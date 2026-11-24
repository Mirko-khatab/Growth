import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/error_messages.dart';
import '../../auth/presentation/auth_controller.dart';

/// Permanent account deletion (required by Google Play and the App Store). Asks for the password.
Future<void> showDeleteAccountSheet(BuildContext context) => showFrostedSheet(context, const _DeleteAccountSheet());

class _DeleteAccountSheet extends ConsumerStatefulWidget {
  const _DeleteAccountSheet();

  @override
  ConsumerState<_DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends ConsumerState<_DeleteAccountSheet> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  /// Google / Apple-only accounts have no password to confirm with.
  bool get _hasPassword => ref.read(authControllerProvider).valueOrNull?.hasPassword ?? true;

  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).deleteAccount(_hasPassword ? _password.text : null);
      // signed out → the router takes the user to the login screen
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = localizedError(context.l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final hasPassword = _hasPassword;
    return FrostedSheet(
      title: l10n.deleteAccount,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.warning_amber_rounded, color: c.danger),
            Space.gapMd,
            Expanded(child: Text(l10n.deleteAccountBody, style: context.text.bodyMedium)),
          ],
        ),
        if (hasPassword) ...[
          Space.gapLg,
          TextField(
            controller: _password,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(labelText: l10n.authPassword, errorText: _error),
            onChanged: (_) => setState(() {}),
          ),
        ] else if (_error != null) ...[
          Space.gapMd,
          Text(_error!, style: context.text.bodySmall?.copyWith(color: c.danger)),
        ],
        Space.gapXl,
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: c.danger,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(52),
            shape: const StadiumBorder(),
          ),
          onPressed: _busy || (hasPassword && _password.text.isEmpty) ? null : _delete,
          icon: _busy
              ? const SizedBox.square(
                  dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.delete_forever_rounded),
          label: Text(l10n.deleteAccountConfirm),
        ),
      ],
    );
  }
}
