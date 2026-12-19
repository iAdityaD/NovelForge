import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/app_database.dart';
import '../db/database_provider.dart';

/// Colours of the text reader's page.
enum TextReaderTheme {
  app('Follow app'),
  paper('Paper'),
  sepia('Sepia'),
  night('Night'),
  black('Black');

  const TextReaderTheme(this.label);
  final String label;
}

/// Letter shapes for the text reader.
enum TextReaderFont {
  sans('Sans'),
  serif('Serif');

  const TextReaderFont(this.label);
  final String label;
}

/// The text reader's look (reader mode for novels, D33).
typedef TextReaderPrefs = ({
  double fontScale,
  double lineHeight,
  TextReaderFont font,
  TextReaderTheme theme,
  double maxWidth,
  bool justify,
});

const TextReaderPrefs defaultTextReaderPrefs = (
  fontScale: 1.1,
  lineHeight: 1.7,
  font: TextReaderFont.serif,
  theme: TextReaderTheme.app,
  maxWidth: 680,
  justify: false,
);

/// Stored as key/value text in `app_settings`.
class TextReaderPrefsRepository {
  TextReaderPrefsRepository(this._db);

  final AppDatabase _db;
  static const _prefix = 'text_reader.';

  Stream<TextReaderPrefs> watch() =>
      (_db.select(
        _db.appSettings,
      )..where((row) => row.key.like('$_prefix%'))).watch().map((rows) {
        final values = {
          for (final row in rows) row.key.substring(_prefix.length): row.value,
        };
        double number(String key, double fallback, double min, double max) =>
            (double.tryParse(values[key] ?? '') ?? fallback).clamp(min, max);
        T named<T extends Enum>(List<T> all, String key, T fallback) =>
            all.firstWhere(
              (value) => value.name == values[key],
              orElse: () => fallback,
            );
        return (
          fontScale: number(
            'font_scale',
            defaultTextReaderPrefs.fontScale,
            0.8,
            2,
          ),
          lineHeight: number(
            'line_height',
            defaultTextReaderPrefs.lineHeight,
            1.3,
            2.2,
          ),
          font: named(
            TextReaderFont.values,
            'font',
            defaultTextReaderPrefs.font,
          ),
          theme: named(
            TextReaderTheme.values,
            'theme',
            defaultTextReaderPrefs.theme,
          ),
          maxWidth: number(
            'max_width',
            defaultTextReaderPrefs.maxWidth,
            480,
            1000,
          ),
          justify: values['justify'] == 'true',
        );
      });

  Future<void> _set(String key, String value) => _db
      .into(_db.appSettings)
      .insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: '$_prefix$key', value: value),
      );

  Future<void> setFontScale(double value) => _set('font_scale', '$value');
  Future<void> setLineHeight(double value) => _set('line_height', '$value');
  Future<void> setFont(TextReaderFont font) => _set('font', font.name);
  Future<void> setTheme(TextReaderTheme theme) => _set('theme', theme.name);
  Future<void> setMaxWidth(double value) => _set('max_width', '$value');
  Future<void> setJustify({required bool enabled}) =>
      _set('justify', '$enabled');
}

final textReaderPrefsRepositoryProvider = Provider<TextReaderPrefsRepository>(
  (ref) => TextReaderPrefsRepository(ref.watch(appDatabaseProvider)),
);

final textReaderPrefsProvider = StreamProvider<TextReaderPrefs>(
  (ref) => ref.watch(textReaderPrefsRepositoryProvider).watch(),
);
