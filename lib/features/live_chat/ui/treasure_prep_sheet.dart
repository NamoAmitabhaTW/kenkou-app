import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/debug_log.dart';
import '../../../core/media/temporary_images.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/bottom_action_bar.dart';
import '../data/photo_service.dart';
import '../data/treasure_bank_store.dart';
import '../domain/treasure_activity.dart';
import '../domain/treasure_bank.dart';
import 'live_activity_widgets.dart';
import 'treasure_bank_page.dart';

Future<List<TreasureChoice>?> showTreasurePrepSheet(
  BuildContext context, {
  TreasureBankStore? bankStore,
}) =>
    showModalBottomSheet<List<TreasureChoice>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _TreasurePrepSheet(bankStore: bankStore),
    );

class _Slot {
  final name = TextEditingController();
  final look = TextEditingController();
  Uint8List? photo;
  bool looking = false;

  SavedTreasure? fromBank;

  File? bankPhoto;

  String? nameError;

  final nameKey = GlobalKey();

  String? photoError;

  void dispose() {
    name.dispose();
    look.dispose();
  }
}

class _TreasurePrepSheet extends StatefulWidget {
  const _TreasurePrepSheet({this.bankStore});

  final TreasureBankStore? bankStore;

  @override
  State<_TreasurePrepSheet> createState() => _TreasurePrepSheetState();
}

class _TreasurePrepSheetState extends State<_TreasurePrepSheet> {
  final _photoService = PhotoService();
  late final _bankStore = widget.bankStore ?? TreasureBankStore();
  final _slots = List.generate(TreasureActivity.count, (_) => _Slot());
  TreasureBank _bank = const TreasureBank.empty();

  bool _saveNew = true;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    _reloadBank();
  }

  Future<void> _reloadBank() async {
    final bank = await _bankStore.load();
    if (mounted) setState(() => _bank = bank);
  }

  Future<void> _openBank() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => TreasureBankPage(store: _bankStore)),
    );
    await _reloadBank();
  }

  Future<void> _fill(_Slot slot, SavedTreasure treasure) async {
    final photo = await _bankStore.photo(treasure);
    if (!mounted) return;
    setState(() {
      slot.fromBank = treasure;
      slot.name.text = treasure.name;
      slot.look.text = treasure.look;
      slot.photo = null;
      slot.bankPhoto = photo;
      slot.nameError = null;
      slot.photoError = null;
    });
  }

  Future<void> _drawFromBank() async {
    final picked = _bank.draw(count: _slots.length);
    for (final (i, treasure) in picked.indexed) {
      await _fill(_slots[i], treasure);
    }
  }

  Future<void> _pickFromBank(_Slot slot) async {
    final chosen = await showModalBottomSheet<SavedTreasure>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          shrinkWrap: true,
          children: [
            const Text('從題庫選一個寶物',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            for (final treasure in _bank.items) ...[
              TreasureTile(
                treasure: treasure,
                store: _bankStore,
                onTap: () => Navigator.pop(context, treasure),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
    if (chosen != null) await _fill(slot, chosen);
  }

  @override
  void dispose() {
    for (final slot in _slots) {
      slot.dispose();
    }
    super.dispose();
  }

  Future<void> _takePhoto(_Slot slot, ImageSource source) async {
    final name = slot.name.text.trim();
    final problem = TreasureActivity.nameProblem(name);
    if (problem != null) {
      setState(() => slot.nameError = '先填寶物的名稱,再拍照');
      return;
    }
    final XFile? picked;
    try {
      picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 80,
      );
    } catch (e) {
      debugLog('TREASURE', '拍照失敗:$e');
      setState(() => slot.photoError = '沒辦法打開相機或相簿,請確認權限');
      return;
    }
    if (picked == null) return;
    final bytes = await readAndDeleteTemporaryImage(picked);
    if (!mounted) return;
    setState(() {
      slot.photo = bytes;
      slot.bankPhoto = null;
      slot.looking = true;
      slot.photoError = null;
    });
    try {
      final look = await _photoService.describeItem(bytes, name);
      if (mounted) setState(() => slot.look.text = look);
    } on FirebaseFunctionsException catch (e) {
      debugLog('TREASURE', '看寶物照片失敗:${e.code} ${e.message}');
      if (mounted) setState(() => slot.photoError = '平安這次沒看清楚,可以再拍一次,或直接開始');
    } catch (e) {
      debugLog('TREASURE', '看寶物照片失敗:$e');
      if (mounted) setState(() => slot.photoError = '平安這次沒看清楚,可以再拍一次,或直接開始');
    } finally {
      if (mounted) setState(() => slot.looking = false);
    }
  }

  Future<void> _start() async {
    var allNamed = true;
    setState(() {
      for (final slot in _slots) {
        slot.nameError = TreasureActivity.nameProblem(slot.name.text.trim());
        if (slot.nameError != null) allNamed = false;
      }
    });
    if (!allNamed) {
      final first = _slots.firstWhere((slot) => slot.nameError != null);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = first.nameKey.currentContext;
        if (target != null && target.mounted) {
          Scrollable.ensureVisible(target,
              alignment: 0.1, duration: const Duration(milliseconds: 300));
        }
      });
      return;
    }
    setState(() => _starting = true);
    await _rememberInBank();
    if (!mounted) return;
    Navigator.pop(context, [
      for (final slot in _slots)
        TreasureChoice(name: slot.name.text.trim(), look: slot.look.text.trim()),
    ]);
  }

  Future<void> _rememberInBank() async {
    try {
      final used = <String>[];
      for (final slot in _slots) {
        final name = slot.name.text.trim();
        final look = slot.look.text.trim();
        final fromBank = slot.fromBank;
        if (fromBank != null) {
          if (look != fromBank.look) {
            await _bankStore.save(fromBank.copyWith(look: look));
          }
          used.add(fromBank.id);
        } else if (_saveNew) {
          final existing = _bank.byName(name);
          final treasure = (existing ??
                  SavedTreasure(id: SavedTreasure.newId(), name: name))
              .copyWith(look: look.isEmpty ? existing?.look : look);
          await _bankStore.save(treasure, photo: slot.photo);
          used.add(treasure.id);
        }
      }
      if (used.isNotEmpty) await _bankStore.markUsed(used);
    } catch (e) {
      debugLog('TREASURE', '題庫存檔失敗:$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _starting || _slots.any((slot) => slot.looking);
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(child: _form(busy)),
          BottomActionBar(
            child: BigButton(label: '開始', onPressed: busy ? null : _start),
          ),
        ],
      ),
    );
  }

  Widget _form(bool busy) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('今天要找哪兩個寶物?',
                    style:
                        TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
              ),
              TextButton.icon(
                onPressed: busy ? null : _openBank,
                icon: const Icon(Icons.inventory_2_outlined, size: 26),
                label: const Text('題庫', style: TextStyle(fontSize: 20)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_bank.isEmpty)
            const NoticeLines(['照片可以不拍；', '拍了，平安比較認得出來。'], boxed: false)
          else
            BigButton(
              label: '從題庫抽 ${_slots.length} 個',
              tonal: true,
              icon: Icons.casino_outlined,
              onPressed: busy ? null : _drawFromBank,
            ),
          for (final (i, slot) in _slots.indexed) ...[
            const SizedBox(height: 16),
            _slotCard(i, slot),
          ],
          const SizedBox(height: 12),
          const NoticeLines([
            '請選輕、好拿的東西，',
            '放在不用爬高、不用彎腰的地方；',
            '找的時候，請家人陪著長輩一起走。',
          ], boxed: false),
          const SizedBox(height: 8),
          const NoticeLines([
            '拍的照片會傳給 Google Gemini，',
            '寫成一句「樣子」，不會保存；',
            '按「拍照」時，',
            '那一張畫面也會傳給 Google Gemini。',
          ], boxed: false),
          SwitchListTile(
            value: _saveNew,
            onChanged: (checked) => setState(() => _saveNew = checked),
            contentPadding: EdgeInsets.zero,
            title: const Text('新填的寶物存進題庫',
                style: TextStyle(fontSize: 20)),
            subtitle: const Text('下次可以直接抽，不用再拍照',
                style: TextStyle(fontSize: 16)),
          ),
        ],
      ),
    );
  }

  Widget _slotCard(int index, _Slot slot) {
    final photo = slot.photo;
    final bankPhoto = slot.bankPhoto;
    Widget photoButton(ImageSource source, IconData icon, String label) =>
        Expanded(
          child: FilledButton.tonalIcon(
            onPressed: slot.looking ? null : () => _takePhoto(slot, source),
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52)),
            icon: Icon(icon, size: 26),
            label: Text(label, style: const TextStyle(fontSize: 19)),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: panelDecoration(radius: 14, color: kSurfaceMuted),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: slot.nameKey,
            controller: slot.name,
            maxLength: TreasureActivity.nameLimit,
            style: const TextStyle(fontSize: 22),
            onChanged: (text) {
              setState(() {
                slot.nameError = null;
                if (slot.fromBank != null && text.trim() != slot.fromBank!.name) {
                  slot.fromBank = null;
                  slot.bankPhoto = null;
                }
              });
            },
            decoration: fieldDecoration(
              label: '寶物 ${index + 1} 的名稱',
              hint: '例如：阿公的老相機',
              error: slot.nameError,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              photoButton(ImageSource.camera, Icons.photo_camera, '拍照'),
              const SizedBox(width: 10),
              photoButton(ImageSource.gallery, Icons.photo_library, '從相簿選'),
            ],
          ),
          if (!_bank.isEmpty) ...[
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              onPressed: slot.looking ? null : () => _pickFromBank(slot),
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52)),
              icon: const Icon(Icons.inventory_2_outlined, size: 26),
              label: const Text('從題庫選', style: TextStyle(fontSize: 19)),
            ),
          ],
          if (photo != null || bankPhoto != null || slot.looking ||
              slot.fromBank != null) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (photo != null || bankPhoto != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: photo != null
                        ? Image.memory(photo,
                            width: 72, height: 72, fit: BoxFit.cover)
                        : Image.file(bankPhoto!,
                            width: 72,
                            height: 72,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink()),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: slot.looking
                      ? const Padding(
                          padding: EdgeInsets.only(top: 22),
                          child: Row(
                            children: [
                              SizedBox(
                                  width: 22,
                                  height: 22,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 3)),
                              SizedBox(width: 10),
                              Text('平安在看照片…', style: TextStyle(fontSize: 18)),
                            ],
                          ),
                        )
                      : TextField(
                          controller: slot.look,
                          maxLength: TreasureActivity.lookLimit,
                          maxLines: null,
                          style: const TextStyle(fontSize: 20),
                          decoration: fieldDecoration(
                              label: '平安看到的樣子（看錯可以改）'),
                        ),
                ),
              ],
            ),
          ],
          if (slot.photoError != null) ...[
            const SizedBox(height: 6),
            Text(slot.photoError!,
                style: const TextStyle(fontSize: 17, color: kAlertRed)),
          ],
        ],
      ),
    );
  }
}
