/** Small URL helpers that never throw. */

export function toAbsoluteUrl(value: string, base: string): string | null {
  const trimmed = value.trim();
  if (trimmed === '') return null;
  try {
    return new URL(trimmed, base).href;
  } catch {
    return null;
  }
}

export function hostOf(url: string): string {
  try {
    return new URL(url).hostname.toLowerCase();
  } catch {
    return '';
  }
}

/**
 * Rough registrable domain (last two labels, three for common second-level
 * country domains like co.uk). Good enough to tell same-site from external.
 */
export function siteOf(url: string): string {
  const host = hostOf(url);
  const labels = host.split('.');
  if (labels.length <= 2) return host;
  const secondLevel = labels[labels.length - 2] ?? '';
  const take = /^(co|com|net|org|gov|edu|ac)$/.test(secondLevel) && (labels.at(-1)?.length ?? 0) === 2 ? 3 : 2;
  return labels.slice(-take).join('.');
}

/** Directory part of the path: https://cdn.x/a/b/001.jpg → cdn.x/a/b/ */
export function pathPrefixOf(url: string): string {
  try {
    const parsed = new URL(url);
    const path = parsed.pathname;
    return parsed.hostname + path.slice(0, path.lastIndexOf('/') + 1);
  } catch {
    return '';
  }
}

export function fileNameOf(url: string): string {
  try {
    const path = new URL(url).pathname;
    return decodeURIComponent(path.slice(path.lastIndexOf('/') + 1));
  } catch {
    return '';
  }
}

/** URL without query and hash, used to spot resized duplicates. */
export function withoutQuery(url: string): string {
  try {
    const parsed = new URL(url);
    return parsed.origin + parsed.pathname;
  } catch {
    return url;
  }
}

/** Last number in a file name without its extension: p_012.webp → 12. */
export function fileNumberOf(url: string): number | null {
  const name = fileNameOf(url).replace(/\.[a-z0-9]{2,5}$/i, '');
  const matches = name.match(/\d+/g);
  const last = matches?.at(-1);
  return last === undefined ? null : Number(last);
}

/** URL without the #fragment, to compare "same page" links. */
export function withoutHash(url: string): string {
  const index = url.indexOf('#');
  return index < 0 ? url : url.slice(0, index);
}
