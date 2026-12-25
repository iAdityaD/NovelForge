import { expect, test } from '@playwright/test';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { SERIES_PAGES } from '../series_pages';

// The web simulation bundle in real Chromium: page and list replies served
// for the site's own address, requests made by the page itself.
const bundle = readFileSync(join(import.meta.dirname, '..', '..', 'dist', 'engine.sim.js'), 'utf8');

interface SimulatedSeries {
  readonly listing: { readonly layoutId: string; readonly title: string };
  readonly full: { readonly chapters: { readonly number: number }[]; readonly incomplete: boolean };
}

for (const series of SERIES_PAGES) {
  test(`series: ${series.layout} (${new URL(series.url).host})`, async ({ page }) => {
    await page.route('**/*', async (route) => {
      const url = new URL(route.request().url());
      const reply = route.request().isNavigationRequest() ? series.html : series.replies?.[url.pathname + url.search];
      if (reply === undefined) return route.fulfill({ status: 404 });
      return route.fulfill({ contentType: 'text/html; charset=utf-8', body: reply });
    });
    await page.addInitScript(bundle);
    await page.goto(series.url);
    const result = await page.evaluate(() =>
      (globalThis as unknown as Record<string, (all: boolean) => Promise<SimulatedSeries>>)['__nfSeries']!(true),
    );
    expect(result.listing).toMatchObject({ layoutId: series.layout, title: 'Solo Hero' });
    expect(result.full.chapters.map((chapter) => chapter.number)).toEqual(series.numbers);
    expect(result.full.incomplete).toBe(false);
  });
}
