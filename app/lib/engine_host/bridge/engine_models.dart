import 'dart:convert';

import 'package:freezed_annotation/freezed_annotation.dart';

part 'engine_models.freezed.dart';

/// What kind of page the engine thinks it is looking at.
enum PageKind {
  chapterImages('chapter_images'),
  chapterText('chapter_text'),
  titleDetails('title_details'),
  listing('listing'),
  other('other');

  const PageKind(this.wireName);

  final String wireName;

  static PageKind? fromWire(Object? value) {
    for (final kind in values) {
      if (kind.wireName == value) return kind;
    }
    return null;
  }
}

/// Why the engine left an image out of the chapter.
enum DropReason {
  adContainer('ad_container', 'Inside an ad slot'),
  adHost('ad_host', 'Ad network image'),
  adSize('ad_size', 'Standard ad size'),
  externalLink('external_link', 'Links to another site'),
  tiny('tiny', 'Too small to be a page'),
  placeholder('placeholder', 'Placeholder image'),
  duplicate('duplicate', 'Duplicate of another page');

  const DropReason(this.wireName, this.label);

  final String wireName;
  final String label;

  static DropReason? fromWire(Object? value) {
    for (final reason in values) {
      if (reason.wireName == value) return reason;
    }
    return null;
  }
}

@freezed
abstract class ChapterPage with _$ChapterPage {
  const factory ChapterPage({
    required int index,
    required String url,
    int? width,
    int? height,

    /// Kept although it does not clearly match the other pages.
    @Default(false) bool uncertain,
  }) = _ChapterPage;
}

@freezed
abstract class DroppedImage with _$DroppedImage {
  const factory DroppedImage({
    required String url,
    required DropReason reason,
  }) = _DroppedImage;
}

@freezed
abstract class NavLink with _$NavLink {
  const factory NavLink({required String url, required double confidence}) =
      _NavLink;
}

@freezed
abstract class ChapterExtraction with _$ChapterExtraction {
  const factory ChapterExtraction({
    String? titleName,
    String? chapterLabel,
    double? chapterNumber,
    @Default(<ChapterPage>[]) List<ChapterPage> pages,
    @Default(<DroppedImage>[]) List<DroppedImage> dropped,
    @Default(0) int pendingCount,
    @Default(0) int omittedCount,
    NavLink? next,
    NavLink? prev,
    NavLink? chapterList,

    /// No next / previous link, but a button the engine can press (v4).
    @Default(false) bool nextClick,
    @Default(false) bool prevClick,

    /// Set when the chapter is split over several pages (v4).
    ChapterParts? parts,

    /// Set when the pages are drawn on canvases the engine cannot read.
    String? unsupportedReason,
  }) = _ChapterExtraction;

  const ChapterExtraction._();

  int get uncertainCount => pages.where((page) => page.uncertain).length;
}

/// The pages of a chapter that is split over several page URLs (v4).
@freezed
abstract class ChapterParts with _$ChapterParts {
  const factory ChapterParts({
    /// 1-based part the analysis ran on.
    required int current,

    /// Every part in order; urls[0] is part 1. Same site as the chapter.
    required List<String> urls,
  }) = _ChapterParts;
}

/// A chapter link on a title page.
@freezed
abstract class TitleChapterLink with _$TitleChapterLink {
  const factory TitleChapterLink({
    required String url,
    required String label,
    double? number,
  }) = _TitleChapterLink;
}

/// A text chapter for reader mode (protocol v9). [html] is sanitized by
/// the engine to p, h1-h4, em, strong, br, img, blockquote and hr; the app
/// parses it into its own widgets and never renders it as HTML. Null with
/// [tooLong] when the chapter is over the size limit.
@freezed
abstract class TextChapter with _$TextChapter {
  const factory TextChapter({
    String? html,
    @Default(false) bool tooLong,
    required int paragraphs,
    String? titleName,
    String? chapterLabel,
    double? chapterNumber,
    String? next,
    String? prev,
  }) = _TextChapter;
}

/// What a title (series) page says about the series (protocol v3).
@freezed
abstract class TitleInfo with _$TitleInfo {
  const factory TitleInfo({
    required String name,
    String? coverUrl,

    /// Newest first.
    @Default(<TitleChapterLink>[]) List<TitleChapterLink> chapters,

    /// Other pages of the chapter list, in order (v4). Same site.
    @Default(<String>[]) List<String> listPages,

    /// Genres and tags linked from the series page (v4).
    @Default(<String>[]) List<String> tags,

    /// Numbered list page buttons without links of their own (v6). Only
    /// when [listPages] is empty.
    ChapterPager? pager,
  }) = _TitleInfo;
}

/// A chapter list split over numbered buttons that swap the list in place
/// (v6). [current] is the page the list shows now, from 1.
@freezed
abstract class ChapterPager with _$ChapterPager {
  const factory ChapterPager({required int count, required int current}) =
      _ChapterPager;
}

@freezed
abstract class PageAnalysis with _$PageAnalysis {
  const factory PageAnalysis({
    required String url,
    required int seq,
    required PageKind kind,
    required Map<PageKind, double> confidence,
    @Default(<String>[]) List<String> signals,
    ChapterExtraction? extraction,
    int? textParagraphs,

    /// v9: only on text chapters.
    TextChapter? text,

    /// Only on title pages.
    TitleInfo? title,

    /// v5: whether the host's site rule matched this page.
    RuleState? rule,

    /// v8: stable selectors the engine was sure about on this page.
    LearnedRecipe? learned,
    @Default(0) double timingMs,
  }) = _PageAnalysis;

  const PageAnalysis._();

  double get kindConfidence => confidence[kind] ?? 0;
}

/// What a page taught the engine about its host (v8, ENGINE.md §7.2):
/// CSS selectors for the pages' container, the next / previous links and
/// a series' chapter list. At least one is set.
@freezed
abstract class LearnedRecipe with _$LearnedRecipe {
  const factory LearnedRecipe({
    String? pages,
    String? next,
    String? prev,
    String? chapters,
  }) = _LearnedRecipe;

  const LearnedRecipe._();

  /// The `setRecipe` argument.
  Map<String, String> toWire() => {
    'pages': ?pages,
    'next': ?next,
    'prev': ?prev,
    'chapters': ?chapters,
  };

  /// A saved recipe ([toSaved]), or null when it is not one.
  static LearnedRecipe? fromSaved(String? json) {
    if (json == null) return null;
    try {
      final map = jsonDecode(json);
      if (map is! Map) return null;
      String? field(String name) {
        final value = map[name];
        return value is String && value.isNotEmpty && value.length <= 512
            ? value
            : null;
      }

      final recipe = LearnedRecipe(
        pages: field('pages'),
        next: field('next'),
        prev: field('prev'),
        chapters: field('chapters'),
      );
      return recipe.toWire().isEmpty ? null : recipe;
    } on FormatException {
      return null;
    }
  }

  String toSaved() => jsonEncode(toWire());
}

/// Whether a site rule matched the page (v5). A stale rule's selectors no
/// longer find their elements; the heuristics ran instead.
enum RuleState {
  applied('applied'),
  stale('stale');

  const RuleState(this.wireName);

  final String wireName;

  static RuleState? fromWire(Object? value) {
    for (final state in values) {
      if (state.wireName == value) return state;
    }
    return null;
  }
}
