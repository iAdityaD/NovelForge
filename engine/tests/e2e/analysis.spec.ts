import { expect, test } from '@playwright/test';
import { join } from 'node:path';
import { deflateSync } from 'node:zlib';
import type { PageAnalysis } from '../../src/model';
import { checkAnalysis, loadFixtures } from '../fixture_expectations';

// Runs every analysis fixture in real Chromium, with real layout. All image
// requests get the same 800x1200 placeholder PNG; sizes on the page come
// from the fixture's own attributes and styles.

const bundlePath = join(import.meta.dirname, '..', '..', 'dist', 'engine.test.js');

function crc32(buffer: Buffer): number {
  let crc = ~0;
  for (const byte of buffer) {
    crc ^= byte;
    for (let k = 0; k < 8; k++) crc = (crc >>> 1) ^ (0xedb88320 & -(crc & 1));
  }
  return ~crc >>> 0;
}

function chunk(type: string, data: Buffer): Buffer {
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length);
  const body = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body));
  return Buffer.concat([length, body, crc]);
}

/** Grey PNG of the given size. */
function placeholderPng(width: number, height: number): Buffer {
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header[8] = 8; // bit depth
  header[9] = 0; // greyscale
  const row = Buffer.alloc(width + 1, 0xcc);
  row[0] = 0;
  const raw = Buffer.concat(Array.from({ length: height }, () => row));
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', header),
    chunk('IDAT', deflateSync(raw)),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

/** Size each image URL has in the fixture's HTML, so placeholders match it. */
function sizesFromHtml(html: string): Map<string, { width: number; height: number }> {
  const sizes = new Map<string, { width: number; height: number }>();
  for (const tag of html.match(/<img\b[^>]*>/g) ?? []) {
    const width = Number(/\bwidth="(\d+)"/.exec(tag)?.[1] ?? 0);
    const height = Number(/\bheight="(\d+)"/.exec(tag)?.[1] ?? 0);
    if (!width || !height) continue;
    for (const match of tag.matchAll(/(?:src|data-[a-z-]+)="\s*([^"\s]+)/g)) {
      if (match[1]) sizes.set(match[1], { width, height });
    }
  }
  return sizes;
}

const pngCache = new Map<string, Buffer>();
function pngFor(width: number, height: number): Buffer {
  const key = `${width}x${height}`;
  let png = pngCache.get(key);
  if (!png) {
    png = placeholderPng(width, height);
    pngCache.set(key, png);
  }
  return png;
}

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
