import { expect, test, type Page } from '@playwright/test';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import type { PageAnalyzedPayload, WireExtraction } from '../../src/protocol';
import { loadFixtures } from '../fixture_expectations';
import { pngFor, sizesFromHtml } from './images';

// The shipped bundle (dist/engine.js) injected at document start, as the app
// does, with a stand-in for flutter_inappwebview's handler. Checks the live
// messages, not a one-off analysis.

const bundle = readFileSync(join(import.meta.dirname, '..', '..', 'dist', 'engine.js'), 'utf8');
const config = { tabNonce: 'live-e2e-nonce-0123456789', apiName: '__nf_live_e2e_0001' };

interface Received {
  readonly at: number;
  readonly message: { type: string; tabNonce: string; payload: Record<string, unknown> };
}

async function inject(page: Page): Promise<void> {
  await page.addInitScript(() => {
    const received: unknown[] = [];
    const scope = window as unknown as Record<string, unknown>;
    scope['__received'] = received;
    scope['__loadAt'] = 0;
    window.addEventListener('load', () => (scope['__loadAt'] = performance.now()));
    scope['flutter_inappwebview'] = {
      callHandler: (_name: string, message: unknown) => received.push({ at: performance.now(), message }),
    };
  });
  await page.addInitScript(`window.__NF_CONFIG__ = ${JSON.stringify(config)};\n${bundle}`);
}

async function serve(page: Page, html: string): Promise<void> {
  const sizes = sizesFromHtml(html);
  await page.route('**/*', async (route) => {
    const request = route.request();
    if (request.isNavigationRequest()) {
      await route.fulfill({ contentType: 'text/html; charset=utf-8', body: html });
    } else if (request.resourceType() === 'image') {
      const size = sizes.get(request.url()) ?? { width: 800, height: 1200 };
      await route.fulfill({ contentType: 'image/png', body: pngFor(size.width, size.height) });
    } else {
      await route.abort();
    }
  });
}

async function received(page: Page): Promise<Received[]> {
  return page.evaluate(() => (window as unknown as Record<string, Received[]>)['__received'] ?? []);
}

/** Latest page list the app would hold after all messages so far. */
function latestPages(messages: readonly Received[]): string[] {
  let extraction: WireExtraction | undefined;
  for (const { message } of messages) {
    if (message.type === 'PAGE_ANALYZED') extraction = (message.payload as unknown as PageAnalyzedPayload).extraction;
    if (message.type === 'EXTRACTION_UPDATED') extraction = message.payload['extraction'] as WireExtraction;
  }
  return extraction?.pages.map((page) => page.url) ?? [];
}

function latestExtraction(messages: readonly Received[]): WireExtraction | undefined {
  let extraction: WireExtraction | undefined;
  for (const { message } of messages) {
    if (message.type === 'PAGE_ANALYZED') extraction = (message.payload as unknown as PageAnalyzedPayload).extraction;
    if (message.type === 'EXTRACTION_UPDATED') extraction = message.payload['extraction'] as WireExtraction;
  }
  return extraction;
}

function latestKind(messages: readonly Received[]): string | undefined {
  const analyzed = messages.filter(({ message }) => message.type === 'PAGE_ANALYZED');
  return analyzed.at(-1)?.message.payload['kind'] as string | undefined;
}

// Every analysis fixture, live: final kind and page list match.
for (const fixture of loadFixtures()) {
  test(`live: ${fixture.name}`, async ({ page }) => {
    await serve(page, fixture.html);
    await inject(page);
    await page.goto(fixture.expected.url);
    await page.waitForLoadState('load');
    await page.waitForTimeout(1200);
    const messages = await received(page);

    expect(messages[0]?.message.type).toBe('READY');
    for (const { message } of messages) expect(message.tabNonce).toBe(config.tabNonce);
    expect(latestKind(messages)).toBe(fixture.expected.kind);
    if (fixture.expected.pages) expect(latestPages(messages)).toEqual(fixture.expected.pages);
  });
}

test('chapter is reported within 500 ms of images loading', async ({ page }) => {
  const fixture = loadFixtures().find((entry) => entry.name === 'basic-vertical');
  expect(fixture).toBeDefined();
  await serve(page, fixture!.html);
  await inject(page);
  await page.goto(fixture!.expected.url);
  await page.waitForLoadState('load');
  await page.waitForTimeout(1000);
  const loadAt = await page.evaluate(() => (window as unknown as Record<string, number>)['__loadAt'] ?? 0);
  const messages = await received(page);
  const chapter = messages.find(
    ({ message }) => message.type === 'PAGE_ANALYZED' && message.payload['kind'] === 'chapter_images',
  );
  expect(chapter).toBeDefined();
  const delay = chapter!.at - loadAt;
  console.log(`chapter reported ${delay.toFixed(0)} ms after load`);
  expect(delay).toBeLessThan(500);
});

test('lazy pages arrive as EXTRACTION_UPDATED', async ({ page }) => {
  const pages = Array.from({ length: 6 }, (_, i) => `https://cdn.reader.test/ch-5/${i + 1}.jpg`);
  const html = `<!doctype html><html><head><title>Lazy · Chapter 5</title></head><body>
    <div class="reading-content">
      ${pages.map((url) => `<img class="lazy" data-src="${url}" src="data:image/gif;base64,R0lGODlhAQABAAAAACw=" width="800" height="1200">`).join('\n')}
    </div>
    <script>
      setTimeout(() => {
        document.querySelectorAll('img.lazy').forEach((img, i) => {
          if (i < 3) { img.src = img.dataset.src; img.removeAttribute('data-src'); }
        });
      }, 400);
      setTimeout(() => {
        document.querySelectorAll('img.lazy').forEach((img) => {
          if (img.dataset.src) { img.src = img.dataset.src; img.removeAttribute('data-src'); }
        });
      }, 1400);
    </script></body></html>`;
  await serve(page, html);
  await inject(page);
  await page.goto('https://reader.test/manga/lazy/chapter-5/');
  await page.waitForTimeout(2600);
  const messages = await received(page);
  expect(latestPages(messages)).toEqual(pages);
  expect(messages.some(({ message }) => message.type === 'PAGE_ANALYZED')).toBe(true);
});

test('SPA navigation sends a new PAGE_ANALYZED for the new URL', async ({ page }) => {
  const html = `<!doctype html><html><head><title>SPA reader</title></head><body>
    <main id="app"><p>Loading…</p></main>
    <script>
      function render(chapter) {
        const pages = [1, 2, 3, 4].map((n) =>
          '<img src="https://cdn.spa.test/c' + chapter + '/' + n + '.jpg" width="800" height="1200">').join('');
        document.getElementById('app').innerHTML = '<div class="viewer">' + pages + '</div>';
      }
      render(1);
      window.goNext = () => { history.pushState({}, '', '/read/chapter-2'); render(2); };
    </script></body></html>`;
  await serve(page, html);
  await inject(page);
  await page.goto('https://spa.test/read/chapter-1');
  await page.waitForTimeout(1000);
  await page.evaluate(() => (window as unknown as { goNext: () => void }).goNext());
  await page.waitForTimeout(1200);
  const messages = await received(page);
  const analyzed = messages.filter(({ message }) => message.type === 'PAGE_ANALYZED');
  expect(analyzed.at(-1)?.message.payload['url']).toBe('https://spa.test/read/chapter-2');
  expect(latestPages(messages)).toEqual([1, 2, 3, 4].map((n) => `https://cdn.spa.test/c2/${n}.jpg`));
});

test('the app API is hidden and needs the nonce', async ({ page }) => {
  const fixture = loadFixtures().find((entry) => entry.name === 'basic-vertical');
  await serve(page, fixture!.html);
  await inject(page);
  await page.goto(fixture!.expected.url);
  await page.waitForTimeout(800);

  const result = await page.evaluate(
    ({ apiName, tabNonce }) => {
      const scope = window as unknown as Record<string, (nonce: string, command: string) => void>;
      const visible = Object.keys(window).includes(apiName);
      scope[apiName]?.('guess', 'devOverlayOn');
      const afterGuess = document.querySelector('[data-nf-overlay]') !== null;
      scope[apiName]?.(tabNonce, 'devOverlayOn');
      const afterNonce = document.querySelector('[data-nf-overlay]') !== null;
      let replaced = true;
      try {
        scope[apiName] = () => undefined;
        replaced = scope[apiName].length === 0;
      } catch {
        replaced = false;
      }
      return { visible, afterGuess, afterNonce, replaced, hasConfig: '__NF_CONFIG__' in window };
    },
    config,
  );
  expect(result).toEqual({ visible: false, afterGuess: false, afterNonce: true, replaced: false, hasConfig: false });
  await page.screenshot({ path: test.info().outputPath('dev-overlay.png') });
});

test('collectChapters presses through list page buttons (v6)', async ({ page }) => {
  const fixture = loadFixtures().find((entry) => entry.name === 'title-details-button-pager');
  expect(fixture).toBeDefined();
  await serve(page, fixture!.html);
  await inject(page);
  await page.goto(fixture!.expected.url);
  await page.waitForLoadState('load');
  await page.waitForTimeout(800);
  const analyzed = (await received(page)).filter(({ message }) => message.type === 'PAGE_ANALYZED').at(-1);
  expect((analyzed?.message.payload['title'] as { pager?: unknown } | undefined)?.pager).toEqual({ count: 3, current: 2 });

  await page.evaluate(
    ({ apiName, nonce }) => (window as unknown as Record<string, (n: string, c: string) => void>)[apiName]?.(nonce, 'collectChapters'),
    { apiName: config.apiName, nonce: config.tabNonce },
  );
  await expect
    .poll(async () => (await received(page)).some(({ message }) => message.type === 'CHAPTER_LIST'), { timeout: 10000 })
    .toBe(true);
  const list = (await received(page)).find(({ message }) => message.type === 'CHAPTER_LIST')!.message.payload as {
    chapters: { url: string; number?: number }[];
    complete: boolean;
  };
  expect(list.complete).toBe(true);
  // 13 + 13 + 6 rows, two uploads of 11, 10, 9, 8 and 7 each.
  expect(list.chapters).toHaveLength(32);
  expect(list.chapters[0]?.number).toBe(27);
  expect(list.chapters.at(-1)?.number).toBe(1);
  // The visible list is back on page 2.
  await page.waitForTimeout(400);
  await expect(page.locator('#chapter-pager .active')).toHaveText('2');
});

// Real-site case (MangaFire): one sized box per page, images created only
// when a box comes near the screen. Pending boxes count, and loadPending
// brings them in one by one (v7).
test('page boxes without images count as pending and load on request (v7)', async ({ page }) => {
  const total = 20;
  const pageUrl = 'https://virtual.test/title/hero/chapter/abc12';
  const boxes = Array.from(
    { length: total },
    (_, n) =>
      `<div class="reader-page reader-page--loading" data-index="${n}" style="height:1200px;width:100%"><span>${n + 1}</span></div>`,
  ).join('');
  const html = `<!doctype html><html><head><title>Hero Chapter 12</title></head><body style="margin:0">
    <div id="root"><main class="reader-surface"><div class="reader-strip">${boxes}</div></main></div>
    <script>
      const fill = (box) => {
        if (box.querySelector('img')) return;
        const n = Number(box.dataset.index);
        const img = document.createElement('img');
        img.src = 'https://cdn.virtual.test/hero/12/' + (n + 1) + '.jpg';
        img.width = 800; img.height = 1200; img.style.width = '100%';
        box.className = 'reader-page reader-page--loaded';
        box.appendChild(img);
      };
      const io = new IntersectionObserver((entries) => entries.forEach((e) => e.isIntersecting && fill(e.target)), { rootMargin: '1000px' });
      document.querySelectorAll('.reader-page').forEach((box) => io.observe(box));
    </script></body></html>`;
  await serve(page, html);
  await inject(page);
  await page.goto(pageUrl);
  await page.waitForLoadState('load');
  await page.waitForTimeout(1200);
  const first = latestExtraction(await received(page));
  expect(first?.pages.length).toBeGreaterThan(0);
  expect((first?.pages.length ?? 0) + (first?.pendingCount ?? 0)).toBe(total);

  for (let i = 0; i < total; i++) {
    const current = latestExtraction(await received(page));
    if (current && current.pendingCount === 0) break;
    await page.evaluate(
      ({ apiName, nonce }) => (window as unknown as Record<string, (n: string, c: string) => void>)[apiName]?.(nonce, 'loadPending'),
      { apiName: config.apiName, nonce: config.tabNonce },
    );
    await page.waitForTimeout(500);
  }
  const last = latestExtraction(await received(page));
  expect(last?.pages.length).toBe(total);
  expect(last?.pendingCount).toBe(0);
});

// Real-site case (MangaFire, after going back): the series page with the
// old reader still in the DOM but hidden. Hidden images are not pages.
test('a hidden reader left in the page does not make a series page a chapter', async ({ page }) => {
  const pages = Array.from({ length: 8 }, (_, n) => `<img src="https://cdn.spa.test/c12/${n + 1}.jpg" width="800" height="1200" style="width:100%">`).join('');
  const chapters = Array.from({ length: 30 }, (_, n) => `<li><a href="/title/hero/chapter-${30 - n}">Chapter ${30 - n}</a></li>`).join('');
  const html = `<!doctype html><html><head><title>Hero - SPA</title></head><body>
    <div class="reader" style="display:none"><div class="strip">${pages}</div></div>
    <main><h1>Hero</h1><ul class="chapters">${chapters}</ul></main></body></html>`;
  await serve(page, html);
  await inject(page);
  await page.goto('https://spa.test/title/hero');
  await page.waitForLoadState('load');
  await page.waitForTimeout(1000);
  expect(latestKind(await received(page))).toBe('title_details');
});

// Real-site case (MangaFire): the list buttons slide, 1–5 then 3–7, so
// pages past 5 only get a button once you are near them.
test('collectChapters follows list buttons that slide (v7)', async ({ page }) => {
  const html = `<!doctype html><html><head><title>Hero - Read Manga - SlideSite</title></head><body>
    <main><h1>Hero</h1><ul id="chapters"></ul><nav><ul id="pager"></ul></nav></main>
    <script>
      const perPage = 10, pages = 9, total = perPage * pages;
      const show = (p) => {
        const top = total - (p - 1) * perPage;
        document.getElementById('chapters').innerHTML = Array.from({ length: perPage }, (_, i) => top - i)
          .map((n) => '<li><a href="/title/hero/chapter-' + n + '">Chapter ' + n + '</a></li>').join('');
        const from = Math.max(1, Math.min(p - 2, pages - 4));
        document.getElementById('pager').innerHTML = Array.from({ length: 5 }, (_, i) => from + i)
          .map((n) => '<li><a href="#" class="page-link' + (n === p ? ' active' : '') + '" data-p="' + n + '">' + n + '</a></li>').join('');
      };
      document.addEventListener('click', (e) => {
        const p = e.target.closest('[data-p]');
        if (p) { e.preventDefault(); setTimeout(() => show(Number(p.dataset.p)), 150); }
      });
      show(1);
    </script></body></html>`;
  await serve(page, html);
  await inject(page);
  await page.goto('https://slide.test/title/hero');
  await page.waitForLoadState('load');
  await page.waitForTimeout(800);
  await page.evaluate(
    ({ apiName, nonce }) => (window as unknown as Record<string, (n: string, c: string) => void>)[apiName]?.(nonce, 'collectChapters'),
    { apiName: config.apiName, nonce: config.tabNonce },
  );
  await expect
    .poll(async () => (await received(page)).some(({ message }) => message.type === 'CHAPTER_LIST'), { timeout: 20000 })
    .toBe(true);
  const list = (await received(page)).find(({ message }) => message.type === 'CHAPTER_LIST')!.message.payload as {
    chapters: { number?: number }[];
    complete: boolean;
  };
  expect(list.chapters).toHaveLength(90);
  expect(list.chapters[0]?.number).toBe(90);
  expect(list.chapters.at(-1)?.number).toBe(1);
  expect(list.complete).toBe(true);
});

// v8: a sure page sends what it learned; setRecipe hands a host's recipe
// back, and it finds the one-strip chapter the heuristics alone miss.
test('learned recipes go out with sure pages and come back with setRecipe (v8)', async ({ page }) => {
  const strip = (n: number): string =>
    `<img src="https://cdn.learn.test/hero/${n}.jpg" width="800" height="1200" style="width:100%">`;
  const related = Array.from(
    { length: 6 },
    (_, n) => `<a href="/other-${n}"><img src="https://cdn.learn.test/covers/${n}.jpg" width="400" height="560"></a>`,
  ).join('');
  const html = `<!doctype html><html><head><title>Hero Chapter 12</title></head><body>
    <div class="chapter-nav"><a class="btn-prev" href="/hero/chapter-11">Previous chapter</a><a class="btn-next" href="/hero/chapter-13">Next chapter</a></div>
    <div class="viewer"><div class="strip">${[1, 2, 3, 4, 5, 6].map(strip).join('')}</div></div></body></html>`;
  await serve(page, html);
  await inject(page);
  await page.goto('https://learn.test/hero/chapter-12');
  await page.waitForLoadState('load');
  await page.waitForTimeout(1000);
  const sure = (await received(page)).filter(({ message }) => message.type === 'PAGE_ANALYZED').at(-1);
  const learned = (sure?.message.payload as unknown as PageAnalyzedPayload | undefined)?.learned;
  expect(learned).toEqual({ pages: 'div.strip', next: 'a.btn-next', prev: 'a.btn-prev' });

  const oneStrip = `<!doctype html><html><head><title>Hero Chapter 13</title></head><body>
    <div class="viewer"><div class="strip">${strip(7).replace('1200', '9000')}</div></div>
    <section class="related">${related}</section></body></html>`;
  await serve(page, oneStrip);
  await page.goto('https://learn.test/hero/chapter-13');
  await page.waitForLoadState('load');
  await page.evaluate(
    ({ apiName, nonce, recipe }) =>
      (window as unknown as Record<string, (n: string, c: string, a: unknown) => void>)[apiName]?.(nonce, 'setRecipe', recipe),
    { apiName: config.apiName, nonce: config.tabNonce, recipe: learned },
  );
  await page.waitForTimeout(800);
  expect(latestKind(await received(page))).toBe('chapter_images');
  expect(latestPages(await received(page))).toEqual(['https://cdn.learn.test/hero/7.jpg']);
});
