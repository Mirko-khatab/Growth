import '../../l10n/generated/app_localizations.dart';
import '../network/api_exception.dart';

/// Turns any error into a sentence in the user's language.
String localizedError(AppLocalizations l10n, Object error) {
  if (error is! ApiException) return l10n.errorGeneric;
  return switch (error.code) {
    ApiErrorCode.network => l10n.errorNetwork,
    ApiErrorCode.invalidCredentials => l10n.errorInvalidCredentials,
    ApiErrorCode.emailTaken => l10n.errorEmailTaken,
    ApiErrorCode.invalidCode => l10n.errorInvalidCode,
    ApiErrorCode.unauthenticated || ApiErrorCode.tokenExpired => l10n.errorSessionExpired,
    ApiErrorCode.limitReached => l10n.errorLimitReached,
    ApiErrorCode.featureLocked => l10n.errorFeatureLocked,
    ApiErrorCode.rateLimited => l10n.errorRateLimited,
    ApiErrorCode.validationFailed => l10n.errorValidation,
    _ => l10n.errorGeneric,
  };
}
