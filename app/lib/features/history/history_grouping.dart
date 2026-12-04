import '../../data/db/app_database.dart';

/// History entries that share a day label.
class HistoryDayGroup {
  const HistoryDayGroup(this.label, this.entries);

  final String label;
  final List<HistoryEntry> entries;
}

const List<String> _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "Today", "Yesterday", or a date like "3 December" (with the year when it
/// is not the current one).
String dayLabel(DateTime day, {required DateTime now}) {
  final date = DateTime(day.year, day.month, day.day);
  final today = DateTime(now.year, now.month, now.day);
  final difference = today.difference(date).inDays;
  if (difference == 0) return 'Today';
  if (difference == 1) return 'Yesterday';
  final label = '${date.day} ${_months[date.month - 1]}';
  return date.year == today.year ? label : '$label ${date.year}';
}

/// Groups [entries] (newest first) by local day, keeping their order.
List<HistoryDayGroup> groupHistoryByDay(
  List<HistoryEntry> entries, {
  required DateTime now,
}) {
  final groups = <HistoryDayGroup>[];
  for (final entry in entries) {
    final label = dayLabel(entry.visitedAt.toLocal(), now: now);
    if (groups.isEmpty || groups.last.label != label) {
      groups.add(HistoryDayGroup(label, []));
    }
    groups.last.entries.add(entry);
  }
  return groups;
}
