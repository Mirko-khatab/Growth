import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme_x.dart';
import '../tokens/spacing.dart';

class BarPair {
  const BarPair({required this.label, required this.a, required this.b});

  /// x-axis label for this period ("12", "Nov")
  final String label;
  final double a;
  final double b;
}

/// Two series side by side per period (income vs expense), on ONE shared axis.
///
/// Follows the chart spec: legend always present, recessive gridlines, bars with 4px rounded
/// data-ends on the baseline and a 2px gap, selective axis labels, and tap-to-inspect with a
/// tooltip (the touch equivalent of hover). Mirrors in right-to-left layouts.
class PairedBarChart extends StatefulWidget {
  const PairedBarChart({
    super.key,
    required this.pairs,
    required this.labelA,
    required this.labelB,
    required this.colorA,
    required this.colorB,
    required this.formatValue,
    this.height = 180,
  });

  final List<BarPair> pairs;
  final String labelA;
  final String labelB;
  final Color colorA;
  final Color colorB;
  final String Function(double) formatValue;
  final double height;

  @override
  State<PairedBarChart> createState() => _PairedBarChartState();
}

class _PairedBarChartState extends State<PairedBarChart> {
  int? _selected;

  int? _indexAt(Offset local, double width) {
    if (widget.pairs.isEmpty) return null;
    final slot = width / widget.pairs.length;
    var i = (local.dx / slot).floor().clamp(0, widget.pairs.length - 1);
    if (context.isRtl) i = widget.pairs.length - 1 - i;
    return i;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final max = widget.pairs.fold<double>(0, (m, p) => math.max(m, math.max(p.a, p.b)));
    final selected = _selected == null ? null : widget.pairs[_selected!];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // legend — always present for two series; text stays in text colors
        Row(
          children: [
            _LegendDot(color: widget.colorA, label: widget.labelA),
            Space.gapLg,
            _LegendDot(color: widget.colorB, label: widget.labelB),
            const Spacer(),
            if (max > 0) Text(widget.formatValue(max), style: context.text.labelSmall),
          ],
        ),
        Space.gapSm,
        SizedBox(
          height: widget.height,
          child: LayoutBuilder(
            builder: (context, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) {
                HapticFeedback.selectionClick();
                final i = _indexAt(d.localPosition, box.maxWidth);
                setState(() => _selected = i == _selected ? null : i);
              },
              onHorizontalDragUpdate: (d) => setState(() => _selected = _indexAt(d.localPosition, box.maxWidth)),
              child: CustomPaint(
                size: Size(box.maxWidth, widget.height),
                painter: _PairedBarsPainter(
                  pairs: widget.pairs,
                  max: max,
                  colorA: widget.colorA,
                  colorB: widget.colorB,
                  grid: c.glassBorder,
                  selected: _selected,
                  rtl: context.isRtl,
                ),
              ),
            ),
          ),
        ),
        Space.gapXs,
        _AxisLabels(pairs: widget.pairs, rtl: context.isRtl),
        AnimatedSize(
          duration: Motion.fast,
          child: selected == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: Space.sm),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
                    decoration: BoxDecoration(color: c.tealGlass, borderRadius: Radii.brMd),
                    child: Row(
                      children: [
                        Text(selected.label, style: context.text.titleSmall),
                        const Spacer(),
                        _LegendDot(color: widget.colorA, label: widget.formatValue(selected.a)),
                        Space.gapMd,
                        _LegendDot(color: widget.colorB, label: widget.formatValue(selected.b)),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
              width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 6),
          Text(label, style: context.text.labelMedium?.copyWith(color: context.colors.onBg)),
        ],
      );
}

/// First, middle and last labels only — enough to orient, never crowded.
class _AxisLabels extends StatelessWidget {
  const _AxisLabels({required this.pairs, required this.rtl});

  final List<BarPair> pairs;
  final bool rtl;

  @override
  Widget build(BuildContext context) {
    if (pairs.isEmpty) return const SizedBox.shrink();
    final picks = {0, pairs.length ~/ 2, pairs.length - 1}.toList()..sort();
    final style = context.text.labelSmall;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      children: [for (final i in picks) Text(pairs[i].label, style: style)],
    );
  }
}

class _PairedBarsPainter extends CustomPainter {
  _PairedBarsPainter({
    required this.pairs,
    required this.max,
    required this.colorA,
    required this.colorB,
    required this.grid,
    required this.selected,
    required this.rtl,
  });

  final List<BarPair> pairs;
  final double max;
  final Color colorA;
  final Color colorB;
  final Color grid;
  final int? selected;
  final bool rtl;

  static const _gap = 2.0;
  static const _radius = Radius.circular(4);

  @override
  void paint(Canvas canvas, Size size) {
    // recessive gridlines at 0, ½ and max
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final f in [0.0, 0.5, 1.0]) {
      final y = size.height - f * size.height;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    if (pairs.isEmpty || max <= 0) return;

    final slot = size.width / pairs.length;
    // thin bars: at most 40% of the slot each, capped for short ranges
    final barWidth = math.min(14.0, math.max(1.5, (slot * 0.8 - _gap) / 2));
    for (var i = 0; i < pairs.length; i++) {
      final p = pairs[i];
      final center = (rtl ? pairs.length - 1 - i : i) * slot + slot / 2;
      final dim = selected != null && selected != i;
      _bar(canvas, size, center - _gap / 2 - barWidth, barWidth, p.a / max, colorA.withValues(alpha: dim ? 0.35 : 1));
      _bar(canvas, size, center + _gap / 2, barWidth, p.b / max, colorB.withValues(alpha: dim ? 0.35 : 1));
    }
  }

  void _bar(Canvas canvas, Size size, double left, double width, double ratio, Color color) {
    if (ratio <= 0) return;
    final h = math.max(2.0, ratio * size.height);
    canvas.drawRRect(
      RRect.fromRectAndCorners(Rect.fromLTWH(left, size.height - h, width, h), topLeft: _radius, topRight: _radius),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_PairedBarsPainter old) =>
      old.pairs != pairs || old.max != max || old.selected != selected || old.rtl != rtl || old.colorA != colorA;
}
