import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'platform/app_log.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  AppLog.init();

  FlutterError.onError = (details) {
    AppLog.log('FlutterError', details.exception, details.stack);
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLog.log('PlatformError', error, stack);
    return true;
  };

  runZonedGuarded(
    () => runApp(const PixStudioApp()),
    (error, stack) => AppLog.log('Uncaught', error, stack),
  );
}
