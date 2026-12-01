import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/error_messages.dart';
import 'auth_controller.dart';
import 'auth_scaffold.dart';
import 'validators.dart';

/// Two steps on one screen: ask for a code, then set a new password with it (which also signs in).
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _codeSent = false;
  bool _loading = false;
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _run(Future<void> Function() action) async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await action();
    } catch (e) {
      if (mounted) _snack(localizedError(context.l10n, e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendCode() => _run(() async {
        await ref.read(authControllerProvider.notifier).forgotPassword(_email.text.trim());
        if (mounted) setState(() => _codeSent = true);
      });

  // on success the user is signed in and the router moves on
  Future<void> _reset() => _run(() => ref.read(authControllerProvider.notifier).resetPassword(
        email: _email.text.trim(),
        code: _code.text,
        password: _password.text,
      ));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuthScaffold(
      title: l10n.resetTitle,
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_codeSent ? l10n.resetCodeSent(_email.text.trim()) : l10n.resetIntro, style: context.text.bodyMedium),
            Space.gapXl,
            TextFormField(
              controller: _email,
              enabled: !_codeSent,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(labelText: l10n.authEmail, prefixIcon: const Icon(Icons.alternate_email)),
              validator: Validators.email(l10n),
            ),
            if (_codeSent) ...[
              Space.gapLg,
              TextFormField(
                controller: _code,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                decoration: InputDecoration(labelText: l10n.verifyCode, prefixIcon: const Icon(Icons.pin_outlined)),
                validator: (v) => (v?.length ?? 0) == 6 ? null : l10n.verifyCode,
              ),
              Space.gapLg,
              TextFormField(
                controller: _password,
                obscureText: _obscure,
                autofillHints: const [AutofillHints.newPassword],
                decoration: InputDecoration(
                  labelText: l10n.resetNewPassword,
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  ),
                ),
                validator: Validators.password(l10n),
              ),
            ],
            Space.gapXl,
            GradientButton(
              label: _codeSent ? l10n.resetSave : l10n.resetSendCode,
              loading: _loading,
              onPressed: _codeSent ? _reset : _sendCode,
            ),
            if (_codeSent)
              TextButton(
                onPressed: _loading ? null : () => setState(() => _codeSent = false),
                child: Text(l10n.verifyResend),
              ),
          ],
        ),
      ),
    );
  }
}
