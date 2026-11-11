import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

import 'blend.dart';

/// Straight-alpha RGBA8888 pixel buffer. All CPU painting happens here;
/// [toUiImage] converts to premultiplied for GPU display.
class Raster {
  Raster(this.width, this.height) : bytes = Uint8List(width * height * 4);

  Raster.fromBytes(this.width, this.height, this.bytes)
      : assert(bytes.length == width * height * 4);

  final int width;
  final int height;
  final Uint8List bytes;

  int get byteLength => bytes.length;

  Raster clone() => Raster.fromBytes(width, height, Uint8List.fromList(bytes));

  void clear() => bytes.fillRange(0, bytes.length, 0);

  bool inBounds(int x, int y) => x >= 0 && y >= 0 && x < width && y < height;

  int idx(int x, int y) => (y * width + x) * 4;

  void setPixel(int x, int y, int r, int g, int b, int a) {
    if (!inBounds(x, y)) return;
    final i = idx(x, y);
    bytes[i] = r;
    bytes[i + 1] = g;
    bytes[i + 2] = b;
    bytes[i + 3] = a;
  }

  /// Fast src-over / dst-out blit used by dab stamping.
  void blendPixel(int x, int y, int r, int g, int b, int a,
      {bool erase = false, double opacity = 1}) {
    if (a == 0 || !inBounds(x, y)) return;
    final i = idx(x, y);
    final sa = (a / 255) * opacity;
    if (sa <= 0) return;
    final da = bytes[i + 3] / 255;
    if (erase) {
      final oa = da * (1 - sa);
      bytes[i + 3] = (oa * 255).round();
      return;
    }
    final oa = sa + da * (1 - sa);
    if (oa <= 0) return;
    final dr = bytes[i] / 255, dg = bytes[i + 1] / 255, db = bytes[i + 2] / 255;
    final sr = r / 255, sg = g / 255, sb = b / 255;
    final k = da * (1 - sa);
    bytes[i] = (((sr * sa + dr * k) / oa) * 255).round().clamp(0, 255);
    bytes[i + 1] = (((sg * sa + dg * k) / oa) * 255).round().clamp(0, 255);
    bytes[i + 2] = (((sb * sa + db * k) / oa) * 255).round().clamp(0, 255);
    bytes[i + 3] = (oa * 255).round().clamp(0, 255);
  }

  void blendPixelMode(int x, int y, int r, int g, int b, int a, PixBlend mode,
      {double opacity = 1}) {
    if (mode == PixBlend.normal) {
      blendPixel(x, y, r, g, b, a, opacity: opacity);
      return;
    }
    if (a == 0 || !inBounds(x, y)) return;
    if (mode == PixBlend.dissolve) {
      if (dissolveKeeps(x, y, (a / 255) * opacity)) {
        blendPixel(x, y, r, g, b, 255);
      }
      return;
    }
    final i = idx(x, y);
    final sa = (a / 255) * opacity;
    final da = bytes[i + 3] / 255;
    if (mode == PixBlend.behind) {
      // dst-over: source only shows where destination is transparent.
      final oa = da + sa * (1 - da);
      if (oa <= 0) return;
      final ks = sa * (1 - da);
      final src = [r, g, b];
      for (var c = 0; c < 3; c++) {
        final v = (bytes[i + c] * da + src[c] * ks) / oa;
        bytes[i + c] = v.round().clamp(0, 255);
      }
      bytes[i + 3] = (oa * 255).round().clamp(0, 255);
      return;
    }
    if (da == 0) {
      blendPixel(x, y, r, g, b, a, opacity: opacity);
      return;
    }
    final s = [r / 255, g / 255, b / 255];
    final bb = [bytes[i] / 255, bytes[i + 1] / 255, bytes[i + 2] / 255];
    final blended = blendChannels(mode, s, bb);
    final oa = sa + da * (1 - sa);
    final k = sa * (1 - da);
    final k2 = sa * da;
    final k3 = (1 - sa) * da;
    for (var c = 0; c < 3; c++) {
      final v = (k * s[c] + k2 * blended[c] + k3 * bb[c]) / oa;
      bytes[i + c] = (v * 255).round().clamp(0, 255);
    }
    bytes[i + 3] = (oa * 255).round().clamp(0, 255);
  }

  /// Composite [src] onto this raster at (dx, dy).
  void composite(Raster src,
      {double opacity = 1,
      PixBlend mode = PixBlend.normal,
      int dx = 0,
      int dy = 0,
      Raster? mask}) {
    final x0 = dx < 0 ? -dx : 0;
    final y0 = dy < 0 ? -dy : 0;
    final x1 = (width - dx) < src.width ? (width - dx) : src.width;
    final y1 = (height - dy) < src.height ? (height - dy) : src.height;
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        final si = src.idx(x, y);
        var a = src.bytes[si + 3];
        if (a == 0) continue;
        if (mask != null) {
          final mi = mask.idx(x + dx, y + dy);
          a = (a * mask.bytes[mi + 3] / 255).round();
          if (a == 0) continue;
        }
        blendPixelMode(x + dx, y + dy, src.bytes[si], src.bytes[si + 1],
            src.bytes[si + 2], a, mode, opacity: opacity);
      }
    }
  }

  Future<ui.Image> toUiImage() async {
    final premul = Uint8List(bytes.length);
    for (var i = 0; i < bytes.length; i += 4) {
      final a = bytes[i + 3];
      premul[i] = (bytes[i] * a) ~/ 255;
      premul[i + 1] = (bytes[i + 1] * a) ~/ 255;
      premul[i + 2] = (bytes[i + 2] * a) ~/ 255;
      premul[i + 3] = a;
    }
    return decodeImageFromPixels(
        premul, width, height, ui.PixelFormat.rgba8888);
  }

  Uint8List encodePng() {
    final image = img.Image.fromBytes(
        width: width,
        height: height,
        bytes: bytes.buffer,
        numChannels: 4,
        order: img.ChannelOrder.rgba);
    return Uint8List.fromList(img.encodePng(image));
  }

  Uint8List encodeJpeg({int quality = 92}) {
    final image = img.Image.fromBytes(
        width: width,
        height: height,
        bytes: bytes.buffer,
        numChannels: 4,
        order: img.ChannelOrder.rgba);
    return Uint8List.fromList(img.encodeJpg(image, quality: quality));
  }

  static Raster? fromPng(Uint8List data) {
    final image = img.decodePng(data);
    if (image == null) return null;
    return fromImage(image);
  }

  static Raster fromImage(img.Image image) {
    final out = Raster(image.width, image.height);
    var i = 0;
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final p = image.getPixel(x, y);
        out.bytes[i] = p.r.toInt();
        out.bytes[i + 1] = p.g.toInt();
        out.bytes[i + 2] = p.b.toInt();
        out.bytes[i + 3] = p.a.toInt();
        i += 4;
      }
    }
    return out;
  }

  /// Bilinear resample of this raster into [dw] x [dh].
  Raster resized(int dw, int dh) {
    final out = Raster(dw, dh);
    final sx = width / dw, sy = height / dh;
    for (var y = 0; y < dh; y++) {
      final fy = (y + 0.5) * sy - 0.5;
      final y0 = fy.floor().clamp(0, height - 1);
      final y1 = (y0 + 1).clamp(0, height - 1);
      final ty = fy - y0;
      for (var x = 0; x < dw; x++) {
        final fx = (x + 0.5) * sx - 0.5;
        final x0 = fx.floor().clamp(0, width - 1);
        final x1 = (x0 + 1).clamp(0, width - 1);
        final tx = fx - x0;
        final i00 = idx(x0, y0), i10 = idx(x1, y0);
        final i01 = idx(x0, y1), i11 = idx(x1, y1);
        final oi = out.idx(x, y);
        for (var c = 0; c < 4; c++) {
          final top = bytes[i00 + c] * (1 - tx) + bytes[i10 + c] * tx;
          final bot = bytes[i01 + c] * (1 - tx) + bytes[i11 + c] * tx;
          out.bytes[oi + c] = (top * (1 - ty) + bot * ty).round();
        }
      }
    }
    return out;
  }

  void flip({bool horizontal = false, bool vertical = false}) {
    if (horizontal) {
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width ~/ 2; x++) {
          final a = idx(x, y), b = idx(width - 1 - x, y);
          for (var c = 0; c < 4; c++) {
            final t = bytes[a + c];
            bytes[a + c] = bytes[b + c];
            bytes[b + c] = t;
          }
        }
      }
    }
    if (vertical) {
      for (var y = 0; y < height ~/ 2; y++) {
        final a = y * width * 4, b = (height - 1 - y) * width * 4;
        for (var i = 0; i < width * 4; i++) {
          final t = bytes[a + i];
          bytes[a + i] = bytes[b + i];
          bytes[b + i] = t;
        }
      }
    }
  }
}

Future<ui.Image> decodeImageFromPixels(
    Uint8List pixels, int width, int height, ui.PixelFormat format) {
  final completer = Completer<ui.Image>();
  ui.decodeImageFromPixels(pixels, width, height, format, completer.complete);
  return completer.future;
}