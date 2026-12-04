import {
  createMessage,
  HANDLER_NAME,
  type EngineConfig,
  type ImplementedMessageType,
  type PayloadByType,
} from './protocol';

/** Signature of flutter_inappwebview's `callHandler`. */
export type CallHandler = (name: string, ...args: unknown[]) => unknown;

export interface Bridge {
  send<T extends ImplementedMessageType>(type: T, payload: PayloadByType[T]): void;
}

/**
 * Captures the native `callHandler` at boot, before page scripts run, so a
 * page cannot swap it out later. The nonce lives only in this closure.
 */
export function createBridge(config: EngineConfig, callHandler: CallHandler): Bridge {
  const { tabNonce } = config;
  return {
    send(type, payload) {
      try {
        void callHandler(HANDLER_NAME, createMessage(type, tabNonce, payload));
      } catch {
        // The bridge can disappear during navigation; there is nobody to tell.
      }
    },
  };
}

interface InAppWebViewGlobal {
  flutter_inappwebview?: { callHandler?: unknown };
}

/** Finds the native handler on `scope` and binds it, or returns null. */
export function findCallHandler(scope: object): CallHandler | null {
  const host = (scope as InAppWebViewGlobal).flutter_inappwebview;
  const handler = host?.callHandler;
  if (typeof handler !== 'function') return null;
  return (handler as CallHandler).bind(host);
}
