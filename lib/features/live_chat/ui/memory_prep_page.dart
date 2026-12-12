import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/debug_log.dart';
import '../../../core/media/temporary_images.dart';
import '../../../core/ui/app_theme.dart';
import '../data/photo_service.dart';
import '../domain/memory_activity.dart';
import 'live_activity_widgets.dart';

class MemoryPrep {
  const MemoryPrep({required this.photo, required this.plan});

  final Uint8List photo;
  final MemoryPlan plan;
}

class MemoryPrepPage extends StatefulWidget {
  const MemoryPrepPage({super.key});

  @override
  State<MemoryPrepPage> createState() => _MemoryPrepPageState();
}

class _MemoryPrepPageState extends State<MemoryPrepPage> {
  final _photoService = PhotoService();
  final _note = TextEditingController();
  final _avoid = TextEditingController();
  final _description = TextEditingController();
  final _choiceA = TextEditingController();
  final _choiceB = TextEditingController();
  final _questions = List.generate(MemoryPlan.maxQuestions, (_) => TextEditingController());
  final _askFamily = TextEditingController();

  Uint8List? _photo;
  bool _looking = false;

  final _planKey = GlobalKey();
  bool _described = false;
  String? _problem;

  static const _maxRelooks = 2;
  int _relooks = 0;

  @override
  void dispose() {
    for (final controller in [
      _note, _avoid, _description, _choiceA, _choiceB, _askFamily, ..._questions,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final XFile? picked;
    try {
      picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 80,
      );
    } catch (e) {
      debugLog('MEMORY', '選照片失敗:$e');
      setState(() => _problem = '沒辦法打開相簿,請確認相簿權限');
      return;
    }
    if (picked == null) return;
    final bytes = await readAndDeleteTemporaryImage(picked);
    if (!mounted) return;
    setState(() {
      _photo = bytes;
      _described = false;
      _relooks = 0;
      _problem = null;
    });
  }

  Future<void> _describe({bool again = false}) async {
    final photo = _photo;
    if (photo == null || _looking) return;
    if (again && _relooks >= _maxRelooks) return;
    setState(() {
      _looking = true;
      _problem = null;
      if (again) _relooks++;
    });
    try {
      final result = await _photoService.describeMemory(
        photo,
        note: _note.text.trim(),
        avoid: _avoid.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _description.text = result.description;
        _choiceA.text = result.firstChoice.isNotEmpty ? result.firstChoice[0] : '';
        _choiceB.text = result.firstChoice.length > 1 ? result.firstChoice[1] : '';
        for (var i = 0; i < _questions.length; i++) {
          _questions[i].text = i < result.questions.length ? result.questions[i] : '';
        }
        _askFamily.text = result.askFamily;
        _described = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _planKey.currentContext;
        if (target == null) return;
        Scrollable.ensureVisible(target,
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOut);
      });
      if (again) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              '平安重新看好了,下面的內容換成新的了'
              '(還可以再看 ${_maxRelooks - _relooks} 次)',
              style: const TextStyle(fontSize: 18)),
        ));
      }
    } on FirebaseFunctionsException catch (e) {
      debugLog('MEMORY', '看照片失敗:${e.code} ${e.message}');
      if (mounted) setState(() => _problem = e.message ?? '平安暫時沒辦法看照片,請稍後再試');
    } catch (e) {
      debugLog('MEMORY', '看照片失敗:$e');
      if (mounted) setState(() => _problem = '平安暫時沒辦法看照片,請稍後再試');
    } finally {
      if (mounted) setState(() => _looking = false);
    }
  }

  void _start() {
    final photo = _photo;
    if (photo == null) return;
    final choices = [_choiceA.text.trim(), _choiceB.text.trim()]
        .where((choice) => choice.isNotEmpty)
        .toList();
    final plan = MemoryPlan(
      description: _description.text.trim(),
      note: _note.text.trim(),
      avoid: _avoid.text.trim(),
      firstChoice: choices,
      questions: _questions
          .map((controller) => controller.text.trim())
          .where((question) => question.isNotEmpty)
          .toList(),
      askFamily: _askFamily.text.trim(),
    );
    final problem = plan.problem;
    if (problem != null) {
      setState(() => _problem = problem);
      return;
    }
    Navigator.pop(context, MemoryPrep(photo: photo, plan: plan));
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    return Scaffold(
      appBar: AppBar(title: const Text(MemoryActivity.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            if (photo == null) ...[
              const ActivityMessage(
                icon: Icons.photo_library,
                text: '選一張家裡的照片,\n大家一起看、一起聊',
              ),
              BigButton(
                label: '選一張照片',
                icon: Icons.photo,
                onPressed: _pickPhoto,
              ),
            ] else ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: Image.memory(photo, fit: BoxFit.contain),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _looking ? null : _pickPhoto,
                  icon: const Icon(Icons.swap_horiz),
                  label: const Text('換一張', style: TextStyle(fontSize: 18)),
                ),
              ),
              _field(_note, '這張照片的小故事或補充訊息（可以不填）', '例如：全家第一次去墾丁玩',
                  MemoryPlan.noteLimit,
                  helper: '平安看照片、聊天時會用到這句話'),
              _field(_avoid, '這次不要聊的人或事（可以不填）', '例如：阿公',
                  MemoryPlan.noteLimit,
                  helper: '平安不會主動提起'),
              const NoticeLines([
                '照片會傳給 Google Gemini，',
                '寫成一段描述，照片不會保存；',
                '活動中，平安只拿到',
                '你在下面確認過的文字。',
              ]),
              const SizedBox(height: 16),
              if (!_described)
                _looking
                    ? const ActivityMessage(
                        icon: Icons.visibility, text: '平安在看照片…', busy: true)
                    : BigButton(
                        label: '請平安看照片',
                        icon: Icons.visibility,
                        onPressed: _describe,
                      )
              else ..._planFields(),
            ],
            if (_problem != null) ...[
              const SizedBox(height: 12),
              Text(_problem!,
                  style: const TextStyle(fontSize: 18, color: kAlertRed)),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _planFields() => [
        Text('平安看到的（看錯的地方直接改）',
            key: _planKey,
            style: TextStyle(
                fontSize: 22, fontWeight: FontWeight.w800, color: kAccentGreen)),
        const SizedBox(height: 10),
        _field(_description, '照片的內容', null, MemoryPlan.descriptionLimit,
            lines: 3),
        const Text('第一題（二選一）', style: TextStyle(fontSize: 20)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _field(_choiceA, null, '夏天', MemoryPlan.choiceLimit)),
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 0, 8, 22),
              child: Text('還是', style: TextStyle(fontSize: 20)),
            ),
            Expanded(child: _field(_choiceB, null, '冬天', MemoryPlan.choiceLimit)),
          ],
        ),
        for (var i = 0; i < _questions.length; i++)
          _field(_questions[i], '參考問題 ${i + 1}', null, MemoryPlan.questionLimit),
        _field(_askFamily, '請長輩問家人', null, MemoryPlan.questionLimit),
        const SizedBox(height: 8),
        BigButton(label: '開始', onPressed: _looking ? null : _start),
        const SizedBox(height: 8),
        if (_looking)
          const ActivityMessage(
              icon: Icons.visibility, text: '平安在重新看照片…', busy: true)
        else ...[
          OutlinedButton(
            onPressed: _relooks < _maxRelooks
                ? () => _describe(again: true)
                : null,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                  _relooks < _maxRelooks
                      ? '請平安再看一次（還有 ${_maxRelooks - _relooks} 次）'
                      : '已經重新看過 $_maxRelooks 次',
                  maxLines: 1,
                  style: const TextStyle(fontSize: 18)),
            ),
          ),
          if (_relooks < _maxRelooks)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Center(child: NoticeLines(['看完會換掉上面的內容'], boxed: false)),
            ),
        ],
      ];

  Widget _field(TextEditingController controller, String? label, String? hint,
          int maxLength,
          {int lines = 1, String? helper}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: TextField(
          controller: controller,
          maxLength: maxLength,
          minLines: lines,
          maxLines: null,
          style: const TextStyle(fontSize: 22),
          decoration: fieldDecoration(label: label, hint: hint, helper: helper),
        ),
      );
}
