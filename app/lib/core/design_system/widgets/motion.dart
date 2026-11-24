import 'package:material_ui/material_ui.dart';

import '../tokens/spacing.dart';

/// Shrinks its child slightly while pressed and springs back: tactile feedback for tappable surfaces.
/// Pointer events pass straight through, so the child's own InkWell still handles the tap.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.enabled = true, this.scale = 0.97});

  final Widget child;
  final bool enabled;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool down) {
    if (widget.enabled && _down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: _down ? Motion.fast : Motion.medium,
        // a small overshoot on release feels like a spring
        curve: _down ? Curves.easeOut : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

/// An integer that counts up (or down) to [value] whenever it changes.
class CountUp extends StatelessWidget {
  const CountUp({super.key, required this.value, this.style, this.format, this.duration = Motion.slow});

  final int value;
  final TextStyle? style;

  /// e.g. localized digits; defaults to `toString`
  final String Function(int)? format;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.toDouble()),
      duration: reduceMotion ? Duration.zero : duration,
      curve: Curves.easeOutCubic,
      builder: (context, v, _) {
        final n = v.round();
        return Text(format?.call(n) ?? '$n', style: style);
      },
    );
  }
}
