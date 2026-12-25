// Bundles src/index.ts into a single minified IIFE at dist/engine.js and
// enforces the size budget from docs/ARCHITECTURE.md.
import { build } from 'esbuild';
import { readFile, stat } from 'node:fs/promises';

const MAX_BUNDLE_BYTES = 60 * 1024;
const outfile = 'dist/engine.js';
const pkg = JSON.parse(await readFile('package.json', 'utf8'));

await build({
  entryPoints: ['src/index.ts'],
  outfile,
  bundle: true,
  format: 'iife',
  minify: true,
  target: ['chrome80'],
  legalComments: 'none',
  define: { __ENGINE_VERSION__: JSON.stringify(pkg.version) },
  logLevel: 'info',
});

// Test bundle with the full analyser exposed for Playwright (never shipped).
await build({
  entryPoints: ['src/test_entry.ts'],
  outfile: 'dist/engine.test.js',
  bundle: true,
  format: 'iife',
  minify: true,
  target: ['chrome80'],
  legalComments: 'none',
  define: { __ENGINE_VERSION__: JSON.stringify(pkg.version) },
  logLevel: 'warning',
});
// Series layouts for the web simulation (scripts/browse.mjs, never shipped).
await build({
  entryPoints: ['src/sim_entry.ts'],
  outfile: 'dist/engine.sim.js',
  bundle: true,
  format: 'iife',
  minify: true,
  target: ['chrome80'],
  legalComments: 'none',
  logLevel: 'warning',
});

const analyzerSize = (await stat('dist/engine.test.js')).size;
console.log(`analyzer (test bundle): ${analyzerSize} bytes`);
if (analyzerSize > MAX_BUNDLE_BYTES) {
  console.error('the analyzer alone is over the engine size budget');
  process.exit(1);
}

const { size } = await stat(outfile);
console.log(`engine.js: ${size} bytes (budget ${MAX_BUNDLE_BYTES})`);
if (size > MAX_BUNDLE_BYTES) {
  console.error('engine.js is over the size budget');
  process.exit(1);
}
