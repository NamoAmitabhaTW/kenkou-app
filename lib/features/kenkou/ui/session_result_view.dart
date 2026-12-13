import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/debug_log.dart';
import '../../../core/media/album_queue.dart';
import '../../../core/ui/adaptive_layout.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/fit_page.dart';
import '../../../core/ui/kit/buttons.dart';
import '../../../core/ui/result_pieces.dart';
import '../data/certificate_file.dart';
import 'certificate.dart';

typedef ShareCertificate = Future<void> Function(Rect? origin);

typedef RenderCertificate = Future<Uint8List> Function();

class SessionResultView extends StatefulWidget {
  const SessionResultView({
    super.key,
    required this.completed,
    required this.total,
    required this.at,
    this.recordId,
    this.shareCertificate,
    this.renderCertificate,
    this.queue,
  });

  final int completed;
  final int total;

  final DateTime at;

  final String? recordId;

  final ShareCertificate? shareCertificate;

  final RenderCertificate? renderCertificate;

  final AlbumQueue? queue;

  @override
  State<SessionResultView> createState() => _SessionResultViewState();
}

class _SessionResultViewState extends State<SessionResultView> {
  final _shareKey = GlobalKey();
  bool _renderingCertificate = false;

  late final Future<Uint8List> _certificate = _renderAndKeep();

  String? _albumFile;

  @override
  void initState() {
    super.initState();
    _certificate.ignore();
  }

  Future<Uint8List> _renderAndKeep() async {
    final png = await (widget.renderCertificate ??
        () => Certificate.render(
            completed: widget.completed, total: widget.total, at: widget.at))();
    final recordId = widget.recordId;
    if (recordId != null) {
      try {
        final name = await (widget.queue ?? AlbumQueue.shared)
            .addBytes(png, recordId: recordId, extension: 'png', kind: AlbumKind.certificate);
        if (mounted) setState(() => _albumFile = name);
      } catch (e) {
        debugLog('KENKOU', '獎狀放不進待存區:$e');
      }
    }
    return png;
  }

  Future<void> _share() async {
    final box = _shareKey.currentContext?.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    setState(() => _renderingCertificate = true);
    try {
      await (widget.shareCertificate ?? _shareRendered)(origin);
    } catch (e) {
      debugLog('KENKOU', '獎狀產生失敗:$e');
    } finally {
      if (mounted) setState(() => _renderingCertificate = false);
    }
  }

  Future<void> _shareRendered(Rect? origin) async {
    final png = await _certificate;
    final file = await writeCertificateForSharing(png, widget.at);
    await SharePlus.instance.share(
      ShareParams(
        text: '今天的我也健康！健口操做完 ${widget.completed} 個動作 🎉',
        files: [XFile(file.path, mimeType: 'image/png')],
        sharePositionOrigin: origin,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return LayoutBuilder(
      builder: (context, box) {
        final padding = centeredListPadding(
          box.maxWidth,
          maxWidth: 760,
          padding: 24 * scale,
        ).copyWith(top: 24 * scale, bottom: 28 * scale);
        final certificateWidth = math.min(300 * scale, box.maxWidth * 0.62);
        return FitPage(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _sharing(context, scale, certificateWidth),
            ],
          ),
        );
      },
    );
  }

  Widget _sharing(BuildContext context, double scale, double certificateWidth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: FitShrink(
            child: Container(
              width: certificateWidth,
              decoration: const BoxDecoration(boxShadow: kSoftShadow),
              child: CertificatePreview(
                completed: widget.completed,
                total: widget.total,
                at: widget.at,
              ),
            ),
          ),
        ),
        FitGap(8 * scale),
        AlbumFileStatus(
          label: '獎狀',
          fileName: _albumFile,
          queue: widget.queue,
        ),
        FitGap(20 * scale),
        KeyedSubtree(
          key: _shareKey,
          child: AppButton(
            label: _renderingCertificate ? '正在準備獎狀' : '把獎狀傳給家人',
            icon: Icons.ios_share,
            onPressed: _renderingCertificate ? null : _share,
          ),
        ),
        FitGap(14 * scale),
        AppButton(
          label: '回首頁',
          icon: Icons.home_outlined,
          tone: AppButtonTone.secondary,
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }
}
