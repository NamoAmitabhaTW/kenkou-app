import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/ui/privacy_policy.dart';

void main() {
  Future<bool> throws(String code) =>
      Future.error(PlatformException(code: code));

  group('privacyPolicyOpened', () {
    test('iOS:Safari 視窗開了但第一次載入沒成功，不算打不開', () async {
      expect(await privacyPolicyOpened(() => throws('Error'), iOS: true), isTrue);
    });

    test('iOS:載完前就關掉(回 false)，不算打不開', () async {
      expect(await privacyPolicyOpened(() async => false, iOS: true), isTrue);
    });

    test('iOS:沒有畫面可以跳視窗，算打不開', () async {
      expect(
        await privacyPolicyOpened(() => throws('no_ui_available'), iOS: true),
        isFalse,
      );
    });

    test('Android:回 false 就是沒打開', () async {
      expect(await privacyPolicyOpened(() async => false, iOS: false), isFalse);
      expect(await privacyPolicyOpened(() => throws('Error'), iOS: false), isFalse);
    });

    test('打開成功', () async {
      expect(await privacyPolicyOpened(() async => true, iOS: false), isTrue);
      expect(await privacyPolicyOpened(() async => true, iOS: true), isTrue);
    });
  });
}
