import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/project_file.dart';
import 'app_icon_designer.dart';

/// أصول صفحة Google Play التي يمكن للمصنع تجهيزها محلياً (بدون خدمة خارجية):
/// أيقونة المتجر 512×512، وصورة العرض 1024×500، وإطار للقطات الشاشة 1080×1920.
/// لقطات الشاشة نفسها يلتقطها المستخدم من التطبيق وهو يعمل؛ المصنع يضعها في إطار بالمقاس المطلوب.
class StoreAssets {
  StoreAssets._();

  static const int iconSize = 512;
  static const int featureW = 1024;
  static const int featureH = 500;
  static const int shotW = 1080;
  static const int shotH = 1920;

  /// ألوان ورمز احتياطيان (تخمين من اسم التطبيق فقط؛ الوصف يحوي كلمات عامة مثل «تطبيق» تخلط التخمين).
  static IconSpec specFor(List<ProjectFile> files, String name) => AppIconDesigner.heuristic(name, label: name);

  /// هوية التطبيق البصرية: ألوان أيقونته الحقيقية وصورتها إن وُجدت في المشروع، وإلا التخمين الاحتياطي.
  static Future<_Brand> _brand(List<ProjectFile> files, String name) async {
    final fallback = specFor(files, name);
    final existing = files.where((f) => f.path == AppIconDesigner.fullPath).toList();
    if (existing.isNotEmpty && existing.first.bytes.isNotEmpty) {
      try {
        final codec = await ui.instantiateImageCodec(existing.first.bytes, targetWidth: 512, targetHeight: 512);
        final frame = await codec.getNextFrame();
        final img = frame.image;
        codec.dispose();
        final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
        if (data != null) {
          Color px(int x, int y) {
            final i = (y * 512 + x) * 4;
            return Color.fromARGB(255, data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2));
          }
          return _Brand(px(6, 6), px(505, 505), img, fallback.icon);
        }
        img.dispose();
      } catch (_) {
        // نكمل بالتخمين الاحتياطي.
      }
    }
    return _Brand(fallback.bg1, fallback.bg2, null, fallback.icon);
  }

  static void _bg(ui.Canvas c, double w, double h, _Brand b) {
    c.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(w, h), [b.a, b.b]),
    );
  }

  static Future<Uint8List> _png(int w, int h, void Function(ui.Canvas c, double w, double h) paint) async {
    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);
    paint(canvas, w.toDouble(), h.toDouble());
    final img = await rec.endRecording().toImage(w, h);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return data!.buffer.asUint8List();
  }

  static TextPainter _text(
    String text,
    double size, {
    required double maxWidth,
    int maxLines = 2,
    FontWeight weight = FontWeight.w700,
    Color color = Colors.white,
    TextAlign align = TextAlign.center,
  }) {
    return TextPainter(
      text: TextSpan(text: text, style: TextStyle(color: color, fontSize: size, fontWeight: weight, height: 1.3)),
      textDirection: TextDirection.rtl,
      textAlign: align,
      maxLines: maxLines,
      ellipsis: '…',
    )..layout(minWidth: maxWidth, maxWidth: maxWidth);
  }

  static void _background(ui.Canvas c, double w, double h, IconSpec spec) {
    c.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(w, h), [spec.bg1, spec.bg2]),
    );
  }

  static void _glyph(ui.Canvas c, Offset center, double size, IconData icon) {
    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: size, color: Colors.white),
      ),
    )..layout();
    tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
    tp.dispose();
  }

  /// أيقونة المتجر 512×512. إن كان للمشروع أيقونة من المصنع نصغّرها (لتطابق أيقونة التطبيق)، وإلا نرسم واحدة.
  static Future<Uint8List> icon512(List<ProjectFile> files, String name) async {
    final existing = files.where((f) => f.path == AppIconDesigner.fullPath).toList();
    if (existing.isNotEmpty && existing.first.bytes.isNotEmpty) {
      try {
        final codec = await ui.instantiateImageCodec(existing.first.bytes, targetWidth: iconSize, targetHeight: iconSize);
        final frame = await codec.getNextFrame();
        final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
        frame.image.dispose();
        codec.dispose();
        if (data != null) return data.buffer.asUint8List();
      } catch (_) {
        // نرسم أيقونة جديدة بدلاً منها.
      }
    }
    final spec = specFor(files, name);
    final icon = AppIconDesigner.glyphs[spec.icon] ?? Icons.apps;
    return _png(iconSize, iconSize, (c, w, h) {
      _background(c, w, h, spec);
      c.drawCircle(Offset(w / 2, h / 2), w * 0.36, Paint()..color = const Color(0x1FFFFFFF));
      _glyph(c, Offset(w / 2, h / 2), w * 0.5, icon);
    });
  }

  /// صورة العرض 1024×500: اسم التطبيق وجملة قصيرة وأيقونة التطبيق الحقيقية (أو رمز احتياطي).
  static Future<Uint8List> featureGraphic(List<ProjectFile> files, String name, String tagline) async {
    final brand = await _brand(files, name);
    final icon = AppIconDesigner.glyphs[brand.glyph] ?? Icons.apps;
    try {
      return await _png(featureW, featureH, (c, w, h) {
        _bg(c, w, h, brand);
        c.drawCircle(Offset(w * 0.2, h * 0.5), h * 0.42, Paint()..color = const Color(0x1FFFFFFF));
        final img = brand.image;
        if (img != null) {
          final size = h * 0.52;
          final dst = Rect.fromCenter(center: Offset(w * 0.2, h * 0.5), width: size, height: size);
          c.drawRRect(RRect.fromRectAndRadius(dst.inflate(4), Radius.circular(size * 0.24)), Paint()..color = const Color(0x55000000));
          c.save();
          c.clipRRect(RRect.fromRectAndRadius(dst, Radius.circular(size * 0.22)));
          c.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), dst, Paint()..filterQuality = ui.FilterQuality.high);
          c.restore();
        } else {
          _glyph(c, Offset(w * 0.2, h * 0.5), h * 0.46, icon);
        }
        const textW = 560.0;
        final title = _text(name, 64, maxWidth: textW, maxLines: 2, align: TextAlign.right);
        final sub = tagline.trim().isEmpty
            ? null
            : _text(tagline.trim(), 30, maxWidth: textW, maxLines: 3, weight: FontWeight.w500, color: const Color(0xE6FFFFFF), align: TextAlign.right);
        final total = title.height + (sub == null ? 0 : sub.height + 16);
        final x = w - 60 - textW;
        var y = (h - total) / 2;
        title.paint(c, Offset(x, y));
        y += title.height + 16;
        sub?.paint(c, Offset(x, y));
        title.dispose();
        sub?.dispose();
      });
    } finally {
      brand.image?.dispose();
    }
  }

  /// يضع لقطة شاشة التقطها المستخدم في إطار 1080×1920 بخلفية التطبيق وعنوان اختياري في الأعلى.
  static Future<Uint8List> framedScreenshot(
    Uint8List shot, {
    required List<ProjectFile> files,
    required String name,
    String caption = '',
  }) async {
    final brand = await _brand(files, name);
    final codec = await ui.instantiateImageCodec(shot);
    final frame = await codec.getNextFrame();
    final img = frame.image;
    try {
      return await _png(shotW, shotH, (c, w, h) {
        _bg(c, w, h, brand);
        final hasCaption = caption.trim().isNotEmpty;
        final top = hasCaption ? 300.0 : 90.0;
        if (hasCaption) {
          final tp = _text(caption.trim(), 68, maxWidth: w - 160, maxLines: 2);
          tp.paint(c, Offset(80, (top - tp.height) / 2 + 20));
          tp.dispose();
        }
        final availW = w - 160;
        final availH = h - top - 90;
        final scale = math.min(availW / img.width, availH / img.height);
        final dw = img.width * scale;
        final dh = img.height * scale;
        final dst = Rect.fromLTWH((w - dw) / 2, top + (availH - dh) / 2, dw, dh);
        c.drawRRect(
          RRect.fromRectAndRadius(dst.inflate(8), const Radius.circular(50)),
          Paint()..color = const Color(0x66000000),
        );
        c.save();
        c.clipRRect(RRect.fromRectAndRadius(dst, const Radius.circular(42)));
        c.drawImageRect(
          img,
          Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          dst,
          Paint()..filterQuality = ui.FilterQuality.high,
        );
        c.restore();
      });
    } finally {
      img.dispose();
      codec.dispose();
      brand.image?.dispose();
    }
  }
}

class _Brand {
  const _Brand(this.a, this.b, this.image, this.glyph);
  final Color a;
  final Color b;
  final ui.Image? image;
  final String glyph;
}
