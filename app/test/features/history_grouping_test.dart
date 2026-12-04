import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/data/db/app_database.dart';
import 'package:novelforge/features/history/history_grouping.dart';

HistoryEntry entry(int id, DateTime visitedAt) => HistoryEntry(
  id: id,
  url: 'https://a.test/$id',
  title: '',
  visitedAt: visitedAt,
);

void main() {
  final now = DateTime(2026, 12, 4, 9);

  test('labels today, yesterday, dates and other years', () {
    expect(dayLabel(DateTime(2026, 12, 4, 23), now: now), 'Today');
    expect(dayLabel(DateTime(2026, 12, 3, 1), now: now), 'Yesterday');
    expect(dayLabel(DateTime(2026, 11, 28), now: now), '28 November');
    expect(dayLabel(DateTime(2025, 1, 2), now: now), '2 January 2025');
  });

  test('groups consecutive entries by day in order', () {
    final groups = groupHistoryByDay([
      entry(1, DateTime(2026, 12, 4, 8)),
      entry(2, DateTime(2026, 12, 4, 7)),
      entry(3, DateTime(2026, 12, 3, 20)),
    ], now: now);
    expect(groups.map((group) => group.label), ['Today', 'Yesterday']);
    expect(groups.first.entries.map((e) => e.id), [1, 2]);
  });
}
