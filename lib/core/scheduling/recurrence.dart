/// Calendar arithmetic preserves the original billing day across short months.
/// UTC is used only to count calendar days, never to measure local DST hours.
abstract final class Recurrence {
  static DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
  static int daysBetween(DateTime a, DateTime b) => DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

  static DateTime occurrence(
    DateTime anchor,
    String period,
    int frequency,
    int index,
  ) {
    final step = (frequency < 1 ? 1 : frequency) * index;
    switch (period) {
      case 'Day':
        return DateTime(anchor.year, anchor.month, anchor.day + step);
      case 'Week':
        return DateTime(anchor.year, anchor.month, anchor.day + step * 7);
      case 'Year':
        return _clamped(anchor, anchor.year + step, anchor.month);
      default:
        final first = DateTime(anchor.year, anchor.month + step, 1);
        return _clamped(anchor, first.year, first.month);
    }
  }

  static DateTime _clamped(DateTime anchor, int year, int month) {
    final last = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, anchor.day > last ? last : anchor.day);
  }

  static int indexOnOrAfter(
    DateTime anchor,
    DateTime target,
    String period,
    int frequency,
  ) {
    final f = frequency < 1 ? 1 : frequency;
    int index;
    switch (period) {
      case 'Day':
        index = daysBetween(anchor, target) ~/ f;
        break;
      case 'Week':
        index = daysBetween(anchor, target) ~/ (f * 7);
        break;
      case 'Year':
        index = (target.year - anchor.year) ~/ f;
        break;
      default:
        index =
            ((target.year - anchor.year) * 12 + target.month - anchor.month) ~/
            f;
    }
    if (index < 0) index = 0;
    while (occurrence(anchor, period, f, index).isBefore(day(target))) {
      index++;
    }
    return index;
  }
}
