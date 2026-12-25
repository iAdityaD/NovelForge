// Web simulation: opens comic pages in a phone-size Chromium, the way the
// app's WebView does, runs the engine's series layouts on them and fetches
// the full chapter list from inside the page. Used to check site recipes
// on the live sites (docs/SITE_RECIPES.md).
//
//   npm run browse -- https://site/manga/one https://other/series/two
//   npm run browse -- --show --out results https://site/manga/one
//
// --show   open a visible window
// --out D  folder for results.json and a screenshot per page (default: browse-results)
//
// It only opens the addresses it is given, one at a time. A site that shows
// a bot check or refuses the visit is reported as such; nothing here tries
// to get past it (CLAUDE.md rule 11).
import { chromium, devices } from '@playwright/test';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { join } from 'node:path';

const LOAD_TIMEOUT_MS = 30_000;
const SETTLE_TIMEOUT_MS = 10_000;

function parseArguments(values) {
  const options = { show: false, out: 'browse-results', urls: [] };
  for (let index = 0; index < values.length; index++) {
    const value = values[index];
    if (value === '--show') options.show = true;
    else if (value === '--out') options.out = values[++index] ?? options.out;
    else if (/^https?:\/\//.test(value)) options.urls.push(value);
    else throw new Error(`Not an address or option: ${value}`);
  }
  if (options.urls.length === 0) throw new Error('Give at least one comic page address.');
  return options;
}

/** The page is a bot check, not the site. */
async function isBotCheck(page) {
  return page.evaluate(
    () =>
      document.querySelector('#challenge-form, #challenge-running, script[src*="/cdn-cgi/challenge-platform/h/"]') !== null ||
      /^(just a moment|attention required|access denied)/i.test(document.title),
  );
}

async function visit(context, url, screenshot) {
  const page = await context.newPage();
  try {
    const response = await page.goto(url, { waitUntil: 'domcontentloaded', timeout: LOAD_TIMEOUT_MS });
    await page.waitForLoadState('networkidle', { timeout: SETTLE_TIMEOUT_MS }).catch(() => {});
    await page.screenshot({ path: screenshot }).catch(() => {});
    const status = response?.status() ?? 0;
    if (await isBotCheck(page)) return { url, result: 'bot-check', status };
    if (status >= 400) return { url, result: 'refused', status };
    const found = await page.evaluate(() => globalThis.__nfSeries(true));
    if (found === null) return { url, result: 'not-recognized', finalUrl: page.url(), title: await page.title() };
    const chapters = found.full?.chapters ?? found.listing.chapters;
    return {
      url,
      result: chapters.length > 0 ? 'ok' : 'no-chapters',
      finalUrl: page.url(),
      layout: found.listing.layoutId,
      title: found.listing.title,
      cover: found.listing.cover,
      shown: found.listing.chapters.length,
      source: found.full?.source ?? null,
      incomplete: found.full?.incomplete ?? false,
      total: chapters.length,
      withoutNumber: chapters.filter((chapter) => chapter.number === null).length,
      first: chapters.at(-1) ?? null,
      last: chapters[0] ?? null,
      chapters,
    };
  } catch (error) {
    return { url, result: 'failed', error: String(error?.message ?? error).split('\n')[0] };
  } finally {
    await page.close();
  }
}

const options = parseArguments(process.argv.slice(2));
const bundle = await readFile(join(import.meta.dirname, '..', 'dist', 'engine.sim.js'), 'utf8');
await mkdir(options.out, { recursive: true });

const executablePath = process.env.PLAYWRIGHT_CHROMIUM_PATH;
const proxy = process.env.HTTPS_PROXY;
const browser = await chromium.launch({
  headless: !options.show,
  ...(executablePath ? { executablePath } : {}),
  ...(proxy ? { proxy: { server: proxy, bypass: 'localhost,127.0.0.1' } } : {}),
});
const context = await browser.newContext(devices['Pixel 7']);
await context.addInitScript(bundle);

const results = [];
for (const [index, url] of options.urls.entries()) {
  const result = await visit(context, url, join(options.out, `${index + 1}.png`));
  results.push(result);
  const detail =
    result.result === 'ok'
      ? `${result.layout}: "${result.title}", ${result.total} chapters (${result.shown} shown, list from ${result.source ?? 'the page'}${result.incomplete ? ', incomplete' : ''})`
      : (result.error ?? result.status ?? result.title ?? '');
  console.log(`${result.result.padEnd(15)} ${url}\n                ${detail}`);
}
await browser.close();
await writeFile(join(options.out, 'results.json'), JSON.stringify(results, null, 2));
if (results.some((result) => result.result !== 'ok')) process.exitCode = 1;
