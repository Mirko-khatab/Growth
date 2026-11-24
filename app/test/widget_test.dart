import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:growth/core/design_system/design_system.dart';

void main() {
  testWidgets('FireStreak and GlassCard render in both themes', (tester) async {
    for (final theme in [GrowthTheme.dark, GrowthTheme.light]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: GlassCard(child: FireStreak(days: 12)),
          ),
        ),
      );
      // the flame pulses forever, so pump a frame instead of pumpAndSettle
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('12'), findsOneWidget);
      expect(find.byIcon(Icons.local_fire_department_rounded), findsOneWidget);
    }
  });
}
