/// A calendar date without time or timezone (pure Dart).
class LocalDate implements Comparable<LocalDate> {
  const LocalDate(this.year, this.month, this.day);

  factory LocalDate.fromDateTime(DateTime d) =>
      LocalDate(d.year, d.month, d.day);

  factory LocalDate.parse(String s) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
    if (m == null) throw FormatException('Invalid date key', s);
    return LocalDate(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }

  final int year;
  final int month;
  final int day;

  DateTime get _utc => DateTime.utc(year, month, day);

  String toKey() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

  /// Local midnight of this date.
  DateTime toDateTime() => DateTime(year, month, day);

  LocalDate addDays(int n) =>
      LocalDate.fromDateTime(_utc.add(Duration(days: n)));

  int daysUntil(LocalDate other) => other._utc.difference(_utc).inDays;

  /// 1 = Monday ... 7 = Sunday.
  int get weekday => _utc.weekday;

  @override
  int compareTo(LocalDate other) => _utc.compareTo(other._utc);

  @override
  bool operator ==(Object other) =>
      other is LocalDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => toKey();
}

/// Attributes a quest to a date. A session started on day D and finished on
/// D+1 at or before 01:00 (inclusive) still counts for D.
LocalDate questDateFor({
  required DateTime startedAt,
  required DateTime finishedAt,
}) {
  final started = LocalDate.fromDateTime(startedAt);
  final finished = LocalDate.fromDateTime(finishedAt);
  if (started.compareTo(finished) < 0) {
    final grace = DateTime(finished.year, finished.month, finished.day, 1);
    if (!finishedAt.isAfter(grace)) return started;
  }
  return finished;
}

/// The effective game day: a game day runs from 01:00 to 01:00, so anything
/// before 01:00 belongs to the previous calendar date.
LocalDate gameDay(DateTime now) =>
    LocalDate.fromDateTime(now.subtract(const Duration(hours: 1)));
