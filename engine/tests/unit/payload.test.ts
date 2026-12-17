import { describe, expect, it } from 'vitest';
import type { ChapterExtraction, PageAnalysis } from '../../src/model';
import { fingerprintOf, onlyExtractionChanged, toPageAnalyzedPayload, toWireExtraction, toWireText } from '../../src/live/payload';
import { LIMITS } from '../../src/protocol';

const confidence = { chapter_images: 0.9, chapter_text: 0.02, title_details: 0.03, listing: 0.03, other: 0.02 };

function extraction(urls: string[], overrides: Partial<ChapterExtraction> = {}): ChapterExtraction {
  return {
    pages: urls.map((url, index) => ({ index, url, uncertain: false, sourceSelector: `img:nth-of-type(${index + 1})` })),
    dropped: [],
    pendingCount: 0,
    nav: {},
    ...overrides,
  };
}

function analysis(overrides: Partial<PageAnalysis> = {}): PageAnalysis {
  return {
    url: 'https://read.test/ch-1',
    kind: 'chapter_images',
    confidence,
    signals: ['3 confident pages'],
    extraction: extraction(['https://cdn.test/1.jpg', 'https://cdn.test/2.jpg']),
    timingMs: 4.2,
    ...overrides,
  };
}

describe('toWireExtraction', () => {
  it('keeps pages and leaves out selectors', () => {
    const wire = toWireExtraction(extraction(['https://cdn.test/1.jpg']));
    expect(wire.pages).toEqual([{ index: 0, url: 'https://cdn.test/1.jpg', uncertain: false }]);
    expect(wire.omittedCount).toBe(0);
  });

  it('counts pages whose URL is over the limit instead of sending them', () => {
    const long = 'data:image/png;base64,' + 'A'.repeat(LIMITS.maxUrlLength);
    const wire = toWireExtraction(extraction(['https://cdn.test/1.jpg', long]));
    expect(wire.pages).toHaveLength(1);
    expect(wire.omittedCount).toBe(1);
  });

  it('caps the page list at the protocol maximum', () => {
    const urls = Array.from({ length: LIMITS.maxImages + 5 }, (_, i) => `https://cdn.test/${i}.jpg`);
    const wire = toWireExtraction(extraction(urls));
    expect(wire.pages).toHaveLength(LIMITS.maxImages);
    expect(wire.omittedCount).toBe(5);
  });

  it('flattens navigation links', () => {
    const wire = toWireExtraction(
      extraction([], { nav: { next: { url: 'https://read.test/ch-2', confidence: 0.9 } } }),
    );
    expect(wire.next).toEqual({ url: 'https://read.test/ch-2', confidence: 0.9 });
    expect(wire.prev).toBeUndefined();
  });
});

describe('toPageAnalyzedPayload', () => {
  it('carries kind, confidence, seq and the extraction', () => {
    const payload = toPageAnalyzedPayload(analysis(), 3);
    expect(payload.seq).toBe(3);
    expect(payload.kind).toBe('chapter_images');
    expect(payload.confidence.chapter_images).toBe(0.9);
    expect(payload.extraction?.pages).toHaveLength(2);
  });

  it('caps signals', () => {
    const signals = Array.from({ length: LIMITS.maxSignals + 10 }, (_, i) => `s${i}`);
    expect(toPageAnalyzedPayload(analysis({ signals }), 1).signals).toHaveLength(LIMITS.maxSignals);
  });
});

describe('fingerprintOf', () => {
  it('ignores small confidence jitter and timing', () => {
    const a = analysis();
    const b = analysis({ confidence: { ...confidence, chapter_images: 0.91 }, timingMs: 9 });
    expect(fingerprintOf(a)).toBe(fingerprintOf(b));
  });

  it('changes when a lazy page resolves', () => {
    const a = analysis({ extraction: extraction(['https://cdn.test/1.jpg'], { pendingCount: 1 }) });
    const b = analysis({ extraction: extraction(['https://cdn.test/1.jpg', 'https://cdn.test/2.jpg']) });
    expect(fingerprintOf(a)).not.toBe(fingerprintOf(b));
    expect(onlyExtractionChanged(a, b)).toBe(true);
  });

  it('treats a new kind as a new analysis', () => {
    const a = analysis({ kind: 'listing' });
    const b = analysis();
    expect(onlyExtractionChanged(a, b)).toBe(false);
  });
});

function textAnalysis(overrides: Partial<PageAnalysis>): PageAnalysis {
  const { extraction: _omitted, ...rest } = analysis({ kind: 'chapter_text', ...overrides });
  return rest;
}

describe('toWireText (v9)', () => {
  const text = {
    html: '<p>It was a quiet night.</p>',
    paragraphCount: 1,
    titleName: 'Sword Path',
    chapterLabel: 'Chapter 40',
    chapterNumber: 40,
    nav: {
      next: { url: 'https://read.test/novel/41', confidence: 0.9 },
      prev: { url: 'https://read.test/novel/39', confidence: 0.9 },
    },
  };

  it('sends the chapter text with its name and neighbours', () => {
    const payload = toPageAnalyzedPayload(textAnalysis({ text }), 1);
    expect(payload.textParagraphs).toBe(1);
    expect(payload.text).toEqual({
      html: '<p>It was a quiet night.</p>',
      paragraphs: 1,
      titleName: 'Sword Path',
      chapterLabel: 'Chapter 40',
      chapterNumber: 40,
      next: 'https://read.test/novel/41',
      prev: 'https://read.test/novel/39',
    });
  });

  it('leaves out text over the limit instead of cutting it', () => {
    const long = { ...text, html: `<p>${'a'.repeat(LIMITS.maxTextHtmlLength)}</p>` };
    const wire = toWireText(long);
    expect(wire.html).toBeUndefined();
    expect(wire.tooLong).toBe(true);
  });

  it('resends when the text changes', () => {
    const before = fingerprintOf(textAnalysis({ text }));
    const after = fingerprintOf(
      textAnalysis({ text: { ...text, html: `${text.html}<p>More.</p>` } }),
    );
    expect(after).not.toBe(before);
  });
});
