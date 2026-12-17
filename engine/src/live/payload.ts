/** Turns analyses into bridge payloads within the protocol limits. */

import type { ChapterExtraction, NavLink, PageAnalysis, TextExtraction, TitleChapter, TitleInfo } from '../model';
import {
  clampString,
  LIMITS,
  type PageAnalyzedPayload,
  type WireExtraction,
  type WireNavLink,
  type WireText,
  type WireTitle,
  type WireTitleChapter,
} from '../protocol';

function fitsUrl(url: string): boolean {
  return url.length <= LIMITS.maxUrlLength;
}

function wireNav(link: NavLink | undefined): WireNavLink | undefined {
  return link !== undefined && fitsUrl(link.url) ? { url: link.url, confidence: link.confidence } : undefined;
}

export function toWireExtraction(extraction: ChapterExtraction): WireExtraction {
  const fitting = extraction.pages.filter((page) => fitsUrl(page.url));
  const pages = fitting.slice(0, LIMITS.maxImages).map((page) => ({
    index: page.index,
    url: page.url,
    ...(page.width !== undefined ? { width: page.width } : {}),
    ...(page.height !== undefined ? { height: page.height } : {}),
    uncertain: page.uncertain,
  }));
  const dropped = extraction.dropped
    .filter((image) => fitsUrl(image.url))
    .slice(0, LIMITS.maxImages)
    .map((image) => ({ url: image.url, reason: image.reason }));
  const next = wireNav(extraction.nav.next);
  const prev = wireNav(extraction.nav.prev);
  const chapterList = wireNav(extraction.nav.chapterList);
  const parts = extraction.pagination;
  const pagination =
    parts && parts.urls.length <= LIMITS.maxChapterParts && parts.urls.every(fitsUrl)
      ? { current: parts.current, urls: [...parts.urls] }
      : undefined;
  return {
    ...(extraction.titleName ? { titleName: clampString(extraction.titleName) } : {}),
    ...(extraction.chapterLabel ? { chapterLabel: clampString(extraction.chapterLabel) } : {}),
    ...(extraction.chapterNumber !== undefined ? { chapterNumber: extraction.chapterNumber } : {}),
    pages,
    dropped,
    pendingCount: extraction.pendingCount,
    omittedCount: extraction.pages.length - pages.length,
    ...(next ? { next } : {}),
    ...(prev ? { prev } : {}),
    ...(chapterList ? { chapterList } : {}),
    ...(extraction.nav.nextClick ? { nextClick: true } : {}),
    ...(extraction.nav.prevClick ? { prevClick: true } : {}),
    ...(pagination ? { pagination } : {}),
    ...(extraction.unsupportedReason ? { unsupportedReason: extraction.unsupportedReason } : {}),
  };
}

export function toWireTitle(title: TitleInfo): WireTitle {
  const cover = title.coverUrl !== undefined && fitsUrl(title.coverUrl) ? title.coverUrl : undefined;
  return {
    name: clampString(title.name),
    ...(cover ? { coverUrl: cover } : {}),
    chapters: toWireChapters(title.chapters),
    ...(title.listPages && title.listPages.length > 0
      ? { listPages: title.listPages.filter(fitsUrl).slice(0, LIMITS.maxListPages) }
      : {}),
    ...(title.tags && title.tags.length > 0
      ? {
          tags: title.tags
            .filter((tag) => tag.length <= LIMITS.maxTagLength)
            .slice(0, LIMITS.maxTitleTags),
        }
      : {}),
    ...(title.pager && !(title.listPages && title.listPages.length > 0)
      ? {
          pager: {
            count: Math.min(title.pager.count, LIMITS.maxListPages),
            current: Math.min(title.pager.current, LIMITS.maxListPages),
          },
        }
      : {}),
  };
}

export function toWireChapters(chapters: readonly TitleChapter[]): WireTitleChapter[] {
  return chapters
    .filter((chapter) => fitsUrl(chapter.url))
    .slice(0, LIMITS.maxChapters)
    .map((chapter) => ({
      url: chapter.url,
      label: clampString(chapter.label),
      ...(chapter.number !== undefined ? { number: chapter.number } : {}),
    }));
}

/** A text chapter for the wire (v9). */
export function toWireText(text: TextExtraction): WireText {
  const fits = text.html.length <= LIMITS.maxTextHtmlLength;
  const next = text.nav?.next?.url;
  const prev = text.nav?.prev?.url;
  return {
    ...(fits ? { html: text.html } : { tooLong: true as const }),
    paragraphs: text.paragraphCount,
    ...(text.titleName ? { titleName: clampString(text.titleName) } : {}),
    ...(text.chapterLabel ? { chapterLabel: clampString(text.chapterLabel) } : {}),
    ...(text.chapterNumber !== undefined ? { chapterNumber: text.chapterNumber } : {}),
    ...(next && fitsUrl(next) ? { next } : {}),
    ...(prev && fitsUrl(prev) ? { prev } : {}),
  };
}

export function toPageAnalyzedPayload(analysis: PageAnalysis, seq: number): PageAnalyzedPayload {
  return {
    url: clampString(analysis.url, LIMITS.maxUrlLength),
    seq,
    kind: analysis.kind,
    confidence: { ...analysis.confidence },
    signals: analysis.signals.slice(0, LIMITS.maxSignals).map((signal) => clampString(signal)),
    ...(analysis.extraction ? { extraction: toWireExtraction(analysis.extraction) } : {}),
    ...(analysis.text ? { textParagraphs: analysis.text.paragraphCount, text: toWireText(analysis.text) } : {}),
    ...(analysis.title ? { title: toWireTitle(analysis.title) } : {}),
    ...(analysis.rule ? { rule: analysis.rule } : {}),
    ...(analysis.learned ? { learned: { ...analysis.learned } } : {}),
    timingMs: analysis.timingMs,
  };
}

/**
 * Short string that changes whenever anything the app shows changes:
 * kind, page list, pending count, navigation, metadata. Confidence is
 * rounded so small score jitter does not resend.
 */
export function fingerprintOf(analysis: PageAnalysis): string {
  const extraction = analysis.extraction;
  const parts: string[] = [
    analysis.kind,
    String(Math.round((analysis.confidence[analysis.kind] ?? 0) * 20)),
    analysis.rule ?? '',
    learnedKey(analysis),
  ];
  if (extraction) {
    parts.push(
      extraction.pages.map((page) => `${page.url}${page.uncertain ? '?' : ''}`).join('|'),
      String(extraction.pendingCount),
      String(extraction.dropped.length),
      extraction.nav.next?.url ?? '',
      extraction.nav.prev?.url ?? '',
      `${extraction.nav.nextClick ? 'n' : ''}${extraction.nav.prevClick ? 'p' : ''}`,
      extraction.pagination?.urls.length.toString() ?? '',
      extraction.titleName ?? '',
      extraction.chapterLabel ?? '',
    );
  }
  if (analysis.text) {
    parts.push(
      String(analysis.text.paragraphCount),
      String(analysis.text.html.length),
      analysis.text.nav?.next?.url ?? '',
      analysis.text.nav?.prev?.url ?? '',
    );
  }
  if (analysis.title) {
    parts.push(
      analysis.title.name,
      analysis.title.coverUrl ?? '',
      String(analysis.title.chapters.length),
      String(analysis.title.listPages?.length ?? 0),
      (analysis.title.tags ?? []).join(','),
      analysis.title.pager ? `${analysis.title.pager.current}/${analysis.title.pager.count}` : '',
    );
  }
  return parts.join('\u0000');
}

function learnedKey(analysis: PageAnalysis): string {
  const learned = analysis.learned;
  return learned ? [learned.pages, learned.next, learned.prev, learned.chapters].join('\u0001') : '';
}

/** Whether the change from [before] to [after] only touched the extraction. */
export function onlyExtractionChanged(before: PageAnalysis, after: PageAnalysis): boolean {
  return (
    before.url === after.url &&
    before.kind === after.kind &&
    learnedKey(before) === learnedKey(after) &&
    after.extraction !== undefined &&
    Math.round((before.confidence[before.kind] ?? 0) * 20) === Math.round((after.confidence[after.kind] ?? 0) * 20)
  );
}
