import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { Window } from 'happy-dom';
import { describe, expect, it } from 'vitest';
import { analyzePage } from '../../src/analyze';
import { toPageAnalyzedPayload, toWireChapters, toWireExtraction } from '../../src/live/payload';
import { createMessage } from '../../src/protocol';
import type { SiteRule } from '../../src/rules/site_rule';
import { loadFixtures } from '../fixture_expectations';

// Real engine messages saved to engine/contract/. The app's tests parse the
// same files (app/test/engine_host/contract_test.dart), so both sides of the
// bridge are checked against one example. Regenerate with
// UPDATE_CONTRACT=1 npx vitest run tests/unit/contract.test.ts

const contractDir = join(import.meta.dirname, '..', '..', 'contract');
const nonce = 'contract-nonce-0123456789';

function analyse(name: string, rule: SiteRule | null = null) {
  const fixture = loadFixtures().find((entry) => entry.name === name);
  if (!fixture) throw new Error(`missing fixture ${name}`);
  const window = new Window({
    url: fixture.expected.url,
    settings: {
      disableJavaScriptFileLoading: true,
      disableCSSFileLoading: true,
      disableIframePageLoading: true,
      navigation: { disableMainFrameNavigation: true },
    },
  });
  window.document.write(fixture.html);
  const analysis = analyzePage(window.document as unknown as Document, fixture.expected.url, () => 0, rule);
  void window.happyDOM.close();
  return analysis;
}

function check(file: string, message: unknown): void {
  const path = join(contractDir, file);
  const json = `${JSON.stringify(message, null, 2)}\n`;
  if (process.env['UPDATE_CONTRACT'] === '1' || !existsSync(path)) writeFileSync(path, json);
  expect(json).toBe(readFileSync(path, 'utf8'));
}

describe('bridge contract samples', () => {
  it('PAGE_ANALYZED for a chapter with ads between pages', () => {
    const analysis = analyse('ads-between-pages');
    check('page_analyzed.json', createMessage('PAGE_ANALYZED', nonce, toPageAnalyzedPayload(analysis, 1)));
  });

  it('EXTRACTION_UPDATED for a lazy chapter', () => {
    const analysis = analyse('lazy-data-src');
    expect(analysis.extraction).toBeDefined();
    check(
      'extraction_updated.json',
      createMessage('EXTRACTION_UPDATED', nonce, {
        url: analysis.url,
        seq: 2,
        extraction: toWireExtraction(analysis.extraction!),
        timingMs: 0,
      }),
    );
  });

  it('PAGE_ANALYZED for a title page', () => {
    const analysis = analyse('title-details-sidebar');
    expect(analysis.title).toBeDefined();
    check('title_analyzed.json', createMessage('PAGE_ANALYZED', nonce, toPageAnalyzedPayload(analysis, 1)));
  });

  it('PAGE_ANALYZED for a chapter split over pages (v4)', () => {
    const analysis = analyse('chapter-split-pages');
    expect(analysis.extraction?.pagination).toBeDefined();
    check('split_chapter_analyzed.json', createMessage('PAGE_ANALYZED', nonce, toPageAnalyzedPayload(analysis, 1)));
  });

  it('PAGE_ANALYZED for a text chapter with reader-mode text (v9)', () => {
    const analysis = analyse('text-chapter');
    expect(analysis.text).toBeDefined();
    check('text_analyzed.json', createMessage('PAGE_ANALYZED', nonce, toPageAnalyzedPayload(analysis, 1)));
  });

  it('PAGE_ANALYZED for a chapter with buttons only (v4)', () => {
    const analysis = analyse('nav-buttons-only');
    check('button_nav_analyzed.json', createMessage('PAGE_ANALYZED', nonce, toPageAnalyzedPayload(analysis, 1)));
  });

  it('PAGE_ANALYZED for a series with chapter list pages (v4)', () => {
    const analysis = analyse('title-details-paged');
    check('paged_title_analyzed.json', createMessage('PAGE_ANALYZED', nonce, toPageAnalyzedPayload(analysis, 1)));
  });

  it('PAGE_ANALYZED with a site rule applied (v5)', () => {
    const analysis = analyse('ads-between-pages', { content: '#reader' });
    expect(analysis.rule).toBe('applied');
    check('rule_analyzed.json', createMessage('PAGE_ANALYZED', nonce, toPageAnalyzedPayload(analysis, 1)));
  });

  it('PICKER_RESULT for the content step (v5)', () => {
    check(
      'picker_result.json',
      createMessage('PICKER_RESULT', nonce, {
        step: 'content',
        selector: '#reader',
        imageCount: 12,
        label: 'div#reader',
      }),
    );
  });

  it('PICKER_RESULT for the next step (v5)', () => {
    check(
      'picker_next_result.json',
      createMessage('PICKER_RESULT', nonce, {
        step: 'next',
        selector: 'a.next',
        imageCount: 0,
        label: 'Next',
        href: 'https://example.test/series/ch-2',
      }),
    );
  });

  it('PAGE_ANALYZED for a series with list page buttons (v6)', () => {
    const analysis = analyse('title-details-button-pager');
    expect(analysis.title?.pager).toEqual({ count: 3, current: 2 });
    check('pager_title_analyzed.json', createMessage('PAGE_ANALYZED', nonce, toPageAnalyzedPayload(analysis, 1)));
  });

  it('CHAPTER_LIST after pressing through the list pages (v6)', () => {
    check(
      'chapter_list.json',
      createMessage('CHAPTER_LIST', nonce, {
        url: 'https://mangasite.test/manga/hero',
        chapters: toWireChapters([
          { url: 'https://mangasite.test/read/hero/en/chapter-2', label: 'Chapter 2', number: 2 },
          { url: 'https://mangasite.test/read/hero/en/chapter-1', label: 'Chapter 1', number: 1 },
        ]),
        complete: true,
      }),
    );
  });
});
