import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../core/blend.dart';
import '../core/raster.dart';
import '../engine/document.dart';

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
      } catch (_) {}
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

  /// Writes the project. Layer pixel snapshots and metadata are captured
  /// synchronously before the first await so the files always describe one
  /// consistent state of [doc], while heavy PNG/ZIP encoding runs off the
  /// UI thread via [compute]. Unchanged layers reuse cached PNG bytes.
  Future<void> save(PaintDocument doc, String id, {Raster? thumbnail}) async {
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
    await _writeAtomic(File('${pdir.path}/project.pix'), encoded.zip);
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
    final archive = ZipDecoder().decodeBytes(await file.readAsBytes());
    final manifestEntry = archive.findFile('manifest.json');
    if (manifestEntry == null) return null;
    final m = jsonDecode(utf8.decode(manifestEntry.content as List<int>))
        as Map<String, dynamic>;
    final rawFrames = (m['frames'] as List?) ?? const [];
    final frames = <Frame>[];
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
        layers.add(PaintLayer(
          id: (lMap['id'] as String?) ?? 'layer',
          name: (lMap['name'] as String?) ?? 'Layer',
          raster: raster ?? Raster(m['width'] as int, m['height'] as int),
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
            id: 'base',
            name: 'Layer 1',
            raster: Raster(m['width'] as int, m['height'] as int)));
      }
      final rawActiveIndex = (fMap['activeIndex'] as int?) ?? 0;
      final activeIndex = rawActiveIndex.clamp(0, layers.length - 1);
      frames.add(Frame(layers: layers, activeIndex: activeIndex));
    }
    if (frames.isEmpty) {
      final defaultLayer = PaintLayer(
        id: 'base',
        name: 'Layer 1',
        raster: Raster(m['width'] as int, m['height'] as int),
      );
      frames.add(Frame(layers: [defaultLayer], activeIndex: 0));
    }
    final rawFrameIndex = (m['frameIndex'] as int?) ?? 0;
    final doc = PaintDocument(
      width: m['width'] as int,
      height: m['height'] as int,
      frames: frames,
      name: (m['name'] as String?) ?? 'Untitled',
      frameIndex: rawFrameIndex.clamp(0, frames.length - 1),
      created: m['created'] != null
          ? DateTime.fromMillisecondsSinceEpoch(m['created'] as int)
          : null,
    );
    doc.paperTemplate = (m['paperTemplate'] as String?) ?? 'none';
    doc.paperWarmTint = (m['paperWarmTint'] as bool?) ?? false;
    return doc;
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