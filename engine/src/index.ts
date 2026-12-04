import { boot } from './boot';

// Entry point of dist/engine.js. Runs at DOCUMENT_START in the main frame.
// Analysis, observers and extraction arrive in M2/M3.
boot(globalThis as unknown as Record<string, unknown>, location.href);
