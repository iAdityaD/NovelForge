# Architecture

## Principles

1. **Local-first.** Everything works with no account and no server.
2. **The engine is a separate product.** It is a TypeScript library with its own tests; the Flutter app only hosts it.
3. **The page the user opened is the source of truth.** Extraction runs on the live DOM in the user's session. We never re-scrape behind the user's back in v1.
4. **Strict bridge.** Web pages never talk to the app directly; only typed, validated engine messages cross the bridge.
5. **Lightweight by default.** No heavy dependencies without a measured reason.

## Tech stack

| Layer | Choice | Why |
|---|---|---|
| App framework | **Flutter (stable)** + Dart | One codebase, iOS later, fast UI |
| WebView | **`flutter_inappwebview`** | User scripts at document start, JS handlers, cookie manager, content blockers, multi-window |
| State | **Riverpod** (with code generation) | Testable, no BuildContext coupling |
| Navigation | **go_router** with `StatefulShellRoute` | Bottom tabs that keep their own stacks |
| Database | **Drift** (SQLite) | Type-safe, reactive queries, migrations |
| Key-value prefs | `shared_preferences` (small settings only) | Simple |
| Image loading (reader) | Own `ImageProvider` over `dart:io` HttpClient with the page's cookies/Referer/UA, decoded at screen width (D17); disk cache later | No extra package; zoom via `InteractiveViewer` |
| Engine language | **TypeScript** (strict) | Runs inside every page |
| Engine bundling | **esbuild** → single IIFE file, minified | Tiny, fast builds |
| Engine tests | **Vitest** (+ happy-dom/jsdom for unit) and **Playwright** (real Chromium on fixtures) | Fast loop on desktop |
| Ad blocking | EasyList / EasyPrivacy compiled to a domain set + cosmetic selectors | Cheap lookups |
| CI | GitHub Actions | analyze, test, build APK, run engine tests |

No backend in v1. When sync arrives (v4), Spring Boot + PostgreSQL is acceptable, but a managed option (e.g. Supabase) should be re-evaluated first.

## High-level flow

```
User opens URL
  → WebView loads page
  → engine.js injected at DOCUMENT_START (all frames: main frame only in v1)
  → engine observes DOM + navigation, debounced analysis
  → engine posts typed message over bridge: PAGE_ANALYZED { classification, confidence, extraction? }
  → Dart EngineService validates + stores result in TabState
  → Browser chrome shows "Reader" chip (auto-open if confidence ≥ threshold and user enabled it)
  → User opens Reader → ReaderScreen receives normalized Chapter model
  → Images fetched with WebView cookies + Referer; progress saved to Drift
```

## Modules (Flutter app)

```
app/lib/
  main.dart
  app/                 # App widget, router, theme, DI bootstrap
  core/                # result types, logging, utils, constants, errors
  data/
    db/                # Drift database, tables, DAOs, migrations
    repositories/      # HistoryRepo, BookmarkRepo, SiteRuleRepo, ProgressRepo, CorrectionRepo, SettingsRepo
  engine_host/         # Everything that talks to the injected engine
    bridge/            # message schemas (Dart mirrors of engine/src/protocol.ts), validation
    engine_service.dart
    adblock/           # filter list loading, request interception, cosmetic CSS
  features/
    browser/           # tabs, address bar, tab switcher, page sheet, private mode
    reader/            # vertical + paged readers, controls, settings sheet
    history/
    bookmarks/
    site_rules/        # element picker flow, rule list/editor
    settings/          # settings hub + sub-screens
    dev_tools/         # developer overlay host, engine logs
  ui/                  # design system: tokens, components, sheets, chips
```

Rules:
- `features/*` may depend on `data`, `engine_host`, `ui`, `core`; never on each other directly (share via providers/routes).
- `engine_host` is the only place that knows about JavaScript.

## Engine package

```
engine/
  src/
    index.ts           # entry: boot, observers, scheduler
    protocol.ts        # message types + version (single source of truth)
    observe/           # MutationObserver batching, history API hooks, load tracking
    classify/          # feature extraction + weighted scorer
    extract/
      images/          # candidate collection, URL resolution, lazy-load, ordering, outlier filter
      text/            # basic text chapter extraction (v1 minimal)
      nav/             # next/prev/chapter-list link detection
      meta/            # title, chapter label, JSON-LD, Open Graph
    rules/             # applying user site rules (selectors) before heuristics
    devtools/          # overlay rendering (only when enabled)
    util/
  fixtures/            # saved HTML pages + expected.json per fixture
  tests/
    unit/              # Vitest
    e2e/               # Playwright against fixtures
  build.mjs            # esbuild script → dist/engine.js
```

The built `dist/engine.js` is copied into `app/assets/engine/engine.js` by a build step (script in `scripts/`), and its version hash is checked at runtime.

## Bridge protocol

- Engine → app via `window.flutter_inappwebview.callHandler('nf', message)`.
- Every message: `{ v: <protocolVersion>, type, tabNonce, payload }`.
- `tabNonce` is a random value the app makes for each tab and injects with the script on every page load; messages with the wrong nonce are dropped (stops random page scripts from spoofing the engine). Messages from iframes are dropped too.
- Injection: the app's user script sets `window.__NF_CONFIG__ = { tabNonce }` immediately followed by the bundle. At boot the engine reads and **deletes** that global, captures `flutter_inappwebview.callHandler` before any page script runs, and keeps both the nonce and the handler only in a closure. A page that later replaces `callHandler` cannot intercept engine messages.
- The app → engine API is a function on a random global name (`apiName`, passed in the config) that is non-enumerable and non-writable, and every call must carry the nonce. A page script that finds the function still cannot use it.
- Payloads have size limits (e.g. max 2,000 image entries, max string lengths) and are validated in Dart before use.
- App → engine only through `evaluateJavascript` calling `window[apiName](tabNonce, command, argument?)`; the argument is passed as a JSON literal. Commands in protocol v9 (unchanged since v8): `analyze`, `devOverlayOn`, `devOverlayOff`; (v4) `clickNext`/`clickPrev`, which press the page's own next/previous control when it has no link; (v5) `setRule` (argument `{content?, next?, prev?}` selectors, or none to clear), sent after every `READY` on a host with a rule and after saving one, and the picker commands `pickerStart` (argument `content` / `next` / `prev`), `pickerGrow`, `pickerShrink`, `pickerStop`; (v6) `collectChapters`, sent only to off-screen series pages whose `title.pager` is set; (v7) `loadPending`, sent by the reader while the extraction has pending pages; (v8) `setRecipe` (argument `{pages?, next?, prev?, chapters?}` selectors, or none to clear), sent after every `READY` on a host with a learned recipe in use (ENGINE §7.2).
- Off-screen pages: `engine_host/page_analyzer.dart` loads a same-site URL the engine reported (another part of a split chapter, another page of a chapter list) in a headless WebView with the engine injected, and returns its analysis. One page at a time, 20 s timeout.
- Contract samples: `engine/contract/*.json` are real engine messages written by an engine test and parsed by an app test, so both sides are checked against the same example.

Message types (protocol v9; v9 adds `text` (sanitized chapter HTML up to `LIMITS.maxTextHtmlLength`, paragraph count, names, next/prev links) to `PAGE_ANALYZED` on text chapters (D33); v8 adds `learned` (selectors the heuristics were sure about) to `PAGE_ANALYZED` and the `setRecipe` command; v7 adds the `loadPending` command only; v6 adds `CHAPTER_LIST` and `title.pager`; v5 adds `PICKER_RESULT` and `rule: applied | stale` on `PAGE_ANALYZED`; v3 adds `title` to `PAGE_ANALYZED` on series pages; v4 adds `pagination`, `nextClick`/`prevClick` to extractions and `listPages` to `title`):

| Type | Direction | Purpose |
|---|---|---|
| `READY` | engine → app | engine booted, protocol version |
| `PAGE_ANALYZED` | engine → app | classification + confidence + optional extraction |
| `EXTRACTION_UPDATED` | engine → app | more images resolved (lazy load) |
| `PICKER_RESULT` | engine → app | the picker's selection: step, one robust selector (≤ 512 chars) or null, image count, label, link (v5) |
| `CHAPTER_LIST` | engine → app | every chapter gathered by pressing the list's page buttons, newest first (≤ 2000), and whether every page loaded (v6) |
| `ENGINE_ERROR` | engine → app | caught error with context (for dev tools) |

## Normalized models

```text
PageAnalysis { url, canonicalUrl?, kind, confidence: {kind: score}, signals[], extraction?, title? }
TitleInfo { name, coverUrl?, chapters: [{ url, label, number? }], listPages?, tags? }   // series pages; newest first, ≤ 2,000; listPages = other pages of the list (v4, ≤ 100)
ChapterExtraction {
  titleName?, chapterLabel?, chapterNumber?, readingDirectionHint?,
  pages: [{ index, url, srcset?, width?, height?, sourceSelector }],
  dropped: [{ url, reason }],            // for dev overlay + debugging
  nav: { next?, prev?, chapterList?, nextClick?, prevClick? },
  pagination?: { current, urls[] },      // chapter split over page URLs (v4, ≤ 500)
  ruleUsed?: siteRuleId, engineVersion
}
```

## Data model (Drift, v1 tables)

| Table | Purpose |
|---|---|
| `history_entries` | url, title, visited_at (repeat visits within 30 min merge into one row) |
| `bookmarks` | url, title, folder, created_at |
| `site_rules` | domain, path_pattern?, container_selector, next_selector?, prev_selector?, mode_pref, version, created_at, updated_at |
| `site_prefs` | host, auto_reader (null = follow the global switch; v3), reading_mode (`vertical`/`paged_ltr`/`paged_rtl`; v4), ad_block (false = off on this site; v6) |
| `filter_lists` | id (`easylist`/`easyprivacy`), enabled, content, updated_at, checked_at, etag, last_modified (v6) |
| `redirect_rules` | from_host, to_host (sites), allow, created_at (v6) |
| `app_settings` | key, value (auto reader mode, recently-read limit, reader background; v3; ad-blocker and redirect switches; v6) |
| `reading_progress` | chapter_url (PK), host, title_name, chapter_label, page_index, page_count, updated_at (v4; drives resume and Recently read) |
| `library_titles` | title_key (host + normalized name, unique), name, host, title_url?, cover_url?, cover_referer?, status (`reading`/`paused`/`plan`/`completed`/`dropped`), added_at, updated_at, last chapter url/label/number, last_read_at, last page index/count, next_chapter_url? (v5); language?, score?, started_on?, tags (newline-separated), read_through_url? (v7) |
| `reader_prefs` | title_key, settings (JSON reader settings for one series; defaults are `app_settings.reader_defaults`; v7) |
| `library_chapters` | title_id → library_titles (cascade), url, label, number?, position (newest first; the series page's chapter list; v5) |
| `corrections` | url, domain, engine_version, engine_output_json, user_fix_json, created_at |
| `shortcuts` | url (unique; tools use `novelforge:`), title, position, created_at |
| `site_icons` | host, png (≤ 64 KB, from the WebView's favicon callback), updated_at |
| `learned_recipes` | host (key, without `www.`), active (JSON selectors in use), candidate (JSON, a newer recipe), candidate_hits, confirmations, updated_at; at most 500 hosts (schema v9, ENGINE §7.2) |
| `recipe_sources` | url (key), name?, recipes (the downloaded recipe file, cleaned), recipe_count, added_at, updated_at?, error? (schema v10, ENGINE §7.3) |
| `session_tabs` | id, url, title, position, desktop_mode, is_active (restore session; private tabs are never stored) |

The basic library (M4.5, D18) has one source per title. The canonical title / source entry model from the original spec arrives in v2. `reading_progress` is keyed by canonical chapter URL so it can be migrated later.

## Image loading in the reader

Many sites reject image requests that don't look like they came from their own page. The reader therefore:
1. Reads cookies for the image host from the WebView `CookieManager`.
2. Sends `Referer: <chapter page URL>` and the WebView's `User-Agent`.
3. Falls back to **in-page reader mode** (engine re-renders the extracted images inside the WebView with a clean layout) if native fetching fails for a site. This keeps the site's own session and is a safe universal fallback.

## Ad blocking

Code: `engine_host/adblock/` (DECISIONS.md D19).
- **Lists**: EasyList + EasyPrivacy, downloaded from easylist.to on first start and then checked weekly (`If-None-Match`/`If-Modified-Since`), stored as text in `filter_lists`, compiled with `Isolate.run` at start (about 0.5 s on a desktop for ~110k network rules and ~30k hiding rules).
- **Matching** (`FilterSet`): plain `||host^` rules in a hash set, other host rules by host, the rest by their longest URL word; exceptions checked after a hit. About 25 µs per request. Options: types, `third-party`, `domain=`, `match-case`, `popup`, `document`, `generichide`/`elemhide`. Rules with `redirect`, `csp`, `removeparam` and similar are left out, as are regex rules and procedural or scriptlet hiding rules.
- **Network blocking** uses `flutter_inappwebview`'s `shouldInterceptRequest` (on only while the ad-blocker is on). Android does not say what a request is for, so the type comes from `Accept` and the extension. Each request costs a platform-channel round trip; whether that fits the budget is still to be measured on a device. If it does not, the plan is a small native matcher.
- **Never blocked**: main-frame pages, hosts the engine found this page's chapter images on, the site's own images and data requests, and images matched only by a generic (non-host) rule.
- **Hiding**: generic plus site CSS (`display:none!important`, 40 selectors per rule so one bad selector drops only its group), injected at load start and again at load stop with a random style id.
- **Redirects and new windows** (`navigation_guard.dart`): a page may not take the user to another site when the destination is on the lists, when it is a new window, or when it happens without a tap (server redirects are fine). The user's allow/block choices per site pair win.
- Per-site switch (`site_prefs.ad_block`) and a per-tab log of what was blocked.

## Performance budgets (targets)

| Metric | Target |
|---|---|
| Cold start to usable browser | < 1.5 s on a mid-range device |
| Engine script size (minified) | < 60 KB |
| Engine analysis per run | < 30 ms main-thread on typical chapter page |
| Chip shown after images load | < 500 ms |
| Reader open | < 300 ms to first frame |
| Scrolling | 60 fps, no frame > 32 ms in reader |
| Reader memory | bounded decoded-image cache (decode at display size) |

## Security & privacy

- History, rules, corrections stay on device. No analytics in v1.
- Engine never reads form fields, passwords or cookies.
- Private tabs: no history, no progress writes. Android WebView shares one cookie store per app, so clearing cookies when a private tab closes would also clear normal tabs. Private tabs get their own cookies only through a separate WebView profile (`androidx.webkit.Profile`, multi-profile feature), which likely needs a small native plugin; until then, private tabs do not clear cookies and the UI says so (see DECISIONS.md D8).
- Remote rule/adapter updates (future) are data-only JSON, schema-validated, never executable code.
