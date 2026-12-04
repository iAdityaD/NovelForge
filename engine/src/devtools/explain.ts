/** Pure explanation of each image for the developer overlay. */

import type { ImageCandidate } from '../dom/image_candidates';
import type { DropReason, PageAnalysis } from '../model';

export type ImageStatus = 'page' | 'uncertain' | 'dropped' | 'pending' | 'outside';

export interface ImageExplanation {
  readonly status: ImageStatus;
  readonly label: string;
}

const DROP_LABELS: Readonly<Record<DropReason, string>> = {
  ad_container: 'dropped: inside an ad slot',
  ad_host: 'dropped: ad network image',
  ad_size: 'dropped: standard ad size',
  external_link: 'dropped: links to another site',
  tiny: 'dropped: too small',
  placeholder: 'dropped: placeholder',
  duplicate: 'dropped: duplicate',
};

export function explainImages(
  candidates: readonly ImageCandidate[],
  analysis: PageAnalysis,
  container: Element | null,
): ImageExplanation[] {
  const extraction = analysis.extraction;
  const pages = new Map(extraction?.pages.map((page) => [page.url, page]) ?? []);
  const dropped = new Map(extraction?.dropped.map((image) => [image.url, image.reason]) ?? []);

  return candidates.map((candidate): ImageExplanation => {
    const inside = container !== null && container.contains(candidate.element);
    if (candidate.url !== null) {
      const page = pages.get(candidate.url);
      if (page !== undefined) {
        return page.uncertain
          ? { status: 'uncertain', label: `page ${page.index + 1} (kept, uncertain)` }
          : { status: 'page', label: `page ${page.index + 1}` };
      }
      const reason = dropped.get(candidate.url);
      if (reason !== undefined) return { status: 'dropped', label: DROP_LABELS[reason] };
    }
    if (!inside) return { status: 'outside', label: 'outside the chapter area' };
    if (candidate.kind === 'canvas') return { status: 'outside', label: 'canvas (not readable)' };
    return { status: 'pending', label: 'waiting for the real image URL' };
  });
}
