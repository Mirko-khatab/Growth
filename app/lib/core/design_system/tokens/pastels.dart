import 'package:material_ui/material_ui.dart';

/// A soft background + a strong foreground of the same hue, for colorful, friendly cards.
typedef PastelTone = ({Color bg, Color fg});

/// One color per part of the day, so the app is easy to scan and fun to look at:
/// medicines pink, tasks sky blue, habits peach, journal lilac, money mint.
@immutable
class Pastels {
  const Pastels({
    required this.pink,
    required this.sky,
    required this.peach,
    required this.lilac,
    required this.mint,
    required this.sun,
  });

  final PastelTone pink;
  final PastelTone sky;
  final PastelTone peach;
  final PastelTone lilac;
  final PastelTone mint;
  final PastelTone sun;

  static const light = Pastels(
    pink: (bg: Color(0xFFFFE6EE), fg: Color(0xFFD6336C)),
    sky: (bg: Color(0xFFE3F1FF), fg: Color(0xFF1C6FD1)),
    peach: (bg: Color(0xFFFFEEDB), fg: Color(0xFFE8590C)),
    lilac: (bg: Color(0xFFF1E7FF), fg: Color(0xFF8C3FD6)),
    mint: (bg: Color(0xFFDDF6EA), fg: Color(0xFF0B8A5A)),
    sun: (bg: Color(0xFFFFF4CC), fg: Color(0xFFB7791F)),
  );

  static const dark = Pastels(
    pink: (bg: Color(0x33F06595), fg: Color(0xFFFF8FB3)),
    sky: (bg: Color(0x334DABF7), fg: Color(0xFF8CC8FF)),
    peach: (bg: Color(0x33FF922B), fg: Color(0xFFFFB57A)),
    lilac: (bg: Color(0x33B47AFF), fg: Color(0xFFCFA8FF)),
    mint: (bg: Color(0x3338D9A9), fg: Color(0xFF7EE8C2)),
    sun: (bg: Color(0x33FFD43B), fg: Color(0xFFFFE08A)),
  );
}
