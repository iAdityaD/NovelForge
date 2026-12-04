/**
 * Test-only bundle entry (dist/engine.test.js). Exposes the analyser so
 * Playwright can run it in real Chromium. Never shipped in the app.
 */
import { analyzePage } from './analyze';

(globalThis as unknown as Record<string, unknown>)['__nfTestAnalyze'] = () =>
  analyzePage(document, location.href, () => performance.now());
