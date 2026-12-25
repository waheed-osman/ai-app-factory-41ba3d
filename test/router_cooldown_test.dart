import 'package:shared_preferences/shared_preferences.dart';
import 'package:ai_app_factory/core/errors.dart';
import 'package:ai_app_factory/services/ai_router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  group('ProviderStats.cooldownFor', () {
    test('413 does not bench provider globally', () {
      expect(
        ProviderStats.cooldownFor(const ApiException('Request too large', statusCode: 413)),
        Duration.zero,
      );
    });

    test('402 (OpenRouter credit/max_tokens) cools down like auth errors', () {
      expect(
        ProviderStats.cooldownFor(const ApiException('Insufficient credits', statusCode: 402)),
        const Duration(minutes: 30),
      );
    });

    test('429 cools down for 5 minutes', () {
      expect(
        ProviderStats.cooldownFor(const ApiException('Rate limit', statusCode: 429)),
        const Duration(minutes: 5),
      );
    });
  });
}
