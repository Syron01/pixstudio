import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;

import '../core/raster.dart';

class Exporter {
  static Future<bool> saveBytes(Uint8List bytes, String fileName) async {
    final uri = await FilePicker.saveFile(fileName: fileName, bytes: bytes);
    return uri != null;
  }

  static Future<Raster?> pickImage() async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return null;
    final bytes = await files.first.readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    return Raster.fromImage(decoded);
  }

  static Uint8List encodeGif(List<Raster> frames, double fps) {
    final encoder = img.GifEncoder();
    final duration = (100 / fps).round().clamp(2, 255);
    for (final f in frames) {
      final image = img.Image.fromBytes(
          width: f.width,
          height: f.height,
          bytes: f.bytes.buffer,
          numChannels: 4,
          order: img.ChannelOrder.rgba);
      encoder.addFrame(image, duration: duration);
    }
    encoder.repeat = 0;
    final out = encoder.finish();
    return Uint8List.fromList(out ?? []);
  }
}