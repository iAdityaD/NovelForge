/**
 * Keeps the analysis of the live page current: watches the DOM, image
 * loads and SPA navigation, re-analyses on a debounce and posts only what
 * changed. Also owns the app → engine API and the developer overlay.
 */

import { findNavButton } from '../extract/nav/navigation';
import type { Bridge } from '../bridge';
import { createDevOverlay, OVERLAY_ATTRIBUTE, type DevOverlay } from '../devtools/overlay';
import type { PageAnalysis } from '../model';
import { ENGINE_COMMANDS, type EngineCommand, type EngineConfig } from '../protocol';
import { fingerprintOf, onlyExtractionChanged, toPageAnalyzedPayload, toWireExtraction } from './payload';
import { createScheduler, type Clock } from './scheduler';

/** Debounce delays (ms) per trigger; see ARCHITECTURE.md budgets. */
export const DELAYS = {
  domReady: 0,
  windowLoad: 50,
  imageLoad: 120,
  mutation: 250,
  navigation: 200,
  maxWait: 800,
} as const;

/** After this many runs without changes, mutation-driven runs slow down. */
const QUIET_RUNS_BEFORE_BACKOFF = 3;
const MAX_BACKOFF_FACTOR = 8;

const WATCHED_ATTRIBUTES = ['src', 'srcset', 'data-src', 'data-lazy-src', 'data-original', 'data-url', 'style', 'class'];

export interface LiveEngineDeps {
  readonly window: Window;
  readonly document: Document;
  readonly bridge: Bridge;
  readonly config: EngineConfig;
  readonly clock: Clock;
  readonly analyze: (document: Document, url: string) => PageAnalysis;
}

export interface LiveEngine {
  /** Runs an analysis now (used by the app's `analyze` command and tests). */
  analyzeNow(): void;
  setDevOverlay(enabled: boolean): void;
  stop(): void;
}

function isCommand(value: unknown): value is EngineCommand {
  return typeof value === 'string' && (ENGINE_COMMANDS as readonly string[]).includes(value);
}

export function startLiveEngine(deps: LiveEngineDeps): LiveEngine {
  const { window, document, bridge, config, clock, analyze } = deps;
  let seq = 0;
  let lastUrl: string | null = null;
  let lastFingerprint: string | null = null;
  let lastAnalysis: PageAnalysis | null = null;
  let quietRuns = 0;
  let overlay: DevOverlay | null = null;
  let stopped = false;

  const run = (): void => {
    if (stopped) return;
    const url = window.location.href;
    if (url !== lastUrl) {
      lastUrl = url;
      lastFingerprint = null;
      lastAnalysis = null;
      quietRuns = 0;
    }
    let analysis: PageAnalysis;
    try {
      analysis = analyze(document, url);
    } catch (error) {
      bridge.send('ENGINE_ERROR', {
        message: String(error instanceof Error ? error.message : error).slice(0, 300),
        stage: 'analyze',
      });
      return;
    }
    const fingerprint = fingerprintOf(analysis);
    if (fingerprint === lastFingerprint) {
      quietRuns++;
    } else {
      quietRuns = 0;
      seq++;
      if (lastAnalysis !== null && analysis.extraction && onlyExtractionChanged(lastAnalysis, analysis)) {
        bridge.send('EXTRACTION_UPDATED', {
          url: analysis.url,
          seq,
          extraction: toWireExtraction(analysis.extraction),
          timingMs: analysis.timingMs,
        });
      } else {
        bridge.send('PAGE_ANALYZED', toPageAnalyzedPayload(analysis, seq));
      }
      lastFingerprint = fingerprint;
    }
    lastAnalysis = analysis;
    overlay?.render(analysis);
  };

  const scheduler = createScheduler({ clock, run });

  const backoff = (): number =>
    quietRuns < QUIET_RUNS_BEFORE_BACKOFF
      ? 1
      : Math.min(MAX_BACKOFF_FACTOR, 2 ** (quietRuns - QUIET_RUNS_BEFORE_BACKOFF + 1));

  const request = (delay: number, scaled = false): void => {
    const factor = scaled ? backoff() : 1;
    scheduler.request(delay * factor, DELAYS.maxWait * factor);
  };

  // DOM changes (lazy loaders swapping src, SPA renders), ignoring our own overlay.
  const isOwn = (node: Node): boolean =>
    overlay?.owns(node) === true ||
    (node instanceof Element && node.closest(`[${OVERLAY_ATTRIBUTE}]`) !== null);
  const observer = new MutationObserver((records) => {
    if (records.every((record) => isOwn(record.target))) return;
    request(DELAYS.mutation, true);
  });
  observer.observe(document, {
    subtree: true,
    childList: true,
    attributes: true,
    attributeFilter: WATCHED_ATTRIBUTES,
  });

  // Image loads (capture: load does not bubble).
  const onResourceLoad = (event: Event): void => {
    if (event.target instanceof HTMLImageElement) request(DELAYS.imageLoad);
  };
  const onDomReady = (): void => request(DELAYS.domReady);
  const onWindowLoad = (): void => request(DELAYS.windowLoad);
  const onNavigation = (): void => request(DELAYS.navigation);
  document.addEventListener('load', onResourceLoad, true);
  document.addEventListener('DOMContentLoaded', onDomReady);
  window.addEventListener('load', onWindowLoad);
  window.addEventListener('popstate', onNavigation);
  window.addEventListener('hashchange', onNavigation);

  // SPA navigation through the History API.
  const history = window.history;
  const originalPush = history.pushState;
  const originalReplace = history.replaceState;
  const wrap =
    (original: History['pushState']): History['pushState'] =>
    function (this: History, ...args: Parameters<History['pushState']>) {
      const before = window.location.href;
      const result = original.apply(this, args);
      if (window.location.href !== before) onNavigation();
      return result;
    };
  const wrappedPush = wrap(originalPush);
  const wrappedReplace = wrap(originalReplace);
  history.pushState = wrappedPush;
  history.replaceState = wrappedReplace;

  if (document.readyState !== 'loading') request(DELAYS.domReady);

  const setDevOverlay = (enabled: boolean): void => {
    if (enabled && overlay === null) {
      overlay = createDevOverlay(document);
      if (lastAnalysis) overlay.render(lastAnalysis);
      else scheduler.flush();
    } else if (!enabled && overlay !== null) {
      overlay.destroy();
      overlay = null;
    }
  };

  // App → engine API: a random, non-enumerable global that also needs the nonce.
  const api = (nonce: unknown, command: unknown): void => {
    if (nonce !== config.tabNonce || !isCommand(command)) return;
    switch (command) {
      case 'analyze':
        scheduler.flush();
        break;
      case 'devOverlayOn':
        setDevOverlay(true);
        break;
      case 'devOverlayOff':
        setDevOverlay(false);
        break;
      case 'clickNext':
      case 'clickPrev':
        // Only the reader sends these, when the user asks for the next or
        // previous chapter and the page has a button instead of a link.
        findNavButton(document, command === 'clickNext' ? 'next' : 'prev')?.click();
        break;
    }
  };
  try {
    Object.defineProperty(window, config.apiName, {
      value: api,
      writable: false,
      configurable: false,
      enumerable: false,
    });
  } catch {
    // Name already taken (should not happen with a random name): no API.
  }

  return {
    analyzeNow: () => scheduler.flush(),
    setDevOverlay,
    stop() {
      stopped = true;
      scheduler.cancel();
      observer.disconnect();
      document.removeEventListener('load', onResourceLoad, true);
      document.removeEventListener('DOMContentLoaded', onDomReady);
      window.removeEventListener('load', onWindowLoad);
      window.removeEventListener('popstate', onNavigation);
      window.removeEventListener('hashchange', onNavigation);
      // Only undo our own wrappers; leave any the page added on top.
      if (history.pushState === wrappedPush) history.pushState = originalPush;
      if (history.replaceState === wrappedReplace) history.replaceState = originalReplace;
      overlay?.destroy();
      overlay = null;
    },
  };
}
