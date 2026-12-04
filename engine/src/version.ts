/** Replaced at build time by esbuild `define`; falls back for tests. */
declare const __ENGINE_VERSION__: string | undefined;

export const ENGINE_VERSION: string =
  typeof __ENGINE_VERSION__ === 'string' ? __ENGINE_VERSION__ : '0.0.0-dev';
