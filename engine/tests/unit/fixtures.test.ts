import { Window } from 'happy-dom';
import { describe, expect, it } from 'vitest';
import { analyzePage } from '../../src/analyze';
import { loadFixtures, checkAnalysis } from '../fixture_expectations';

// Runs every fixture through the engine in happy-dom (no layout: sizes come
// from attributes). The same expectations run in Chromium in tests/e2e.

describe('fixtures (happy-dom)', () => {
  for (const fixture of loadFixtures()) {
    it(fixture.name, () => {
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
      const analysis = analyzePage(window.document as unknown as Document, fixture.expected.url);
      checkAnalysis(analysis, fixture.expected, expect);
      void window.happyDOM.close();
    });
  }
});

