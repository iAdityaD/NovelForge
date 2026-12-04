import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { Bridge } from '../../src/bridge';
import { OVERLAY_ATTRIBUTE } from '../../src/devtools/overlay';
import { DELAYS, startLiveEngine, type LiveEngine } from '../../src/live/live_engine';
import type { PageAnalysis } from '../../src/model';

const config = { tabNonce: 'n'.repeat(24), apiName: '__nf_test_api_0001' };
let apiCounter = 0;

/** Analysis stub: one page per <img class="page"> with a real src. */
function analyzeStub(doc: Document, url: string): PageAnalysis {
  const urls = Array.from(doc.querySelectorAll('img.page'))
    .map((image) => image.getAttribute('src') ?? '')
    .filter((src) => src.startsWith('https://'));
  const pending = doc.querySelectorAll('img.page:not([src^="https://"])').length;
  const isChapter = urls.length + pending >= 2;
  return {
    url,
    kind: isChapter ? 'chapter_images' : 'other',
    confidence: isChapter
      ? { chapter_images: 0.9, chapter_text: 0.025, title_details: 0.025, listing: 0.025, other: 0.025 }
      : { chapter_images: 0.05, chapter_text: 0.05, title_details: 0.05, listing: 0.05, other: 0.8 },
    signals: [],
    ...(isChapter
      ? {
          extraction: {
            pages: urls.map((page, index) => ({ index, url: page, uncertain: false, sourceSelector: '' })),
            dropped: [],
            pendingCount: pending,
            nav: {},
          },
        }
      : {}),
    timingMs: 1,
  };
}

describe('startLiveEngine', () => {
  let engine: LiveEngine | null = null;
  let send: ReturnType<typeof vi.fn>;
  let apiName: string;

  beforeEach(() => {
    vi.useFakeTimers();
    document.body.innerHTML = '';
    history.replaceState(null, '', '/ch-1');
    send = vi.fn();
    apiName = `${config.apiName}_${apiCounter++}`;
    engine = startLiveEngine({
      window,
      document,
      bridge: { send } as unknown as Bridge,
      config: { ...config, apiName },
      clock: {
        now: () => Date.now(),
        setTimeout: (callback, ms) => setTimeout(callback, ms) as unknown as number,
        clearTimeout: (handle) => clearTimeout(handle),
      },
      analyze: analyzeStub,
    });
  });

  afterEach(() => {
    engine?.stop();
    vi.useRealTimers();
  });

  const types = (): string[] => send.mock.calls.map((call) => call[0] as string);
  const settle = async (ms = DELAYS.maxWait * 2): Promise<void> => {
    await vi.advanceTimersByTimeAsync(ms);
  };

  it('posts PAGE_ANALYZED once the document is ready', async () => {
    await settle();
    expect(types()).toEqual(['PAGE_ANALYZED']);
    expect(send.mock.calls[0]?.[1]).toMatchObject({ kind: 'other', seq: 1 });
  });

  it('posts EXTRACTION_UPDATED when lazy pages resolve, and nothing when nothing changed', async () => {
    document.body.innerHTML = '<img class="page" src="https://cdn.test/1.jpg"><img class="page" src="data:,">';
    await settle();
    expect(types()).toEqual(['PAGE_ANALYZED']);
    expect(send.mock.calls[0]?.[1]).toMatchObject({ kind: 'chapter_images', extraction: { pendingCount: 1 } });

    document.querySelectorAll('img')[1]?.setAttribute('src', 'https://cdn.test/2.jpg');
    await settle();
    expect(types()).toEqual(['PAGE_ANALYZED', 'EXTRACTION_UPDATED']);
    expect(send.mock.calls[1]?.[1]).toMatchObject({ seq: 2, extraction: { pendingCount: 0 } });

    document.body.setAttribute('class', 'scrolled');
    document.body.appendChild(document.createElement('span'));
    await settle();
    expect(types()).toHaveLength(2);
  });

  it('re-analyses after SPA navigation through pushState', async () => {
    await settle();
    history.pushState(null, '', '/ch-2');
    await settle();
    expect(types()).toEqual(['PAGE_ANALYZED', 'PAGE_ANALYZED']);
    expect((send.mock.calls[1]?.[1] as { url: string }).url).toMatch(/\/ch-2$/);
  });

  it('only obeys API calls that carry the nonce', async () => {
    await settle();
    const api = (window as unknown as Record<string, (nonce: string, command: string) => void>)[apiName];
    expect(typeof api).toBe('function');
    expect(Object.keys(window)).not.toContain(apiName);

    api?.('wrong-nonce', 'devOverlayOn');
    expect(document.querySelector(`[${OVERLAY_ATTRIBUTE}]`)).toBeNull();

    api?.(config.tabNonce, 'devOverlayOn');
    expect(document.querySelector(`[${OVERLAY_ATTRIBUTE}]`)).not.toBeNull();

    api?.(config.tabNonce, 'devOverlayOff');
    expect(document.querySelector(`[${OVERLAY_ATTRIBUTE}]`)).toBeNull();
  });

  it('presses the page\'s own next / previous chapter button on command', async () => {
    document.body.innerHTML =
      '<button class="btn-next">Next chapter</button><button class="btn-prev">Previous chapter</button>';
    const pressed: string[] = [];
    document.querySelectorAll('button').forEach((button) =>
      button.addEventListener('click', () => pressed.push(button.className)),
    );
    await settle();
    const api = (window as unknown as Record<string, (nonce: string, command: string) => void>)[apiName];
    api?.('wrong-nonce', 'clickNext');
    expect(pressed).toEqual([]);
    api?.(config.tabNonce, 'clickNext');
    api?.(config.tabNonce, 'clickPrev');
    expect(pressed).toEqual(['btn-next', 'btn-prev']);
  });

  it('ignores its own overlay when watching the DOM', async () => {
    await settle();
    engine?.setDevOverlay(true);
    send.mockClear();
    await settle();
    expect(send).not.toHaveBeenCalled();
  });

  it('reports analysis errors as ENGINE_ERROR', async () => {
    engine?.stop();
    send.mockClear();
    engine = startLiveEngine({
      window,
      document,
      bridge: { send } as unknown as Bridge,
      config: { ...config, apiName: `${apiName}_broken` },
      clock: {
        now: () => Date.now(),
        setTimeout: (callback, ms) => setTimeout(callback, ms) as unknown as number,
        clearTimeout: (handle) => clearTimeout(handle),
      },
      analyze: () => {
        throw new Error('boom');
      },
    });
    await settle();
    expect(send).toHaveBeenCalledWith('ENGINE_ERROR', { message: 'boom', stage: 'analyze' });
  });
});
