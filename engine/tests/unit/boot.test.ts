import { describe, expect, it, vi } from 'vitest';
import { boot, PLATFORM_READY_EVENT } from '../../src/boot';
import { CONFIG_GLOBAL, HANDLER_NAME, LIMITS, PROTOCOL_VERSION } from '../../src/protocol';

const nonce = 'n'.repeat(24);
const apiName = '__nf_abcdef123456';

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
    const { scope, callHandler } = makeScope({ tabNonce: nonce, apiName });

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
    const { scope, callHandler } = makeScope({ tabNonce: nonce, apiName });
    const bridge = boot(scope, 'https://site.test/');
    const spoofed = vi.fn();
    (scope['flutter_inappwebview'] as { callHandler: unknown }).callHandler = spoofed;

    bridge?.send('ENGINE_ERROR', { message: 'x', stage: 'test' });

    expect(spoofed).not.toHaveBeenCalled();
    expect(callHandler).toHaveBeenCalledTimes(2);
  });

  it('does nothing without a valid config', () => {
    const { scope, callHandler } = makeScope({ tabNonce: 'bad', apiName });
    expect(boot(scope, 'https://site.test/')).toBeNull();
    expect(callHandler).not.toHaveBeenCalled();
    expect(CONFIG_GLOBAL in scope).toBe(false);
  });

  it('does nothing without the native bridge', () => {
    const scope: Record<string, unknown> = { [CONFIG_GLOBAL]: { tabNonce: nonce, apiName } };
    expect(boot(scope, 'https://site.test/')).toBeNull();
  });

  it('finishes booting when the platform-ready event arrives', () => {
    const listeners = new Map<string, () => void>();
    const callHandler = vi.fn();
    const onBridge = vi.fn();
    const scope: Record<string, unknown> = {
      [CONFIG_GLOBAL]: { tabNonce: nonce, apiName },
      addEventListener: (type: string, listener: () => void) => listeners.set(type, listener),
    };

    expect(boot(scope, 'https://site.test/', onBridge)).toBeNull();
    expect(onBridge).not.toHaveBeenCalled();

    scope['flutter_inappwebview'] = { callHandler };
    listeners.get(PLATFORM_READY_EVENT)?.();

    expect(callHandler).toHaveBeenCalledOnce();
    expect(onBridge).toHaveBeenCalledWith(expect.anything(), { tabNonce: nonce, apiName });
  });

  it('clamps very long URLs', () => {
    const { scope, callHandler } = makeScope({ tabNonce: nonce, apiName });
    boot(scope, 'https://site.test/' + 'a'.repeat(LIMITS.maxUrlLength));
    const message = callHandler.mock.calls[0]?.[1] as { payload: { url: string } };
    expect(message.payload.url).toHaveLength(LIMITS.maxUrlLength);
  });

  it('survives a handler that throws', () => {
    const scope: Record<string, unknown> = {
      [CONFIG_GLOBAL]: { tabNonce: nonce, apiName },
      flutter_inappwebview: {
        callHandler: () => {
          throw new Error('gone');
        },
      },
    };
    expect(() => boot(scope, 'https://site.test/')).not.toThrow();
  });
});
