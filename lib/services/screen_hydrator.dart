import '../models/ai_profile.dart';
import '../models/project_file.dart';
import 'ai_router.dart';
import 'response_parser.dart';
import 'worker_service.dart';

/// نتيجة مرحلة التوليد متعدد المراحل (استكمال الشاشات غير المكتملة تلقائياً).
class HydrationResult {
  const HydrationResult({
    required this.files,
    required this.found,
    required this.updated,
  });

  final List<ProjectFile> files;
  final List<String> found;
  final List<String> updated;
}

/// يكشف تلقائياً عن شاشات داخل `lib/screens/` أو `lib/pages/` تحتوي على أزرار شكلية أو
/// نصوص مؤقتة (مثل «جاري فتح» أو «قريباً»)، ثم يعيد بناء كل شاشة على حدة في طلب مستقل
/// بميزانية `maxTokens` كاملة مع الحفاظ على الهيكل العام للمشروع وحارس توازن الأقواس.
class ScreenHydrator {
  ScreenHydrator._();

  static final RegExp _stubPattern = RegExp(
    r'جاري\s+فتح|جارٍ\s+فتح|سيتم\s+إضافة|قيد\s+التطوير|قريباً|جاهز\s+للتفعيل|'
    r'coming\s+soon|not\s+implemented|TODO:|onPressed:\s*\(\s*\)\s*\{\s*\}|onTap:\s*\(\s*\)\s*\{\s*\}',
    caseSensitive: false,
  );

  static const String _systemPrompt = '''
أنت مهندس Flutter خبير. مهمتك استكمال وتفعيل شاشة واحدة فقط داخل مشروع Flutter قائم.
القواعد الصارمة:
1. أرجع هذا الملف الواحد فقط بالصيغة الدقيقة:
### FILE: <exact_path>
```dart
... الكود الكامل ...
```
2. حافظ على نفس اسم الكلاس (Class) ونفس معاملات الـ Constructor المستخدمة في الهيكل الحالي حتى لا تنكسر الاستيرادات في باقي المشروع.
3. فعّل كل الأزرار والبطاقات والتبويبات الموجودة في هذه الشاشة بمنطق حقيقي وحالة تفاعلية (StatefulWidget / setState أو المزوّد الموجود) وحفظ محلي إن كانت الحزمة موجودة في pubspec.yaml.
4. ممنوع استخدام SnackBar لعبارات شكلية مثل «جاري فتح» أو «قريباً» أو «سيتم إضافة».
5. ممنوع تماماً استبدال الأدوات أو الشاشات بنوافذ AlertDialog أو showModalBottomSheet تعرض جملة وصفية فقط مع زر «تم» أو «حسناً». يجب أن تفتح كل بطاقة أداة/ميزة تفاعلية حقيقية (مدخلات TextField وحسابات حقيقية، أو قائمة بيانات مع بحث وتصفية، أو شاشة كاملة عبر Navigator.push).
6. ممنوع إضافة حزم جديدة غير موجودة في pubspec.yaml، وممنوع تعديل أو اختراع أسماء ملفات غير موجودة في قائمة الملفات المرفقة.
7. استخدم const بحذر، وتجنّب const قبل أي عنصر يحتوي قيماً غير ثابتة أو .withValues أو Theme.of.
8. اكتب واجهة عربية RTL نظيفة ومتناسقة مع ألوان وثيم المشروع الحالي، والتزم بأسماء الحقول والـ Constructors من كود الملفات المستوردة المرفقة أدناه.
''';

  static final RegExp _dialogCall = RegExp(r'\b(?:showDialog|showModalBottomSheet)\s*(?:<[^>]*>)?\s*\(');
  static final RegExp _dismissOnly = RegExp(r'''['"](?:تم|حسناً|حسنا|إغلاق|موافق|OK|Close)['"]''');
  static final RegExp _realInteraction = RegExp(
    r'\b(?:TextField|TextFormField|Slider|Switch|Checkbox|Radio|ListView\.builder|GridView\.builder|DropdownButton)\b',
  );

  /// يلتقط الشاشات التي تكتفي بعرض نوافذ AlertDialog أو BottomSheet وصفية
  /// بزر «تم / حسناً / إغلاق» فقط دون مدخلات أو قوائم تفاعلية حقيقية.
  static bool _isFakeDialogScreen(String text) {
    final dialogs = _dialogCall.allMatches(text).length;
    if (dialogs == 0) return false;
    final hasDismiss = _dismissOnly.hasMatch(text);
    if (!hasDismiss) return false;
    final hasRealUi = _realInteraction.hasMatch(text);
    if (!hasRealUi) return true;
    return dialogs >= 3;
  }

  /// يرجع مسارات الشاشات التي تحتاج تفعيل فعلي (بحد أقصى [max]).
  static List<String> findIncomplete(List<ProjectFile> files, {int max = 5}) {
    final hits = <String>[];
    for (final f in files) {
      final isScreen = (f.path.startsWith('lib/screens/') || f.path.startsWith('lib/pages/')) &&
          f.path.endsWith('.dart');
      if (!isScreen) continue;
      final t = f.text;
      if (_stubPattern.hasMatch(t) || _isFakeDialogScreen(t)) {
        hits.add(f.path);
      }
      if (hits.length >= max) break;
    }
    return hits;
  }

  static final RegExp _importLine = RegExp(r'''^\s*import\s+['"]([^'"]+)['"]''', multiLine: true);

  /// يحلّ مسارات الاستيراد المحلية inside [target] ويرجع كود أهم الملفات المرتبطة
  /// (models / providers / data / services) حتى يرى الـ LLM أسماء الحقول والـ Constructors الحقيقية.
  static List<ProjectFile> _resolveImportedContext(
    List<ProjectFile> files,
    ProjectFile target,
    String pubspec, {
    int maxFiles = 4,
    int maxTotalChars = 7000,
  }) {
    final pkgName = RegExp(r'^name:\s*([A-Za-z0-9_]+)', multiLine: true).firstMatch(pubspec)?.group(1);
    final byPath = {for (final f in files) f.path: f};
    final parts = target.path.split('/')..removeLast();
    final hits = <ProjectFile>[];
    final seen = <String>{target.path};

    for (final m in _importLine.allMatches(target.text)) {
      final raw = m.group(1)!.trim();
      if (raw.startsWith('dart:')) continue;
      String? resolved;
      if (raw.startsWith('package:')) {
        if (pkgName != null && raw.startsWith('package:$pkgName/')) {
          resolved = 'lib/${raw.substring('package:$pkgName/'.length)}';
        } else {
          continue;
        }
      } else {
        final combined = [...parts, ...raw.split('/')];
        final norm = <String>[];
        for (final seg in combined) {
          if (seg.isEmpty || seg == '.') continue;
          if (seg == '..') {
            if (norm.isNotEmpty) norm.removeLast();
          } else {
            norm.add(seg);
          }
        }
        resolved = norm.join('/');
      }
      if (resolved.isEmpty || seen.contains(resolved)) continue;
      final f = byPath[resolved];
      if (f != null && f.path.endsWith('.dart')) {
        seen.add(resolved);
        hits.add(f);
      }
    }

    int priority(String path) {
      if (path.contains('/models/') || path.contains('/model/')) return 0;
      if (path.contains('/providers/') || path.contains('/controllers/') || path.contains('/state/')) return 1;
      if (path.contains('/data/')) return 2;
      if (path.contains('/services/')) return 3;
      return 4;
    }

    hits.sort((a, b) => priority(a.path).compareTo(priority(b.path)));
    final out = <ProjectFile>[];
    var total = 0;
    for (final f in hits) {
      if (out.length >= maxFiles) break;
      final len = f.text.length > 2600 ? 2600 : f.text.length;
      if (total + len > maxTotalChars && out.isNotEmpty) break;
      out.add(f);
      total += len;
    }
    return out;
  }

  /// يعيد ملفات المشروع بعد محاولة استكمال الشاشات غير المكتملة واحدة تلو الأخرى.
  static Future<HydrationResult> hydrate({
    required AiRouter router,
    required List<ProjectFile> files,
    required void Function(String line) onLog,
    void Function(String status)? onStatus,
    int maxScreens = 5,
  }) async {
    final targets = findIncomplete(files, max: maxScreens);
    if (targets.isEmpty) {
      return HydrationResult(files: files, found: const [], updated: const []);
    }

    onLog('🧩 التوليد متعدد المراحل: رُصدت ${targets.length} شاشة تحتاج تفعيل حقيقي (${targets.join('، ')}).');

    var current = List<ProjectFile>.of(files);
    final updated = <String>[];
    final pubspec = current.where((f) => f.path == 'pubspec.yaml').map((f) => f.text).firstOrNull ?? '';
    final libPaths = current.where((f) => f.path.startsWith('lib/') && f.path.endsWith('.dart')).map((f) => f.path).toList()
      ..sort();

    for (var i = 0; i < targets.length; i++) {
      final path = targets[i];
      final idx = current.indexWhere((f) => f.path == path);
      if (idx < 0) continue;
      final orig = current[idx];
      onStatus?.call('تفعيل شاشة (${i + 1}/${targets.length}): ${path.split('/').last}');
      onLog('  ↳ [${i + 1}/${targets.length}] تفعيل $path...');

      final user = StringBuffer()
        ..writeln('المطلوب: تفعيل الملف `$path` بالكامل ليصبح شاشة حقيقية تعمل فعلاً بدون أزرار وهمية.')
        ..writeln()
        ..writeln('## ملفات المشروع المتاحة (للاستيراد فقط، لا تخترع غيرها):')
        ..writeln(libPaths.join('\n'))
        ..writeln()
        ..writeln('## pubspec.yaml:')
        ..writeln(pubspec)
        ..writeln();

      final ctxFiles = _resolveImportedContext(current, orig, pubspec);
      if (ctxFiles.isNotEmpty) {
        user.writeln('## كود الملفات المستوردة (للاطلاع والالتزام بالـ APIs والحقول المطلوبة فقط — لا تُعد إخراجها):');
        for (final cf in ctxFiles) {
          final snippet = cf.text.length > 2600 ? '${cf.text.substring(0, 2600)}\n// ... (مقتطع)' : cf.text;
          user
            ..writeln('### ${cf.path}')
            ..writeln('```dart')
            ..writeln(snippet)
            ..writeln('```')
            ..writeln();
        }
      }

      user
        ..writeln('## الكود الحالي للملف `$path` (حافظ على اسم الكلاس والـ Constructor):')
        ..writeln('```dart')
        ..writeln(orig.text)
        ..writeln('```');

      try {
        final raw = await router
            .forRole(
              AiRole.edit,
              check: (out) {
                try {
                  final parsed = ResponseParser.parse(out);
                  return parsed.any((f) => f.path == path) ? null : 'الرد لا يحتوي على الملف المطلوب $path';
                } catch (e) {
                  return e.toString();
                }
              },
            )
            .complete(system: _systemPrompt, user: user.toString());

        final parsed = ResponseParser.parse(raw);
        final match = parsed.where((f) => f.path == path).firstOrNull;
        if (match == null || match.text.trim().length < 150) {
          onLog('    ⚠ تجاهلت الرد لـ $path (غير مكتمل).');
          continue;
        }

        // نقبل النسخة الجديدة عبر حارس توازن الأقواس الموجود في ProjectWorker.
        final candidateList = List<ProjectFile>.of(current)..[idx] = match;
        final guarded = ProjectWorker.guard(current, candidateList, onLog);
        final finalFile = guarded[idx];
        if (finalFile.text == orig.text) {
          onLog('    ⚠ أُبقي على النسخة السابقة لـ $path (حارس الجودة أو عدم تغيير).');
          continue;
        }
        current = guarded;
        updated.add(path);
        onLog('    ✔ تم تفعيل $path بنجاح.');
      } catch (e) {
        onLog('    ⚠ تعذّر تفعيل $path (سيكمل البناء بالنسخة الحالية): $e');
      }
    }

    return HydrationResult(files: current, found: targets, updated: updated);
  }
}
