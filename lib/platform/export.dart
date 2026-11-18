import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;

import '../core/raster.dart';

class Exporter {
  static String sanitizeFileName(String fileName) {
    // Replace illegal characters: / \ : * ? " < > |
    var safe = fileName.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_').trim();
    if (safe.isEmpty || safe.startsWith('.')) {
      safe = 'export$safe';
    }
    return safe;
  }

  static String guessMimeType(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.pix')) return 'application/zip';
    if (lower.endsWith('.json')) return 'application/json';
    return 'application/octet-stream';
  }

  static Future<bool> saveBytes(
    Uint8List bytes,
    String fileName, {
    String? mimeType,
  }) async {
    final safeName = sanitizeFileName(fileName);
    final mime = mimeType ?? guessMimeType(safeName);
    final uri = await FilePicker.saveFile(
      fileName: safeName,
      bytes: bytes,
      mimeType: mime,
    );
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