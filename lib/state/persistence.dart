import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../core/blend.dart';
import '../core/raster.dart';
import '../engine/document.dart';
import '../platform/app_log.dart';

class ProjectLoadException implements Exception {
  const ProjectLoadException(this.message);
  final String message;

  @override
  String toString() => 'ProjectLoadException: $message';
}

extension PaintDocumentGoodnotes on PaintDocument {
  static final _templateExpando = Expando<String>();
  static final _warmTintExpando = Expando<bool>();

  String get paperTemplate => _templateExpando[this] ?? 'none';
  set paperTemplate(String val) => _templateExpando[this] = val;

  bool get paperWarmTint => _warmTintExpando[this] ?? false;
  set paperWarmTint(bool val) => _warmTintExpando[this] = val;
}

class ProjectMeta {
  ProjectMeta({
    required this.id,
    required this.name,
    required this.width,
    required this.height,
    required this.created,
    required this.modified,
    this.frameCount = 1,
  });
  final String id;
  String name;
  final int width, height;
  final DateTime created, modified;
  final int frameCount;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'width': width,
        'height': height,
        'created': created.millisecondsSinceEpoch,
        'modified': modified.millisecondsSinceEpoch,
        'frameCount': frameCount,
      };

  static ProjectMeta fromJson(Map<String, dynamic> j) => ProjectMeta(
        id: j['id'] as String,
        name: j['name'] as String,
        width: j['width'] as int,
        height: j['height'] as int,
        created: DateTime.fromMillisecondsSinceEpoch(j['created'] as int),
        modified: DateTime.fromMillisecondsSinceEpoch(j['modified'] as int),
        frameCount: (j['frameCount'] as int?) ?? 1,
      );
}

class ProjectStore {
  ProjectStore({Directory? root}) {
    _root = root;
  }
  Directory? _root;

  Future<Directory> root() async {
    if (_root != null) return _root!;
    final support = await getApplicationSupportDirectory();
    final dir = Directory('${support.path}/projects');
    if (!await dir.exists()) await dir.create(recursive: true);
    _root = dir;
    return dir;
  }

  Future<List<ProjectMeta>> list() async {
    final dir = await root();
    final out = <ProjectMeta>[];
    await for (final e in dir.list()) {
      if (e is! Directory) continue;
      final metaFile = File('${e.path}/meta.json');
      if (!await metaFile.exists()) continue;
      try {
        out.add(ProjectMeta.fromJson(
            jsonDecode(await metaFile.readAsString()) as Map<String, dynamic>));
      } catch (err, st) {
        AppLog.log('Unreadable project meta: ${e.path}', err, st);
      }
    }
    out.sort((a, b) => b.modified.compareTo(a.modified));
    return out;
  }

  Future<File> thumbFile(String id) async {
    final dir = await root();
    return File('${dir.path}/$id/thumb.png');
  }

  final Map<String, ({int version, int identity, int rev, List<int> png})>
      _pngCache = {};

  static List<List<String>> _layerFileNames(PaintDocument doc) {
    final idCounts = <String, int>{};
    for (final f in doc.frames) {
      for (final l in f.layers) {
        idCounts[l.id] = (idCounts[l.id] ?? 0) + 1;
      }
    }
    final used = <String>{};
    return [
      for (var fi = 0; fi < doc.frames.length; fi++)
        [
          for (var li = 0; li < doc.frames[fi].layers.length; li++)
            () {
              final id = doc.frames[fi].layers[li].id;
              var name =
                  (idCounts[id] ?? 0) > 1 ? 'f${fi}_$id.png' : '$id.png';
              if (!used.add(name)) {
                name = 'f${fi}_${li}_$id.png';
                used.add(name);
              }
              return name;
            }()
        ]
    ];
  }

  static final Map<String, Future<void>> _writeLocks = {};

  /// Writes the project. Layer pixel snapshots and metadata are captured
  /// synchronously before the first await so the files always describe one
  /// consistent state of [doc], while heavy PNG/ZIP encoding runs off the
  /// UI thread via [compute]. Unchanged layers reuse cached PNG bytes.
  /// Writes for one project are serialized so concurrent saves cannot fight
  /// over the temp file.
  Future<void> save(PaintDocument doc, String id, {Raster? thumbnail}) {
    final prev = _writeLocks[id] ?? Future<void>.value();
    final run = prev.then((_) => _saveImpl(doc, id, thumbnail: thumbnail),
        onError: (_) => _saveImpl(doc, id, thumbnail: thumbnail));
    _writeLocks[id] = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<void> _saveImpl(PaintDocument doc, String id,
      {Raster? thumbnail}) async {
    final fileNames = _layerFileNames(doc);
    final layers = <({
      String key,
      String file,
      int version,
      int identity,
      int rev,
      int width,
      int height,
      Uint8List? rawBytes,
      List<int>? cachedPng,
    })>[];
    for (var fi = 0; fi < doc.frames.length; fi++) {
      final f = doc.frames[fi];
      for (var li = 0; li < f.layers.length; li++) {
        final l = f.layers[li];
        final fileName = fileNames[fi][li];
        final cacheKey = '$id:$fi:$li:${l.id}';
        final ident = identityHashCode(l.raster);
        final rrev = l.raster.rev;
        final hit = _pngCache[cacheKey];
        if (hit != null &&
            hit.version == l.version &&
            hit.identity == ident &&
            hit.rev == rrev) {
          layers.add((
            key: cacheKey,
            file: fileName,
            version: l.version,
            identity: ident,
            rev: rrev,
            width: l.raster.width,
            height: l.raster.height,
            rawBytes: null,
            cachedPng: hit.png,
          ));
        } else {
          layers.add((
            key: cacheKey,
            file: fileName,
            version: l.version,
            identity: ident,
            rev: rrev,
            width: l.raster.width,
            height: l.raster.height,
            rawBytes: Uint8List.fromList(l.raster.bytes),
            cachedPng: null,
          ));
        }
      }
    }

    final manifest = _manifestJson(doc, fileNames);
    final meta = utf8.encode(jsonEncode(ProjectMeta(
      id: id,
      name: doc.name,
      width: doc.width,
      height: doc.height,
      created: doc.created,
      modified: DateTime.now(),
      frameCount: doc.frames.length,
    ).toJson()));
    final thumbSnap = thumbnail == null
        ? null
        : (
            width: thumbnail.width,
            height: thumbnail.height,
            bytes: Uint8List.fromList(thumbnail.bytes),
          );

    final encoded = await compute(_encodeSaveJob, (
      manifest: manifest,
      layers: layers,
      thumb: thumbSnap,
    ));

    for (final item in encoded.newPngs) {
      if (_pngCache.length > 64) _pngCache.remove(_pngCache.keys.first);
      _pngCache[item.key] = (
        version: item.version,
        identity: item.identity,
        rev: item.rev,
        png: item.png,
      );
    }

    final dir = await root();
    final pdir = Directory('${dir.path}/$id');
    if (!await pdir.exists()) await pdir.create(recursive: true);
    final pixFile = File('${pdir.path}/project.pix');
    if (await pixFile.exists()) {
      try {
        await pixFile.copy('${pixFile.path}.bak');
      } catch (_) {}
    }
    await _writeAtomic(pixFile, encoded.zip);
    await _writeAtomic(File('${pdir.path}/meta.json'), meta);
    if (encoded.thumbBytes != null) {
      await _writeAtomic(File('${pdir.path}/thumb.png'), encoded.thumbBytes!);
    }
  }

  static ({
    List<int> zip,
    List<int>? thumbBytes,
    List<({String key, int version, int identity, int rev, List<int> png})>
        newPngs,
  }) _encodeSaveJob(
    ({
      String manifest,
      List<({
        String key,
        String file,
        int version,
        int identity,
        int rev,
        int width,
        int height,
        Uint8List? rawBytes,
        List<int>? cachedPng,
      })> layers,
      ({int width, int height, Uint8List bytes})? thumb,
    }) job,
  ) {
    final archive = Archive();
    final manifestBytes = utf8.encode(job.manifest);
    archive.addFile(
        ArchiveFile('manifest.json', manifestBytes.length, manifestBytes));
    final newPngs = <({
      String key,
      int version,
      int identity,
      int rev,
      List<int> png
    })>[];
    for (final l in job.layers) {
      final png = l.cachedPng ??
          Raster.fromBytes(l.width, l.height, l.rawBytes!).encodePng();
      if (l.cachedPng == null) {
        newPngs.add((
          key: l.key,
          version: l.version,
          identity: l.identity,
          rev: l.rev,
          png: png,
        ));
      }
      archive.addFile(ArchiveFile(l.file, png.length, png));
    }
    final zip = ZipEncoder().encode(archive);
    final thumbBytes = job.thumb == null
        ? null
        : Raster.fromBytes(
                job.thumb!.width, job.thumb!.height, job.thumb!.bytes)
            .encodePng();
    return (zip: zip, thumbBytes: thumbBytes, newPngs: newPngs);
  }

  static String _manifestJson(
      PaintDocument doc, List<List<String>> fileNames) {
    final manifest = <String, dynamic>{
      'name': doc.name,
      'width': doc.width,
      'height': doc.height,
      'created': doc.created.millisecondsSinceEpoch,
      'frameIndex': doc.frameIndex,
      'paperTemplate': doc.paperTemplate,
      'paperWarmTint': doc.paperWarmTint,
      'frames': [
        for (var fi = 0; fi < doc.frames.length; fi++)
          {
            'activeIndex': doc.frames[fi].activeIndex,
            'layers': [
              for (var li = 0; li < doc.frames[fi].layers.length; li++)
                {
                  'id': doc.frames[fi].layers[li].id,
                  'name': doc.frames[fi].layers[li].name,
                  'opacity': doc.frames[fi].layers[li].opacity,
                  'blend': doc.frames[fi].layers[li].blend.index,
                  'visible': doc.frames[fi].layers[li].visible,
                  'locked': doc.frames[fi].layers[li].locked,
                  'alphaLock': doc.frames[fi].layers[li].alphaLock,
                  'clipped': doc.frames[fi].layers[li].clipped,
                  'file': fileNames[fi][li],
                }
            ],
          }
      ],
    };
    return jsonEncode(manifest);
  }

  static Future<void> _writeAtomic(File target, List<int> bytes) async {
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(target.path);
  }

  Future<PaintDocument?> load(String id) async {
    final dir = await root();
    var file = File('${dir.path}/$id/project.pix');
    if (!await file.exists()) {
      // A save that crashed after writing the temp file but before the rename.
      file = File('${dir.path}/$id/project.pix.tmp');
      if (!await file.exists()) return null;
    }
    var raw = await file.readAsBytes();
    // Zip + PNG decoding on the UI thread froze large projects for seconds.
    var decoded = await Isolate.run(() => _decodeProjectArchive(raw));
    if (decoded.frames == null) {
      final bak = File('${dir.path}/$id/project.pix.bak');
      if (await bak.exists()) {
        raw = await bak.readAsBytes();
        decoded = await Isolate.run(() => _decodeProjectArchive(raw));
        if (decoded.frames != null) {
          AppLog.log('Project recovered from backup: $id');
          try {
            await _writeAtomic(File('${dir.path}/$id/project.pix'), raw);
          } catch (_) {}
        }
      }
    }
    final frames = decoded.frames;
    if (frames == null) {
      AppLog.log('Project load failed (no valid archive): $id');
      throw const ProjectLoadException('project archive is corrupt');
    }
    if (decoded.total > 0 && decoded.missing * 4 > decoded.total) {
      AppLog.log(
          'Project $id is missing ${decoded.missing} of ${decoded.total} layers');
      throw const ProjectLoadException('too many layers are missing');
    }
    if (decoded.missing > 0) {
      AppLog.log(
          'Project $id opened with ${decoded.missing}/${decoded.total} layers blank');
    }
    final doc = PaintDocument(
      width: decoded.width,
      height: decoded.height,
      frames: frames,
      name: decoded.name,
      frameIndex: decoded.frameIndex.clamp(0, frames.length - 1),
      created: decoded.createdMs != null
          ? DateTime.fromMillisecondsSinceEpoch(decoded.createdMs!)
          : null,
    );
    doc.paperTemplate = decoded.paperTemplate;
    doc.paperWarmTint = decoded.paperWarmTint;
    return doc;
  }

  /// Raw .pix archive bytes for cloud backup.
  Future<Uint8List?> packageBytes(String id) async {
    final dir = await root();
    var file = File('${dir.path}/$id/project.pix');
    if (!await file.exists()) {
      file = File('${dir.path}/$id/project.pix.tmp');
      if (!await file.exists()) return null;
    }
    return file.readAsBytes();
  }

  /// Imports a .pix archive as a NEW project; existing projects are never
  /// overwritten. The archive is validated before anything touches disk.
  Future<String> importBytes(Uint8List zipBytes, String name,
      {Uint8List? thumbBytes}) async {
    if (zipBytes.length > 64 * 1024 * 1024) {
      throw const FormatException('project is too large');
    }
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(zipBytes, verify: true);
    } catch (_) {
      throw const FormatException('project is not a valid archive');
    }
    final manifestEntry = archive.findFile('manifest.json');
    if (manifestEntry == null) {
      throw const FormatException('manifest.json missing');
    }
    final m = jsonDecode(utf8.decode(manifestEntry.content as List<int>))
        as Map<String, dynamic>;
    final width = m['width'];
    final height = m['height'];
    if (width is! int ||
        height is! int ||
        width <= 0 ||
        height <= 0 ||
        width > 8192 ||
        height > 8192) {
      throw const FormatException('invalid canvas size');
    }
    final newId = DateTime.now().microsecondsSinceEpoch.toString();
    final dir = await root();
    final pdir = Directory('${dir.path}/$newId');
    await pdir.create(recursive: true);
    await _writeAtomic(File('${pdir.path}/project.pix'), zipBytes);
    final meta = utf8.encode(jsonEncode(ProjectMeta(
      id: newId,
      name: name.trim().isEmpty ? 'Imported' : name.trim(),
      width: width,
      height: height,
      created: DateTime.now(),
      modified: DateTime.now(),
      frameCount: (m['frames'] as List?)?.length ?? 1,
    ).toJson()));
    await _writeAtomic(File('${pdir.path}/meta.json'), meta);
    if (thumbBytes != null && thumbBytes.isNotEmpty) {
      try {
        await _writeAtomic(File('${pdir.path}/thumb.png'), thumbBytes);
      } catch (_) {}
    }
    await rename(newId, name.trim().isEmpty ? 'Imported' : name.trim());
    return newId;
  }

  /// Lightweight rename that updates [meta.json] and [manifest.json] without
  /// decoding and re-encoding layer PNGs.
  Future<void> rename(String id, String newName) async {
    final dir = await root();
    final pdir = Directory('${dir.path}/$id');
    if (!await pdir.exists()) return;

    // 1. Update meta.json
    final metaFile = File('${pdir.path}/meta.json');
    if (await metaFile.exists()) {
      try {
        final metaJson =
            jsonDecode(await metaFile.readAsString()) as Map<String, dynamic>;
        metaJson['name'] = newName;
        metaJson['modified'] = DateTime.now().millisecondsSinceEpoch;
        await _writeAtomic(metaFile, utf8.encode(jsonEncode(metaJson)));
      } catch (_) {}
    }

    // 2. Update manifest.json inside project.pix without re-encoding PNG layers
    var pixFile = File('${pdir.path}/project.pix');
    if (!await pixFile.exists()) {
      pixFile = File('${pdir.path}/project.pix.tmp');
      if (!await pixFile.exists()) return;
    }

    try {
      final archive = ZipDecoder().decodeBytes(await pixFile.readAsBytes());
      final newArchive = Archive();
      for (final file in archive) {
        if (file.name == 'manifest.json') {
          final manifestMap = jsonDecode(utf8.decode(file.content as List<int>))
              as Map<String, dynamic>;
          manifestMap['name'] = newName;
          final newBytes = utf8.encode(jsonEncode(manifestMap));
          newArchive.addFile(
              ArchiveFile('manifest.json', newBytes.length, newBytes));
        } else {
          newArchive.addFile(file);
        }
      }
      final newZip = ZipEncoder().encode(newArchive);
      await _writeAtomic(File('${pdir.path}/project.pix'), newZip);
    } catch (_) {}
  }

  Future<void> delete(String id) async {
    _pngCache.removeWhere((k, _) => k.startsWith('$id:'));
    final dir = await root();
    final pdir = Directory('${dir.path}/$id');
    if (await pdir.exists()) await pdir.delete(recursive: true);
  }

  Future<String> duplicate(String id, String newName) async {
    final doc = await load(id);
    if (doc == null) throw StateError('project missing');
    doc.name = newName;
    final newId = DateTime.now().microsecondsSinceEpoch.toString();
    await save(doc, newId);
    return newId;
  }
}

/// Zip + per-layer PNG decode, run inside an isolate when a project opens.
/// Returns frames (or `frames == null` when the archive has no manifest).
({
  List<Frame>? frames,
  int frameIndex,
  int width,
  int height,
  String name,
  int? createdMs,
  String paperTemplate,
  bool paperWarmTint,
  int missing,
  int total,
}) _decodeProjectArchive(Uint8List raw) {
  Archive? archive;
  try {
    final candidate = ZipDecoder().decodeBytes(raw);
    if (candidate.findFile('manifest.json') != null) archive = candidate;
  } catch (_) {}
  if (archive == null) {
    return (
      frames: null,
      frameIndex: 0,
      width: 0,
      height: 0,
      name: '',
      createdMs: null,
      paperTemplate: 'none',
      paperWarmTint: false,
      missing: 0,
      total: 0,
    );
  }
  final manifestEntry = archive.findFile('manifest.json')!;
  final m = jsonDecode(utf8.decode(manifestEntry.content as List<int>))
      as Map<String, dynamic>;
  final width = m['width'] as int;
  final height = m['height'] as int;
  final rawFrames = (m['frames'] as List?) ?? const [];
  final frames = <Frame>[];
  var totalLayers = 0;
  var missingLayers = 0;
  for (final f in rawFrames) {
    final fMap = f as Map<String, dynamic>;
    final layers = <PaintLayer>[];
    final rawLayers = (fMap['layers'] as List?) ?? const [];
    for (final l in rawLayers) {
      final lMap = l as Map<String, dynamic>;
      final fileName = lMap['file'] as String?;
      final entry = fileName != null ? archive.findFile(fileName) : null;
      final raster = entry != null
          ? Raster.fromPng(Uint8List.fromList(entry.content as List<int>))
          : null;
      totalLayers++;
      if (raster == null) missingLayers++;
      layers.add(PaintLayer(
        id: (lMap['id'] as String?) ?? 'layer',
        name: (lMap['name'] as String?) ?? 'Layer',
        raster: raster ?? Raster(width, height),
        opacity: ((lMap['opacity'] as num?) ?? 1.0).toDouble(),
        blend: PixBlend.values[((lMap['blend'] as int?) ?? 0)
            .clamp(0, PixBlend.values.length - 1)],
        visible: (lMap['visible'] as bool?) ?? true,
        locked: (lMap['locked'] as bool?) ?? false,
        alphaLock: (lMap['alphaLock'] as bool?) ?? false,
        clipped: (lMap['clipped'] as bool?) ?? false,
      ));
    }
    if (layers.isEmpty) {
      layers.add(PaintLayer(
          id: 'base', name: 'Layer 1', raster: Raster(width, height)));
    }
    final rawActiveIndex = (fMap['activeIndex'] as int?) ?? 0;
    final activeIndex = rawActiveIndex.clamp(0, layers.length - 1);
    frames.add(Frame(layers: layers, activeIndex: activeIndex));
  }
  if (frames.isEmpty) {
    frames.add(Frame(layers: [
      PaintLayer(id: 'base', name: 'Layer 1', raster: Raster(width, height))
    ], activeIndex: 0));
  }
  return (
    frames: frames,
    frameIndex: (m['frameIndex'] as int?) ?? 0,
    width: width,
    height: height,
    name: (m['name'] as String?) ?? 'Untitled',
    createdMs: m['created'] as int?,
    paperTemplate: (m['paperTemplate'] as String?) ?? 'none',
    paperWarmTint: (m['paperWarmTint'] as bool?) ?? false,
    missing: missingLayers,
    total: totalLayers,
  );
}