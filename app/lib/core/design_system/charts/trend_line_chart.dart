import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme_x.dart';
import '../tokens/spacing.dart';

class TrendPoint {
  const TrendPoint({required this.label, required this.value});

  /// shown in the tap tooltip (e.g. a date)
  final String label;
  final double value;
}

/// Single-series line over time (goal progress, estimated 1RM).
///
/// One series → no legend box (the section title names it). 2px line, soft area fill,
/// 8px end marker, optional dashed target, recessive gridlines, tap/drag to inspect a point.
class TrendLineChart extends StatefulWidget {
  const TrendLineChart({
    super.key,
    required this.points,
    required this.color,
    required this.formatValue,
    this.target,
    this.height = 160,
  });

  final List<TrendPoint> points;
  final Color color;
  final String Function(double) formatValue;
  final double? target;
  final double height;

  @override
  State<TrendLineChart> createState() => _TrendLineChartState();
}

class _TrendLineChartState extends State<TrendLineChart> {
  int? _selected;

  void _select(Offset local, double width) {
    final n = widget.points.length;
    if (n == 0) return;
    var i = n == 1 ? 0 : (local.dx / width * (n - 1)).round().clamp(0, n - 1);
    if (context.isRtl) i = n - 1 - i;
    if (i != _selected) HapticFeedback.selectionClick();
    setState(() => _selected = i);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final selected = _selected == null || _selected! >= widget.points.length ? null : widget.points[_selected!];
    final last = widget.points.isEmpty ? null : widget.points.last;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // the current value is always labeled; tapping shows any other point
        Row(
          children: [
            Text((selected ?? last)?.label ?? '', style: context.text.labelMedium),
            const Spacer(),
            if (selected ?? last case final p?)
              Text(widget.formatValue(p.value), style: context.text.titleMedium?.copyWith(color: c.onBg)),
          ],
        ),
        Space.gapSm,
        SizedBox(
          height: widget.height,
          child: LayoutBuilder(
            builder: (context, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _select(d.localPosition, box.maxWidth),
              onHorizontalDragUpdate: (d) => _select(d.localPosition, box.maxWidth),
              onHorizontalDragEnd: (_) => setState(() => _selected = null),
              child: CustomPaint(
                size: Size(box.maxWidth, widget.height),
                painter: _TrendPainter(
                  values: [for (final p in widget.points) p.value],
                  target: widget.target,
                  line: widget.color,
                  grid: c.glassBorder,
                  targetColor: c.fireStart,
                  surface: c.bg,
                  selected: _selected,
                  rtl: context.isRtl,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({
    required this.values,
    required this.target,
    required this.line,
    required this.grid,
    required this.targetColor,
    required this.surface,
    required this.selected,
    required this.rtl,
  });

  final List<double> values;
  final double? target;
  final Color line;
  final Color grid;
  final Color targetColor;
  final Color surface;
  final int? selected;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final f in [0.0, 0.5, 1.0]) {
      canvas.drawLine(Offset(0, size.height * f), Offset(size.width, size.height * f), gridPaint);
    }
    if (values.isEmpty) return;

    // pad the range by 10% so the line never touches the edges
    final all = [...values, if (target != null) target!];
    var lo = all.reduce(math.min);
    var hi = all.reduce(math.max);
    final pad = (hi - lo == 0 ? (hi == 0 ? 1 : hi.abs()) : hi - lo) * 0.1;
    lo -= pad;
    hi += pad;

    Offset at(int i, double v) {
      final x = values.length == 1 ? size.width / 2 : size.width * i / (values.length - 1);
      return Offset(rtl ? size.width - x : x, size.height - (v - lo) / (hi - lo) * size.height);
    }

    if (target != null) {
      final y = at(0, target!).dy;
      final dash = Paint()
        ..color = targetColor
        ..strokeWidth = 1.5;
      for (var x = 0.0; x < size.width; x += 10) {
        canvas.drawLine(Offset(x, y), Offset(math.min(x + 5, size.width), y), dash);
      }
    }

    final path = Path()..moveTo(at(0, values[0]).dx, at(0, values[0]).dy);
    for (var i = 1; i < values.length; i++) {
      final p = at(i, values[i]);
      path.lineTo(p.dx, p.dy);
    }
    final fill = Path.from(path)
      ..lineTo(at(values.length - 1, lo).dx, size.height)
      ..lineTo(at(0, lo).dx, size.height)
      ..close();

    canvas
      ..drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [line.withValues(alpha: 0.25), line.withValues(alpha: 0)],
          ).createShader(Offset.zero & size),
      )
      ..drawPath(
        path,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );

    // 8px marker with a 2px surface ring: the latest point, or the inspected one
    final focus = selected ?? values.length - 1;
    final p = at(focus, values[focus]);
    if (selected != null) {
      canvas.drawLine(
          Offset(p.dx, 0),
          Offset(p.dx, size.height),
          Paint()
            ..color = grid
            ..strokeWidth = 1);
    }
    canvas
      ..drawCircle(p, 6, Paint()..color = surface)
      ..drawCircle(p, 4, Paint()..color = line);
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.values != values || old.target != target || old.selected != selected || old.line != line || old.rtl != rtl;
}
