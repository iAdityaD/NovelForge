/**
 * Bridge protocol between the injected engine and the app.
 *
 * This file is the single source of truth. When it changes, update the Dart
 * mirror in app/lib/engine_host/bridge/ and bump PROTOCOL_VERSION in both.
 */

export const PROTOCOL_VERSION = 1;

/** Name of the flutter_inappwebview JavaScript handler the engine posts to. */
export const HANDLER_NAME = 'nf';

/** Global the app sets right before the bundle; the engine reads and deletes it. */
export const CONFIG_GLOBAL = '__NF_CONFIG__';

/** Limits the app enforces when validating payloads. */
export const LIMITS = {
  maxImages: 2000,
  maxUrlLength: 4096,
  maxStringLength: 1024,
  maxNonceLength: 128,
} as const;

export type MessageType =
  | 'READY'
  | 'PAGE_ANALYZED'
  | 'EXTRACTION_UPDATED'
  | 'PICKER_RESULT'
  | 'ENGINE_ERROR';

/** Configuration the app injects with the bundle on every page load. */
export interface EngineConfig {
  /** Random per-page value; the app drops messages that do not carry it. */
  readonly tabNonce: string;
}

export interface ReadyPayload {
  readonly engineVersion: string;
  readonly url: string;
}

export interface EngineErrorPayload {
  readonly message: string;
  readonly stage: string;
}

/** Payload type for each message. Later milestones fill in the rest. */
export interface PayloadByType {
  READY: ReadyPayload;
  ENGINE_ERROR: EngineErrorPayload;
}

export type ImplementedMessageType = keyof PayloadByType;

export interface EngineMessage<T extends ImplementedMessageType> {
  readonly v: typeof PROTOCOL_VERSION;
  readonly type: T;
  readonly tabNonce: string;
  readonly payload: PayloadByType[T];
}

export function createMessage<T extends ImplementedMessageType>(
  type: T,
  tabNonce: string,
  payload: PayloadByType[T],
): EngineMessage<T> {
  return { v: PROTOCOL_VERSION, type, tabNonce, payload };
}

/** Returns the config if `value` is a well-formed EngineConfig, else null. */
export function parseConfig(value: unknown): EngineConfig | null {
  if (typeof value !== 'object' || value === null) return null;
  const tabNonce: unknown = (value as Record<string, unknown>)['tabNonce'];
  if (typeof tabNonce !== 'string') return null;
  if (tabNonce.length < 16 || tabNonce.length > LIMITS.maxNonceLength) return null;
  return { tabNonce };
}

/** Cuts a string to the protocol's maximum length. */
export function clampString(value: string, max: number = LIMITS.maxStringLength): string {
  return value.length > max ? value.slice(0, max) : value;
}
