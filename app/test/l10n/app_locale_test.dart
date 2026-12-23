import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/state/locale_state.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    AppLanguageController.initial = AppLanguage.zh;
    AppLocale.use(AppLocale.zhCN);
  });

  group('AppLocale.resolve', () {
    test('a fixed choice wins over the system for all 6 locales', () {
      expect(AppLocale.resolve(AppLocale.en, const [Locale('zh', 'CN')]), AppLocale.en);
      expect(AppLocale.resolve(AppLocale.zhCN, const [Locale('en', 'US')]), AppLocale.zhCN);
      expect(AppLocale.resolve(AppLocale.ja, const [Locale('zh', 'CN')]), AppLocale.ja);
      expect(AppLocale.resolve(AppLocale.ru, const [Locale('zh', 'CN')]), AppLocale.ru);
      expect(AppLocale.resolve(AppLocale.es, const [Locale('zh', 'CN')]), AppLocale.es);
      expect(AppLocale.resolve(AppLocale.ko, const [Locale('zh', 'CN')]), AppLocale.ko);
    });

    test('any Chinese system language is Chinese', () {
      for (final l in const [
        Locale('zh'),
        Locale('zh', 'TW'),
        Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
      ]) {
        expect(AppLocale.resolve(null, [l]), AppLocale.zhCN, reason: '$l');
      }
    });

    test('the first matching system language decides; unsupported languages fall back to English', () {
      expect(AppLocale.resolve(null, const [Locale('ja', 'JP'), Locale('zh')]), AppLocale.ja);
      expect(AppLocale.resolve(null, const [Locale('ru', 'RU'), Locale('en')]), AppLocale.ru);
      expect(AppLocale.resolve(null, const [Locale('es', 'MX')]), AppLocale.es);
      expect(AppLocale.resolve(null, const [Locale('ko', 'KR')]), AppLocale.ko);
      expect(AppLocale.resolve(null, const [Locale('fr'), Locale('zh')]), AppLocale.zhCN);
      expect(AppLocale.resolve(null, const [Locale('fr'), Locale('en')]), AppLocale.en);
      expect(AppLocale.resolve(null, const [Locale('fr'), Locale('de')]), AppLocale.en);
      expect(AppLocale.resolve(null, const []), AppLocale.zhCN);
    });
  });

  group('AppLanguage', () {
    test('parses all 7 options and defaults unknown values to system', () {
      expect(AppLanguage.parse('system'), AppLanguage.system);
      expect(AppLanguage.parse('zh'), AppLanguage.zh);
      expect(AppLanguage.parse('en'), AppLanguage.en);
      expect(AppLanguage.parse('ja'), AppLanguage.ja);
      expect(AppLanguage.parse('ru'), AppLanguage.ru);
      expect(AppLanguage.parse('es'), AppLanguage.es);
      expect(AppLanguage.parse('ko'), AppLanguage.ko);
      expect(AppLanguage.parse('fr'), AppLanguage.system);
      expect(AppLanguage.parse(null), AppLanguage.system);

      expect(AppLanguage.system.locale, isNull);
      expect(AppLanguage.zh.locale, AppLocale.zhCN);
      expect(AppLanguage.en.locale, AppLocale.en);
      expect(AppLanguage.ja.locale, AppLocale.ja);
      expect(AppLanguage.ru.locale, AppLocale.ru);
      expect(AppLanguage.es.locale, AppLocale.es);
      expect(AppLanguage.ko.locale, AppLocale.ko);
    });
  });

  test('appL10n follows AppLocale.use and never falls back to Chinese for non-zh locales', () {
    expect(appL10n.commonCancel, '取消');
    expect(AppLocale.isChinese, isTrue);
    expect(AppLocale.usesEnglishFallback, isFalse);

    AppLocale.use(AppLocale.en);
    expect(appL10n.commonCancel, 'Cancel');
    expect(AppLocale.isChinese, isFalse);
    expect(AppLocale.usesEnglishFallback, isTrue);
    expect(appL10n.commonItemCount(1), '1 item');
    expect(appL10n.commonItemCount(3), '3 items');
    expect(appL10n.monthDay(DateTime(2026, 3, 5)), 'Mar 5');

    for (final locale in const [AppLocale.ja, AppLocale.ru, AppLocale.es, AppLocale.ko]) {
      AppLocale.use(locale);
      expect(AppLocale.current, locale);
      expect(AppLocale.isChinese, isFalse);
      expect(AppLocale.usesEnglishFallback, isTrue);
      // Until a locale's ARB is generated, lookup falls back to English rather than Chinese.
      expect(appL10n.commonCancel, isNot('取消'), reason: '$locale');
    }

    AppLocale.use(const Locale('zh'));
    expect(AppLocale.current, AppLocale.zhCN);
    expect(appL10n.monthDay(DateTime(2026, 3, 5)), '3月5日');
  });

  test('CJK glyph locale and desktop fonts follow active locale', () {
    expect(AppLocale.glyphLocaleFor(AppLocale.zhCN), isNull);
    expect(AppLocale.glyphLocaleFor(AppLocale.en), AppLocale.zhCN);
    expect(AppLocale.glyphLocaleFor(AppLocale.ja), const Locale('ja', 'JP'));
    expect(AppLocale.glyphLocaleFor(AppLocale.ko), const Locale('ko', 'KR'));
    expect(AppLocale.glyphLocaleFor(AppLocale.ru), isNull);
    expect(AppLocale.glyphLocaleFor(AppLocale.es), isNull);

    expect(AppType.desktopFamily('windows', locale: AppLocale.zhCN), 'Noto Sans SC');
    expect(AppType.desktopFamily('windows', locale: AppLocale.ja), 'Yu Gothic UI');
    expect(AppType.desktopFamily('windows', locale: AppLocale.ko), 'Malgun Gothic');
    expect(AppType.desktopFamily('windows', locale: AppLocale.ru), 'Segoe UI');
    expect(AppType.desktopFamily('windows', locale: AppLocale.es), 'Segoe UI');
    expect(AppType.desktopFallback('macos', locale: AppLocale.ja), contains('Hiragino Sans'));
    expect(AppType.desktopFallback('macos', locale: AppLocale.ko), contains('Apple SD Gothic Neo'));
    expect(AppType.desktopFallback('linux', locale: AppLocale.ja), contains('Noto Sans CJK JP'));
    expect(AppType.desktopFallback('linux', locale: AppLocale.ko), contains('Noto Sans CJK KR'));
  });

}
