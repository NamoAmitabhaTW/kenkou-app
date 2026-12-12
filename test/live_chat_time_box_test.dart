import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/features/live_chat/data/live_chat_settings_store.dart';
import 'package:futuremode2026/features/live_chat/domain/memory_activity.dart';
import 'package:futuremode2026/features/live_chat/domain/treasure_activity.dart';

void main() {
  final prompts = File('functions/live/prompts.js').readAsStringSync();
  final request = File('functions/live/request.js').readAsStringSync();

  group('我們的好時光', () {
    test('App 送的提示都寫在守則裡', () {
      for (final message in [
        MemoryActivity.start,
        MemoryActivity.canMakeCard,
        MemoryActivity.twoMinutesLeft,
        MemoryActivity.twoMinutesLeftNoCard,
        MemoryActivity.wrapUp,
        MemoryActivity.quiet,
        for (final button in MemoryButton.values) button.message,
      ]) {
        expect(prompts, contains('「$message」'), reason: message);
      }
    });

    test('工具的結果、平安問要不要做卡片的那句,守則都有寫', () {
      for (final result in [
        MemoryActivity.notConfirmed,
        MemoryActivity.alreadyMade,
        MemoryActivity.madeWithoutPicture,
      ]) {
        expect(prompts, contains('工具的結果是「$result」'), reason: result);
      }
      expect(prompts,
          contains('make_memory_card 的結果「${MemoryActivity.made}」'));
      expect(prompts, contains('做成一張${MemoryActivity.askPhrase}嗎？'));
    });

    test('第 5 分鐘提醒整理故事,做好之後還有時間一起看', () {
      expect(MemoryActivity.makeCardAt < MemoryActivity.twoMinutesLeftAt,
          isTrue);
      expect(MemoryActivity.twoMinutesLeftAt < MemoryActivity.wrapUpAt, isTrue);
    });

    test('卡片的字:平安寫太長就切掉,家人改的時候要檢查', () {
      final text = MemoryCardText.fromTool('墾丁的夏天' * 5, '故事' * 100);
      expect(text.title.runes.length, MemoryCardText.titleLimit);
      expect(text.story.runes.length, MemoryCardText.storyLimit);
      expect(text.problem, isNull);
      expect(const MemoryCardText(title: ' ', story: '海邊').problem, isNotNull);
      expect(const MemoryCardText(title: '海邊', story: '').problem, isNotNull);
      const untitled = MemoryCardText(title: '', story: '大家一起看海。');
      expect(untitled.hasTitle, isFalse);
      expect(untitled.withTitle('墾丁的夏天').title, '墾丁的夏天');
      expect(untitled.withTitle('字' * 20).title.runes.length,
          MemoryCardText.titleLimit);
    });

    test('照片資料:描述必填,長度上限跟 Cloud Functions 一致', () {
      expect(request, contains('description: ${MemoryPlan.descriptionLimit}'));
      expect(request, contains('note: ${MemoryPlan.noteLimit}'));
      expect(request, contains('choice: ${MemoryPlan.choiceLimit}'));
      expect(request, contains('question: ${MemoryPlan.questionLimit}'));
      expect(const MemoryPlan(description: ' ').problem, isNotNull);
      expect(MemoryPlan(description: '海邊' * 151).problem, isNotNull);
      expect(const MemoryPlan(description: '海邊', firstChoice: ['夏天']).problem,
          isNotNull);
      expect(const MemoryPlan(description: '三個人坐在海邊。').problem, isNull);
    });

    test('二選一只有一個時不送,讓平安自己出', () {
      final json = const MemoryPlan(
        description: '海邊',
        firstChoice: ['夏天', '冬天'],
        questions: ['那天怎麼去的？'],
      ).toJson();
      expect(json['firstChoice'], ['夏天', '冬天']);
      expect(json['questions'], ['那天怎麼去的？']);
      expect(const MemoryPlan(description: '海邊').toJson()
          .containsKey('firstChoice'), isFalse);
    });
  });

  group('家中尋寶', () {
    test('App 送的提示都寫在守則裡', () {
      for (final message in [
        TreasureActivity.start,
        TreasureActivity.twoMinutesLeft,
        TreasureActivity.wrapUp,
        TreasureActivity.quiet,
        for (final button in TreasureButton.values) button.message,
      ]) {
        expect(prompts, contains('「$message」'), reason: message);
      }
    });

    test('再確認對不上時回給平安的結果,守則有寫', () {
      expect(prompts,
          contains('工具 mark_found 的結果是「${TreasureActivity.lookAgain}」'));
    });

    test('寶物名稱不收的字,跟 Cloud Functions 一致', () {
      for (final word in TreasureActivity.unsafeWords) {
        expect(request, contains('"$word"'), reason: word);
      }
    });

    test('自己填的寶物:必填、最多 12 個字、刀剪藥這類不收', () {
      expect(TreasureActivity.nameProblem(''), isNotNull);
      expect(TreasureActivity.nameProblem('一二三四五六七八九十一二三'), isNotNull);
      expect(TreasureActivity.nameProblem('水果刀'), isNotNull);
      expect(TreasureActivity.nameProblem('降血壓的藥'), isNotNull);
      expect(TreasureActivity.nameProblem('阿公的老相機'), isNull);
    });

    test('送給 Cloud Functions:名稱,拍了照片的再加上樣子', () {
      expect(const TreasureChoice(name: '手錶').toJson(), {'name': '手錶'});
      expect(const TreasureChoice(name: '眼鏡架', look: '木頭做的柴犬造型').toJson(),
          {'name': '眼鏡架', 'look': '木頭做的柴犬造型'});
      expect(request, contains('MAX_LOOK_LENGTH = ${TreasureActivity.lookLimit}'));
    });
  });

  group('同意說明', () {
    test('只同意過舊版說明的,要再看一次加了照片、鏡頭的說明', () {
      final old = LiveChatSettings.fromJson({'consentVersion': 1, 'elderName': '阿嬤'});
      expect(old.consented, isFalse);
      final now = old.copyWith(
          consentVersion: LiveChatSettings.currentConsentVersion);
      expect(now.consented, isTrue);
      expect(LiveChatSettings.fromJson(now.toJson()).consented, isTrue);
      expect(LiveChatSettings.fromJson(const {}).consentVersion, 0);
    });
  });
}
