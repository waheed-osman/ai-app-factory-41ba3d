import '../models/project_file.dart';

/// نتيجة رصد سرّ محتمل داخل محتوى ملف قبل رفعه إلى GitHub أو مزوّد بناء سحابي.
/// يُحفظ [masked] مقنَّعاً فقط ولا يُطبع النص السري الكامل أبداً.
class SecretFinding {
  const SecretFinding({
    required this.path,
    required this.line,
    required this.kind,
    required this.masked,
  });

  final String path;
  final int line;
  final String kind;
  final String masked;

  String toWarningLine() => '$path:$line — $kind ($masked)';
}

/// فاحص أسرار خفيف وسريع يعمل محلياً على محتوى الملفات النصية قبل الرفع.
class SecretScanner {
  SecretScanner._();

  static const Set<String> _textExts = {
    '.dart',
    '.kt',
    '.kts',
    '.java',
    '.xml',
    '.json',
    '.yaml',
    '.yml',
    '.env',
    '.properties',
    '.gradle',
    '.js',
    '.ts',
    '.py',
    '.sh',
    '.txt',
    '.md',
  };

  static final List<(String, RegExp)> _tokenPatterns = [
    ('GitHub Token', RegExp(r'\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}\b')),
    ('GitHub Fine-Grained Token', RegExp(r'\bgithub_pat_[A-Za-z0-9_]{25,}\b')),
    ('Google / Gemini API Key', RegExp(r'\bAIza[0-9A-Za-z\-_]{30,}\b')),
    ('OpenRouter Key', RegExp(r'\bsk-or-v1-[A-Za-z0-9]{20,}\b')),
    ('Groq Key', RegExp(r'\bgsk_[A-Za-z0-9]{20,}\b')),
    ('OpenAI-style API Key', RegExp(r'\bsk-(?:proj-)?[A-Za-z0-9\-_]{24,}\b')),
    ('AWS Access Key', RegExp(r'\bAKIA[0-9A-Z]{16}\b')),
    ('Private Key Block', RegExp(r'-----BEGIN (?:RSA |EC |DSA |OPENSSH )?PRIVATE KEY-----')),
  ];

  static final RegExp _genericAssign = RegExp(
    r'''(?:api[_-]?key|secret[_-]?key|auth[_-]?token|client[_-]?secret|password|storePassword|keyPassword)\s*[:=]\s*['"]([^'"\r\n]{12,})['"]''',
    caseSensitive: false,
  );

  static final RegExp _placeholderRe = RegExp(
    r'YOUR_|REPLACE_|EXAMPLE|PLACEHOLDER|DUMMY|SAMPLE|CHANGEME|TEST_|FAKE|XXXX|\$\{|\{\{|androiddebugkey|^android$|^test',
    caseSensitive: false,
  );

  static bool _shouldScan(String path) {
    final low = path.toLowerCase();
    if (low.startsWith('test/') || low.contains('/test/')) return false;
    if (low.endsWith('.g.dart') || low.endsWith('.freezed.dart')) return false;
    if (low.endsWith('pubspec.lock') || low.endsWith('gradle-wrapper.jar')) return false;
    final dot = low.lastIndexOf('.');
    if (dot < 0) return low.endsWith('.env');
    return _textExts.contains(low.substring(dot));
  }

  static String _mask(String raw) {
    if (raw.startsWith('-----BEGIN')) return '-----BEGIN … PRIVATE KEY-----';
    if (raw.length <= 8) return '***';
    return '${raw.substring(0, 4)}…${raw.substring(raw.length - 3)}';
  }

  /// يفحص قائمة [files] ويرجع كل الأسرار المحتملة (بحد أقصى [maxFindings]).
  static List<SecretFinding> scan(List<ProjectFile> files, {int maxFindings = 15}) {
    final out = <SecretFinding>[];
    for (final f in files) {
      if (!_shouldScan(f.path)) continue;
      if (f.bytes.length > 256 * 1024) continue;
      final lines = f.text.split('\n');
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        final trimmed = line.trim();
        if (trimmed.isEmpty || trimmed.startsWith('//') || trimmed.startsWith('#')) continue;

        var matchedStrong = false;
        for (final (kind, re) in _tokenPatterns) {
          final m = re.firstMatch(line);
          if (m != null) {
            out.add(SecretFinding(
              path: f.path,
              line: i + 1,
              kind: kind,
              masked: _mask(m.group(0)!),
            ));
            matchedStrong = true;
            break;
          }
        }
        if (matchedStrong) {
          if (out.length >= maxFindings) return out;
          continue;
        }

        final gm = _genericAssign.firstMatch(line);
        if (gm != null) {
          final val = gm.group(1)!.trim();
          if (!_placeholderRe.hasMatch(val) && !val.contains(' ') && !val.startsWith('http')) {
            out.add(SecretFinding(
              path: f.path,
              line: i + 1,
              kind: 'Hardcoded Secret/Key',
              masked: _mask(val),
            ));
            if (out.length >= maxFindings) return out;
          }
        }
      }
    }
    return out;
  }
}
