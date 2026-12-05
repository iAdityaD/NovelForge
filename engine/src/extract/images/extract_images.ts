/** Orchestrates image extraction on a document. */

import type { ChapterPage, DroppedImage } from '../../model';
import { collectImageCandidates, type ImageCandidate } from '../../dom/image_candidates';
import { uniqueSelector } from '../../dom/elements';
import { siteOf } from '../../util/url';
import { findContentContainer, isLargeCandidate } from './container';
import { classifyCandidates, type CandidateFacts } from './filter';
import { orderPages } from './order';
import { countEmptySlots } from './page_slots';

export interface ImageExtractionResult {
  readonly container: Element | null;
  readonly containerSelector?: string;
  readonly pages: ChapterPage[];
  readonly dropped: DroppedImage[];
  readonly pendingCount: number;
  /** Large images anywhere on the page (classification signal). */
  readonly largeImageCount: number;
  readonly canvasCount: number;
}

function factsOf(candidate: ImageCandidate & { url: string }, pageSite: string): CandidateFacts {
  return {
    url: candidate.url,
    width: candidate.width,
    height: candidate.height,
    alt: candidate.alt,
    inAdContainer: candidate.inAdContainer,
    linksElsewhere: candidate.linkHref !== null && siteOf(candidate.linkHref) !== pageSite,
  };
}

/**
 * [ruleContainer], when given (a site rule), replaces container detection;
 * every image in it is a candidate, however few.
 */
export function extractImages(
  document: Document,
  pageUrl: string,
  ruleContainer: Element | null = null,
): ImageExtractionResult {
  const viewportWidth = document.defaultView?.innerWidth || 1024;
  const candidates = collectImageCandidates(document);
  const forced = ruleContainer === null ? null : { element: ruleContainer, largeCount: 0 };
  const largeImageCount = candidates.filter(
    (candidate) => candidate.kind !== 'canvas' && isLargeCandidate(candidate, viewportWidth) && !candidate.inAdContainer,
  ).length;
  const container = forced ?? findContentContainer(candidates, viewportWidth);
  if (container === null) {
    return { container: null, pages: [], dropped: [], pendingCount: 0, largeImageCount, canvasCount: 0 };
  }

  const inside = candidates.filter((candidate) => container.element.contains(candidate.element));
  const canvasCount = inside.filter((candidate) => candidate.kind === 'canvas').length;
  const withUrl = inside.filter(
    (candidate): candidate is ImageCandidate & { url: string } => candidate.url !== null,
  );
  const pendingCount = inside.filter((candidate) => candidate.kind !== 'canvas' && candidate.url === null).length;

  const pageSite = siteOf(pageUrl);
  const decisions = classifyCandidates(withUrl.map((candidate) => factsOf(candidate, pageSite)));

  const kept: Array<{ candidate: ImageCandidate & { url: string }; uncertain: boolean }> = [];
  const dropped: DroppedImage[] = [];
  decisions.forEach((decision, index) => {
    const candidate = withUrl[index];
    if (candidate === undefined) return;
    if (decision.keep) kept.push({ candidate, uncertain: decision.uncertain });
    else dropped.push({ url: candidate.url, reason: decision.reason });
  });

  const order = orderPages(
    kept.map(({ candidate }) => ({ url: candidate.url, explicitPage: candidate.explicitPage })),
  );
  const pages: ChapterPage[] = order.map((keptIndex, index) => {
    const { candidate, uncertain } = kept[keptIndex] as (typeof kept)[number];
    return {
      index,
      url: candidate.url,
      ...(candidate.width > 0 ? { width: Math.round(candidate.width) } : {}),
      ...(candidate.height > 0 ? { height: Math.round(candidate.height) } : {}),
      uncertain,
      sourceSelector: uniqueSelector(candidate.element),
    };
  });

  // Page boxes whose image the site has not created yet count as pending.
  const emptySlots = countEmptySlots(
    container.element,
    kept.map(({ candidate }) => candidate.element),
  );

  return {
    container: container.element,
    containerSelector: uniqueSelector(container.element),
    pages,
    dropped,
    pendingCount: pendingCount + emptySlots,
    largeImageCount,
    canvasCount,
  };
}
