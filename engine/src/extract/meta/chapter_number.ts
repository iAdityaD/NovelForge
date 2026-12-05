/** Parses chapter numbers from labels, titles and URLs. */

const LABEL_PATTERNS: readonly RegExp[] = [
  // Row labels that start with the number: "#390 - Page 390", "C157 - Title".
  /^\s*(?:#|c)\s*(\d+(?:\.\d+)?)\b/i,
  /\b(?:chapter|chap|ch|episode|ep|cap[ií]tulo|cap)\.?\s*[-#:]?\s*(\d+(?:\.\d+)?)/i,
  /第\s*(\d+(?:\.\d+)?)\s*[話话章回]/,
  /(\d+(?:\.\d+)?)\s*화/,
];

/** Number from a label like "Chapter 10.5", "Ch. 10 Part 2", "第10話", "10화". */
export function parseChapterNumber(text: string): number | null {
  for (const pattern of LABEL_PATTERNS) {
    const match = pattern.exec(text);
    if (match?.[1] !== undefined) return Number(match[1]);
  }
  return null;
}

/** The short chapter label as written, e.g. "Chapter 10.5" or "Episode 3". */
export function extractChapterLabel(text: string): string | null {
  const match =
    /\b(chapter|chap|ch|episode|ep)\.?\s*[-#:]?\s*(\d+(?:\.\d+)?)(?:\s*(?:part|pt)\.?\s*(\d+))?/i.exec(text);
  if (match) {
    const word = (match[1] ?? '').toLowerCase();
    const name = word.startsWith('ep') ? 'Episode' : 'Chapter';
    return match[3] ? `${name} ${match[2]} Part ${match[3]}` : `${name} ${match[2]}`;
  }
  const leading = /^\s*(?:#|c)\s*(\d+(?:\.\d+)?)\b/i.exec(text);
  if (leading) return `Chapter ${leading[1]}`;
  const japanese = /第\s*(\d+(?:\.\d+)?)\s*[話话章回]/.exec(text);
  if (japanese) return japanese[0];
  const korean = /(\d+(?:\.\d+)?)\s*화/.exec(text);
  return korean ? korean[0] : null;
}

/** Chapter number from a URL path: /read/solo/chapter-110 → 110. */
export function parseChapterNumberFromUrl(url: string): number | null {
  let path: string;
  try {
    path = decodeURIComponent(new URL(url).pathname);
  } catch {
    return null;
  }
  // "chapter-10-5" is 10.5, but "chapter-157-157-title" is 157.
  const labelled = /(?:chapter|chap|ch|episode|ep|c)[-_/.]?(\d+(?:\.\d+|-\d(?!\d))?)(?=\D*$|[/?#-])/i.exec(path);
  if (labelled?.[1] !== undefined) return Number(labelled[1].replace('-', '.'));
  const trailing = /\/(\d+(?:\.\d+)?)\/?$/.exec(path);
  return trailing?.[1] !== undefined ? Number(trailing[1]) : null;
}
