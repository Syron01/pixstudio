import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/app_log.dart';
import '../state/persistence.dart';
import 'auth_service.dart';
import 'cloud_backend.dart';

/// Cloud backup on the Spark plan: metadata in Firestore, bytes as base64
/// chunks in RTDB (Cloud Storage requires Blaze for new projects).
class CloudSyncService extends ChangeNotifier {
  CloudSyncService({CloudBackend? backend, this.uidOverride})
      : _backend = backend ?? FirebaseCloudBackend();

  static final CloudSyncService instance = CloudSyncService();

  static const int maxProjectBytes = 8 * 1024 * 1024;
  static const int chunkBytes = 400 * 1024;
  static const int maxThumbBase64 = 300 * 1024;
  static const String _autoBackupKey = 'cloud.autoBackup';
  static const String _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  final CloudBackend _backend;
  final String? uidOverride;
  final Map<String, DateTime> _lastAuto = {};
  final Set<String> _autoInFlight = {};

  bool busy = false;
  String? error;
  bool autoBackup = false;
  bool _prefsLoaded = false;
  List<CloudProjectInfo> cloudProjects = const [];

  int get usedBytes =>
      cloudProjects.fold<int>(0, (sum, p) => sum + p.sizeBytes);

  Future<String?> _uid() async {
    if (uidOverride != null) return uidOverride;
    await AuthService.instance.init();
    return AuthService.instance.user?.uid;
  }

  Future<void> loadPrefs() async {
    if (_prefsLoaded) return;
    _prefsLoaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      autoBackup = p.getBool(_autoBackupKey) ?? false;
    } catch (_) {}
    notifyListeners();
  }

  Future<void> setAutoBackup(bool value) async {
    autoBackup = value;
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_autoBackupKey, value);
    } catch (_) {}
  }

  static String newShareCode() {
    final rnd = Random.secure();
    return String.fromCharCodes([
      for (var i = 0; i < 8; i++)
        _codeAlphabet.codeUnitAt(rnd.nextInt(_codeAlphabet.length)),
    ]);
  }

  static List<String> encodeChunks(Uint8List bytes) {
    final out = <String>[];
    for (var offset = 0; offset < bytes.length; offset += chunkBytes) {
      final end = (offset + chunkBytes).clamp(0, bytes.length);
      out.add(base64Encode(Uint8List.sublistView(bytes, offset, end)));
    }
    return out;
  }

  static Uint8List? decodeChunks(List<String> chunks) {
    try {
      final builder = BytesBuilder(copy: false);
      for (final chunk in chunks) {
        builder.add(base64Decode(chunk));
      }
      return builder.takeBytes();
    } catch (_) {
      return null;
    }
  }

  Future<String?> _thumbB64(ProjectStore store, String id) async {
    try {
      final file = await store.thumbFile(id);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      if (bytes.length > maxThumbBase64) return null;
      return base64Encode(bytes);
    } catch (_) {
      return null;
    }
  }

  Future<bool> backup(ProjectStore store, String id, String name,
      {int width = 0, int height = 0}) async {
    if (busy) return false;
    final uid = await _uid();
    if (uid == null) {
      error = 'sign-in-required';
      notifyListeners();
      return false;
    }
    busy = true;
    error = null;
    notifyListeners();
    try {
      final bytes = await store.packageBytes(id);
      if (bytes == null) {
        error = 'project-missing';
        return false;
      }
      if (bytes.length > maxProjectBytes) {
        error = 'too-large';
        return false;
      }
      final hash = sha256.convert(bytes).toString();
      final existing = await _backend.getProject(uid, id);
      if (existing?.sha256 == hash) return true;
      final chunks = encodeChunks(bytes);
      final info = CloudProjectInfo(
        id: id,
        name: name,
        width: width,
        height: height,
        sizeBytes: bytes.length,
        chunkCount: chunks.length,
        sha256: hash,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
        thumbB64: await _thumbB64(store, id),
      );
      await _backend.writeProject(uid, info, chunks);
      await refresh();
      return true;
    } catch (err, st) {
      error = 'failed';
      AppLog.log('Cloud backup failed', err, st);
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<bool> refresh() async {
    final uid = await _uid();
    if (uid == null) {
      error = 'sign-in-required';
      notifyListeners();
      return false;
    }
    try {
      cloudProjects = await _backend.listProjects(uid);
      notifyListeners();
      return true;
    } catch (err, st) {
      error = 'failed';
      AppLog.log('Cloud list failed', err, st);
      notifyListeners();
      return false;
    }
  }

  Future<String?> restore(ProjectStore store, String cloudId) async {
    final uid = await _uid();
    if (uid == null) {
      error = 'sign-in-required';
      notifyListeners();
      return null;
    }
    busy = true;
    error = null;
    notifyListeners();
    try {
      final info = await _backend.getProject(uid, cloudId);
      if (info == null) {
        error = 'not-found';
        return null;
      }
      final newId = await _import(store, info, await _backend.readChunks(uid, cloudId, info.chunkCount));
      return newId;
    } catch (err, st) {
      error = 'failed';
      AppLog.log('Cloud restore failed', err, st);
      return null;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<String?> _import(
    ProjectStore store,
    CloudProjectInfo info,
    List<String>? chunks,
  ) async {
    if (chunks == null) {
      error = 'chunks-missing';
      return null;
    }
    final bytes = decodeChunks(chunks);
    if (bytes == null || sha256.convert(bytes).toString() != info.sha256) {
      error = 'corrupt';
      return null;
    }
    Uint8List? thumb;
    final b64 = info.thumbB64;
    if (b64 != null && b64.isNotEmpty) {
      try {
        thumb = base64Decode(b64);
      } catch (_) {}
    }
    return store.importBytes(bytes, info.name, thumbBytes: thumb);
  }

  Future<String?> share(ProjectStore store, String id, String name) async {
    final uid = await _uid();
    if (uid == null) {
      error = 'sign-in-required';
      notifyListeners();
      return null;
    }
    busy = true;
    error = null;
    notifyListeners();
    try {
      final bytes = await store.packageBytes(id);
      if (bytes == null) {
        error = 'project-missing';
        return null;
      }
      if (bytes.length > maxProjectBytes) {
        error = 'too-large';
        return null;
      }
      final chunks = encodeChunks(bytes);
      final info = CloudProjectInfo(
        id: id,
        name: name,
        width: 0,
        height: 0,
        sizeBytes: bytes.length,
        chunkCount: chunks.length,
        sha256: sha256.convert(bytes).toString(),
        updatedAt: DateTime.now().millisecondsSinceEpoch,
        thumbB64: await _thumbB64(store, id),
      );
      for (var attempt = 0; attempt < 3; attempt++) {
        final code = newShareCode();
        try {
          await _backend.createShare(code, uid, info, chunks);
          return code;
        } catch (err, st) {
          AppLog.log('Share create attempt failed', err, st);
        }
      }
      error = 'failed';
      return null;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<String?> importShare(ProjectStore store, String rawCode) async {
    final code = rawCode.trim().toUpperCase();
    if (code.length != 8) {
      error = 'invalid-code';
      notifyListeners();
      return null;
    }
    if (await _uid() == null) {
      error = 'sign-in-required';
      notifyListeners();
      return null;
    }
    busy = true;
    error = null;
    notifyListeners();
    try {
      ({CloudProjectInfo info, List<String> chunks})? share;
      try {
        share = await _backend.readShare(code);
      } catch (_) {
        // Rules deny reading missing/expired codes; treat as not found.
        share = null;
      }
      if (share == null) {
        error = 'code-not-found';
        return null;
      }
      final newId = await _import(store, share.info, share.chunks);
      return newId;
    } catch (err, st) {
      error = 'failed';
      AppLog.log('Share import failed', err, st);
      return null;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<bool> deleteCloudProject(String cloudId) async {
    final uid = await _uid();
    if (uid == null) return false;
    try {
      await _backend.deleteProject(uid, cloudId);
      await refresh();
      return true;
    } catch (err, st) {
      error = 'failed';
      AppLog.log('Cloud delete failed', err, st);
      notifyListeners();
      return false;
    }
  }

  /// Called after every successful local save. Throttled per project so a long
  /// drawing session cannot hammer the free Firestore quota.
  Future<bool> maybeAutoBackup(ProjectStore store, String id, String name,
      {int width = 0, int height = 0}) async {
    if (!autoBackup || !AuthService.instance.signedIn) return false;
    if (_autoInFlight.contains(id)) return false;
    final last = _lastAuto[id];
    final now = DateTime.now();
    if (last != null && now.difference(last).inSeconds < 60) return false;
    _autoInFlight.add(id);
    _lastAuto[id] = now;
    try {
      final ok = await backup(store, id, name, width: width, height: height);
      if (!ok) AppLog.log('Auto backup failed: ${error ?? 'unknown'}');
      return ok;
    } finally {
      _autoInFlight.remove(id);
    }
  }
}
