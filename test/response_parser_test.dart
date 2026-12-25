import 'package:shared_preferences/shared_preferences.dart';
import 'package:ai_app_factory/core/errors.dart';
import 'package:ai_app_factory/services/response_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  test('parses standard ### FILE header', () {
    final files = ResponseParser.parse('''
### FILE: lib/main.dart
```dart
void main() {}
```
''');
    expect(files.length, 1);
    expect(files.first.path, 'lib/main.dart');
    expect(files.first.text, 'void main() {}\n');
  });

  test('parses flexible heading and bold file headers', () {
    final files = ResponseParser.parse('''
## FILE: lib/a.dart
```dart
class A {}
```

#### file: `lib/b.dart`
```dart
class B {}
```

**FILE:** lib/c.dart
```dart
class C {}
```

**File: `lib/d.dart`**
```dart
class D {}
```

### **FILE:** lib/e.dart
```dart
class E {}
```

### الملف: pubspec.yaml
```yaml
name: sample_app
```
''');
    expect(
      files.map((f) => f.path).toList(),
      ['lib/a.dart', 'lib/b.dart', 'lib/c.dart', 'lib/d.dart', 'lib/e.dart', 'pubspec.yaml'],
    );
  });

  test('rejects missing headers and unsafe paths', () {
    expect(
      () => ResponseParser.parse('هنا شرح بدون ملفات.'),
      throwsA(isA<FactoryException>()),
    );
    expect(
      () => ResponseParser.parse('''
### FILE: ../secret.txt
```txt
bad
```
'''),
      throwsA(isA<FactoryException>()),
    );
  });

  test('detects truncated code fence', () {
    expect(
      () => ResponseParser.parse('''
## FILE: lib/main.dart
```dart
void main() {
'''),
      throwsA(isA<FactoryException>()),
    );
  });
}
