import 'package:flutter_test/flutter_test.dart';
import 'package:li_cal/services/vegetable_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    VegetableService.clearCache();
  });

  group('VegetableService', () {
    test('returns 5 default vegetables initially', () async {
      final list = await VegetableService.getVegetables();
      expect(list.length, 5);
      expect(list.first.name, '豆角');
    });

    test('adds, prevents duplicates, deletes, and restores defaults', () async {
      expect(await VegetableService.addVegetable(name: '黄瓜'), isTrue);
      expect(await VegetableService.addVegetable(name: '黄瓜'), isFalse);

      var list = await VegetableService.getVegetables();
      expect(list.length, 6);
      expect(list.last.name, '黄瓜');

      expect(await VegetableService.deleteVegetable('豆角'), isTrue);
      list = await VegetableService.getVegetables();
      expect(list.any((v) => v.name == '豆角'), isFalse);

      await VegetableService.restoreDefaults();
      list = await VegetableService.getVegetables();
      expect(list.any((v) => v.name == '豆角'), isTrue);
      expect(list.any((v) => v.name == '黄瓜'), isTrue);
    });
  });
}
