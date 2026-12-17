import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_maker/l10n.dart';

void main() {
  tearDown(() => appLang.value = 'en');

  test('all 16 languages are registered and fallback works', () {
    expect(langs.length, 16);
    for (final code in langs.keys) {
      appLang.value = code;
      expect(t('home').trim(), isNotEmpty);
      expect(t('myFiles').trim(), isNotEmpty);
      expect(t('settings').trim(), isNotEmpty);
    }
    expect(t('nonexistent_key_xyz'), 'nonexistent_key_xyz');
  });
}
