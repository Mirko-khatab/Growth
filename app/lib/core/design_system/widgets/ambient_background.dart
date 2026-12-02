import 'dart:math' as math;
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../theme_x.dart';

/// Deep teal gradient with slowly drifting, motion-blurred light bars
/// (echoing the brand reference image). Put it behind every screen.
class AmbientBackground extends StatefulWidget {
  const AmbientBackground({super.key, required this.child, this.animate = true});

  final Widget child;
  final bool animate;

  @override
  State<AmbientBackground> createState() => _AmbientBackgroundState();
}

class _AmbientBackgroundState extends State<AmbientBackground> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 40),
  );

  // (vertical position 0..1, width factor, height, speed multiplier, phase)
  static const _bars = [
    (0.06, 0.55, 26.0, 1.0, 0.0),
    (0.14, 0.30, 18.0, 1.6, 0.4),
    (0.78, 0.45, 24.0, 0.8, 0.2),
    (0.88, 0.60, 30.0, 1.2, 0.7),
    (0.95, 0.35, 16.0, 1.9, 0.5),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    // light mode: a calm, still, warm page (no moving bars) — friendlier and lighter on the battery
    if ((reduceMotion || c.isLight) && _controller.isAnimating) _controller.stop();
    if (c.isLight) return _LightBackground(child: widget.child);

    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -0.35),
              radius: 1.2,
              colors: [c.bg, c.bgDeep],
            ),
          ),
        ),
        // two large, soft teal glows that wander slowly behind everything
        RepaintBoundary(
          child: CustomPaint(painter: _GlowPainter(_controller, c.primary, c.primaryLight)),
        ),
        RepaintBoundary(
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 6),
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => LayoutBuilder(
                builder: (context, box) => Stack(
                  children: [
                    for (final (top, width, height, speed, phase) in _bars)
                      _bar(box, c.ambientBar, top, width, height, speed, phase),
                  ],
                ),
              ),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }

  Widget _bar(BoxConstraints box, Color color, double top, double width, double height, double speed, double phase) {
    final w = box.maxWidth * width;
    final t = (_controller.value * speed + phase) % 1.0;
    // travel from fully off-screen left to fully off-screen right, eased for a gentle drift
    final x = -w + (box.maxWidth + w) * (0.5 - 0.5 * math.cos(t * 2 * math.pi));
    return Positioned(
      top: box.maxHeight * top,
      left: x,
      child: Container(
        width: w,
        height: height,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(height)),
      ),
    );
  }
}

/// Warm cream page with two soft, still color blooms (peach top-start, violet bottom-end).
class _LightBackground extends StatelessWidget {
  const _LightBackground({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(color: c.bgDeep),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: AlignmentDirectional(-1.1, -1.05),
                  radius: 0.9,
                  colors: [Color(0x66FFD3B5), Color(0x00FFD3B5)],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const AlignmentDirectional(1.2, 0.9),
                  radius: 0.9,
                  colors: [c.primaryLight.withValues(alpha: 0.16), c.primaryLight.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.t, this.primary, this.light) : super(repaint: t);

  final Animation<double> t;
  final Color primary;
  final Color light;

  @override
  void paint(Canvas canvas, Size size) {
    final a = t.value * 2 * math.pi;
    final r = size.shortestSide * 0.75;
    _glow(canvas, Offset(size.width * (0.15 + 0.12 * math.sin(a)), size.height * (0.18 + 0.06 * math.cos(a))), r,
        primary.withValues(alpha: 0.16));
    _glow(canvas, Offset(size.width * (0.9 - 0.12 * math.cos(a)), size.height * (0.72 + 0.08 * math.sin(a))), r * 0.9,
        light.withValues(alpha: 0.09));
  }

  void _glow(Canvas canvas, Offset center, double radius, Color color) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.primary != primary || old.light != light;
}
