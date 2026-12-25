import 'dart:convert';

import '../core/errors.dart';
import '../models/project_file.dart';

/// يحوّل رد النموذج (### FILE: path + كتلة كود، مع مرونة في صيغ العناوين القريبة) إلى ملفات مشروع.
class ResponseParser {
  ResponseParser._();

  /// يطابق صيغ العناوين الشائعة التي قد يُرجعها الذكاء الاصطناعي:
  /// - `### FILE: lib/main.dart` / `## FILE: ...` / `# file: ...`
  /// - `**FILE:** lib/main.dart` / `**File: lib/main.dart**`
  /// - `### الملف: lib/main.dart` / `FILE: lib/main.dart`
  static final RegExp _header = RegExp(
    r'^\s*(?:#{1,6}\s*)?(?:\*\*\s*)?(?:FILE|الملف)(?:\s*\*\*)?\s*:\s*(?:\*\*\s*)?(.+?)(?:\s*\*\*)?\s*$',
    caseSensitive: false,
  );

  /// يطابق عنوان مسار ملف مباشر بدون كلمة FILE: (مثل `### lib/main.dart` أو `` **`pubspec.yaml`** ``).
  static final RegExp _barePathHeader = RegExp(
    r'^\s*(?:#{1,6}\s+|\*\*\s*)?`?((?:lib|test|tool|assets|android|web|windows)/[A-Za-z0-9_./-]+\.(?:dart|yaml|yml|json|xml|md|txt|arb|gradle|kts)|pubspec\.yaml|analysis_options\.yaml|README\.md|main\.dart)`?(?:\s*\*\*)?\s*:?\s*$',
    caseSensitive: false,
  );

  /// احتياطي: تعليق مسار الملف في أول سطر داخل كتلة الكود (`// lib/main.dart` أو `# pubspec.yaml`).
  static final RegExp _fenceCommentPath = RegExp(
    r'^\s*(?://|#)\s*(?:FILE\s*:\s*)?((?:lib|test|tool|assets)/[A-Za-z0-9_./-]+\.(?:dart|yaml|yml|json|xml|md|txt|arb)|pubspec\.yaml|analysis_options\.yaml|main\.dart)\s*$',
    caseSensitive: false,
  );

  static String? _matchHeader(String line) {
    final m1 = _header.firstMatch(line);
    if (m1 != null) return m1.group(1)!.replaceAll('**', '');
    final m2 = _barePathHeader.firstMatch(line);
    if (m2 != null) return m2.group(1)!;
    return null;
  }

  static String _normalizePath(String path) {
    if (path == 'main.dart') return 'lib/main.dart';
    return path;
  }

  static List<ProjectFile> parse(String response) {
    final lines = const LineSplitter().convert(response);
    final contents = <String, String>{};
    var truncated = false;
    var i = 0;
    while (i < lines.length) {
      final rawPath = _matchHeader(lines[i]);
      if (rawPath == null) {
        i++;
        continue;
      }
      final cleaned = cleanPath(rawPath);
      final path = cleaned == null ? null : _normalizePath(cleaned);
      i++;
      while (i < lines.length && lines[i].trim().isEmpty) {
        i++;
      }
      if (i >= lines.length || !lines[i].trimLeft().startsWith('```')) {
        continue;
      }
      i++;
      final buf = <String>[];
      var closed = false;
      while (i < lines.length) {
        if (lines[i].trim() == '```') {
          closed = true;
          i++;
          break;
        }
        buf.add(lines[i]);
        i++;
      }
      if (!closed) truncated = true;
      if (path != null) contents[path] = '${buf.join('\n')}\n';
    }

    // مسار احتياطي: إن لم تُطابق أي عناوين، نبحث عن مسار الملف كتعليق في أول سطر داخل كتل الكود.
    if (contents.isEmpty) {
      var j = 0;
      while (j < lines.length) {
        if (!lines[j].trimLeft().startsWith('```')) {
          j++;
          continue;
        }
        j++;
        final buf = <String>[];
        var closed = false;
        while (j < lines.length) {
          if (lines[j].trim() == '```') {
            closed = true;
            j++;
            break;
          }
          buf.add(lines[j]);
          j++;
        }
        if (buf.isNotEmpty) {
          final cm = _fenceCommentPath.firstMatch(buf.first);
          if (cm != null) {
            final cleaned = cleanPath(cm.group(1)!);
            if (cleaned != null) {
              if (!closed) truncated = true;
              final norm = _normalizePath(cleaned);
              contents[norm] = '${buf.join('\n')}\n';
            }
          }
        }
      }
    }

    if (contents.isEmpty) {
      throw const FactoryException(
        'لم يُرجع النموذج أي ملفات بالصيغة المطلوبة. أعد المحاولة أو غيّر الوصف.',
      );
    }
    if (truncated) {
      throw const FactoryException(
        'الرد مقطوع قبل اكتمال الملفات (تجاوز حد الطول). بسّط الفكرة وأعد المحاولة.',
      );
    }
    return contents.entries
        .map((e) => ProjectFile.text(e.key, e.value))
        .toList();
  }

  /// تنظيف المسار: يرفض المسارات المطلقة والخروج من الجذر.
  static String? cleanPath(String raw) {
    var p = raw.trim();
    p = p.replaceAll('**', '').replaceAll('`', '').replaceAll('"', '').replaceAll("'", '');
    p = p.replaceAll('\\', '/');
    while (p.startsWith('./')) {
      p = p.substring(2);
    }
    if (p.isEmpty || p.startsWith('/') || RegExp(r'^[A-Za-z]:').hasMatch(p)) {
      return null;
    }
    final parts = p.split('/');
    if (parts.any((s) => s == '..' || s.isEmpty)) return null;
    return p;
  }
}
