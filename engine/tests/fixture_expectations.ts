/** Shared fixture loading and checks for the unit and e2e fixture runners. */

import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import type { PageAnalysis, PageKind } from '../src/model';

export interface FixtureExpectation {
  readonly description?: string;
  readonly url: string;
  readonly kind: PageKind;
  /** Exact ordered page URLs (kept + uncertain). */
  readonly pages?: readonly string[];
  /** URLs that must be dropped. */
  readonly mustDrop?: readonly string[];
  /** URLs that must be kept but marked uncertain. */
  readonly uncertain?: readonly string[];
  /** null: the page is the newest chapter, so no next link and no next button. */
  readonly next?: string | null;
  readonly prev?: string | null;
  readonly chapterList?: string;
  readonly titleName?: string;
  readonly chapterLabel?: string;
  readonly chapterNumber?: number;
  readonly pendingCount?: number;
  readonly unsupported?: 'canvas';
  readonly minParagraphs?: number;
  /** v9: the text chapter's next/previous links for reader mode. */
  readonly textNext?: string;
  readonly textPrev?: string;
  /** The page has next / previous chapter buttons but no links. */
  readonly nextClick?: boolean;
  readonly prevClick?: boolean;
  /** Split chapters: every part URL in order, and the 1-based current part. */
  readonly parts?: readonly string[];
  readonly partCurrent?: number;
  /** Title pages: series name, cover URL, chapter count and newest chapter. */
  readonly title?: {
    readonly name: string;
    readonly coverUrl?: string;
    readonly chapterCount: number;
    readonly newestChapter?: string;
    readonly listPages?: readonly string[];
    readonly pager?: { readonly count: number; readonly current: number };
    readonly tags?: readonly string[];
  };
  /** Legacy smoke fixtures: expected bridge messages. */
  readonly messages?: ReadonlyArray<{ readonly type: string }>;
}

export interface Fixture {
  readonly name: string;
  readonly html: string;
  readonly expected: FixtureExpectation;
}

export const fixturesDir = join(import.meta.dirname, '..', 'fixtures');

/** Every fixture folder that has an analysis expectation (a `kind`). */
export function loadFixtures(): Fixture[] {
  return readdirSync(fixturesDir, { withFileTypes: true })
    .filter((entry) => entry.isDirectory())
    .map((entry) => ({
      name: entry.name,
      html: readFileSync(join(fixturesDir, entry.name, 'page.html'), 'utf8'),
      expected: JSON.parse(readFileSync(join(fixturesDir, entry.name, 'expected.json'), 'utf8')) as FixtureExpectation,
    }))
    .filter((fixture) => fixture.expected.kind !== undefined);
}

type Expect = (value: unknown, message?: string) => {
  toBe(expected: unknown): void;
  toEqual(expected: unknown): void;
  toContain(expected: unknown): void;
  toBeUndefined(): void;
  toBeGreaterThanOrEqual(expected: number): void;
  not: { toContain(expected: unknown): void };
};

export function checkAnalysis(analysis: PageAnalysis, expected: FixtureExpectation, expect: Expect): void {
  expect(analysis.kind, `kind (confidence ${JSON.stringify(analysis.confidence)})`).toBe(expected.kind);
  const extraction = analysis.extraction;

  if (expected.pages !== undefined) {
    const pages = extraction?.pages.map((page) => page.url) ?? [];
    expect(pages, 'pages in order').toEqual(expected.pages);
  }
  for (const url of expected.mustDrop ?? []) {
    expect(extraction?.dropped.map((item) => item.url) ?? [], `dropped ${url}`).toContain(url);
  }
  for (const url of expected.uncertain ?? []) {
    const page = extraction?.pages.find((item) => item.url === url);
    expect(page?.uncertain, `uncertain ${url}`).toBe(true);
  }
  const nav = extraction?.nav;
  if (expected.next !== undefined) expect(nav?.next?.url ?? null, 'next').toBe(expected.next);
  if (expected.prev !== undefined) expect(nav?.prev?.url ?? null, 'prev').toBe(expected.prev);
  if (expected.next === null) expect(nav?.nextClick ?? false, 'no next button').toBe(false);
  if (expected.prev === null) expect(nav?.prevClick ?? false, 'no prev button').toBe(false);
  if (expected.chapterList !== undefined) expect(nav?.chapterList?.url, 'chapter list').toBe(expected.chapterList);
  if (expected.titleName !== undefined) expect(extraction?.titleName, 'title').toBe(expected.titleName);
  if (expected.chapterLabel !== undefined) expect(extraction?.chapterLabel, 'chapter label').toBe(expected.chapterLabel);
  if (expected.chapterNumber !== undefined) expect(extraction?.chapterNumber, 'chapter number').toBe(expected.chapterNumber);
  if (expected.pendingCount !== undefined) expect(extraction?.pendingCount, 'pending').toBe(expected.pendingCount);
  if (expected.unsupported !== undefined) expect(extraction?.unsupportedReason, 'unsupported').toBe(expected.unsupported);
  if (expected.title !== undefined) {
    expect(analysis.title?.name, 'title name').toBe(expected.title.name);
    expect(analysis.title?.coverUrl, 'cover').toBe(expected.title.coverUrl);
    expect(analysis.title?.chapters.length, 'chapter count').toBe(expected.title.chapterCount);
    if (expected.title.newestChapter !== undefined) {
      expect(analysis.title?.chapters[0]?.url, 'newest chapter').toBe(expected.title.newestChapter);
    }
  }
  if (expected.nextClick !== undefined) expect(nav?.nextClick ?? false, 'next button').toBe(expected.nextClick);
  if (expected.prevClick !== undefined) expect(nav?.prevClick ?? false, 'prev button').toBe(expected.prevClick);
  if (expected.parts !== undefined) {
    expect(extraction?.pagination?.urls, 'parts').toEqual(expected.parts);
    expect(extraction?.pagination?.current, 'current part').toBe(expected.partCurrent);
  } else if (expected.kind === 'chapter_images') {
    expect(extraction?.pagination, 'no parts').toBeUndefined();
  }
  if (expected.title !== undefined) {
    expect(analysis.title?.tags ?? [], 'tags').toEqual(expected.title.tags ?? []);
  }
  if (expected.title !== undefined) {
    expect(analysis.title?.pager, 'pager').toEqual(expected.title.pager);
  }
  if (expected.title?.listPages !== undefined) {
    expect(analysis.title?.listPages, 'list pages').toEqual(expected.title.listPages);
  } else if (expected.title !== undefined) {
    expect(analysis.title?.listPages, 'no list pages').toBeUndefined();
  }
  if (expected.minParagraphs !== undefined) {
    expect(analysis.text?.paragraphCount ?? 0, 'paragraphs').toBeGreaterThanOrEqual(expected.minParagraphs);
    // Reader mode (v9) gets the text itself, sanitized.
    expect(analysis.text?.html ?? '', 'text html').toContain('<p>');
    expect(analysis.text?.html ?? '', 'no scripts').not.toContain('<script');
  }
  if (expected.textNext !== undefined) {
    expect(analysis.text?.nav?.next?.url, 'text next').toBe(expected.textNext);
  }
  if (expected.textPrev !== undefined) {
    expect(analysis.text?.nav?.prev?.url, 'text prev').toBe(expected.textPrev);
  }
}
