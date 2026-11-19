import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';

import '../platform/app_log.dart';

class FirebaseServices {
  FirebaseServices._();

  static bool _ready = false;
  static Future<bool>? _pending;

  static bool get ready => _ready;
  static FirebaseAuth get auth => FirebaseAuth.instance;
  static FirebaseFirestore get firestore => FirebaseFirestore.instance;
  static FirebaseDatabase get db => FirebaseDatabase.instance;

  static Future<bool> init() {
    if (_ready) return Future.value(true);
    return _pending ??= _doInit();
  }

  static Future<bool> _doInit() async {
    try {
      await Firebase.initializeApp();
      _ready = true;
      try {
        await FirebaseAuth.instance.setLanguageCode('tr');
      } catch (_) {}
    } catch (err, st) {
      AppLog.log('Firebase init failed', err, st);
      _pending = null;
    }
    return _ready;
  }
}
