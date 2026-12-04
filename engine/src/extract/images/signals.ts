/** Keyword and size signals for telling pages from ads and junk (pure). */

const AD_SIGNATURE =
  /(?:^|[\s_-])(?:ads?|advert\w*|adsbygoogle|adslot|ad-?unit|banner\w*|sponsor\w*|promo\w*|dfp|gpt)(?:$|[\s_-])/;

/** Matches ids/classes like `ad-slot`, `top_ad`, `adsbygoogle`, `banner`. */
export function looksLikeAdSignature(signature: string): boolean {
  return AD_SIGNATURE.test(signature);
}

const CHROME_SIGNATURE =
  /(?:^|[\s_-])(?:header|footer|navbar|nav|menu|sidebar|aside|comments?|disqus|related|recommend\w*|popular|trending|avatar|logo|breadcrumbs?|share|social)(?:$|[\s_-])/;

/** Page chrome (header, nav, comments, sidebars) that never holds chapter pages. */
export function looksLikeChromeSignature(signature: string): boolean {
  return CHROME_SIGNATURE.test(signature) || /^(?:header|footer|nav|aside)\b/.test(signature);
}

const JUNK_IMAGE = /(?:^|[/_.-])(?:logo|icon|favicon|avatar|emoji|sprite|badge|button|btn|arrow|star|rating|flag)s?(?:[/_.-]|\d|$)/i;

/** Logos, icons, avatars and other UI images, judged by URL or alt text. */
export function looksLikeJunkImage(url: string, alt: string): boolean {
  return JUNK_IMAGE.test(url) || /^(?:logo|icon|avatar)\b/i.test(alt.trim());
}

const AD_SITES = new Set([
  'doubleclick.net',
  'googlesyndication.com',
  'googleadservices.com',
  'adnxs.com',
  'taboola.com',
  'outbrain.com',
  'amazon-adsystem.com',
  'criteo.com',
  'criteo.net',
  'pubmatic.com',
  'rubiconproject.com',
  'exoclick.com',
  'juicyads.com',
  'mgid.com',
  'propellerads.com',
  'popads.net',
  'adsterra.com',
  'trafficjunky.net',
  'revcontent.com',
  'adform.net',
]);

/** Built-in fallback list; the full filter lists arrive with ad blocking (M5). */
export function isAdSite(site: string): boolean {
  return AD_SITES.has(site);
}

/** Standard IAB ad sizes (width x height). */
const AD_SIZES = new Set([
  '300x250', '728x90', '320x50', '320x100', '336x280', '160x600', '300x600',
  '970x250', '970x90', '468x60', '234x60', '120x600', '250x250', '200x200', '300x50', '300x100',
]);

export function isStandardAdSize(width: number, height: number): boolean {
  return AD_SIZES.has(`${Math.round(width)}x${Math.round(height)}`);
}
