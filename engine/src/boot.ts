import { createBridge, findCallHandler, type Bridge } from './bridge';
import { CONFIG_GLOBAL, clampString, LIMITS, parseConfig } from './protocol';
import { ENGINE_VERSION } from './version';

/**
 * Reads and removes the injected config, captures the bridge and announces
 * READY. Returns null (and does nothing) when the config or bridge is missing.
 */
export function boot(scope: Record<string, unknown>, url: string): Bridge | null {
  const config = parseConfig(scope[CONFIG_GLOBAL]);
  delete scope[CONFIG_GLOBAL];
  if (config === null) return null;

  const callHandler = findCallHandler(scope);
  if (callHandler === null) return null;

  const bridge = createBridge(config, callHandler);
  bridge.send('READY', {
    engineVersion: ENGINE_VERSION,
    url: clampString(url, LIMITS.maxUrlLength),
  });
  return bridge;
}
