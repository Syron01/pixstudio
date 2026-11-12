import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/engine/document.dart';
import 'package:pixstudio/state/editor_controller.dart';
import 'package:pixstudio/state/persistence.dart';

/// Controller over a fresh [w] x [h] document with one empty layer. Saves go to
/// a temp directory, never to the app's support folder.
EditorController makeEditor({int w = 64, int h = 64, Directory? root}) {
  final doc = PaintDocument(
    width: w,
    height: h,
    frames: [
      Frame(layers: [
        PaintLayer(id: 'base', name: 'Layer 1', raster: Raster(w, h)),
      ]),
    ],
  );
  final c = EditorController(
    doc: doc,
    projectId: 'test',
    store: ProjectStore(root: root ?? tempRoot('editor')),
  );
  c.timelapseEnabled = false;
  c.pressureEnabled = false;
  return c;
}

Directory tempRoot(String tag) =>
    Directory.systemTemp.createTempSync('pix_${tag}_');

/// Number of pixels with alpha above zero.
int opaqueCount(Raster r) {
  var n = 0;
  for (var i = 3; i < r.bytes.length; i += 4) {
    if (r.bytes[i] > 0) n++;
  }
  return n;
}

/// Sum of all alpha bytes.
int alphaSum(Raster r) {
  var s = 0;
  for (var i = 3; i < r.bytes.length; i += 4) {
    s += r.bytes[i];
  }
  return s;
}

Color pickedColor(Raster r, int x, int y) {
  final i = r.idx(x, y);
  return Color.fromARGB(r.bytes[i + 3], r.bytes[i], r.bytes[i + 1], r.bytes[i + 2]);
}
