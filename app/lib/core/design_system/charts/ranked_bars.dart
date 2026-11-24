import 'package:material_ui/material_ui.dart';

import '../theme_x.dart';
import '../tokens/spacing.dart';

class RankedBar {
  const RankedBar({required this.label, required this.value, required this.ratio, this.icon, this.trailing});

  final String label;

  /// pre-formatted value shown at the end of the row (e.g. "45%", "$120")
  final String value;

  /// bar length relative to the largest row, 0..1
  final double ratio;
  final IconData? icon;

  /// optional secondary text under the label (e.g. a budget hint)
  final String? trailing;
}

/// Ranked horizontal bars for "which X is biggest": one hue, every row directly labeled,
/// so identity never depends on color. Used for spending by category and relapse reasons.
class RankedBars extends StatelessWidget {
  const RankedBars({super.key, required this.rows, this.color, this.highlightFirst = false});

  final List<RankedBar> rows;
  final Color? color;

  /// draw the top row in the warm accent so the #1 item jumps out
  final bool highlightFirst;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final barColor = color ?? c.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0) Space.gapMd,
          Row(
            children: [
              if (row.icon != null) ...[Icon(row.icon, size: 18, color: c.onBgMuted), Space.gapSm],
              Expanded(
                  child: Text(row.label, style: context.text.bodyMedium, maxLines: 1, overflow: TextOverflow.ellipsis)),
              Space.gapSm,
              Text(row.value, style: context.text.labelLarge),
            ],
          ),
          const SizedBox(height: 6),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: row.ratio.clamp(0, 1)),
            duration: Duration(milliseconds: 600 + 60 * i),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => ClipRRect(
              borderRadius: Radii.brPill,
              child: LinearProgressIndicator(
                value: value,
                minHeight: 8,
                backgroundColor: c.glassBorder,
                color: highlightFirst && i == 0 ? c.fireEnd : barColor,
              ),
            ),
          ),
          if (row.trailing != null) ...[
            const SizedBox(height: 2),
            Text(row.trailing!, style: context.text.labelSmall),
          ],
        ],
      ],
    );
  }
}
