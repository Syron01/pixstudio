import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads the real app fonts + Material icons so screenshots are legible.
Future<void> loadFonts() async {
  Future<void> load(String family, List<String> paths) async {
    final l = FontLoader(family);
    for (final p in paths) {
      final bytes = File(p).readAsBytesSync();
      l.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await l.load();
  }

  final sdk = Platform.environment['FLUTTER_ROOT'] ?? 'C:/flutter';
  final mf = '$sdk/bin/cache/artifacts/material_fonts';
  await load('Manrope', ['assets/fonts/Manrope.ttf']);
  await load('Space Grotesk', ['assets/fonts/SpaceGrotesk.ttf']);
  await load('Roboto', ['$mf/roboto-regular.ttf', '$mf/roboto-medium.ttf', '$mf/roboto-bold.ttf']);
  await load('MaterialIcons', ['$mf/materialicons-regular.otf']);
}

final GlobalKey shotKey = GlobalKey();

/// Wraps the app so it can be captured.
Widget shotRoot(Widget child) => RepaintBoundary(key: shotKey, child: child);

void setSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
}

/// Writes the current frame to test/shots/`name`.png.
Future<void> shot(WidgetTester tester, String name) async {
  await tester.pump(const Duration(milliseconds: 50));
  await tester.runAsync(() async {
    final b = shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 1);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory('test/shots').createSync(recursive: true);
    File('test/shots/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
}
