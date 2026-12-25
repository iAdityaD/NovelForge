/**
 * Web simulation entry (dist/engine.sim.js). Exposes the series layouts to
 * scripts/browse.mjs and the e2e tests. Never shipped in the app.
 */
import { fetchFullList, findSeries } from './series';

/** The comic home page the series layouts read, with its full list fetched from inside the page. */
(globalThis as unknown as Record<string, unknown>)['__nfSeries'] = async (fetchAll: boolean) => {
  const found = findSeries(document, location.href);
  if (found === null) return null;
  const { listing, layout } = found;
  if (layout === null || !fetchAll) return { listing, full: null };
  const full = await fetchFullList(document, location.href, layout, listing.chapters, async (request) => {
    const response = await fetch(request.url, {
      method: request.method,
      credentials: 'same-origin',
      headers: {
        'X-Requested-With': 'XMLHttpRequest',
        ...(request.body === undefined ? {} : { 'Content-Type': 'application/x-www-form-urlencoded' }),
      },
      ...(request.body === undefined ? {} : { body: request.body }),
    });
    return response.ok ? response.text() : null;
  });
  return { listing, full };
};
