import { expect, test } from '@playwright/test';
import { readdirSync, readFileSync, existsSync } from 'node:fs';
import { join } from 'node:path';
import { PROTOCOL_VERSION } from '../../src/protocol';

// Loads every fixture under engine/fixtures/ in Chromium with the built
// engine injected at document start, and checks the messages it posts.
// Each fixture: <name>/page.html + <name>/expected.json.

interface Expected {
  readonly messages: ReadonlyArray<{ readonly type: string }>;
}

const fixturesDir = join(import.meta.dirname, '..', '..', 'fixtures');
const bundlePath = join(import.meta.dirname, '..', '..', 'dist', 'engine.js');
const nonce = 'e2e-nonce-0123456789abcdef';

// Boot fixtures are the ones that list expected bridge messages.
const fixtureNames = readdirSync(fixturesDir, { withFileTypes: true })
  .filter((entry) => entry.isDirectory())
  .map((entry) => entry.name)
  .filter((name) => {
    const expected = JSON.parse(readFileSync(join(fixturesDir, name, 'expected.json'), 'utf8')) as Partial<Expected>;
    return expected.messages !== undefined;
  });

for (const name of fixtureNames) {
  test(`fixture: ${name}`, async ({ page }) => {
    expect(existsSync(bundlePath), 'run `npm run build` first').toBe(true);
    const html = readFileSync(join(fixturesDir, name, 'page.html'), 'utf8');
    const expected = JSON.parse(
      readFileSync(join(fixturesDir, name, 'expected.json'), 'utf8'),
    ) as Expected;
    const url = `https://fixtures.novelforge.test/${name}/`;

    await page.route('https://fixtures.novelforge.test/**', (route) =>
      route.fulfill({ contentType: 'text/html', body: html }),
    );
    // Stand-in for flutter_inappwebview's handler, then the app's injection.
    await page.addInitScript(() => {
      const received: unknown[] = [];
      (window as unknown as Record<string, unknown>)['__received'] = received;
      (window as unknown as Record<string, unknown>)['flutter_inappwebview'] = {
        callHandler: (_name: string, message: unknown) => {
          received.push(message);
        },
      };
    });
    await page.addInitScript(`window.__NF_CONFIG__ = ${JSON.stringify({ tabNonce: nonce, apiName: '__nf_e2e_api_0001' })};`);
    await page.addInitScript({ path: bundlePath });

    await page.goto(url);
    await page.waitForFunction(
      (count) => ((window as unknown as Record<string, unknown[]>)['__received'] ?? []).length >= count,
      expected.messages.length,
    );
    await page.waitForTimeout(300);

    const received = await page.evaluate(
      () => (window as unknown as Record<string, unknown>)['__received'] as Array<Record<string, unknown>>,
    );
    expect(received.map((message) => message['type'])).toEqual(
      expected.messages.map((message) => message.type),
    );
    for (const message of received) {
      expect(message['tabNonce']).toBe(nonce);
      expect(message['v']).toBe(PROTOCOL_VERSION);
    }
    expect(await page.evaluate(() => '__NF_CONFIG__' in window)).toBe(false);
  });
}
