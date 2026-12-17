/** Runs classification and extraction on a document. */

import type { ChapterExtraction, ChapterNavigation, NavLink, PageAnalysis, TitleInfo } from './model';
import { chapterLinkStats, ownSeriesKey, sameSeries, seriesKeyOf } from './classify/chapter_links';
import { describeSignals, scoreKinds, toConfidences, topKind, type PageFeatures } from './classify/classifier';
import { extractImages } from './extract/images/extract_images';
import { extractChapterLabel, parseChapterNumber } from './extract/meta/chapter_number';
import { readMetadata } from './extract/meta/metadata';
import { collectPageLinks, findNavigation } from './extract/nav/navigation';
import { findPagination } from './extract/nav/pagination';
import { extractText, findMainTextBlock, statsOf } from './extract/text/text_extraction';
import { extractTitleInfo } from './extract/title/title_info';
import { learnRecipe } from './recipes/learn';
import { pickRecipe, type Recipe, type RecipeMatch } from './recipes/recipe';
import { THEME_RECIPES } from './recipes/themes';
import { matchOne, type SiteRule } from './rules/site_rule';
import { toAbsoluteUrl, withoutHash, withoutQuery } from './util/url';

const URL_CHAPTER = /(?:chapter|chap|[/_-]ch[-_.]?\d|episode|[/_-]ep[-_.]?\d|\/read\/|viewer|\/c\d+)/i;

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
 * Next / previous from a recipe: only a real link to another page. Themes
 * keep the button when there is no next chapter, pointing at "#" or
 * marked disabled.
 */
function recipeNav(element: Element | null, pageUrl: string): { link?: NavLink } {
  const anchor = element?.closest('a[href]');
  if (!anchor || /\bdisabled\b/i.test(anchor.className)) return {};
  const href = toAbsoluteUrl(anchor.getAttribute('href') ?? '', pageUrl);
  if (!href || !/^https?:/i.test(href) || withoutHash(href) === withoutHash(pageUrl)) return {};
  return { link: { url: href, confidence: 0.95 } };
}

/**
 * Whether a recipe's chapter list is this page's own series: it has links,
 * and when their URLs name a series, it is the page's (a learned list
 * selector can also match another page's sidebar of other series).
 */
function isOwnList(root: Element | null, pageUrl: string): boolean {
  if (root === null) return false;
  const anchors = Array.from(root.querySelectorAll('a[href]'));
  if (anchors.length === 0) return false;
  const counts = new Map<string, number>();
  for (const anchor of anchors) {
    const href = toAbsoluteUrl(anchor.getAttribute('href') ?? '', pageUrl);
    const key = href ? seriesKeyOf(href) : null;
    if (key !== null) counts.set(key, (counts.get(key) ?? 0) + 1);
  }
  if (counts.size === 0) return true;
  if (counts.size > 3) return false;
  const [main] = [...counts.entries()].sort((a, b) => b[1] - a[1])[0] ?? [''];
  return sameSeries(ownSeriesKey(pageUrl), main);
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
  recipes: readonly Recipe[] = THEME_RECIPES,
): PageAnalysis {
  const started = now();
  // The user's own rule wins over a recipe (ENGINE.md §7.1).
  const recipeMatch: RecipeMatch | null = pickRecipe(document, recipes);
  const userContent = matchOne(document, rule?.content);
  const recipePages = userContent === null && recipeMatch?.pages?.querySelector('img, picture, [data-src]') ? recipeMatch.pages : null;
  const ruleContent = userContent ?? recipePages;
  const images = extractImages(document, pageUrl, ruleContent);
  const userNext = ruleNav(matchOne(document, rule?.next), pageUrl);
  const userPrev = ruleNav(matchOne(document, rule?.prev), pageUrl);
  const ruleNext = userNext.link || userNext.click ? userNext : recipeNav(recipeMatch?.next ?? null, pageUrl);
  const rulePrev = userPrev.link || userPrev.click ? userPrev : recipeNav(recipeMatch?.prev ?? null, pageUrl);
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
      : (rule.content === undefined || userContent !== null) &&
          (rule.next === undefined || userNext.link !== undefined || userNext.click !== undefined) &&
          (rule.prev === undefined || userPrev.link !== undefined || userPrev.click !== undefined)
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

  const links = chapterLinkStats(document, pageUrl);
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
    chapterLinkCount: links.total,
    seriesChapterLinks: links.largestSeries,
    linkedSeriesCount: links.seriesCount,
    pageIsSeries: links.pageIsSeries,
    pageIsChapter: links.pageIsChapter,
    thumbnailLinkCount: countThumbnailLinks(document),
    jsonLdTypes: metadata.jsonLdTypes,
  };

  // The user (or a recipe) said where the pages are: trust it.
  const ruled = ruleContent !== null && images.pages.length > 0;
  // A recipe's chapter list with links in it makes a series page.
  const seriesList =
    !ruled && !links.pageIsChapter && recipeMatch?.chapters && isOwnList(recipeMatch.chapters, pageUrl)
      ? recipeMatch.chapters
      : null;
  const scored = toConfidences(scoreKinds(features));
  const confidence = ruled
    ? { ...scored, chapter_images: userContent !== null ? 0.99 : Math.max(scored.chapter_images, 0.95) }
    : seriesList
      ? { ...scored, title_details: Math.max(scored.title_details, 0.95) }
      : scored;
  const kind = ruled ? 'chapter_images' : seriesList ? 'title_details' : topKind(confidence);
  const signals = describeSignals(features);
  if (recipeMatch) signals.push(`recipe:${recipeMatch.id}`);
  const recipeHeading = recipePages && recipeMatch?.heading ? recipeMatch.heading : null;
  const chapterLabel = (recipeHeading ? extractChapterLabel(recipeHeading) : null) ?? metadata.chapterLabel;
  const chapterNumber =
    (recipeHeading ? parseChapterNumber(recipeHeading) : null) ?? metadata.chapterNumber;

  let extraction: ChapterExtraction | undefined;
  if (kind === 'chapter_images' || images.pages.length >= 2) {
    const unsupported = images.canvasCount >= 2 && images.pages.length < 2;
    extraction = {
      ...(metadata.titleName ? { titleName: metadata.titleName } : {}),
      ...(chapterLabel ? { chapterLabel } : {}),
      ...(chapterNumber !== undefined && chapterNumber !== null ? { chapterNumber } : {}),
      pages: images.pages,
      dropped: images.dropped,
      pendingCount: images.pendingCount,
      nav,
      ...(pagination ? { pagination } : {}),
      ...(images.containerSelector ? { containerSelector: images.containerSelector } : {}),
      ...(unsupported ? { unsupportedReason: 'canvas' as const } : {}),
    };
  }
  const textBody = kind === 'chapter_text' ? extractText(document) : null;
  // Reader mode for text needs the chapter's name and its neighbours (v9).
  const text = textBody
    ? {
        ...textBody,
        ...(metadata.titleName ? { titleName: metadata.titleName } : {}),
        ...(chapterLabel ? { chapterLabel } : {}),
        ...(chapterNumber !== undefined && chapterNumber !== null ? { chapterNumber } : {}),
        nav,
      }
    : null;
  const titleInfo =
    kind === 'title_details'
      ? extractTitleInfo(
          document,
          pageUrl,
          (seriesList ? recipeMatch?.name : null) ?? metadata.titleName,
          seriesList ?? document,
        )
      : undefined;
  const listPages = pagination?.urls.filter((_, index) => index + 1 !== pagination.current).slice(0, 100);
  // Page URLs beat buttons: the app can load those without pressing.
  const title =
    titleInfo && listPages && listPages.length > 0
      ? { ...withoutPager(titleInfo), listPages }
      : titleInfo;

  const analysis: PageAnalysis = {
    url: pageUrl,
    kind,
    confidence,
    signals,
    ...(extraction ? { extraction } : {}),
    ...(text ? { text } : {}),
    ...(title ? { title } : {}),
    ...(ruleState ? { rule: ruleState } : {}),
    timingMs: 0,
  };
  // Only the heuristics teach (§7.2): what a rule or recipe found is
  // already written down.
  const learned = !ruled && seriesList === null ? learnRecipe(document, analysis) : null;
  return {
    ...analysis,
    ...(learned ? { learned } : {}),
    timingMs: Math.round((now() - started) * 10) / 10,
  };
}

function withoutPager(title: TitleInfo): TitleInfo {
  const { pager: _pager, ...rest } = title;
  return rest;
}
