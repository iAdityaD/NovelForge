/**
 * Picks the real image URL from an element's attributes (ENGINE.md 3.2).
 * Pure: takes a plain attribute map so it can be unit-tested.
 */

const LAZY_ATTRIBUTES = [
  'data-src',
  'data-original',
  'data-lazy-src',
  'data-url',
  'data-lazy',
  'data-echo',
  'data-cfsrc',
] as const;

const LAZY_SRCSET_ATTRIBUTES = ['data-srcset', 'data-lazy-srcset'] as const;

const IMAGE_URL = /\.(?:jpe?g|png|gif|webp|avif|bmp)(?:[?#].*)?$/i;

/** Placeholder sources: data: GIFs, blank pixels, loading spinners. */
export function isPlaceholderUrl(url: string): boolean {
  if (/^data:image\/(?:gif|png|svg)/i.test(url)) return url.length < 2000;
  if (url.startsWith('data:')) return true;
  return /(?:^|[/_-])(?:blank|spacer|pixel|loading|loader|spinner|lazy|placeholder|transparent)[^/]*\.(?:gif|png|svg|webp)/i.test(
    url,
  );
}

export interface SrcsetCandidate {
  readonly url: string;
  readonly width: number;
  readonly density: number;
}

/** Parses `srcset`; descriptors without a unit count as 1x. */
export function parseSrcset(srcset: string): SrcsetCandidate[] {
  const candidates: SrcsetCandidate[] = [];
  for (const part of srcset.split(/,\s+(?=\S)/)) {
    const [url, descriptor = ''] = part.trim().split(/\s+/);
    if (!url) continue;
    const width = /^(\d+)w$/.exec(descriptor);
    const density = /^(\d+(?:\.\d+)?)x$/.exec(descriptor);
    candidates.push({
      url,
      width: width ? Number(width[1]) : 0,
      density: density ? Number(density[1]) : 1,
    });
  }
  return candidates;
}

/** Largest candidate in a srcset. */
export function bestSrcsetUrl(srcset: string): string | null {
  const candidates = parseSrcset(srcset);
  if (candidates.length === 0) return null;
  const best = candidates.reduce((a, b) =>
    b.width > a.width || (b.width === a.width && b.density > a.density) ? b : a,
  );
  return best.url;
}

export interface ResolvedSource {
  /** Raw (possibly relative) URL, or null if only placeholders were found. */
  readonly url: string | null;
  /** True when the element only has a placeholder so far (lazy loading). */
  readonly pending: boolean;
}

/**
 * Order of preference (ENGINE.md 3.2, adjusted for lazy loaders):
 * 1. lazy data-* attributes, because `src`/`currentSrc` is often still the
 *    placeholder the lazy loader will replace;
 * 2. the widest srcset candidate (readers want the largest image);
 * 3. currentSrc; 4. any other data-* attribute that looks like an image URL;
 * 5. src.
 */
export function resolveImageSource(
  attributes: ReadonlyMap<string, string>,
  currentSrc: string,
): ResolvedSource {
  const usable = (value: string | undefined | null): value is string =>
    typeof value === 'string' && value.trim() !== '' && !isPlaceholderUrl(value.trim());

  for (const name of LAZY_ATTRIBUTES) {
    const value = attributes.get(name);
    if (usable(value)) return { url: value.trim(), pending: false };
  }
  for (const name of [...LAZY_SRCSET_ATTRIBUTES, 'srcset']) {
    const value = attributes.get(name);
    const best = value ? bestSrcsetUrl(value) : null;
    if (usable(best)) return { url: best, pending: false };
  }
  if (usable(currentSrc)) return { url: currentSrc.trim(), pending: false };
  for (const [name, value] of attributes) {
    if (name.startsWith('data-') && IMAGE_URL.test(value.trim()) && usable(value)) {
      return { url: value.trim(), pending: false };
    }
  }
  const src = attributes.get('src');
  if (usable(src)) return { url: src.trim(), pending: false };
  return { url: null, pending: true };
}
