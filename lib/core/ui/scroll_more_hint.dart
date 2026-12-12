import 'package:flutter/material.dart';

import 'app_theme.dart';

class ScrollMoreHint extends StatefulWidget {
  const ScrollMoreHint({
    super.key,
    this.color = kPageBackground,
    required this.child,
  });

  final Color color;
  final Widget child;

  @override
  State<ScrollMoreHint> createState() => _ScrollMoreHintState();
}

class _ScrollMoreHintState extends State<ScrollMoreHint> {
  bool _more = false;

  bool _onMetrics(ScrollMetricsNotification notification) {
    if (notification.depth == 0) _update(notification.metrics);
    return false;
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth == 0) _update(notification.metrics);
    return false;
  }

  void _update(ScrollMetrics metrics) {
    if (metrics.axis != Axis.vertical) return;
    final more = metrics.extentAfter > 24;
    if (more != _more) setState(() => _more = more);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        NotificationListener<ScrollMetricsNotification>(
          onNotification: _onMetrics,
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: widget.child,
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _more ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: Container(
                height: 96,
                alignment: Alignment.bottomCenter,
                padding: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [widget.color.withAlpha(0), widget.color],
                    stops: const [0, 0.7],
                  ),
                ),
                child: _more ? const _MorePill() : null,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MorePill extends StatelessWidget {
  const _MorePill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 8, 14, 8),
      decoration: BoxDecoration(
        color: kBrandGreen,
        borderRadius: BorderRadius.circular(999),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '往下滑還有',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: kSurface,
            ),
          ),
          SizedBox(width: 4),
          Icon(Icons.keyboard_arrow_down, size: 26, color: kSurface),
        ],
      ),
    );
  }
}
