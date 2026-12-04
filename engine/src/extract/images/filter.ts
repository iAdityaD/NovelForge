/**
 * Separates chapter pages from ads and junk without losing pages
 * (ENGINE.md 3.3). Pure: works on plain facts about each candidate.
 *
 * Rules:
 * - Build a profile of the dominant sequence (median width, host, path).
 * - Drop only on strong evidence: ad container, ad host, standard ad size
 *   that the pages don't share, or a link to another site; or tiny/UI
 *   images; or duplicates.
 * - Anything that fits the profile is kept, wherever it sits.
 * - Weak evidence either way: keep and mark uncertain.
 */

import type { DropReason } from '../../model';
import { isAdSite, isStandardAdSize, looksLikeJunkImage } from './signals';
import { fileNumberOf, hostOf, pathPrefixOf, siteOf, withoutQuery } from '../../util/url';

export interface CandidateFacts {
  readonly url: string;
  readonly width: number;
  readonly height: number;
  readonly alt: string;
  readonly inAdContainer: boolean;
  /** Link around the image points to another site. */
  readonly linksElsewhere: boolean;
}

export type Decision =
  | { readonly keep: true; readonly uncertain: boolean }
  | { readonly keep: false; readonly reason: DropReason };

export interface SequenceProfile {
  readonly medianWidth: number;
  readonly host: string;
  readonly pathPrefix: string;
}

const WIDTH_TOLERANCE = 0.15;

function median(values: number[]): number {
  if (values.length === 0) return 0;
  const sorted = [...values].sort((a, b) => a - b);
  const middle = Math.floor(sorted.length / 2);
  return sorted.length % 2 === 1
    ? (sorted[middle] ?? 0)
    : ((sorted[middle - 1] ?? 0) + (sorted[middle] ?? 0)) / 2;
}

function mostCommon(values: string[]): string {
  const counts = new Map<string, number>();
  let best = '';
  let bestCount = 0;
  for (const value of values) {
    const count = (counts.get(value) ?? 0) + 1;
    counts.set(value, count);
    if (count > bestCount) {
      best = value;
      bestCount = count;
    }
  }
  return best;
}

export function isTiny(facts: CandidateFacts): boolean {
  const smallWidth = facts.width > 0 && facts.width < 120;
  const smallHeight = facts.height > 0 && facts.height < 120;
  return (smallWidth && smallHeight) || (smallWidth && facts.height === 0) || (facts.width === 0 && smallHeight);
}

function strongAdReason(facts: CandidateFacts, profile: SequenceProfile): DropReason | null {
  if (facts.inAdContainer) return 'ad_container';
  if (isAdSite(siteOf(facts.url))) return 'ad_host';
  if (facts.linksElsewhere) return 'external_link';
  if (isStandardAdSize(facts.width, facts.height)) {
    const sharesWidth =
      profile.medianWidth > 0 && Math.abs(facts.width - profile.medianWidth) / profile.medianWidth <= 0.02;
    if (!sharesWidth) return 'ad_size';
  }
  return null;
}

/** Profile of the dominant sequence, ignoring obvious ads and UI images. */
export function buildProfile(candidates: readonly CandidateFacts[]): SequenceProfile {
  const core = candidates.filter(
    (facts) =>
      !facts.inAdContainer &&
      !facts.linksElsewhere &&
      !isAdSite(siteOf(facts.url)) &&
      !isTiny(facts) &&
      !looksLikeJunkImage(facts.url, facts.alt),
  );
  const pool = core.length > 0 ? core : candidates;
  return {
    medianWidth: median(pool.map((facts) => facts.width).filter((width) => width > 0)),
    host: mostCommon(pool.map((facts) => hostOf(facts.url))),
    pathPrefix: mostCommon(pool.map((facts) => pathPrefixOf(facts.url))),
  };
}

/** Whether a set of file numbers looks like page numbering (mostly +1 steps). */
export function looksLikeNumbering(numbers: readonly (number | null)[]): boolean {
  const known = numbers.filter((value): value is number => value !== null);
  if (known.length < 3) return false;
  const sorted = [...new Set(known)].sort((a, b) => a - b);
  let steps = 0;
  for (let i = 1; i < sorted.length; i++) if ((sorted[i] ?? 0) - (sorted[i - 1] ?? 0) === 1) steps++;
  return steps >= (sorted.length - 1) * 0.7;
}

/** Decides keep/drop for every candidate, in order. */
export function classifyCandidates(candidates: readonly CandidateFacts[]): Decision[] {
  const profile = buildProfile(candidates);
  const numbers = candidates.map((facts) => (pathPrefixOf(facts.url) === profile.pathPrefix ? fileNumberOf(facts.url) : null));
  const numbering = looksLikeNumbering(numbers);
  const range = numbers.filter((value): value is number => value !== null);
  const minNumber = Math.min(...range);
  const maxNumber = Math.max(...range);
  const seen = new Set<string>();

  return candidates.map((facts) => {
    const key = withoutQuery(facts.url);
    if (seen.has(key)) return { keep: false, reason: 'duplicate' };
    seen.add(key);

    const samePrefix = pathPrefixOf(facts.url) === profile.pathPrefix && profile.pathPrefix !== '';
    const sameHost = hostOf(facts.url) === profile.host;
    const widthFits =
      profile.medianWidth > 0 &&
      facts.width > 0 &&
      Math.abs(facts.width - profile.medianWidth) / profile.medianWidth <= WIDTH_TOLERANCE;
    const fileNumber = fileNumberOf(facts.url);
    const numberFits = numbering && samePrefix && fileNumber !== null && fileNumber >= minNumber - 1 && fileNumber <= maxNumber + 1;

    const adReason = strongAdReason(facts, profile);
    if (adReason !== null) {
      // An "ad" served from the pages' own folder is more likely a page.
      return samePrefix && (widthFits || numberFits) ? { keep: true, uncertain: true } : { keep: false, reason: adReason };
    }
    if (isTiny(facts) || (looksLikeJunkImage(facts.url, facts.alt) && !samePrefix)) {
      return { keep: false, reason: 'tiny' };
    }
    if (numberFits || (samePrefix && (widthFits || facts.width === 0)) || (widthFits && sameHost)) {
      return { keep: true, uncertain: false };
    }
    return { keep: true, uncertain: true };
  });
}
