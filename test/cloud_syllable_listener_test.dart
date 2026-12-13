import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/voice/cloud_speech_stream.dart';
import 'package:futuremode2026/core/voice/cloud_syllable_listener.dart';
import 'package:futuremode2026/core/voice/syllable.dart';
import 'package:futuremode2026/features/kenkou/domain/exercise_program.dart';
import 'package:futuremode2026/features/kenkou/domain/session_runner.dart';

import 'support/fake_speech_stream.dart';

Uint8List frame(int marker) =>
    Uint8List(CloudSyllableListener.frameBytes)..fillRange(0, CloudSyllableListener.frameBytes, marker);

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<FakeSpeechStream> streams;
  late CloudSyllableListener listener;
  late List<SyllableHit> hits;
  late List<String> stopped;
  FakeSpeechStream Function() factory = FakeSpeechStream.new;

  late DebugPrintCallback previousPrint;
  setUp(() {
    previousPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) {};
    streams = [];
    hits = [];
    stopped = [];
    factory = FakeSpeechStream.new;
    listener = CloudSyllableListener(connect: () {
      final stream = factory();
      streams.add(stream);
      return stream;
    });
    listener.hits.listen(hits.add);
    listener.onStopped = stopped.add;
  });
  tearDown(() {
    listener.dispose();
    debugPrint = previousPrint;
  });

  test('預設用 V2 Chirp 3、開語音調適(怕踏卡啦),題目代號照傳', () async {
    expect(await listener.start(exerciseId: 'pa_8'), isTrue);
    expect(streams.single.provider, 'chirp_3');
    expect(streams.single.adaptation, isTrue);
    expect(streams.single.exerciseId, 'pa_8');
    expect(listener.isListening, isTrue);
  });

  test('錄音不管 chunk 多大,都重切成 100 毫秒一段、順序不變', () async {
    await listener.start(exerciseId: 'patakala');
    final total = Uint8List(10000);
    for (var i = 0; i < total.length; i++) {
      total[i] = i % 251;
    }
    var offset = 0;
    for (final size in [1000, 5001, 333, 3666]) {
      listener.feed(total.sublist(offset, offset + size));
      offset += size;
    }
    final sent = streams.single.audio;
    expect(sent.map((chunk) => chunk.length), [3200, 3200, 3200]);
    expect(sent.expand((chunk) => chunk).toList(), total.sublist(0, 9600));
  });

  test('連上之前的錄音先存著(最多 1.5 秒),連上之後補送最新的那些', () async {
    factory = () => FakeSpeechStream(autoReady: false);
    final starting = listener.start(exerciseId: 'pa_8');
    for (var i = 0; i < 20; i++) {
      listener.feed(frame(i));
    }
    expect(streams.single.audio, isEmpty);
    streams.single.becomeReady();
    expect(await starting, isTrue);
    final markers = streams.single.audio.map((chunk) => chunk.first).toList();
    expect(markers, [for (var i = 5; i < 20; i++) i]);
  });

  test('一筆結果長出好幾個字:每個字一次,起點照順序往回推', () async {
    await listener.start(exerciseId: 'pa_8');
    final before = DateTime.now();
    streams.single.result('怕怕怕', false);
    await settle();
    expect(hits.map((hit) => hit.syllable), List.filled(3, Syllable.pa));
    expect(hits[1].onset.difference(hits[0].onset), CloudSyllableListener.spacing);
    expect(hits[2].onset.difference(hits[1].onset), CloudSyllableListener.spacing);
    final lag = before.difference(hits[2].onset);
    expect(lag.inMilliseconds, inInclusiveRange(600, 800));
    expect(listener.lastHeard, '怕怕怕');
  });

  test('結果擠在一起送到:下一個字的起點還是至少晚 0.5 秒,健口操兩聲都算', () async {
    await listener.start(exerciseId: 'pa_8');
    streams.single.result('怕', false);
    streams.single.result('怕怕', false);
    await settle();
    expect(hits, hasLength(2));
    expect(hits[1].onset.difference(hits[0].onset),
        greaterThanOrEqualTo(CloudSyllableListener.spacing));

    final session = KenkouSession(steps: [
      ExerciseStep(
          id: 'pataka_pa_1',
          section: '發音體操',
          mode: StepMode.speech,
          syllable: Syllable.pa,
          reps: 8),
    ], defaultHold: const Duration(seconds: 3));
    for (final hit in hits) {
      session.onSyllable(hit.syllable, at: hit.onset);
    }
    expect(session.reps, 2, reason: '重複計次間隔(0.4 秒)不能把第二聲吃掉');
  });

  test('一般說話不算;定稿之後下一段從頭算', () async {
    await listener.start(exerciseId: 'patakala');
    streams.single.result('大家好', true);
    streams.single.result('卡', false);
    streams.single.result('卡。', true);
    streams.single.result('卡', true);
    await settle();
    expect(hits.map((hit) => hit.syllable), [Syllable.ka, Syllable.ka]);
  });

  test('換一個動作重新 start:舊串流關掉,晚到的結果不算', () async {
    await listener.start(exerciseId: 'pa_8');
    final first = streams.single;
    await listener.start(exerciseId: 'ta_8');
    expect(first.cancelled, isTrue);
    first.result('怕', false);
    streams.last.result('踏', false);
    await settle();
    expect(hits.map((hit) => hit.syllable), [Syllable.ta]);
    expect(streams.last.exerciseId, 'ta_8');
  });

  test('stop 之後錄音直接丟掉、舊結果不算,也不呼叫 onStopped', () async {
    await listener.start(exerciseId: 'pa_8');
    final stream = streams.single;
    await listener.stop();
    expect(stream.cancelled, isTrue);
    listener.feed(frame(1));
    stream.result('怕', false);
    await settle();
    expect(stream.audio, isEmpty);
    expect(hits, isEmpty);
    expect(stopped, isEmpty);
    expect(listener.isListening, isFalse);
  });

  test('連不上:自動再試一次;還是連不上才回傳 false,原因在 error,不呼叫 onStopped', () async {
    factory = () => FakeSpeechStream(failStart: true);
    expect(await listener.start(exerciseId: 'pa_8'), isFalse);
    expect(streams, hasLength(2), reason: '第一次失敗後再試一次');
    expect(listener.error, contains('連不上'));
    expect(stopped, isEmpty);
    listener.feed(frame(1));
    expect(streams.last.audio, isEmpty);
  });

  test('第一次連不上、再試一次連上了:start 回傳 true', () async {
    var attempts = 0;
    factory = () => FakeSpeechStream(failStart: attempts++ == 0);
    expect(await listener.start(exerciseId: 'patakala'), isTrue);
    expect(streams, hasLength(2));
    expect(listener.isListening, isTrue);
  });

  test('快到串流上限:自己換一條新的,中間的錄音補送到新串流', () async {
    factory = () => FakeSpeechStream(maxSeconds: 30);
    await listener.start(exerciseId: 'patakala');
    for (var i = 0; i < 200; i++) {
      listener.feed(frame(1));
    }
    expect(streams, hasLength(1));
    listener.feed(frame(2));
    expect(streams, hasLength(2));
    expect(streams.first.cancelled, isTrue);
    await settle();
    expect(streams.first.audio, hasLength(200));
    expect(streams.last.audio.map((chunk) => chunk.first), [2]);
    expect(streams.last.exerciseId, 'patakala');
    expect(stopped, isEmpty);
    streams.last.result('啦', false);
    await settle();
    expect(hits.map((hit) => hit.syllable), [Syllable.ra]);
  });

  test('服務自己結束(到了上限):換一條新的繼續聽', () async {
    await listener.start(exerciseId: 'patakala');
    streams.single.serverDone();
    await settle();
    await settle();
    expect(streams, hasLength(2));
    expect(listener.isListening, isTrue);
    expect(stopped, isEmpty);
  });

  group('finish:錄完要等最後的定稿', () {
    test('補送不滿一段的尾巴,等定稿回來才關;最後一聲算進去,也不會換新串流', () async {
      await listener.start(exerciseId: 'patakala');
      final stream = streams.single;
      stream.onFinish = (fake) async {
        fake.result('怕', true);
        fake.result('踏', true);
        fake.serverDone();
      };
      listener.feed(Uint8List(CloudSyllableListener.frameBytes + 1000));
      expect(await listener.finish(), isTrue);
      expect(stream.audio.map((chunk) => chunk.length), [CloudSyllableListener.frameBytes, 1000]);
      expect(stream.finishCalls, 1);
      expect(hits.map((hit) => hit.syllable), [Syllable.pa, Syllable.ta],
          reason: 'finish 回來之前結果就已經送出去');
      expect(stream.cancelled, isTrue);
      expect(streams, hasLength(1), reason: '服務結束是我們要的,不是到了時間上限');
      expect(listener.isListening, isFalse);
      expect(stopped, isEmpty);
    });

    test('送出 stop 之後不再收錄音;結束後的錄音也丟掉', () async {
      await listener.start(exerciseId: 'patakala');
      final stream = streams.single;
      stream.onFinish = (fake) async {
        listener.feed(frame(7));
        fake.serverDone();
      };
      expect(await listener.finish(), isTrue);
      listener.feed(frame(8));
      expect(stream.audio, isEmpty);
    });

    test('等不到定稿:超過時間就關掉、回傳 false,已經收到的字照算', () async {
      await listener.start(exerciseId: 'patakala');
      final stream = streams.single;
      stream.result('卡', true);
      expect(await listener.finish(timeout: const Duration(milliseconds: 20)), isFalse);
      expect(stream.finishCalls, 1);
      expect(stream.cancelled, isTrue);
      expect(hits.map((hit) => hit.syllable), [Syllable.ka]);
      expect(listener.isListening, isFalse);
    });

    test('等的時候服務出錯:回傳 false,onStopped 只呼叫一次', () async {
      await listener.start(exerciseId: 'patakala');
      streams.single.onFinish = (fake) async =>
          fake.error(const SpeechStreamException('即時辨識連線中斷,請重新開始。'));
      expect(await listener.finish(), isFalse);
      expect(stopped, hasLength(1));
      expect(streams.single.cancelled, isTrue);
    });

    test('連線還沒好、或沒在聽:不送 stop,直接關掉回傳 false', () async {
      expect(await listener.finish(), isFalse);

      factory = () => FakeSpeechStream(autoReady: false);
      unawaited(listener.start(exerciseId: 'patakala'));
      await settle();
      expect(await listener.finish(), isFalse);
      expect(streams.single.finishCalls, 0);
      expect(streams.single.cancelled, isTrue);
    });
  });

  test('串流出錯:呼叫 onStopped,之後的錄音不送', () async {
    await listener.start(exerciseId: 'patakala');
    final stream = streams.single;
    stream.error(const SpeechStreamException('即時辨識連線中斷,請重新開始。'));
    expect(stopped, hasLength(1));
    expect(stream.cancelled, isTrue);
    listener.feed(frame(1));
    expect(stream.audio, isEmpty);
    expect(listener.isListening, isFalse);
  });

  test('App 到背景:停下來並呼叫 onStopped;沒在聽的時候不呼叫', () async {
    final binding = WidgetsBinding.instance;
    addTearDown(() => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));

    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(stopped, isEmpty, reason: '還沒開始聽');
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    await listener.start(exerciseId: 'patakala');
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(stopped, isEmpty);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(stopped, hasLength(1));
    expect(streams.single.cancelled, isTrue);
  });
}
