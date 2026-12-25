import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ai_app_factory/models/project_file.dart';
import 'package:ai_app_factory/services/screen_hydrator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  test('findIncomplete detects screens with stub SnackBar or placeholder text', () {
    final files = [
      ProjectFile.text(
        'lib/screens/islamic_screen.dart',
        "onTap: () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('جاري فتح: صفحات المصحف')));",
      ),
      ProjectFile.text(
        'lib/screens/real_screen.dart',
        "class RealScreen extends StatelessWidget { Widget build(c) => Text('OK'); }",
      ),
      ProjectFile.text(
        'lib/pages/tools_page.dart',
        "ElevatedButton(onPressed: () {}, child: Text('Tool'));",
      ),
    ];

    final found = ScreenHydrator.findIncomplete(files);
    expect(found, contains('lib/screens/islamic_screen.dart'));
    expect(found, contains('lib/pages/tools_page.dart'));
    expect(found, isNot(contains('lib/screens/real_screen.dart')));
  });

  test('findIncomplete detects fake showDialog/showModalBottomSheet with dismiss-only buttons', () {
    final files = [
      ProjectFile.text(
        'lib/screens/culture_screen.dart',
        "onTap: () => showModalBottomSheet(context: c, builder: (_) => Column(children: [Text('موسوعة الشعر'), ElevatedButton(onPressed: () => Navigator.pop(c), child: Text('حسناً'))]));",
      ),
      ProjectFile.text(
        'lib/screens/health_screen.dart',
        "onTap: () => showDialog(context: c, builder: (_) => AlertDialog(title: Text('السعرات'), actions: [TextButton(onPressed: () {}, child: Text('تم'))]));",
      ),
      ProjectFile.text(
        'lib/screens/real_calc_screen.dart',
        "Column(children: [TextField(), ElevatedButton(onPressed: () => showDialog(context: c, builder: (_) => AlertDialog(actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text('حسناً'))])), child: Text('احسب'))]);",
      ),
    ];

    final found = ScreenHydrator.findIncomplete(files);
    expect(found, contains('lib/screens/culture_screen.dart'));
    expect(found, contains('lib/screens/health_screen.dart'));
    expect(found, isNot(contains('lib/screens/real_calc_screen.dart')));
  });
}
