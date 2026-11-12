import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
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

  /// Writes the project. The archive, metadata and thumbnail are encoded
  /// synchronously before the first await, so the files always describe one
  /// consistent state of [doc] even if it keeps changing during the write.
  /// Each file is written to a temp file and renamed into place, so a crash
  /// mid-save never leaves a truncated project behind.
  Future<void> save(PaintDocument doc, String id, {Raster? thumbnail}) async {
    final zip = _encodeArchive(doc);
    final meta = utf8.encode(jsonEncode(ProjectMeta(
      id: id,
      name: doc.name,
      width: doc.width,
      height: doc.height,
      created: doc.created,
      modified: DateTime.now(),
      frameCount: doc.frames.length,
    ).toJson()));
    final thumbBytes = thumbnail?.encodePng();

    final dir = await root();
    final pdir = Directory('${dir.path}/$id');
    if (!await pdir.exists()) await pdir.create(recursive: true);
    await _writeAtomic(File('${pdir.path}/project.pix'), zip);
    await _writeAtomic(File('${pdir.path}/meta.json'), meta);
    if (thumbBytes != null) {
      await _writeAtomic(File('${pdir.path}/thumb.png'), thumbBytes);
    }
  }

  static List<int> _encodeArchive(PaintDocument doc) {
    final archive = Archive();
    final manifest = <String, dynamic>{
      'name': doc.name,
      'width': doc.width,
      'height': doc.height,
      'created': doc.created.millisecondsSinceEpoch,
      'frameIndex': doc.frameIndex,
      'frames': doc.frames
          .map((f) => {
                'activeIndex': f.activeIndex,
                'layers': f.layers
                    .map((l) => {
                          'id': l.id,
                          'name': l.name,
                          'opacity': l.opacity,
                          'blend': l.blend.index,
                          'visible': l.visible,
                          'locked': l.locked,
                          'alphaLock': l.alphaLock,
                          'clipped': l.clipped,
                          'file': '${l.id}.png',
                        })
                    .toList(),
              })
          .toList(),
    };
    final manifestBytes = utf8.encode(jsonEncode(manifest));
    archive.addFile(ArchiveFile('manifest.json', manifestBytes.length, manifestBytes));
    for (final f in doc.frames) {
      for (final l in f.layers) {
        final png = l.raster.encodePng();
        archive.addFile(ArchiveFile('${l.id}.png', png.length, png));
      }
    }
    return ZipEncoder().encode(archive);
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