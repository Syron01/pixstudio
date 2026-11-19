import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../firebase/firebase_bootstrap.dart';
import '../firebase/firebase_config.dart';
import '../platform/app_log.dart';

class AuthService extends ChangeNotifier {
  AuthService._();
  static final AuthService instance = AuthService._();

  bool _initialized = false;
  bool _gsiReady = false;
  StreamSubscription<User?>? _sub;
  bool busy = false;
  String? error;

  User? get user =>
      FirebaseServices.ready ? FirebaseServices.auth.currentUser : null;
  bool get signedIn => user != null;
  bool get available => FirebaseServices.ready;

  Future<bool> init() async {
    if (_initialized) return FirebaseServices.ready;
    _initialized = true;
    final ok = await FirebaseServices.init();
    if (!ok) return false;
    _sub ??= FirebaseServices.auth.authStateChanges().listen((u) {
      if (u != null) unawaited(_ensureUserDoc(u));
      notifyListeners();
    });
    notifyListeners();
    return true;
  }

  Future<void> _ensureUserDoc(User u) async {
    try {
      await FirebaseServices.firestore.collection('users').doc(u.uid).set({
        'name': u.displayName ?? '',
        'email': u.email ?? '',
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      }, SetOptions(merge: true));
    } catch (err, st) {
      AppLog.log('User profile write failed', err, st);
    }
  }

  Future<AuthCredential> _googleCredential() async {
    final gsi = GoogleSignIn.instance;
    if (!_gsiReady) {
      await gsi.initialize(
        serverClientId:
            kGoogleWebClientId.isEmpty ? null : kGoogleWebClientId,
      );
      _gsiReady = true;
    }
    final account = await gsi.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw StateError('Google did not return an id token');
    }
    return GoogleAuthProvider.credential(idToken: idToken);
  }

  Future<bool> signInWithGoogle() async {
    if (busy) return false;
    if (!await init()) {
      error = 'unavailable';
      notifyListeners();
      return false;
    }
    busy = true;
    error = null;
    notifyListeners();
    try {
      final credential = await _googleCredential();
      await FirebaseServices.auth.signInWithCredential(credential);
      return true;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return false;
      error = 'failed';
      AppLog.log('Google sign-in failed: ${e.code.name}', e);
      return false;
    } catch (err, st) {
      error = 'failed';
      AppLog.log('Google sign-in failed', err, st);
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await FirebaseServices.auth.signOut();
    notifyListeners();
  }

  Future<bool> deleteAccount() async {
    if (busy) return false;
    if (!await init() || FirebaseServices.auth.currentUser == null) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      final u = FirebaseServices.auth.currentUser!;
      await _wipeUserData(u.uid);
      try {
        await u.delete();
      } on FirebaseAuthException catch (e) {
        if (e.code != 'requires-recent-login') rethrow;
        final credential = await _googleCredential();
        await u.reauthenticateWithCredential(credential);
        await u.delete();
      }
      return true;
    } catch (err, st) {
      error = 'delete-failed';
      AppLog.log('Account deletion failed', err, st);
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> _wipeUserData(String uid) async {
    final fs = FirebaseServices.firestore;
    final projects = await fs
        .collection('users')
        .doc(uid)
        .collection('cloudProjects')
        .get();
    for (final doc in projects.docs) {
      await doc.reference.delete();
    }
    await fs.collection('users').doc(uid).delete();
    try {
      await FirebaseServices.db.ref('blobs/$uid').remove();
    } catch (_) {}
  }
}
