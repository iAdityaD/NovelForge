/** Runs classification and extraction on a document. */

import type { ChapterExtraction, ChapterNavigation, NavLink, PageAnalysis, TitleInfo } from './model';
import { describeSignals, scoreKinds, toConfidences, topKind, type PageFeatures } from './classify/classifier';
import { extractImages } from './extract/images/extract_images';
import { parseChapterNumber } from './extract/meta/chapter_number';
import { readMetadata } from './extract/meta/metadata';
import { collectPageLinks, findNavigation } from './extract/nav/navigation';
import { findPagination } from './extract/nav/pagination';
import { extractText, findMainTextBlock, statsOf } from './extract/text/text_extraction';
import { extractTitleInfo } from './extract/title/title_info';
import { matchOne, type SiteRule } from './rules/site_rule';
import { toAbsoluteUrl, withoutQuery } from './util/url';

const URL_CHAPTER = /(?:chapter|chap|[/_-]ch[-_.]?\d|episode|[/_-]ep[-_.]?\d|\/read\/|viewer|\/c\d+)/i;

function countChapterLinks(document: Document, pageUrl: string): number {
  const seen = new Set<string>();
  document.querySelectorAll('a[href]').forEach((anchor) => {
    const text = (anchor.textContent ?? '').trim();
    if (text.length > 80 || parseChapterNumber(text) === null) return;
    const href = anchor.getAttribute('href') ?? '';
    if (withoutQuery(href) !== withoutQuery(pageUrl)) seen.add(href);
  });
  return seen.size;
}

function countThumbnailLinks(document: Document): number {
  const seen = new Set<string>();
  document.querySelectorAll('a[href] img').forEach((image) => {
    const href = image.closest('a')?.getAttribute('href');
    if (href) seen.add(href);
  });
  return seen.size;
}

/** Next / previous from a rule's element: its link, or a button to press. */
function ruleNav(element: Element | null, pageUrl: string): { link?: NavLink; click?: true } {
  if (element === null) return {};
  const anchor = element.closest('a[href]');
  const href = anchor ? toAbsoluteUrl(anchor.getAttribute('href') ?? '', pageUrl) : null;
  if (href && /^https?:/i.test(href)) return { link: { url: href, confidence: 1 } };
  return { click: true };
}

/**
 * Full analysis of [document]. [now] is injectable for tests. A site
 * [rule] (ENGINE.md §7) is tried first; when its content selector does
 * not match, heuristics run and the analysis says the rule is stale.
 */
export function analyzePage(
  document: Document,
  pageUrl: string,
  now: () => number = () => Date.now(),
  rule: SiteRule | null = null,
): PageAnalysis {
  const started = now();
  const ruleContent = matchOne(document, rule?.content);
  const images = extractImages(document, pageUrl, ruleContent);
  const ruleNext = ruleNav(matchOne(document, rule?.next), pageUrl);
  const rulePrev = ruleNav(matchOne(document, rule?.prev), pageUrl);
  const { next: foundNext, prev: foundPrev, nextClick, prevClick, ...otherNav } = findNavigation(document, pageUrl);
  const pick = (
    fromRule: { link?: NavLink; click?: true },
    link: NavLink | undefined,
    click: true | undefined,
  ): { link?: NavLink; click?: true } =>
    fromRule.link || fromRule.click ? fromRule : { ...(link ? { link } : {}), ...(click ? { click } : {}) };
  const nextChoice = pick(ruleNext, foundNext, nextClick);
  const prevChoice = pick(rulePrev, foundPrev, prevClick);
  const foundNav: ChapterNavigation = {
    ...otherNav,
    ...(nextChoice.link ? { next: nextChoice.link } : nextChoice.click ? { nextClick: true as const } : {}),
    ...(prevChoice.link ? { prev: prevChoice.link } : prevChoice.click ? { prevClick: true as const } : {}),
  };
  const ruleState: 'applied' | 'stale' | undefined =
    rule === null
      ? undefined
      : (rule.content === undefined || ruleContent !== null) &&
          (rule.next === undefined || ruleNext.link !== undefined || ruleNext.click !== undefined) &&
          (rule.prev === undefined || rulePrev.link !== undefined || rulePrev.click !== undefined)
        ? 'applied'
        : 'stale';
  const pagination = findPagination(collectPageLinks(document, document.baseURI || pageUrl), pageUrl, {
    maxPages: 500,
    rejectChapterNumbers: true,
  });
  // On a page that is split in parts, "next" links and buttons are often
  // the next part, not the next chapter.
  const partUrls = new Set(pagination?.urls ?? []);
  const nav = pagination
    ? {
        ...(foundNav.next && !partUrls.has(foundNav.next.url) ? { next: foundNav.next } : {}),
        ...(foundNav.prev && !partUrls.has(foundNav.prev.url) ? { prev: foundNav.prev } : {}),
        ...(foundNav.chapterList ? { chapterList: foundNav.chapterList } : {}),
      }
    : foundNav;
  const metadata = readMetadata(document, pageUrl);
  const textBlock = findMainTextBlock(document);
  const textStats = textBlock ? statsOf(textBlock) : { textLength: 0, paragraphCount: 0, linkDensity: 0 };

  const features: PageFeatures = {
    confidentPages: images.pages.filter((page) => !page.uncertain).length,
    canvasPages: images.canvasCount,
    urlHasChapterKeyword: URL_CHAPTER.test(pageUrl),
    hasNavigation: nav.next !== undefined || nav.prev !== undefined,
    hasChapterSelect: Array.from(document.querySelectorAll('select option')).some(
      (option) => parseChapterNumber(option.textContent ?? '') !== null,
    ),
    titleHasChapter: metadata.chapterLabel !== undefined && parseChapterNumber(document.title ?? '') !== null,
    mainTextLength: textStats.textLength,
    mainParagraphs: textStats.paragraphCount,
    mainLinkDensity: textStats.linkDensity,
    chapterLinkCount: countChapterLinks(document, pageUrl),
    thumbnailLinkCount: countThumbnailLinks(document),
    jsonLdTypes: metadata.jsonLdTypes,
  };

  // The user said where the pages are: trust it.
  const ruled = ruleContent !== null && images.pages.length > 0;
  const confidence = ruled
    ? { ...toConfidences(scoreKinds(features)), chapter_images: 0.99 }
    : toConfidences(scoreKinds(features));
  const kind = ruled ? 'chapter_images' : topKind(confidence);

  let extraction: ChapterExtraction | undefined;
  if (kind === 'chapter_images' || images.pages.length >= 2) {
    const unsupported = images.canvasCount >= 2 && images.pages.length < 2;
    extraction = {
      ...(metadata.titleName ? { titleName: metadata.titleName } : {}),
      ...(metadata.chapterLabel ? { chapterLabel: metadata.chapterLabel } : {}),
      ...(metadata.chapterNumber !== undefined ? { chapterNumber: metadata.chapterNumber } : {}),
      pages: images.pages,
      dropped: images.dropped,
      pendingCount: images.pendingCount,
      nav,
      ...(pagination ? { pagination } : {}),
      ...(images.containerSelector ? { containerSelector: images.containerSelector } : {}),
      ...(unsupported ? { unsupportedReason: 'canvas' as const } : {}),
    };
  }
  const text = kind === 'chapter_text' ? extractText(document) : null;
  const titleInfo = kind === 'title_details' ? extractTitleInfo(document, pageUrl, metadata.titleName) : undefined;
  const listPages = pagination?.urls.filter((_, index) => index + 1 !== pagination.current).slice(0, 100);
  // Page URLs beat buttons: the app can load those without pressing.
  const title =
    titleInfo && listPages && listPages.length > 0
      ? { ...withoutPager(titleInfo), listPages }
      : titleInfo;

  return {
    url: pageUrl,
    kind,
    confidence,
    signals: describeSignals(features),
    ...(extraction ? { extraction } : {}),
    ...(text ? { text } : {}),
    ...(title ? { title } : {}),
    ...(ruleState ? { rule: ruleState } : {}),
    timingMs: Math.round((now() - started) * 10) / 10,
  };
}

function withoutPager(title: TitleInfo): TitleInfo {
  const { pager: _pager, ...rest } = title;
  return rest;
}
