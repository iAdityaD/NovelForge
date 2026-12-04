/** Finds the element that holds the chapter pages (ENGINE.md 3.1). */

import type { ImageCandidate } from '../../dom/image_candidates';
import { ancestorsOf, signatureOf } from '../../dom/elements';
import { isAdSite, isStandardAdSize, looksLikeChromeSignature, looksLikeJunkImage } from './signals';
import { siteOf } from '../../util/url';

/** Share of the best score an element needs to count as the container. */
const DOMINANT_SHARE = 0.8;

/** A large image: wide on screen or wide in pixels (ENGINE.md 2, Images). */
export function isLargeCandidate(candidate: ImageCandidate, viewportWidth: number): boolean {
  if (candidate.url === null && candidate.kind !== 'canvas') return false;
  if (candidate.url !== null && looksLikeJunkImage(candidate.url, candidate.alt)) return false;
  // With layout, what matters is how wide it is on screen: a page fills
  // most of a phone (≥ 60% of the viewport) or is at least 400 px wide.
  // Thumbnails are often large files shown small, so natural size alone
  // must not count once the rendered size is known.
  if (candidate.renderedWidth > 0) {
    return candidate.renderedWidth >= Math.min(400, viewportWidth * 0.6);
  }
  if (candidate.width === 0 && candidate.naturalWidth === 0) return true; // unknown size: assume content
  return candidate.naturalWidth >= 400 || candidate.width >= Math.min(400, viewportWidth * 0.6);
}

/** Candidates that should not decide where the chapter is. */
function isObviousAd(candidate: ImageCandidate): boolean {
  if (candidate.inAdContainer) return true;
  if (candidate.url !== null && isAdSite(siteOf(candidate.url))) return true;
  return isStandardAdSize(candidate.width, candidate.height);
}

export interface ContainerResult {
  readonly element: Element;
  /** Large, non-ad candidates inside the container. */
  readonly largeCount: number;
}

/**
 * The lowest element that contains the dominant run of large images. Page
 * chrome (header, nav, comments, sidebars) is penalised so a big related-
 * titles grid does not win over the reader.
 */
export function findContentContainer(
  candidates: readonly ImageCandidate[],
  viewportWidth: number,
): ContainerResult | null {
  const counts = new Map<Element, number>();
  const pageCandidates = candidates.filter(
    (candidate) => isLargeCandidate(candidate, viewportWidth) && !isObviousAd(candidate),
  );
  for (const candidate of pageCandidates) {
    const weight = candidate.inPageChrome ? 0.25 : 1;
    for (const ancestor of ancestorsOf(candidate.element)) {
      counts.set(ancestor, (counts.get(ancestor) ?? 0) + weight);
    }
  }
  const scored: Array<{ element: Element; score: number; depth: number }> = [];
  let maxScore = 0;
  for (const [element, count] of counts) {
    const penalty = looksLikeChromeSignature(signatureOf(element)) ? 0.25 : 1;
    const score = count * penalty;
    scored.push({ element, score, depth: ancestorsOf(element).length });
    maxScore = Math.max(maxScore, score);
  }
  // The deepest element that still holds most of the large images, so a few
  // stray images elsewhere (comments, related covers) don't pull the
  // container up to <body>.
  let best: Element | null = null;
  let bestScore = 0;
  let bestDepth = -1;
  for (const entry of scored) {
    if (entry.score < maxScore * DOMINANT_SHARE) continue;
    if (entry.depth > bestDepth || (entry.depth === bestDepth && entry.score > bestScore)) {
      best = entry.element;
      bestScore = entry.score;
      bestDepth = entry.depth;
    }
  }
  if (best === null || bestScore < 2) return null;
  return { element: best, largeCount: Math.round(bestScore) };
}
