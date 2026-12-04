import { describe, expect, it, vi } from 'vitest';
import { boot } from '../../src/boot';
import { CONFIG_GLOBAL, HANDLER_NAME, LIMITS, PROTOCOL_VERSION } from '../../src/protocol';

const nonce = 'n'.repeat(24);

function makeScope(config: unknown) {
  const callHandler = vi.fn();
  const scope: Record<string, unknown> = {
    [CONFIG_GLOBAL]: config,
    flutter_inappwebview: { callHandler },
  };
  return { scope, callHandler };
}

describe('boot', () => {
  it('posts READY with the nonce and removes the config global', () => {
    const { scope, callHandler } = makeScope({ tabNonce: nonce });

    expect(boot(scope, 'https://site.test/ch-1')).not.toBeNull();

    expect(CONFIG_GLOBAL in scope).toBe(false);
    expect(callHandler).toHaveBeenCalledOnce();
    expect(callHandler).toHaveBeenCalledWith(HANDLER_NAME, {
      v: PROTOCOL_VERSION,
      type: 'READY',
      tabNonce: nonce,
      payload: { engineVersion: '0.0.0-dev', url: 'https://site.test/ch-1' },
    });
  });

  it('keeps using the handler captured at boot if the page replaces it', () => {
    const { scope, callHandler } = makeScope({ tabNonce: nonce });
    const bridge = boot(scope, 'https://site.test/');
    const spoofed = vi.fn();
    (scope['flutter_inappwebview'] as { callHandler: unknown }).callHandler = spoofed;

    bridge?.send('ENGINE_ERROR', { message: 'x', stage: 'test' });

    expect(spoofed).not.toHaveBeenCalled();
    expect(callHandler).toHaveBeenCalledTimes(2);
  });

  it('does nothing without a valid config', () => {
    const { scope, callHandler } = makeScope({ tabNonce: 'bad' });
    expect(boot(scope, 'https://site.test/')).toBeNull();
    expect(callHandler).not.toHaveBeenCalled();
    expect(CONFIG_GLOBAL in scope).toBe(false);
  });

  it('does nothing without the native bridge', () => {
    const scope: Record<string, unknown> = { [CONFIG_GLOBAL]: { tabNonce: nonce } };
    expect(boot(scope, 'https://site.test/')).toBeNull();
  });

  it('clamps very long URLs', () => {
    const { scope, callHandler } = makeScope({ tabNonce: nonce });
    boot(scope, 'https://site.test/' + 'a'.repeat(LIMITS.maxUrlLength));
    const message = callHandler.mock.calls[0]?.[1] as { payload: { url: string } };
    expect(message.payload.url).toHaveLength(LIMITS.maxUrlLength);
  });

  it('survives a handler that throws', () => {
    const scope: Record<string, unknown> = {
      [CONFIG_GLOBAL]: { tabNonce: nonce },
      flutter_inappwebview: {
        callHandler: () => {
          throw new Error('gone');
        },
      },
    };
    expect(() => boot(scope, 'https://site.test/')).not.toThrow();
  });
});
