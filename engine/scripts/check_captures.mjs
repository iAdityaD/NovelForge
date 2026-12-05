import { chromium } from 'playwright';
import { readFileSync, readdirSync, existsSync } from 'node:fs';
import { join } from 'node:path';
// Runs the built engine on pages saved from real sites (Chrome "Download
// page" .mht files, unpacked by extract_capture.py) and compares the page
// kind with labels.json ({"<folder>": "<kind>"}). The pages are the user's
// own copies and stay out of the repository.
//   python3 engine/scripts/extract_capture.py page.mht <root>/<name>
//   node engine/scripts/check_captures.mjs <root> [name]
const root = process.argv[2];
if (!root) throw new Error('usage: check_captures.mjs <captures folder> [name]');
const bundle = readFileSync(new URL('../dist/engine.js', import.meta.url), 'utf8');
const config = { tabNonce: 'cap-nonce-0123456789abcdef', apiName: '__nf_cap_0001' };
const expected = JSON.parse(readFileSync(join(root, 'labels.json'), 'utf8'));
const browser = await chromium.launch({ executablePath: process.env.PLAYWRIGHT_CHROMIUM_PATH || undefined });
const only = process.argv[3];
for (const dir of readdirSync(root).filter((d) => existsSync(join(root, d, 'manifest.json')))) {
  if (only && dir !== only) continue;
  const manifest = JSON.parse(readFileSync(join(root, dir, 'manifest.json'), 'utf8'));
  const context = await browser.newContext({ viewport: { width: 412, height: 915 }, deviceScaleFactor: 1, isMobile: true });
  const page = await context.newPage();
  await page.route('**/*', async (route) => {
    const part = manifest.parts[route.request().url()];
    if (part) await route.fulfill({ contentType: part.type, body: readFileSync(join(root, dir, part.file)) });
    else await route.abort();
  });
  await page.addInitScript(() => {
    const r = []; window.__received = r;
    window.flutter_inappwebview = { callHandler: (_n, m) => r.push(m) };
  });
  await page.addInitScript(`window.__NF_CONFIG__ = ${JSON.stringify(config)};\n${bundle}`);
  await page.goto(manifest.main, { waitUntil: 'load', timeout: 30000 }).catch((e) => console.log('goto', e.message));
  await page.waitForTimeout(2500);
  const msgs = await page.evaluate(() => window.__received);
  const analyzed = msgs.filter((m) => m.type === 'PAGE_ANALYZED').at(-1)?.payload;
  let extraction = analyzed?.extraction;
  for (const m of msgs) if (m.type === 'EXTRACTION_UPDATED') extraction = m.payload.extraction;
  const conf = analyzed ? Object.entries(analyzed.confidence).map(([k, v]) => `${k}:${v.toFixed(2)}`).join(' ') : '';
  const want = expected[dir] ?? '?';
  const got = analyzed?.kind;
  console.log(`\n${got === want ? 'OK  ' : 'FAIL'} ${dir} ${manifest.main}\n  want ${want}, got ${got}  [${conf}]`);
  console.log('  signals:', (analyzed?.signals ?? []).join(', '));
  if (extraction) console.log(`  extraction: ${extraction.pages.length} pages, ${extraction.pendingCount} pending, ${extraction.pages.filter((p) => p.uncertain).length} uncertain, dropped ${extraction.dropped?.length}, label=${extraction.chapterLabel} title=${extraction.titleName} next=${extraction.next?.url ?? '-'} prev=${extraction.prev?.url ?? '-'} buttons=${extraction.nextClick ? 'next' : ''}${extraction.prevClick ? ' prev' : ''}`);
  if (analyzed?.title) console.log(`  title: ${analyzed.title.name} chapters=${analyzed.title.chapters.length} listPages=${analyzed.title.listPages?.length ?? 0} pager=${JSON.stringify(analyzed.title.pager)} first=${JSON.stringify(analyzed.title.chapters.slice(0, 3))}`);
  if (analyzed?.textParagraphs != null) console.log('  textParagraphs:', analyzed.textParagraphs);
  const imgs = await page.evaluate(() => Array.from(document.images).filter((i) => i.naturalWidth > 0).length + '/' + document.images.length);
  console.log('  images loaded:', imgs);
  await context.close();
}
await browser.close();
