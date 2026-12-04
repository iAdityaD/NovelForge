import 'package:material_ui/material_ui.dart';

/// How chapter pages are laid out.
enum ReadingMode {
  vertical(
    'vertical',
    'Vertical',
    'One long strip, for webtoons and manhwa.',
    Icons.swap_vert_rounded,
  ),
  pagedLtr(
    'paged_ltr',
    'Paged',
    'One page at a time, left to right.',
    Icons.arrow_forward_rounded,
  ),
  pagedRtl(
    'paged_rtl',
    'Paged RTL',
    'One page at a time, right to left, for manga.',
    Icons.arrow_back_rounded,
  );

  const ReadingMode(this.wireName, this.label, this.description, this.icon);

  /// Stored in `site_prefs.reading_mode`.
  final String wireName;
  final String label;
  final String description;
  final IconData icon;

  bool get isPaged => this != vertical;

  static ReadingMode fromWire(String? value) {
    for (final mode in values) {
      if (mode.wireName == value) return mode;
    }
    return vertical;
  }
}

/// Reader background behind and between pages.
enum ReaderBackground {
  black('black', 'Black', Color(0xFF000000)),
  gray('gray', 'Gray', Color(0xFF2B2A28)),
  white('white', 'White', Color(0xFFF7F5F2));

  const ReaderBackground(this.wireName, this.label, this.color);

  final String wireName;
  final String label;
  final Color color;

  bool get isLight => this == white;

  static ReaderBackground fromWire(String? value) {
    for (final background in values) {
      if (background.wireName == value) return background;
    }
    return black;
  }
}
