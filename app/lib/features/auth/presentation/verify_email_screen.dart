import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/error_messages.dart';
import 'auth_controller.dart';
import 'auth_scaffold.dart';

/// Shown right after sign-up until the emailed 6-digit code is entered.
/// A typo'd or made-up email would make the account impossible to recover, so this isn't skippable;
/// "wrong email" signs out (nothing on the phone is lost: it stays until the next sign-in).
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  final _code = TextEditingController();
  bool _loading = false;
  bool _resending = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _verify() async {
    if (_code.text.length != 6) return;
    setState(() => _loading = true);
    try {
      // on success the router leaves this screen by itself
      await ref.read(authControllerProvider.notifier).verifyEmail(_code.text);
    } catch (e) {
      if (mounted) _snack(localizedError(context.l10n, e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resend() async {
    setState(() => _resending = true);
    try {
      final sent = await ref.read(authControllerProvider.notifier).resendVerification();
      if (mounted) _snack(sent ? context.l10n.verifyResent : context.l10n.verifyWait);
    } catch (e) {
      if (mounted) _snack(localizedError(context.l10n, e));
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final email = ref.watch(authControllerProvider.select((a) => a.valueOrNull?.email ?? ''));
    return AuthScaffold(
      title: l10n.verifyTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.verifyBody(email), style: context.text.bodyMedium),
          Space.gapXl,
          TextField(
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.center,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            style: context.text.headlineMedium?.copyWith(letterSpacing: 8),
            decoration: InputDecoration(labelText: l10n.verifyCode),
            onChanged: (v) {
              if (v.length == 6) _verify();
            },
          ),
          Space.gapXl,
          GradientButton(label: l10n.verifyConfirm, loading: _loading, onPressed: _verify),
          Space.gapMd,
          TextButton(onPressed: _resending ? null : _resend, child: Text(l10n.verifyResend)),
          TextButton(
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
            style: TextButton.styleFrom(foregroundColor: context.colors.onBgMuted),
            child: Text(l10n.verifyWrongEmail),
          ),
        ],
      ),
    );
  }
}
