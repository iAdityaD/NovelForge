import { expect, test } from '@playwright/test';
import { join } from 'node:path';
import type { PageAnalysis } from '../../src/model';
import { checkAnalysis, loadFixtures } from '../fixture_expectations';
import { pngFor, sizesFromHtml } from './images';

// Runs every analysis fixture in real Chromium, with real layout. All image
// requests get the same 800x1200 placeholder PNG; sizes on the page come
// from the fixture's own attributes and styles.

const bundlePath = join(import.meta.dirname, '..', '..', 'dist', 'engine.test.js');

for (const fixture of loadFixtures()) {
  test(`analysis: ${fixture.name}`, async ({ page }) => {
    const sizes = sizesFromHtml(fixture.html);
    await page.route('**/*', async (route) => {
      const request = route.request();
      if (request.isNavigationRequest()) {
        await route.fulfill({ contentType: 'text/html; charset=utf-8', body: fixture.html });
      } else if (request.resourceType() === 'image') {
        const size = sizes.get(request.url()) ?? { width: 800, height: 1200 };
        await route.fulfill({ contentType: 'image/png', body: pngFor(size.width, size.height) });
      } else {
        await route.abort();
      }
    });
    await page.goto(fixture.expected.url);
    await page.addScriptTag({ path: bundlePath });
    const analysis = (await page.evaluate(
      () => (window as unknown as { __nfTestAnalyze: () => unknown }).__nfTestAnalyze(),
    )) as PageAnalysis;
    checkAnalysis(analysis, fixture.expected, expect);
    test.info().annotations.push({ type: 'analysis ms', description: String(analysis.timingMs) });
    console.log(`${fixture.name}: ${analysis.timingMs} ms`);
  });
}
