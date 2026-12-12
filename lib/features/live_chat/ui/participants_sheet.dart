import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../core/ui/bottom_action_bar.dart';
import '../data/live_chat_settings_store.dart';
import '../domain/draw_activity.dart';

class Participants {
  const Participants({required this.elderName, required this.familyNames});

  final String elderName;
  final List<String> familyNames;
}

Future<Participants?> showParticipantsSheet(
  BuildContext context, {
  required LiveChatSettingsStore store,
}) async {
  final settings = await store.load();
  if (!context.mounted) return null;
  return showModalBottomSheet<Participants>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ParticipantsSheet(settings: settings, store: store),
  );
}

class _ParticipantsSheet extends StatefulWidget {
  const _ParticipantsSheet({required this.settings, required this.store});

  final LiveChatSettings settings;
  final LiveChatSettingsStore store;

  @override
  State<_ParticipantsSheet> createState() => _ParticipantsSheetState();
}

class _ParticipantsSheetState extends State<_ParticipantsSheet> {
  late final _elder = TextEditingController(text: widget.settings.elderName);
  final _family = TextEditingController();
  late bool _consented = widget.settings.consented;
  String? _problem;

  @override
  void dispose() {
    _elder.dispose();
    _family.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final elderName = Nicknames.clean(_elder.text);
    final familyNames = Nicknames.splitFamily(_family.text);
    final problem = Nicknames.problem(elderName, familyNames);
    if (problem != null) {
      setState(() => _problem = problem);
      return;
    }
    final settings = widget.settings;
    if (!settings.consented || settings.elderName.isEmpty) {
      await widget.store.save(settings.copyWith(
        consentVersion: LiveChatSettings.currentConsentVersion,
        elderName: settings.elderName.isEmpty ? elderName : null,
      ));
    }
    if (!mounted) return;
    Navigator.pop(
        context, Participants(elderName: elderName, familyNames: familyNames));
  }

  @override
  Widget build(BuildContext context) {
    const fieldStyle = TextStyle(fontSize: 24);
    final outline = Theme.of(context).colorScheme.outline;
    return Padding(
      padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('今天誰一起玩?',
                      style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _elder,
                    style: fieldStyle,
                    decoration: const InputDecoration(
                      labelText: '使用者的暱稱',
                      hintText: '例如:阿嬤',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _family,
                    style: fieldStyle,
                    decoration: const InputDecoration(
                      labelText: '家人的暱稱(用頓號分開)',
                      hintText: '例如:小美、阿明',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('平安會用這些暱稱叫大家;只在這一場用,不會存在雲端。',
                      style: TextStyle(fontSize: 16, color: outline)),
                  if (!widget.settings.consented) ...[
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: panelDecoration(radius: 12, color: kSurfaceMuted),
                      child: const Text(
                        '平安是 AI(Google Gemini)。活動中大家說話的聲音和暱稱,'
                        '會傳給 Google Gemini 處理;'
                        '好時光選的照片、尋寶設定寶物時拍的照片、按「拍照」拍的那一張畫面,'
                        '也會傳給 Google Gemini。'
                        '畫的圖會存在這支手機裡。\n'
                        'AI 活動請由成年家人陪同使用。',
                        style: TextStyle(fontSize: 18, height: 1.4),
                      ),
                    ),
                    CheckboxListTile(
                      value: _consented,
                      onChanged: (checked) => setState(() => _consented = checked ?? false),
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text('我知道了,同意使用',
                          style: TextStyle(fontSize: 20)),
                    ),
                  ],
                ],
              ),
            ),
          ),
          BottomActionBar(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_problem != null) ...[
                  Text(_problem!,
                      style: const TextStyle(fontSize: 18, color: kAlertRed)),
                  const SizedBox(height: 8),
                ],
                FilledButton(
                  onPressed: _consented ? _start : null,
                  style: kBigButtonStyle,
                  child: const Text('開始',
                      style:
                          TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
