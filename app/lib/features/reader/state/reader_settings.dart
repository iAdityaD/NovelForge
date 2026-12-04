import 'dart:convert';

import 'package:freezed_annotation/freezed_annotation.dart';

import 'reading_mode.dart';

part 'reader_settings.freezed.dart';

/// How pages are laid out.
enum PageStyle implements _Wire {
  longStrip('long_strip', 'Long strip'),
  single('single', 'Single page'),
  double('double', 'Double page');

  const PageStyle(this.wireName, this.label);
  @override
  final String wireName;
  final String label;
}

/// Which way pages advance in the page styles.
enum PageDirection implements _Wire {
  vertical('vertical', 'Vertical'),
  leftToRight('ltr', 'Left to right'),
  rightToLeft('rtl', 'Right to left');

  const PageDirection(this.wireName, this.label);
  @override
  final String wireName;
  final String label;
}

/// When the reader's controls hide by themselves.
enum HideControls implements _Wire {
  never('never', 'Never'),
  onMove('on_move', 'On move'),
  onFirstMove('on_first_move', 'On first move'),
  onLoad('on_load', 'On load');

  const HideControls(this.wireName, this.label);
  @override
  final String wireName;
  final String label;

  /// Controls are showing when a chapter opens.
  bool get shownOnLoad => this != onLoad;
}

/// What taps on the page do (see tap_zones.dart).
enum TapZones implements _Wire {
  standard('default', 'Default'),
  none('none', 'None'),
  lShaped('l_shaped', 'L shaped'),
  kindle('kindle', 'Kindle-ish'),
  edge('edge', 'Edge');

  const TapZones(this.wireName, this.label);
  @override
  final String wireName;
  final String label;
}

/// Screen orientation while reading; null in settings follows the device.
enum ReaderOrientation implements _Wire {
  portrait('portrait', 'Portrait'),
  landscape('landscape', 'Landscape');

  const ReaderOrientation(this.wireName, this.label);
  @override
  final String wireName;
  final String label;
}

/// An enum value saved by its wire name.
abstract interface class _Wire {
  String get wireName;
}

T _byWire<T extends _Wire>(List<T> values, Object? wire, T fallback) {
  for (final value in values) {
    if (value.wireName == wire) return value;
  }
  return fallback;
}

/// Everything the reader settings sheet sets (UI_UX.md, Reader settings).
/// Saved as JSON: the defaults in app settings, overrides per series in
/// `reader_prefs`.
@freezed
abstract class ReaderSettings with _$ReaderSettings {
  const factory ReaderSettings({
    @Default(PageStyle.longStrip) PageStyle style,
    @Default(PageDirection.vertical) PageDirection direction,

    /// Space between pages in the long strip, 0–5 logical pixels.
    @Default(0) int gap,

    /// Height of the reading progress line, 0–10 (0 hides it).
    @Default(2) int progressSize,

    /// Seconds before the next chapter opens at the end, 0–5 (0 = off).
    @Default(0) int autoNextSeconds,
    @Default(HideControls.onFirstMove) HideControls hideControls,

    /// Auto-scroll speed, 0.25–3.0.
    @Default(1.0) double playSpeed,

    /// Long-strip page width, 0.5–2.0 of the screen.
    @Default(1.0) double zoom,
    @Default(TapZones.standard) TapZones tapZones,
    @Default(true) bool pinchToZoom,
    @Default(true) bool doubleTapToZoom,
    ReaderOrientation? orientation,

    /// Start auto-scroll when a chapter opens in the long strip.
    @Default(false) bool autoPlay,
    @Default(ReaderBackground.black) ReaderBackground background,
  }) = _ReaderSettings;

  const ReaderSettings._();

  static const List<int> gapOptions = [0, 1, 2, 3, 4, 5];
  static const List<int> progressOptions = [0, 2, 4, 6, 8, 10];
  static const List<int> autoNextOptions = [0, 1, 2, 3, 4, 5];
  static const double minPlaySpeed = 0.25;
  static const double maxPlaySpeed = 3;
  static const double minZoom = 0.5;
  static const double maxZoom = 2;

  bool get isPaged => style != PageStyle.longStrip;

  /// The page styles turn right-to-left (manga).
  bool get isRtl => isPaged && direction == PageDirection.rightToLeft;

  /// Page styles that turn up and down instead of sideways.
  bool get isVerticalPages => isPaged && direction == PageDirection.vertical;

  /// From the older per-site reading mode.
  ReaderSettings withLegacyMode(ReadingMode mode) => switch (mode) {
    ReadingMode.vertical => copyWith(style: PageStyle.longStrip),
    ReadingMode.pagedLtr => copyWith(
      style: PageStyle.single,
      direction: PageDirection.leftToRight,
    ),
    ReadingMode.pagedRtl => copyWith(
      style: PageStyle.single,
      direction: PageDirection.rightToLeft,
    ),
  };

  String toJson() => jsonEncode({
    'style': style.wireName,
    'direction': direction.wireName,
    'gap': gap,
    'progressSize': progressSize,
    'autoNext': autoNextSeconds,
    'hideControls': hideControls.wireName,
    'playSpeed': playSpeed,
    'zoom': zoom,
    'tapZones': tapZones.wireName,
    'pinchToZoom': pinchToZoom,
    'doubleTapToZoom': doubleTapToZoom,
    'orientation': orientation?.wireName,
    'autoPlay': autoPlay,
    'background': background.wireName,
  });

  /// Settings saved by [toJson]; anything missing or broken falls back to
  /// [fallback]'s value, so older or damaged rows still open.
  static ReaderSettings fromJson(
    String? json, {
    ReaderSettings fallback = const ReaderSettings(),
  }) {
    if (json == null) return fallback;
    Map<String, Object?> map;
    try {
      final decoded = jsonDecode(json);
      if (decoded is! Map<String, Object?>) return fallback;
      map = decoded;
    } on FormatException {
      return fallback;
    }
    int pick(String key, List<int> options, int current) {
      final value = map[key];
      return value is int && options.contains(value) ? value : current;
    }

    double range(String key, double min, double max, double current) {
      final value = map[key];
      return value is num && value.isFinite
          ? value.toDouble().clamp(min, max)
          : current;
    }

    bool flag(String key, bool current) {
      final value = map[key];
      return value is bool ? value : current;
    }

    final orientationWire = map['orientation'];
    return ReaderSettings(
      style: _byWire(PageStyle.values, map['style'], fallback.style),
      direction: _byWire(
        PageDirection.values,
        map['direction'],
        fallback.direction,
      ),
      gap: pick('gap', gapOptions, fallback.gap),
      progressSize: pick(
        'progressSize',
        progressOptions,
        fallback.progressSize,
      ),
      autoNextSeconds: pick(
        'autoNext',
        autoNextOptions,
        fallback.autoNextSeconds,
      ),
      hideControls: _byWire(
        HideControls.values,
        map['hideControls'],
        fallback.hideControls,
      ),
      playSpeed: range(
        'playSpeed',
        minPlaySpeed,
        maxPlaySpeed,
        fallback.playSpeed,
      ),
      zoom: range('zoom', minZoom, maxZoom, fallback.zoom),
      tapZones: _byWire(TapZones.values, map['tapZones'], fallback.tapZones),
      pinchToZoom: flag('pinchToZoom', fallback.pinchToZoom),
      doubleTapToZoom: flag('doubleTapToZoom', fallback.doubleTapToZoom),
      orientation: map.containsKey('orientation')
          ? ReaderOrientation.values
                .where((value) => value.wireName == orientationWire)
                .firstOrNull
          : fallback.orientation,
      autoPlay: flag('autoPlay', fallback.autoPlay),
      background:
          ReaderBackground.values
              .where((value) => value.wireName == map['background'])
              .firstOrNull ??
          fallback.background,
    );
  }
}

/// The settings a chapter is read with: the series' own if it has them,
/// else the defaults with the site's older reading mode applied.
ReaderSettings effectiveSettings({
  required ReaderSettings defaults,
  required ReaderSettings? series,
  required ReadingMode? siteMode,
}) {
  if (series != null) return series;
  return siteMode == null ? defaults : defaults.withLegacyMode(siteMode);
}
