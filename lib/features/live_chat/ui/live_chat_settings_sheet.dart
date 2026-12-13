import 'package:flutter/material.dart';

import '../data/live_chat_settings_store.dart';
import '../domain/draw_activity.dart';

Future<void> showLiveChatSettingsSheet(
  BuildContext context, {
  required LiveChatSettingsStore store,
}) async {
  final settings = await store.load();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _LiveChatSettingsSheet(settings: settings, store: store),
  );
}

class _LiveChatSettingsSheet extends StatefulWidget {
  const _LiveChatSettingsSheet({required this.settings, required this.store});

  final LiveChatSettings settings;
  final LiveChatSettingsStore store;

  @override
  State<_LiveChatSettingsSheet> createState() => _LiveChatSettingsSheetState();
}

class _LiveChatSettingsSheetState extends State<_LiveChatSettingsSheet> {
  late final _elder = TextEditingController(text: widget.settings.elderName);

  @override
  void dispose() {
    _elder.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await widget.store.save(widget.settings.copyWith(
      elderName: Nicknames.clean(_elder.text),
    ));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final outline = Theme.of(context).colorScheme.outline;
    return Padding(
      padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('玩AI 設定',
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
            const SizedBox(height: 20),
            TextField(
              controller: _elder,
              style: const TextStyle(fontSize: 24),
              decoration: const InputDecoration(
                labelText: '使用者的暱稱',
                hintText: '例如:阿嬤',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Text('每場活動開始前會自動帶入,當場也可以改。',
                style: TextStyle(fontSize: 16, color: outline)),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _save,
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('儲存', style: TextStyle(fontSize: 22)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
