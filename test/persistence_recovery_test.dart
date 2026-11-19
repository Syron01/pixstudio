import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/engine/document.dart';
import 'package:pixstudio/state/persistence.dart';

PaintDocument _doc() => PaintDocument(
      width: 24,
      height: 24,
      name: 'Recovered',
      frames: [
        Frame(
          layers: [
            PaintLayer(id: 'base', name: 'Layer 1', raster: Raster(24, 24)),
          ],
        ),
      ],
    );

void main() {
  test('corrupt project.pix falls back to the last backup', () async {
    final dir = Directory.systemTemp.createTempSync('pix_recovery');
    final store = ProjectStore(root: dir);
    final doc = _doc();
    doc.frames[0].layers[0].raster.bytes[0] = 200;
    doc.frames[0].layers[0].raster.bytes[3] = 255;

    await store.save(doc, 'p1');
    // Second save creates project.pix.bak from the first good archive.
    await store.save(doc, 'p1');

    final pix = File('${dir.path}/p1/project.pix');
    expect(pix.existsSync(), isTrue);
    pix.writeAsBytesSync([1, 2, 3, 4]);

    final loaded = await store.load('p1');
    expect(loaded, isNotNull);
    expect(loaded!.name, 'Recovered');
    expect(loaded.frames[0].layers.first.raster.bytes[0], 200);

    dir.deleteSync(recursive: true);
  });

  test('a corrupt archive with no backup throws ProjectLoadException',
      () async {
    final dir = Directory.systemTemp.createTempSync('pix_recovery_bad');
    final store = ProjectStore(root: dir);
    final pdir = Directory('${dir.path}/bad')..createSync(recursive: true);
    File('${pdir.path}/project.pix').writeAsBytesSync([9, 9, 9]);

    await expectLater(store.load('bad'), throwsA(isA<ProjectLoadException>()));

    dir.deleteSync(recursive: true);
  });
}
