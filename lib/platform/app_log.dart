import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Minimal rotating file log. Failures are swallowed on purpose: logging must
/// never take the app down.
class AppLog {
  AppLog._();

  static File? _file;
  static final List<String> _pending = [];
  static bool _writing = false;
  static const int _maxBytes = 256 * 1024;

  static Future<void> init([Directory? directory]) async {
    try {
      final dir = directory ?? Directory('${(await getApplicationSupportDirectory()).path}/logs');
      if (!await dir.exists()) await dir.create(recursive: true);
      final file = File('${dir.path}/app.log');
      if (await file.exists() && await file.length() > _maxBytes) {
        final old = File('${file.path}.1');
        if (await old.exists()) await old.delete();
        await file.rename(old.path);
      }
      _file = file;
    } catch (_) {}
  }

  static void log(String message, [Object? error, StackTrace? stack]) {
    final line = StringBuffer('[${DateTime.now().toIso8601String()}] $message');
    if (error != null) line.write(' | $error');
    if (stack != null) line.write('\n$stack');
    _pending.add(line.toString());
    if (_writing) return;
    _writing = true;
    unawaited(_flush());
  }

  static Future<void> _flush() async {
    try {
      while (_pending.isNotEmpty) {
        final file = _file;
        if (file == null) {
          _pending.clear();
          break;
        }
        final chunk = '${_pending.join('\n')}\n';
        _pending.clear();
        await file.writeAsString(chunk, mode: FileMode.append, flush: true);
        if (await file.length() > _maxBytes * 2) {
          final old = File('${file.path}.1');
          try {
            if (await old.exists()) await old.delete();
            await file.rename(old.path);
          } catch (_) {}
        }
      }
    } catch (_) {
    } finally {
      _writing = false;
    }
  }
}
