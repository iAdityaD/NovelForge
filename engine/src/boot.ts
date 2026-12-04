import { createBridge, findCallHandler, type Bridge } from './bridge';
import { CONFIG_GLOBAL, clampString, LIMITS, parseConfig, type EngineConfig } from './protocol';
import { ENGINE_VERSION } from './version';

/** Event flutter_inappwebview fires once its JavaScript bridge is ready. */
export const PLATFORM_READY_EVENT = 'flutterInAppWebViewPlatformReady';

export type OnBridge = (bridge: Bridge, config: EngineConfig) => void;

interface EventScope {
  addEventListener?: (type: string, listener: () => void, options?: { once?: boolean }) => void;
}

/**
 * Reads and removes the injected config, captures the bridge and announces
 * READY, then hands the bridge to [onBridge]. Returns the bridge, or null
 * when the config is missing (nothing happens) or the native bridge is not
 * there yet (boot finishes on the platform-ready event).
 */
export function boot(scope: Record<string, unknown>, url: string, onBridge?: OnBridge): Bridge | null {
  const config = parseConfig(scope[CONFIG_GLOBAL]);
  delete scope[CONFIG_GLOBAL];
  if (config === null) return null;

  const start = (): Bridge | null => {
    const callHandler = findCallHandler(scope);
    if (callHandler === null) return null;
    const bridge = createBridge(config, callHandler);
    bridge.send('READY', {
      engineVersion: ENGINE_VERSION,
      url: clampString(url, LIMITS.maxUrlLength),
    });
    onBridge?.(bridge, config);
    return bridge;
  };

  const bridge = start();
  if (bridge === null) {
    // Some WebViews define the bridge a moment after document-start scripts.
    (scope as EventScope).addEventListener?.(PLATFORM_READY_EVENT, () => void start(), { once: true });
  }
  return bridge;
}
