# Roadmap (after v1)

v1 = Browser + Website Engine + minimal Reader. See `PLAN.md`.

## v2 — Library & reading

- Full library (building on the basic v1 library) with the three-entity model: **Canonical Title**, **Source Entry** (a site's version), **Library Entry** (the user's relationship)
- Categories as tabs, tags, statuses (Reading, Completed, On hold, Dropped, Plan to read), sort/filter sheets
- Title details page extraction (chapter lists) from `title_details` pages
- Normalized chapter identity (10, 10.5, 10 part 2, extras)
- Update checking (best effort): on app open and via WorkManager, using a hidden WebView for sites that need JS; adaptive intervals; respectful rate limits
- New-chapter notifications (local)
- Novel reader: Mozilla Readability + custom layer, typography settings, paragraph-anchored progress
- Engine: first trained tree model from the corrections log

## v3 — Offline & portability

- Chapter downloads: queue, bounded concurrency, Wi-Fi-only, pause/resume, per-title storage view, auto-cleanup
- Backup/restore to a local file (JSON + SQLite export)
- Source migration with chapter mapping and confirmation for uncertain matches
- Data-only site adapters (JSON), versioned, updatable without app updates
- Statistics (active reading time, chapters, streaks), private by default

## v4 — Connected

- Tracker integrations: AniList, MyAnimeList, MangaUpdates (OAuth, clear sync direction)
- Optional cloud sync (account, devices, conflict rules: versioned ops, per-field merge for progress)
- Optional small image classifier for uncertain images
- iOS build (WKWebView, BackgroundTasks limits accepted)

## Always

- Every real-site bug → fixture + test
- Performance budgets enforced
- Privacy: local by default, nothing uploaded without explicit action
