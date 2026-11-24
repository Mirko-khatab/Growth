import '../../../l10n/generated/app_localizations.dart';

/// Form validators that return localized messages. Reusable across all forms.
abstract final class Validators {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? Function(String?) required(AppLocalizations l10n) =>
      (v) => (v == null || v.trim().isEmpty) ? l10n.validationRequired : null;

  static String? Function(String?) email(AppLocalizations l10n) => (v) {
        if (v == null || v.trim().isEmpty) return l10n.validationRequired;
        return _email.hasMatch(v.trim()) ? null : l10n.validationEmail;
      };

  static String? Function(String?) password(AppLocalizations l10n) => (v) {
        if (v == null || v.isEmpty) return l10n.validationRequired;
        return v.length < 8 ? l10n.validationPasswordLength : null;
      };
}
