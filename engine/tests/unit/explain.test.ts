import { describe, expect, it } from 'vitest';
import { collectImageCandidates } from '../../src/dom/image_candidates';
import { explainImages } from '../../src/devtools/explain';
import type { PageAnalysis } from '../../src/model';

describe('explainImages', () => {
  it('labels every image as a page, a drop, pending or outside', () => {
    document.body.innerHTML = `
      <img id="logo" src="https://read.test/logo.png" width="120" height="40">
      <div id="reader">
        <img src="https://cdn.test/1.jpg" width="800" height="1200">
        <img src="https://cdn.test/2.jpg" width="800" height="1200">
        <img src="https://ads.test/banner.gif" width="300" height="250">
        <img data-src="" src="data:image/gif;base64,R0lGOD" width="800" height="1200">
      </div>`;
    const reader = document.getElementById('reader');
    const analysis: PageAnalysis = {
      url: 'https://read.test/ch-1',
      kind: 'chapter_images',
      confidence: { chapter_images: 0.9, chapter_text: 0.025, title_details: 0.025, listing: 0.025, other: 0.025 },
      signals: [],
      extraction: {
        pages: [
          { index: 0, url: 'https://cdn.test/1.jpg', uncertain: false, sourceSelector: '' },
          { index: 1, url: 'https://cdn.test/2.jpg', uncertain: true, sourceSelector: '' },
        ],
        dropped: [{ url: 'https://ads.test/banner.gif', reason: 'ad_size' }],
        pendingCount: 1,
        nav: {},
      },
      timingMs: 1,
    };

    const labels = explainImages(collectImageCandidates(document), analysis, reader).map((entry) => entry.label);

    expect(labels).toEqual([
      'outside the chapter area',
      'page 1',
      'page 2 (kept, uncertain)',
      'dropped: standard ad size',
      'waiting for the real image URL',
    ]);
  });
});
