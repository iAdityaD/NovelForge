import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/app_database.dart';
import '../db/database_provider.dart';

/// Made-up series on reserved example domains, so the web preview's
/// Library, Updates and title screens have something to show (D32). Added
/// once, only on the web, only to an empty library, and tagged "Sample" so
/// they are easy to tell apart and remove.
const _samples =
    <
      ({
        String name,
        String host,
        String status,
        int chapters,
        int read,
        int fresh,
        int? score,
        List<String> tags,
      })
    >[
      (
        name: 'The Lantern Archivist',
        host: 'example.com',
        status: 'reading',
        chapters: 86,
        read: 83,
        fresh: 3,
        score: 9,
        tags: ['Fantasy', 'Mystery'],
      ),
      (
        name: 'Tidewater Academy',
        host: 'example.org',
        status: 'reading',
        chapters: 142,
        read: 140,
        fresh: 2,
        score: 8,
        tags: ['School', 'Action'],
      ),
      (
        name: 'Ember Road',
        host: 'example.net',
        status: 'reading',
        chapters: 54,
        read: 31,
        fresh: 1,
        score: null,
        tags: ['Adventure'],
      ),
      (
        name: 'Glass Garden Courier',
        host: 'example.com',
        status: 'reading',
        chapters: 23,
        read: 23,
        fresh: 0,
        score: 7,
        tags: ['Slice of life'],
      ),
      (
        name: 'Midnight Cartographer',
        host: 'example.org',
        status: 'paused',
        chapters: 210,
        read: 97,
        fresh: 4,
        score: 8,
        tags: ['Fantasy'],
      ),
      (
        name: 'Paper Moon Bakery',
        host: 'example.net',
        status: 'plan',
        chapters: 40,
        read: 0,
        fresh: 0,
        score: null,
        tags: ['Romance', 'Comedy'],
      ),
      (
        name: 'Stormglass Knights',
        host: 'example.com',
        status: 'completed',
        chapters: 120,
        read: 120,
        fresh: 0,
        score: 10,
        tags: ['Action'],
      ),
      (
        name: 'Quiet Orbit',
        host: 'example.org',
        status: 'dropped',
        chapters: 18,
        read: 6,
        fresh: 0,
        score: 4,
        tags: ['Sci-fi'],
      ),
    ];

const _seededKey = 'web.samples_seeded';

/// Adds the samples if this database never had them and has no titles.
Future<void> seedWebSamples(AppDatabase db, {DateTime? now}) async {
  final clock = now ?? DateTime.now();
  await db.transaction(() async {
    final seeded = await (db.select(
      db.appSettings,
    )..where((row) => row.key.equals(_seededKey))).getSingleOrNull();
    if (seeded != null) return;
    await db
        .into(db.appSettings)
        .insert(AppSettingsCompanion.insert(key: _seededKey, value: 'true'));
    final existing = await db.select(db.libraryTitles).get();
    if (existing.isNotEmpty) return;

    for (var index = 0; index < _samples.length; index++) {
      final sample = _samples[index];
      final slug = sample.name.toLowerCase().replaceAll(' ', '-');
      final base = 'https://${sample.host}/series/$slug';
      String chapterUrl(int number) => '$base/chapter-$number';
      final lastRead = sample.read;
      final id = await db
          .into(db.libraryTitles)
          .insert(
            LibraryTitlesCompanion.insert(
              titleKey: '${sample.host}|${sample.name.toLowerCase()}',
              name: sample.name,
              host: sample.host,
              titleUrl: Value(base),
              status: Value(sample.status),
              addedAt: clock.subtract(Duration(days: 40 + index * 3)),
              updatedAt: clock.subtract(Duration(hours: 2 + index * 5)),
              lastChapterUrl: Value(
                lastRead == 0 ? null : chapterUrl(lastRead),
              ),
              lastChapterLabel: Value(lastRead == 0 ? '' : 'Chapter $lastRead'),
              lastChapterNumber: Value(
                lastRead == 0 ? null : lastRead.toDouble(),
              ),
              lastReadAt: Value(
                lastRead == 0
                    ? null
                    : clock.subtract(Duration(hours: 5 + index * 19)),
              ),
              lastPageIndex: Value(lastRead == 0 ? 0 : 41),
              lastPageCount: Value(lastRead == 0 ? 0 : 42),
              readThroughUrl: Value(
                lastRead == 0 ? null : chapterUrl(lastRead),
              ),
              score: Value(sample.score),
              tags: Value(['Sample', ...sample.tags].join('\n')),
            ),
          );
      await db.batch(
        (batch) => batch.insertAll(db.libraryChapters, [
          for (var number = sample.chapters; number >= 1; number--)
            LibraryChaptersCompanion.insert(
              titleId: id,
              url: chapterUrl(number),
              label: 'Chapter $number',
              number: Value(number.toDouble()),
              position: sample.chapters - number,
              // The newest [fresh] chapters arrived over the last days.
              foundAt: Value(
                number > sample.chapters - sample.fresh
                    ? clock.subtract(
                        Duration(
                          hours: (sample.chapters - number) * 26 + index * 3,
                        ),
                      )
                    : null,
              ),
            ),
        ]),
      );
    }
  });
}

/// Runs [seedWebSamples] once per app start; watched by the app shell on
/// the web only.
final webSamplesProvider = FutureProvider<void>(
  (ref) => seedWebSamples(ref.watch(appDatabaseProvider)),
);
