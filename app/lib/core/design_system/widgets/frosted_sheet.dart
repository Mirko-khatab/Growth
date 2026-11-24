import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme_x.dart';
import '../tokens/spacing.dart';

/// Frosted bottom-sheet frame used by every editor sheet (money, gym…).
class FrostedSheet extends StatelessWidget {
  const FrostedSheet({super.key, required this.title, required this.children, this.actions = const []});

  final String title;
  final List<Widget> children;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.xl)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: ColoredBox(
            color: c.bg.withValues(alpha: 0.94),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(Space.page, Space.lg, Space.page, Space.xl),
              children: [
                Row(
                  children: [
                    Expanded(child: Text(title, style: context.text.headlineSmall)),
                    ...actions,
                  ],
                ),
                Space.gapLg,
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<T?> showFrostedSheet<T>(BuildContext context, Widget sheet) => showModalBottomSheet<T>(
      context: context,
      // above the floating tab bar, which would otherwise cover the sheet's bottom actions
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => sheet,
    );

/// Big, centered amount input — the star of every money form.
class AmountField extends StatelessWidget {
  const AmountField({
    super.key,
    required this.controller,
    required this.currencyLabel,
    this.validator,
    this.autofocus = false,
    this.onChanged,
    this.label,
  });

  final TextEditingController controller;
  final String currencyLabel;
  final String? Function(String?)? validator;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      autofocus: autofocus,
      onChanged: onChanged,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      textAlign: TextAlign.center,
      // amounts are always typed left-to-right, even in Arabic / Kurdish
      textDirection: TextDirection.ltr,
      style: context.text.displaySmall,
      decoration: InputDecoration(labelText: label, suffixText: currencyLabel, hintText: '0'),
      validator: validator,
    );
  }
}
