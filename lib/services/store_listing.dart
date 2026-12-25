import '../models/ai_profile.dart';
import '../models/project_file.dart';
import 'ai_router.dart';

/// نصوص صفحة التطبيق على Google Play (عربي + إنجليزي) جاهزة للنسخ واللصق.
class StoreListing {
  const StoreListing({
    required this.titleAr,
    required this.shortAr,
    required this.fullAr,
    required this.titleEn,
    required this.shortEn,
    required this.fullEn,
  });

  final String titleAr;
  final String shortAr;
  final String fullAr;
  final String titleEn;
  final String shortEn;
  final String fullEn;

  static const int maxTitle = 30;
  static const int maxShort = 80;
  static const int maxFull = 4000;
}

/// يولّد مسودة نصوص صفحة المتجر (Google Play) من ملفات المشروع:
/// مسودة فورية أوفلاين بدون تكلفة، أو صياغة احترافية عبر [AiRouter].
class StoreListingGenerator {
  StoreListingGenerator._();

  static String _clip(String s, int max) {
    final t = s.trim();
    if (t.length <= max) return t;
    return t.substring(0, max).trim();
  }

  static String _detectName(List<ProjectFile> files, String? override) {
    if (override != null && override.trim().isNotEmpty) return override.trim();
    final label = files.where((f) => f.path == 'tool/app_label.txt').map((f) => f.text.trim()).firstOrNull;
    if (label != null && label.isNotEmpty) return label;
    final manifest = files.where((f) => f.path.endsWith('AndroidManifest.xml')).map((f) => f.text).firstOrNull ?? '';
    final ml = RegExp(r'android:label="([^"@][^"]*)"').firstMatch(manifest)?.group(1)?.trim();
    if (ml != null && ml.isNotEmpty) return ml;
    final pub = files.where((f) => f.path == 'pubspec.yaml').map((f) => f.text).firstOrNull ?? '';
    final pn = RegExp(r'^name:\s*([A-Za-z0-9_]+)', multiLine: true).firstMatch(pub)?.group(1);
    return pn?.replaceAll('_', ' ') ?? 'App';
  }

  static String _detectDesc(List<ProjectFile> files) {
    final pub = files.where((f) => f.path == 'pubspec.yaml').map((f) => f.text).firstOrNull ?? '';
    return RegExp(r'^description:\s*(.+)$', multiLine: true)
            .firstMatch(pub)
            ?.group(1)
            ?.trim()
            .replaceAll(RegExp(r'''^['"]|['"]$'''), '') ??
        '';
  }

  static const Map<String, String> _screenAr = {
    'home': 'الشاشة الرئيسية',
    'settings': 'الإعدادات',
    'setting': 'الإعدادات',
    'about': 'عن التطبيق',
    'profile': 'الملف الشخصي',
    'history': 'السجل',
    'saved': 'العناصر المحفوظة',
    'favorites': 'المفضلة',
    'favorite': 'المفضلة',
    'search': 'البحث',
    'notifications': 'التنبيهات',
    'reminders': 'التذكيرات',
    'calendar': 'التقويم',
    'calculator': 'الحاسبة',
    'details': 'التفاصيل',
    'stats': 'الإحصائيات',
    'statistics': 'الإحصائيات',
    'reports': 'التقارير',
    'help': 'المساعدة',
  };

  static const Set<String> _noiseWords = {
    'screen', 'page', 'view', 'tab', 'widget', 'splash', 'main', 'app', 'root', 'route', 'index',
  };

  /// أسماء الأقسام من أسماء ملفات الشاشات: [ar] true يعرض الأسماء المعروفة بالعربية فقط (لا تُعرض أسماء إنجليزية خام وسط نص عربي).
  static List<String> _screenNames(List<ProjectFile> files, {required bool ar}) {
    final out = <String>[];
    for (final f in files) {
      if (!((f.path.startsWith('lib/screens/') || f.path.startsWith('lib/pages/')) && f.path.endsWith('.dart'))) continue;
      final base = f.path.split('/').last.replaceAll('.dart', '');
      final words = base.split('_').where((w) => w.isNotEmpty && !_noiseWords.contains(w.toLowerCase())).toList();
      if (words.isEmpty) continue;
      final key = words.join(' ').toLowerCase();
      String? label;
      if (ar) {
        label = _screenAr[key] ?? (words.length == 1 ? _screenAr[words.first.toLowerCase()] : null);
      } else {
        label = words.map((w) => w[0].toUpperCase() + w.substring(1)).join(' ');
      }
      if (label != null && !out.contains(label)) out.add(label);
      if (out.length >= 6) break;
    }
    return out;
  }

  /// وصف pubspec مفيد للمستخدم؟ نتجاهل الوصف التقني (RTL / Flutter / مثال ...).
  static bool _isUserFacingDesc(String d) {
    if (d.isEmpty) return false;
    return !RegExp(
      r'\bRTL\b|flutter|dart|pubspec|material|a new|starter|demo|boilerplate|ثيم|واجهة عربية|حاسبة باسم|باسم ',
      caseSensitive: false,
    ).hasMatch(d);
  }

  /// هل يعتمد المشروع على الإنترنت؟ (بحسب حزم الشبكة في pubspec فقط).
  static bool _usesNetwork(List<ProjectFile> files) {
    final pub = files.where((f) => f.path == 'pubspec.yaml').map((f) => f.text).firstOrNull ?? '';
    return RegExp(r'^\s{2}(?:http|dio|firebase_core|cloud_firestore|supabase_flutter|web_socket_channel):', multiLine: true).hasMatch(pub);
  }


  // ───── تنقية تلقائية للنصوص (تُطبَّق على مسودة الأوفلاين ونتيجة الذكاء الاصطناعي معاً) ─────

  static final RegExp _techLine = RegExp(r'\bRTL\b|flutter|\bdart\b|pubspec|widget|material design|من اليمين\s*(?:(?:إلى|الى)\s*ال|لل|ل)يسار', caseSensitive: false);
  static final RegExp _offlineClaim = RegExp(r'محلي|دون (?:الحاجة إلى )?(?:اتصال|إنترنت|انترنت)|بدون (?:اتصال|إنترنت|انترنت)|offline|without (?:an )?internet|locally', caseSensitive: false);

  /// مجالات حساسة يُضاف لها تنويه تلقائي ويُخفَّف فيها الوعد بالدقة.
  static bool _sensitiveDomain(String blob) => RegExp(
        r'قانون|محام|قضائ|مهل|دعوى|طعن|legal|lawyer|\blaw\b|court|deadline|دواء|علاج|طبي|جرعة|medical|health|مالي|استثمار|أسهم|عملات|finance|invest|loan|قرض',
        caseSensitive: false,
      ).hasMatch(blob);

  static const String _disclaimerAr = 'تنويه: النتائج استرشادية ولا تغني عن مراجعة المصادر الرسمية أو استشارة مختص.';
  static const String _disclaimerEn = 'Note: Results are for guidance only and do not replace official sources or professional advice.';

  /// يحذف السطور التقنية، ويخفف المبالغة، ويحذف ادعاءات «بدون إنترنت» إن كان المشروع يستعمل الشبكة،
  /// ويضيف تنويهاً في المجالات الحساسة. [ar] يحدد لغة التنويه.
  static String _sanitize(String text, {required bool ar, required bool usesNet, required bool sensitive, required int max}) {
    final out = <String>[];
    for (final raw in text.split('\n')) {
      var line = raw;
      if (_techLine.hasMatch(line)) {
        // سطر مزايا يذكر الواجهة العربية مع مصطلح تقني: نستبدله بصياغة بسيطة بدل حذف الميزة.
        if (ar && line.contains('عربي') && RegExp(r'^\s*[-•]').hasMatch(line)) {
          out.add('• واجهة عربية بالكامل.');
        }
        continue;
      }
      if (usesNet && _offlineClaim.hasMatch(line) && RegExp(r'^\s*[-•]').hasMatch(line)) continue;
      if (ar) {
        line = line
            .replaceAll('بدقة عالية', 'بسهولة')
            .replaceAll('بدقة', 'بسهولة')
            .replaceAll('بكل دقة', 'بسهولة')
            .replaceAll('100%', '');
      } else {
        line = line
            .replaceAll(RegExp(r'\b(?:accurately|precisely)\b', caseSensitive: false), 'easily')
            .replaceAll(RegExp(r'\bguaranteed\b', caseSensitive: false), 'helpful')
            .replaceAll(RegExp(r'\bthe best\b', caseSensitive: false), 'a great');
      }
      out.add(line);
    }
    var body = out.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
    if (sensitive) {
      final note = ar ? _disclaimerAr : _disclaimerEn;
      if (!body.contains(note)) {
        final room = max - note.length - 2;
        if (body.length > room) body = body.substring(0, room).trim();
        body = '$body\n\n$note';
      }
    }
    return body.length > max ? body.substring(0, max).trim() : body;
  }

  /// مسودة فورية محلية لا تتطلب اتصالاً بالإنترنت أو أي طلب ذكاء اصطناعي.
  static StoreListing buildOffline(List<ProjectFile> files, {String? appNameOverride}) {
    final name = _detectName(files, appNameOverride);
    final desc = _detectDesc(files);
    final screensAr = _screenNames(files, ar: true);
    final screensEn = _screenNames(files, ar: false);
    final usesNet = _usesNetwork(files);
    final goodDesc = _isUserFacingDesc(desc);

    final shortAr = goodDesc && RegExp(r'[\u0600-\u06FF]').hasMatch(desc)
        ? _clip(desc, StoreListing.maxShort)
        : _clip('$name — تطبيق عملي وسهل الاستخدام بواجهة عربية واضحة.', StoreListing.maxShort);

    final shortEn = goodDesc && !RegExp(r'[\u0600-\u06FF]').hasMatch(desc)
        ? _clip(desc, StoreListing.maxShort)
        : _clip('$name — Simple, fast, and clean everyday mobile experience.', StoreListing.maxShort);

    final fullAr = StringBuffer()
      ..writeln('$name هو تطبيق عملي مصمّم لتقديم تجربة سريعة وواضحة وسهلة الاستخدام.')
      ..writeln()
      ..writeln('أبرز المزايا:');
    if (goodDesc && RegExp(r'[\u0600-\u06FF]').hasMatch(desc)) {
      fullAr.writeln('• ${desc.endsWith('.') ? desc : '$desc.'}');
    }
    if (screensAr.isNotEmpty) {
      fullAr.writeln('• أقسام واضحة تشمل: ${screensAr.join('، ')}.');
    }
    fullAr.writeln('• واجهة عربية بسيطة تدعم القراءة المريحة والتصفح السريع.');
    if (!usesNet) fullAr.writeln('• يعمل دون الحاجة إلى اتصال بالإنترنت.');

    final fullEn = StringBuffer()
      ..writeln('$name is a clean, lightweight app designed for an effortless daily experience.')
      ..writeln()
      ..writeln('Key Features:');
    if (goodDesc && !RegExp(r'[\u0600-\u06FF]').hasMatch(desc)) {
      fullEn.writeln('• ${desc.endsWith('.') ? desc : '$desc.'}');
    }
    if (screensEn.isNotEmpty) {
      fullEn.writeln('• Clear sections including: ${screensEn.join(', ')}.');
    }
    fullEn.writeln('• Simple interface designed for easy, smooth navigation.');
    if (!usesNet) fullEn.writeln('• Works without an internet connection.');

    final sens = _sensitiveDomain('$name $desc ${files.where((f) => f.path == 'pubspec.yaml').map((f) => f.text).join()}');
    return StoreListing(
      titleAr: _clip(name, StoreListing.maxTitle),
      shortAr: shortAr,
      fullAr: _sanitize(fullAr.toString(), ar: true, usesNet: usesNet, sensitive: sens, max: StoreListing.maxFull),
      titleEn: _clip(name, StoreListing.maxTitle),
      shortEn: shortEn,
      fullEn: _sanitize(fullEn.toString(), ar: false, usesNet: usesNet, sensitive: sens, max: StoreListing.maxFull),
    );
  }

  static const String _systemPrompt = '''
أنت خبير تسويق وتجهيز صفحات تطبيقات Google Play باللغتين العربية والإنجليزية.
أرجع النتيجة بالصيغة النصية الدقيقة التالية فقط بدون أي مقدمات أو تنسيق Markdown إضافي:
===TITLE_AR===
(اسم التطبيق بالعربية، بحد أقصى 30 حرفاً)
===SHORT_AR===
(وصف قصير جذاب بالعربية، بحد أقصى 80 حرفاً)
===FULL_AR===
(وصف طويل منظم وواضح بالعربية، بدون وعود كاذبة أو مبالغة، وبدون مصطلحات تقنية مثل RTL أو Flutter أو أسماء ملفات)
===TITLE_EN===
(App title in English, max 30 characters)
===SHORT_EN===
(Short description in English, max 80 characters)
===FULL_EN===
(Clear, structured full description in English based strictly on the provided project files)
''';

  static String _section(String raw, String tag) {
    final re = RegExp('===$tag===\\s*([\\s\\S]*?)(?====[A-Z_]+===|\$)');
    return re.firstMatch(raw)?.group(1)?.trim() ?? '';
  }

  /// يولّد نصوصاً احترافية بالذكاء الاصطناعي بالاستناد إلى هيكل المشروع الفعلي فقط.
  static Future<StoreListing> generateWithAi({
    required AiRouter router,
    required List<ProjectFile> files,
    String? appNameOverride,
  }) async {
    final fallback = buildOffline(files, appNameOverride: appNameOverride);
    final name = _detectName(files, appNameOverride);
    final desc = _detectDesc(files);
    final screens = _screenNames(files, ar: false);
    final pub = files.where((f) => f.path == 'pubspec.yaml').map((f) => f.text).firstOrNull ?? '';

    final user = StringBuffer()
      ..writeln('اسم التطبيق: $name')
      ..writeln(_isUserFacingDesc(desc) ? 'وصف pubspec: $desc' : '')
      ..writeln(screens.isNotEmpty ? 'الشاشات الموجودة: ${screens.join(', ')}' : '')
      ..writeln()
      ..writeln('pubspec.yaml:')
      ..writeln(pub.length > 2000 ? pub.substring(0, 2000) : pub);

    final raw = await router.forRole(AiRole.edit).complete(system: _systemPrompt, user: user.toString());

    final titleAr = _clip(_section(raw, 'TITLE_AR'), StoreListing.maxTitle);
    final shortAr = _sanitize(_section(raw, 'SHORT_AR'), ar: true, usesNet: true, sensitive: false, max: StoreListing.maxShort);
    final usesNet = _usesNetwork(files);
    final sens = _sensitiveDomain('$name $desc $pub');
    String cleanFull(String t, bool ar) => t.isEmpty ? t : _sanitize(t, ar: ar, usesNet: usesNet, sensitive: sens, max: StoreListing.maxFull);
    final fullAr = cleanFull(_section(raw, 'FULL_AR'), true);
    final titleEn = _clip(_section(raw, 'TITLE_EN'), StoreListing.maxTitle);
    final shortEn = _sanitize(_section(raw, 'SHORT_EN'), ar: false, usesNet: true, sensitive: false, max: StoreListing.maxShort);
    final fullEn = cleanFull(_section(raw, 'FULL_EN'), false);

    return StoreListing(
      titleAr: titleAr.isEmpty ? fallback.titleAr : titleAr,
      shortAr: shortAr.isEmpty ? fallback.shortAr : shortAr,
      fullAr: fullAr.isEmpty ? fallback.fullAr : fullAr,
      titleEn: titleEn.isEmpty ? fallback.titleEn : titleEn,
      shortEn: shortEn.isEmpty ? fallback.shortEn : shortEn,
      fullEn: fullEn.isEmpty ? fallback.fullEn : fullEn,
    );
  }
}
