import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_database/firebase_database.dart';

/// Metadata for a project stored in the cloud. The heavy bytes live in RTDB
/// chunks (Cloud Storage requires the paid Blaze plan on new projects).
class CloudProjectInfo {
  const CloudProjectInfo({
    required this.id,
    required this.name,
    required this.width,
    required this.height,
    required this.sizeBytes,
    required this.chunkCount,
    required this.sha256,
    required this.updatedAt,
    this.thumbB64,
  });

  final String id;
  final String name;
  final int width;
  final int height;
  final int sizeBytes;
  final int chunkCount;
  final String sha256;
  final int updatedAt;
  final String? thumbB64;

  Map<String, dynamic> toMetadata() => {
        'name': name,
        'width': width,
        'height': height,
        'sizeBytes': sizeBytes,
        'chunkCount': chunkCount,
        'sha256': sha256,
        'updatedAt': updatedAt,
        if (thumbB64 != null) 'thumbB64': thumbB64,
      };

  static CloudProjectInfo fromMap(String id, Map<String, dynamic> m) {
    return CloudProjectInfo(
      id: id,
      name: (m['name'] as String?) ?? 'Untitled',
      width: (m['width'] as num?)?.toInt() ?? 0,
      height: (m['height'] as num?)?.toInt() ?? 0,
      sizeBytes: (m['sizeBytes'] as num?)?.toInt() ?? 0,
      chunkCount: (m['chunkCount'] as num?)?.toInt() ?? 0,
      sha256: (m['sha256'] as String?) ?? '',
      updatedAt: (m['updatedAt'] as num?)?.toInt() ?? 0,
      thumbB64: m['thumbB64'] as String?,
    );
  }
}

abstract class CloudBackend {
  Future<List<CloudProjectInfo>> listProjects(String uid);
  Future<CloudProjectInfo?> getProject(String uid, String id);
  Future<void> writeProject(
      String uid, CloudProjectInfo info, List<String> chunksB64);
  Future<List<String>?> readChunks(String uid, String id, int count);
  Future<void> deleteProject(String uid, String id);
  Future<void> createShare(
      String code, String uid, CloudProjectInfo info, List<String> chunksB64);
  Future<({CloudProjectInfo info, List<String> chunks})?> readShare(
      String code);
  Future<void> deleteShare(String code);
  Future<void> deleteUserData(String uid);
}

class FirebaseCloudBackend implements CloudBackend {
  FirebaseFirestore get _fs => FirebaseFirestore.instance;
  FirebaseDatabase get _db => FirebaseDatabase.instance;

  CollectionReference<Map<String, dynamic>> _projects(String uid) =>
      _fs.collection('users').doc(uid).collection('cloudProjects');

  static Map<String, String> _chunkMap(List<String> chunks) => {
        for (var i = 0; i < chunks.length; i++) 'c$i': chunks[i],
      };

  static List<String>? _readChunkList(Object? value, int count) {
    if (value is! Map) return null;
    final map = Map<Object?, Object?>.from(value);
    final out = <String>[];
    for (var i = 0; i < count; i++) {
      final chunk = map['c$i'];
      if (chunk is! String) return null;
      out.add(chunk);
    }
    return out;
  }

  @override
  Future<List<CloudProjectInfo>> listProjects(String uid) async {
    final snap =
        await _projects(uid).orderBy('updatedAt', descending: true).limit(100).get();
    return [
      for (final doc in snap.docs) CloudProjectInfo.fromMap(doc.id, doc.data()),
    ];
  }

  @override
  Future<CloudProjectInfo?> getProject(String uid, String id) async {
    final snap = await _projects(uid).doc(id).get();
    final data = snap.data();
    return data == null ? null : CloudProjectInfo.fromMap(id, data);
  }

  @override
  Future<void> writeProject(
      String uid, CloudProjectInfo info, List<String> chunksB64) async {
    await _db.ref('blobs/$uid/${info.id}').set(_chunkMap(chunksB64));
    await _projects(uid).doc(info.id).set(info.toMetadata());
  }

  @override
  Future<List<String>?> readChunks(String uid, String id, int count) async {
    final snap = await _db.ref('blobs/$uid/$id').get();
    return _readChunkList(snap.value, count);
  }

  @override
  Future<void> deleteProject(String uid, String id) async {
    await _projects(uid).doc(id).delete();
    await _db.ref('blobs/$uid/$id').remove();
  }

  @override
  Future<void> createShare(
      String code, String uid, CloudProjectInfo info, List<String> chunksB64) async {
    await _db.ref('shares/$code').set({'ownerId': uid, ..._chunkMap(chunksB64)});
    await _fs.collection('shares').doc(code).set({
      'ownerId': uid,
      ...info.toMetadata(),
      'createdAt': FieldValue.serverTimestamp(),
      'expiresAt': Timestamp.fromDate(DateTime.now().add(const Duration(days: 30))),
      'revoked': false,
    });
  }

  @override
  Future<({CloudProjectInfo info, List<String> chunks})?> readShare(
      String code) async {
    final doc = await _fs.collection('shares').doc(code).get();
    final data = doc.data();
    if (data == null) return null;
    if (data['revoked'] == true) return null;
    final expires = data['expiresAt'];
    if (expires is Timestamp && expires.toDate().isBefore(DateTime.now())) {
      return null;
    }
    final info = CloudProjectInfo.fromMap(code, data);
    final snap = await _db.ref('shares/$code').get();
    final chunks = _readChunkList(snap.value, info.chunkCount);
    if (chunks == null) return null;
    return (info: info, chunks: chunks);
  }

  @override
  Future<void> deleteShare(String code) async {
    await _fs.collection('shares').doc(code).delete();
    await _db.ref('shares/$code').remove();
  }

  @override
  Future<void> deleteUserData(String uid) async {
    final snap = await _projects(uid).get();
    for (final doc in snap.docs) {
      await doc.reference.delete();
    }
    await _fs.collection('users').doc(uid).delete();
    await _db.ref('blobs/$uid').remove();
  }
}
