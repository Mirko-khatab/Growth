import '../../l10n/generated/app_localizations.dart';

/// Local calendar dates travel as "YYYY-MM-DD" strings, matching the API.
abstract final class Dates {
  static String ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static DateTime parseYmd(String s) {
    final p = s.split('-').map(int.parse).toList();
    return DateTime(p[0], p[1], p[2]);
  }

  static String today() => ymd(DateTime.now());

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Calendar-safe day arithmetic (adding a Duration drifts across DST changes).
  static DateTime addDays(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

  /// First day of the week containing [d], for a locale-specific week start (1 = Monday … 7 = Sunday).
  static DateTime weekStart(DateTime d, int firstWeekday) => addDays(d, -((d.weekday - firstWeekday + 7) % 7));

  static DateTime firstOfMonth(DateTime d) => DateTime(d.year, d.month);

  static DateTime lastOfMonth(DateTime d) => DateTime(d.year, d.month + 1, 0);

  static String hhmm(int hour, int minute) => '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

/// Month & weekday names come from the ARB files because `intl` has no Kurdish (ckb) date symbols.
extension CalendarNames on AppLocalizations {
  /// month: 1..12
  String monthName(int month) => monthNames.split('|')[month - 1];

  /// isoWeekday: 1 = Monday … 7 = Sunday
  String weekdayName(int isoWeekday) => weekdayNames.split('|')[isoWeekday - 1];

  String monthYear(DateTime d) => '${monthName(d.month)} ${d.year}';

  String dayMonth(DateTime d) => '${d.day} ${monthName(d.month)}';

  String dayMonthYear(DateTime d) => '${d.day} ${monthName(d.month)} ${d.year}';
}

/// Iraqi calendars usually start the week on Saturday; English ones on Monday.
int firstWeekdayFor(String languageCode) => languageCode == 'en' ? DateTime.monday : DateTime.saturday;
