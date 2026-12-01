import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/error_messages.dart';
import '../../../core/l10n/locale_controller.dart';
import 'auth_controller.dart';
import 'auth_scaffold.dart';
import 'social_buttons.dart';
import 'validators.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await ref.read(authControllerProvider.notifier).register(
            email: _email.text.trim(),
            password: _password.text,
            displayName: _name.text.trim(),
            locale: ref.read(effectiveLocaleProvider).languageCode,
          );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(context.l10n, e))));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuthScaffold(
      title: l10n.authCreateAccount,
      child: Form(
        key: _form,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _name,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                decoration:
                    InputDecoration(labelText: l10n.authDisplayName, prefixIcon: const Icon(Icons.person_outline)),
                validator: Validators.required(l10n),
              ),
              Space.gapLg,
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: l10n.authEmail, prefixIcon: const Icon(Icons.alternate_email)),
                validator: Validators.email(l10n),
              ),
              Space.gapLg,
              TextFormField(
                controller: _password,
                obscureText: true,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newPassword],
                onFieldSubmitted: (_) => _submit(),
                decoration:
                    InputDecoration(labelText: l10n.authPassword, prefixIcon: const Icon(Icons.lock_outline_rounded)),
                validator: Validators.password(l10n),
              ),
              Space.gapXl,
              GradientButton(label: l10n.authRegister, loading: _loading, onPressed: _submit),
              Space.gapMd,
              const SocialButtons(),
              TextButton(onPressed: () => context.pushReplacement(Routes.login), child: Text(l10n.authHaveAccount)),
            ],
          ),
        ),
      ),
    );
  }
}
