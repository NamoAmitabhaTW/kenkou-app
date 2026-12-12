import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/debug_log.dart';
import '../../../core/media/temporary_images.dart';
import '../../../core/ui/adaptive_layout.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/bottom_action_bar.dart';
import '../../../core/ui/scroll_more_hint.dart';
import '../data/photo_service.dart';
import '../data/treasure_bank_store.dart';
import '../domain/treasure_activity.dart';
import '../domain/treasure_bank.dart';
import 'live_activity_widgets.dart';

class TreasureBankPage extends StatefulWidget {
  const TreasureBankPage({super.key, required this.store});

  final TreasureBankStore store;

  @override
  State<TreasureBankPage> createState() => _TreasureBankPageState();
}

class _TreasureBankPageState extends State<TreasureBankPage> {
  TreasureBank? _bank;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final bank = await widget.store.load();
    if (mounted) setState(() => _bank = bank);
  }

  Future<void> _edit([SavedTreasure? treasure]) async {
    await showTreasureEditorSheet(context, store: widget.store, treasure: treasure);
    await _reload();
  }

  Future<void> _delete(SavedTreasure treasure) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('刪除「${treasure.name}」?',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        content: const Text('照片也會一起刪掉,沒辦法復原。',
            style: TextStyle(fontSize: 17)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消', style: TextStyle(fontSize: 18)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('刪除', style: TextStyle(fontSize: 18)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.store.delete(treasure);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final bank = _bank;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          bank == null ? '寶物題庫' : '寶物題庫 (${bank.items.length} 個)',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
      ),
      body: bank == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: bank.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(28),
                            child: NoticeLines([
                              '先把家裡的寶物存起來，',
                              '開始尋寶時就可以直接抽。',
                              '請選輕、好拿的東西。',
                            ], boxed: false),
                          ),
                        )
                      : ScrollMoreHint(
                          child: ListView.separated(
                            padding: centeredListPadding(
                                MediaQuery.sizeOf(context).width,
                                padding: 20),
                            itemCount: bank.items.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 12),
                            itemBuilder: (context, index) => TreasureTile(
                              treasure: bank.items[index],
                              store: widget.store,
                              onTap: () => _edit(bank.items[index]),
                              trailing: IconButton(
                                tooltip: '刪除',
                                icon: const Icon(Icons.delete_outline, size: 28),
                                onPressed: () => _delete(bank.items[index]),
                              ),
                            ),
                          ),
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: SafeArea(
                    top: false,
                    child: ContentWidth(
                      maxWidth: 760,
                      child: FilledButton.tonalIcon(
                        onPressed: _edit,
                        style: kBigButtonStyle,
                        icon: const Icon(Icons.add, size: 26),
                        label: Text(
                          bank.isEmpty ? '存第一個寶物' : '新增寶物',
                          style: const TextStyle(
                              fontSize: 22, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class TreasureTile extends StatelessWidget {
  const TreasureTile({
    super.key,
    required this.treasure,
    required this.store,
    required this.onTap,
    this.trailing,
  });

  final SavedTreasure treasure;
  final TreasureBankStore store;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    Widget placeholder(IconData icon, {Color? color}) => Container(
          width: 64,
          height: 64,
          color: kSurfaceMuted,
          child: Icon(icon, size: 32, color: color),
        );
    final missingPhoto =
        placeholder(Icons.image_not_supported_outlined, color: kAlertRed);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: panelDecoration(radius: 14),
          child: FutureBuilder<File?>(
            future: store.photo(treasure),
            builder: (context, snapshot) {
              final photo = snapshot.data;
              final photoMissing = treasure.photoFile != null &&
                  snapshot.connectionState == ConnectionState.done &&
                  photo == null;
              return Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: photo != null
                        ? Image.file(photo,
                            width: 64,
                            height: 64,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => missingPhoto)
                        : photoMissing
                            ? missingPhoto
                            : placeholder(Icons.redeem),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(treasure.name,
                            style: const TextStyle(
                                fontSize: 22, fontWeight: FontWeight.w800)),
                        if (treasure.look.isNotEmpty)
                          Text(treasure.look,
                              style:
                                  const TextStyle(fontSize: 17, color: kInkSoft)),
                        Text(
                            treasure.timesUsed == 0
                                ? '還沒找過'
                                : '找過 ${treasure.timesUsed} 次',
                            style:
                                const TextStyle(fontSize: 15, color: kInkSoft)),
                        if (photoMissing)
                          const Text('照片不見了',
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: kAlertRed)),
                      ],
                    ),
                  ),
                  ?trailing,
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

Future<void> showTreasureEditorSheet(
  BuildContext context, {
  required TreasureBankStore store,
  SavedTreasure? treasure,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _TreasureEditor(store: store, treasure: treasure),
    );

class _TreasureEditor extends StatefulWidget {
  const _TreasureEditor({required this.store, this.treasure});

  final TreasureBankStore store;
  final SavedTreasure? treasure;

  @override
  State<_TreasureEditor> createState() => _TreasureEditorState();
}

class _TreasureEditorState extends State<_TreasureEditor> {
  final _photoService = PhotoService();
  late final _name = TextEditingController(text: widget.treasure?.name ?? '');
  late final _look = TextEditingController(text: widget.treasure?.look ?? '');

  Uint8List? _newPhoto;
  File? _oldPhoto;

  bool _photoMissing = false;
  bool _looking = false;
  bool _saving = false;
  String? _nameError;
  String? _photoError;

  @override
  void initState() {
    super.initState();
    final treasure = widget.treasure;
    if (treasure != null) {
      widget.store.photo(treasure).then((file) {
        if (!mounted) return;
        setState(() {
          _oldPhoto = file;
          _photoMissing = file == null && treasure.photoFile != null;
        });
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _look.dispose();
    super.dispose();
  }

  Future<void> _takePhoto(ImageSource source) async {
    final name = _name.text.trim();
    final problem = TreasureActivity.nameProblem(name);
    if (problem != null) {
      setState(() => _nameError = '先填寶物的名稱,再拍照');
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
      setState(() => _photoError = '沒辦法打開相機或相簿,請確認權限');
      return;
    }
    if (picked == null) return;
    final bytes = await readAndDeleteTemporaryImage(picked);
    if (!mounted) return;
    setState(() {
      _newPhoto = bytes;
      _looking = true;
      _photoError = null;
    });
    try {
      final look = await _photoService.describeItem(bytes, name);
      if (mounted) setState(() => _look.text = look);
    } on FirebaseFunctionsException catch (e) {
      debugLog('TREASURE', '看寶物照片失敗:${e.code} ${e.message}');
      if (mounted) setState(() => _photoError = '平安這次沒看清楚,可以再拍一次,或直接存');
    } catch (e) {
      debugLog('TREASURE', '看寶物照片失敗:$e');
      if (mounted) setState(() => _photoError = '平安這次沒看清楚,可以再拍一次,或直接存');
    } finally {
      if (mounted) setState(() => _looking = false);
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final problem = TreasureActivity.nameProblem(name);
    if (problem != null) {
      setState(() => _nameError = problem);
      return;
    }
    setState(() => _saving = true);
    final base = widget.treasure ?? SavedTreasure(id: SavedTreasure.newId(), name: name);
    await widget.store.save(
      base.copyWith(name: name, look: _look.text.trim()),
      photo: _newPhoto,
      removePhoto: _photoMissing && _newPhoto == null,
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final busy = _looking || _saving;
    Widget photoButton(ImageSource source, IconData icon, String label) =>
        Expanded(
          child: FilledButton.tonalIcon(
            onPressed: busy ? null : () => _takePhoto(source),
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            icon: Icon(icon, size: 26),
            label: Text(label, style: const TextStyle(fontSize: 19)),
          ),
        );
    final newPhoto = _newPhoto;
    final oldPhoto = _oldPhoto;
    final Widget? preview = newPhoto != null
        ? Image.memory(newPhoto, width: 72, height: 72, fit: BoxFit.cover)
        : oldPhoto != null
            ? Image.file(oldPhoto,
                width: 72,
                height: 72,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink())
            : null;
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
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
                  Text(widget.treasure == null ? '新增寶物' : '修改寶物',
                      style:
                          const TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _name,
                    maxLength: TreasureActivity.nameLimit,
                    style: const TextStyle(fontSize: 22),
                    onChanged: (_) {
                      if (_nameError != null) setState(() => _nameError = null);
                    },
                    decoration: fieldDecoration(
                      label: '寶物的名稱',
                      hint: '例如：阿公的老相機',
                      error: _nameError,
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
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (preview != null) ...[
                        ClipRRect(borderRadius: BorderRadius.circular(8), child: preview),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: _looking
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
                                controller: _look,
                                maxLength: TreasureActivity.lookLimit,
                                maxLines: null,
                                style: const TextStyle(fontSize: 20),
                                decoration: fieldDecoration(
                                  label: '寶物的樣子',
                                  helper: '拍了照片，平安會先寫好；看錯可以改',
                                ),
                              ),
                      ),
                    ],
                  ),
                  if (_photoError != null) ...[
                    const SizedBox(height: 6),
                    Text(_photoError!,
                        style: const TextStyle(fontSize: 17, color: kAlertRed)),
                  ] else if (_photoMissing && newPhoto == null) ...[
                    const SizedBox(height: 6),
                    const Text('照片不見了,可以重拍或從相簿選,不拍也能照樣尋寶',
                        style: TextStyle(fontSize: 17, color: kAlertRed)),
                  ],
                  const SizedBox(height: 8),
                  const NoticeLines([
                    '拍的照片會傳給 Google Gemini，',
                    '寫成一句「樣子」，照片不會保存在雲端；',
                    '照片只留在這支手機的題庫裡。',
                  ], boxed: false),
                ],
              ),
            ),
          ),
          BottomActionBar(
            child: BigButton(
                label: _saving ? '存檔中…' : '存進題庫',
                onPressed: busy ? null : _save),
          ),
        ],
      ),
    );
  }
}
