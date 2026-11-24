import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/utils/formatters.dart';

/// Live "clean for 12d 04h 31m" counter for quit habits. Ticks every second.
class CleanTimer extends ConsumerStatefulWidget {
  const CleanTimer({super.key, required this.since, this.style, this.showSeconds = false});

  final DateTime since;
  final TextStyle? style;
  final bool showSeconds;

  @override
  ConsumerState<CleanTimer> createState() => _CleanTimerState();
}

class _CleanTimerState extends ConsumerState<CleanTimer> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(Duration(seconds: widget.showSeconds ? 1 : 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fmt = ref.fmt(context);
    final elapsed = DateTime.now().difference(widget.since);
    final safe = elapsed.isNegative ? Duration.zero : elapsed;
    final seconds = widget.showSeconds ? fmt.n(' ${(safe.inSeconds % 60).toString().padLeft(2, '0')}') : '';
    return Text(
      '${fmt.dhm(safe)}$seconds',
      style: widget.style ?? context.text.titleMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
    );
  }
}
