import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../core/blend.dart';
import '../core/raster.dart';
import '../engine/document.dart';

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
    final frames = <Frame>[];
    for (final f in (m['frames'] as List)) {
      final layers = <PaintLayer>[];
      for (final l in (f['layers'] as List)) {
        final entry = archive.findFile(l['file'] as String);
        final raster = entry != null
            ? Raster.fromPng(Uint8List.fromList(entry.content as List<int>))
            : null;
        layers.add(PaintLayer(
          id: l['id'] as String,
          name: l['name'] as String,
          raster: raster ?? Raster(m['width'] as int, m['height'] as int),
          opacity: (l['opacity'] as num).toDouble(),
          blend: PixBlend.values[(l['blend'] as int).clamp(0, PixBlend.values.length - 1)],
          visible: l['visible'] as bool,
          locked: l['locked'] as bool,
          alphaLock: l['alphaLock'] as bool,
          clipped: l['clipped'] as bool,
        ));
      }
      if (layers.isEmpty) {
        layers.add(PaintLayer(
            id: 'base', name: 'Layer 1', raster: Raster(m['width'] as int, m['height'] as int)));
      }
      frames.add(Frame(layers: layers, activeIndex: f['activeIndex'] as int));
    }
    final doc = PaintDocument(
      width: m['width'] as int,
      height: m['height'] as int,
      frames: frames,
      name: m['name'] as String,
      frameIndex: (m['frameIndex'] as int).clamp(0, frames.length - 1),
      created: DateTime.fromMillisecondsSinceEpoch(m['created'] as int),
    );
    return doc;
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