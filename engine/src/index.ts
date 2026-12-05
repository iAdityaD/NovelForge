import { analyzePage } from './analyze';
import { boot } from './boot';
import { startLiveEngine } from './live/live_engine';

// Entry point of dist/engine.js. Runs at DOCUMENT_START in the main frame.
boot(globalThis as unknown as Record<string, unknown>, location.href, (bridge, config) => {
  startLiveEngine({
    window,
    document,
    bridge,
    config,
    clock: {
      now: () => performance.now(),
      setTimeout: (callback, ms) => window.setTimeout(callback, ms),
      clearTimeout: (handle) => window.clearTimeout(handle),
    },
    analyze: (doc, url, rule, recipes) => analyzePage(doc, url, () => performance.now(), rule, recipes),
  });
});
