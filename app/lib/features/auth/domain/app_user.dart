class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    required this.displayName,
    required this.locale,
    required this.reportingCurrency,
    required this.timezone,
    this.isAdmin = false,
    this.hasPassword = true,
  });

  final String id;
  final String email;
  final String displayName;
  final String locale;
  final String reportingCurrency;
  final String timezone;

  /// can approve local payments
  final bool isAdmin;

  /// false for Google / Apple-only accounts
  final bool hasPassword;

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id'] as String,
        email: json['email'] as String,
        displayName: json['displayName'] as String,
        locale: json['locale'] as String,
        reportingCurrency: json['reportingCurrency'] as String,
        timezone: json['timezone'] as String,
        isAdmin: json['isAdmin'] as bool? ?? false,
        hasPassword: json['hasPassword'] as bool? ?? true,
      );
}
