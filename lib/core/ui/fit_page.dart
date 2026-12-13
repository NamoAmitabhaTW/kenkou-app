import 'dart:ui' show lerpDouble;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

class FitPage extends StatelessWidget {
  const FitPage({
    super.key,
    this.padding = EdgeInsets.zero,
    this.alignment = Alignment.topCenter,
    required this.child,
  });

  final EdgeInsetsGeometry padding;

  final Alignment alignment;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: _FitPageBox(alignment: alignment, child: child),
      );
}

class FitGap extends LeafRenderObjectWidget {
  const FitGap(this.height, {super.key, double? min}) : min = min ?? height * 0.4;

  final double height;
  final double min;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFitGap(height, min);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderFitGap)
      ..height = height
      ..min = min;
  }
}

class FitShrink extends SingleChildRenderObjectWidget {
  const FitShrink({super.key, this.minScale = 0.6, required Widget super.child});

  final double minScale;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFitShrink(minScale);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderFitShrink).minScale = minScale;
  }
}

class _FitPageBox extends SingleChildRenderObjectWidget {
  const _FitPageBox({required this.alignment, required Widget super.child});

  final Alignment alignment;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderFitPage(alignment);

  @override
  void updateRenderObject(BuildContext context, RenderFitPage renderObject) {
    renderObject.alignment = alignment;
  }
}

class RenderFitPage extends RenderProxyBox {
  RenderFitPage(this._alignment);

  Alignment _alignment;
  set alignment(Alignment value) {
    if (value == _alignment) return;
    _alignment = value;
    markNeedsLayout();
  }

  final _items = <_FitItem>{};

  double get squeeze => _squeeze;
  double _squeeze = 0;

  double get scale => _scale;
  double _scale = 1;

  Matrix4 _transform = Matrix4.identity();

  double _layoutAt(double squeeze, BoxConstraints inner) {
    if (squeeze != _squeeze) {
      _squeeze = squeeze;
      invokeLayoutCallback<BoxConstraints>((_) {
        for (final item in _items) {
          item.markNeedsLayout();
        }
      });
    }
    child!.layout(inner, parentUsesSize: true);
    return child!.size.height;
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    final inner = constraints.hasBoundedWidth
        ? BoxConstraints.tightFor(width: constraints.maxWidth)
        : const BoxConstraints();
    final maxHeight = constraints.maxHeight;
    var height = _layoutAt(0, inner);
    _scale = 1;
    if (constraints.hasBoundedHeight && height > maxHeight) {
      final tightest = _layoutAt(1, inner);
      if (tightest > maxHeight) {
        _scale = maxHeight / tightest;
        height = tightest;
      } else {
        var loose = 0.0, looseHeight = height;
        var tight = 1.0, tightHeight = tightest;
        for (var i = 0; i < 4 && maxHeight - tightHeight > 0.5; i++) {
          final candidate = loose +
              (looseHeight - maxHeight) / (looseHeight - tightHeight) * (tight - loose);
          final candidateHeight = _layoutAt(candidate, inner);
          if (candidateHeight > maxHeight) {
            loose = candidate;
            looseHeight = candidateHeight;
          } else {
            tight = candidate;
            tightHeight = candidateHeight;
          }
        }
        height = _squeeze == tight ? child.size.height : _layoutAt(tight, inner);
      }
    }
    size = constraints.constrain(Size(
      child.size.width,
      constraints.hasBoundedHeight ? maxHeight : height,
    ));
    final shown = child.size * _scale;
    final offset = _alignment.alongOffset(size - shown as Offset);
    _transform = Matrix4.translationValues(offset.dx, offset.dy, 0)
      ..scaleByDouble(_scale, _scale, 1, 1);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    if (constraints.hasBoundedHeight && constraints.hasBoundedWidth) return constraints.biggest;
    return child?.getDryLayout(constraints) ?? constraints.smallest;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    if (_scale == 1) {
      context.paintChild(child, offset + MatrixUtils.getAsTranslation(_transform)!);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      (context, offset) => context.paintChild(child, offset),
      oldLayer: layer is TransformLayer ? layer as TransformLayer : null,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (result, position) => child.hitTest(result, position: position),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(_transform);
  }
}

mixin _FitItem on RenderBox {
  RenderFitPage? _page;

  double get squeeze => _page?._squeeze ?? 0;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    var node = parent;
    while (node != null && node is! RenderFitPage) {
      node = node.parent;
    }
    _page = node as RenderFitPage?;
    _page?._items.add(this);
  }

  @override
  void detach() {
    _page?._items.remove(this);
    _page = null;
    super.detach();
  }
}

class _RenderFitGap extends RenderBox with _FitItem {
  _RenderFitGap(this._height, this._min);

  double _height;
  set height(double value) {
    if (value == _height) return;
    _height = value;
    markNeedsLayout();
  }

  double _min;
  set min(double value) {
    if (value == _min) return;
    _min = value;
    markNeedsLayout();
  }

  double get _current => lerpDouble(_height, _min, squeeze)!;

  @override
  double computeMinIntrinsicHeight(double width) => _current;

  @override
  double computeMaxIntrinsicHeight(double width) => _current;

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(Size(0, _current));

  @override
  void performLayout() {
    size = computeDryLayout(constraints);
  }
}

class _RenderFitShrink extends RenderProxyBox with _FitItem {
  _RenderFitShrink(this._minScale);

  double _minScale;
  set minScale(double value) {
    if (value == _minScale) return;
    _minScale = value;
    markNeedsLayout();
  }

  double get _factor => lerpDouble(1, _minScale, squeeze)!;

  @override
  double computeMinIntrinsicWidth(double height) =>
      (child?.getMinIntrinsicWidth(height / _factor) ?? 0) * _factor;

  @override
  double computeMaxIntrinsicWidth(double height) =>
      (child?.getMaxIntrinsicWidth(height / _factor) ?? 0) * _factor;

  @override
  double computeMinIntrinsicHeight(double width) =>
      (child?.getMinIntrinsicHeight(width / _factor) ?? 0) * _factor;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      (child?.getMaxIntrinsicHeight(width / _factor) ?? 0) * _factor;

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    return constraints.constrain(child.getDryLayout(constraints / _factor) * _factor);
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(constraints / _factor, parentUsesSize: true);
    size = constraints.constrain(child.size * _factor);
  }

  Matrix4 get _transform => Matrix4.diagonal3Values(_factor, _factor, 1);

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    if (_factor == 1) {
      context.paintChild(child, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      (context, offset) => context.paintChild(child, offset),
      oldLayer: layer is TransformLayer ? layer as TransformLayer : null,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (result, position) => child.hitTest(result, position: position),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(_transform);
  }
}
