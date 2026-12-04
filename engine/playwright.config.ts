import { defineConfig } from '@playwright/test';

// Set PLAYWRIGHT_CHROMIUM_PATH to use a preinstalled Chromium instead of
// the one `npx playwright install chromium` downloads.
const executablePath = process.env['PLAYWRIGHT_CHROMIUM_PATH'];

export default defineConfig({
  testDir: 'tests/e2e',
  fullyParallel: true,
  forbidOnly: !!process.env['CI'],
  reporter: process.env['CI'] ? 'github' : 'list',
  use: {
    browserName: 'chromium',
    trace: 'off',
    ...(executablePath ? { launchOptions: { executablePath } } : {}),
  },
});
