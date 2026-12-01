/// Arithmetic on "YYYY-MM-DD" local dates, mirroring server/src/core/dates.ts.
/// Works on epoch days in UTC so daylight-saving changes never shift a date.
abstract final class LocalDates {
  static const _dayMs = 24 * 60 * 60 * 1000;

  static int toEpochDay(String date) {
    final p = date.split('-');
    return DateTime.utc(int.parse(p[0]), int.parse(p[1]), int.parse(p[2])).millisecondsSinceEpoch ~/ _dayMs;
  }

  static String fromEpochDay(int day) {
    final d = DateTime.fromMillisecondsSinceEpoch(day * _dayMs, isUtc: true);
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  static String addDays(String date, int days) => fromEpochDay(toEpochDay(date) + days);

  /// whole days from [from] to [to] (negative when [to] is earlier)
  static int daysBetween(String from, String to) => toEpochDay(to) - toEpochDay(from);

  /// 1 = Monday … 7 = Sunday (1970-01-01 was a Thursday)
  static int isoWeekday(String date) => ((toEpochDay(date) + 3) % 7 + 7) % 7 + 1;

  /// Monday of the ISO week containing [date]
  static String weekStart(String date) => addDays(date, 1 - isoWeekday(date));

  static int daysInMonth(int year, int month) => DateTime.utc(year, month + 1, 0).day;

  /// The device's calendar date at [instant].
  static String of(DateTime instant) {
    final d = instant.toLocal();
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }
}
