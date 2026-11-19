import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/engine/document.dart';
import 'package:pixstudio/services/cloud_backend.dart';
import 'package:pixstudio/services/cloud_sync.dart';
import 'package:pixstudio/state/persistence.dart';

class _MemoryBackend implements CloudBackend {
  final Map<String, CloudProjectInfo> meta = {};
  final Map<String, List<String>> chunks = {};
  final Map<String, ({CloudProjectInfo info, List<String> chunks})> shares =
      {};
  int writes = 0;

  @override
  Future<void> createShare(
      String code, String uid, CloudProjectInfo info, List<String> data) async {
    shares[code] = (info: info, chunks: data);
    meta['share:$code'] = info;
  }

  @override
  Future<void> deleteProject(String uid, String id) async {
    meta.remove(id);
    chunks.remove(id);
  }

  @override
  Future<void> deleteShare(String code) async {
    shares.remove(code);
  }

  @override
  Future<void> deleteUserData(String uid) async {
    meta.clear();
    chunks.clear();
  }

  @override
  Future<CloudProjectInfo?> getProject(String uid, String id) async =>
      meta[id];

  @override
  Future<List<CloudProjectInfo>> listProjects(String uid) async =>
      meta.values.toList();

  @override
  Future<List<String>?> readChunks(String uid, String id, int count) async =>
      chunks[id];

  @override
  Future<({CloudProjectInfo info, List<String> chunks})?> readShare(
      String code) async {
    return shares[code];
  }

  @override
  Future<void> writeProject(
      String uid, CloudProjectInfo info, List<String> data) async {
    writes++;
    meta[info.id] = info;
    chunks[info.id] = data;
  }
}

PaintDocument _doc(String name) => PaintDocument(
      width: 48,
      height: 32,
      name: name,
      frames: [
        Frame(
          layers: [
            PaintLayer(id: 'base', name: 'Layer 1', raster: Raster(48, 32)),
          ],
        ),
      ],
    );

void main() {
  test('backup, hash skip, restore and share round-trip', () async {
    final dirA = Directory.systemTemp.createTempSync('pix_cloud_a');
    final dirB = Directory.systemTemp.createTempSync('pix_cloud_b');
    final storeA = ProjectStore(root: dirA);
    final storeB = ProjectStore(root: dirB);
    final backend = _MemoryBackend();
    final service = CloudSyncService(backend: backend, uidOverride: 'u1');

    final doc = _doc('Sunset');
    await storeA.save(doc, 'local1');

    expect(
        await service.backup(storeA, 'local1', 'Sunset',
            width: 48, height: 32),
        isTrue);
    expect(backend.writes, 1);
    expect(backend.meta['local1']!.sha256.length, 64);

    // Unchanged bytes must not upload again.
    expect(
        await service.backup(storeA, 'local1', 'Sunset',
            width: 48, height: 32),
        isTrue);
    expect(backend.writes, 1);

    final restoredId = await service.restore(storeB, 'local1');
    expect(restoredId, isNotNull);
    final restored = await storeB.load(restoredId!);
    expect(restored, isNotNull);
    expect(restored!.name, 'Sunset');

    final code = await service.share(storeA, 'local1', 'Sunset');
    expect(code, isNotNull);
    final importedId = await service.importShare(storeB, code!);
    expect(importedId, isNotNull);
    final imported = await storeB.load(importedId!);
    expect(imported!.name, 'Sunset');

    await service.deleteCloudProject('local1');
    expect(backend.meta.containsKey('local1'), isFalse);

    dirA.deleteSync(recursive: true);
    dirB.deleteSync(recursive: true);
  });

  test('files larger than 8 MB are rejected', () async {
    final dir = Directory.systemTemp.createTempSync('pix_cloud_big');
    final store = ProjectStore(root: dir);
    final service = CloudSyncService(backend: _MemoryBackend(), uidOverride: 'u1');

    // Fake a large archive directly in the project folder.
    final pdir = Directory('${dir.path}/big')..createSync(recursive: true);
    File('${pdir.path}/project.pix')
        .writeAsBytesSync(List.filled(CloudSyncService.maxProjectBytes + 1, 1));

    expect(await service.backup(store, 'big', 'Big'), isFalse);
    expect(service.error, 'too-large');

    dir.deleteSync(recursive: true);
  });
}
