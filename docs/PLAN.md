# v1 Plan

## Goal

Ship a fast, stable Android browser whose **website engine** reliably turns manga/manhwa chapter pages on arbitrary sites into a clean, ordered list of pages, and opens them in a native reader.

v1 is the foundation. Everything later (library, updates, downloads, sync, trackers) is built on top of the browser + engine, so v1 optimises for engine quality, testability and speed rather than feature count.

## In scope (v1)

### Browser
- Multiple tabs with a tab-switcher screen
- Address bar with search/URL detection, back/forward/reload, pull-to-refresh
- History (searchable, clearable)
- Bookmarks (simple list)
- Desktop/mobile site toggle per tab
- Private tabs (no history, no progress writes; separate cookies only once WebView profiles are wired up, see DECISIONS.md D8)
- Download of ordinary files delegated to Android's DownloadManager
- Ad and tracker blocking (global + per-site toggle, blocked-count badge)

### Website engine
- Injected TypeScript engine running at document start on every page
- Page classification: `chapter_images`, `chapter_text`, `title_details`, `listing`, `other` with confidence scores
- Manga/manhwa extraction: ordered image list, lazy-load resolution, ad/outlier removal without losing content after ads
- Chapter navigation detection: next / previous / chapter-list links
- Title + chapter label detection
- Re-analysis on SPA navigation and DOM changes (debounced)
- **Site rules**: user-assisted element picker that saves a per-domain rule (container, next/prev) and is preferred over heuristics next time
- **Correction log**: every manual fix is stored locally (future training data)
- **Developer overlay**: highlights detected container, images (kept vs. dropped with reason), nav links, scores

### Reader (minimal, to consume the engine)
- Vertical continuous mode (manhwa/webtoon)
- Paged mode with LTR/RTL
- Zoom, immersive fullscreen, tap zones
- Next/previous chapter using engine-detected links
- Remember reading mode per site
- Resume position for the last opened chapter

### App shell
- Bottom navigation, settings hub with sub-screens, theming (light/dark/AMOLED, Material You)

## Explicit non-goals (v1)

- Full library: categories, tags, update checking, multiple sources per title (v2). A basic library ships in v1 (M4.5, DECISIONS.md D11)
- Update checking, notifications (v2)
- Offline downloads of chapters (v2)
- Novel reader (v2; engine classifies text chapters in v1 but only offers "open in simple text view")
- Tracker integrations, cloud sync, accounts, backend (v4)
- Any neural/ML model in the app (heuristics only; logs corrections for later)
- iOS build (keep code portable; do not ship)

## Milestones

Each milestone ends with a working, installable APK.

### M0 — Repo foundation
- Flutter app skeleton, lint rules, CI (analyze + test + build APK)
- `engine/` TypeScript package with esbuild bundle, Vitest, Playwright
- **Done when:** CI is green; `flutter run` shows an empty shell with bottom nav.

### M1 — Browser
- Tabs, address bar, history, bookmarks, private tabs, desktop mode
- **Done when:** can browse normally for a day without the app getting in the way; switching between 10 tabs stays smooth.

### M2 — Engine core (offline-first development)
- Engine built and tested **outside Flutter** against saved HTML fixtures
- Classifier, image extractor, ad/outlier filter, nav-link finder
- **Done when:** ≥ 25 fixture pages (diverse real-world structures, incl. ads between images, lazy-loading, nested containers, SPA readers) pass extraction tests with correct order and zero lost pages.

### M3 — Engine in the browser
- Inject bundle at document start, bridge messages, MutationObserver + history hooks
- "Reader available" chip in the browser chrome with confidence
- Developer overlay
- **Done when:** visiting a supported chapter page shows the chip within ~500 ms of images loading; overlay explains every kept/dropped image.

### M3.5 — Home and shortcuts
- Home page with search pill, tab count and menu; no bottom tab bar
- User-added shortcuts with site icons captured from the WebView; editor sheet with reorder, tools, sites from history, search
- Menu sheet with tool tiles and grouped settings rows
- Top browsing header on web pages (back, forward, address pill with reader toggle, reload, ⋮, home); search screen with All / History / Bookmarks / Sites filters
- ⋮ page menu: share, open in external browser, show reader mode, open tabs, per-site and global auto reader mode, clear history, clear cache and site data (D16)
- **Done when:** a site added from history or by address opens from the home in one tap, History, Bookmarks and Developer are reachable from the menu, and the user can always go back or home from a hijacked page.

### M4 — Reader
- "Recently read" on the home page: title, chapter, site, time ago
- Vertical + paged reader, image loading with the WebView's cookies/referer
- Next/previous chapter, resume position, per-site mode memory
- Reader toggle and "Show reader mode" open the reader; auto reader mode opens it on its own per site; recently-read limit and clear; collapse the toolbar in the reader
- Status: built (D17); waiting on the device check below.
- **Done when:** reading 5 consecutive chapters on 3 different sites never needs the original page.

### M4.5 — Basic library
- "Add to library" from the reader and from title pages; the home page gets status tabs (Reading, Paused, Plan, Completed) and a Library cover grid with the last chapter under each cover (one source each)
- Title sheet: cover, site, last-read chapter and when, status, Chapters link, and a Continue button for the next chapter
- Resume the last chapter; per-title chapter state shown as read, next ready, or started
- Updates, categories, tags, downloads and the full title model stay in v2/v3 (`ROADMAP.md`)
- Status: built (D18); the device check is shared with M4.
- **Done when:** a title added while reading shows in Library with the right state, and Resume opens the next unread chapter.

### M5 — Ad blocking + site rules
- Filter-list based request blocking + cosmetic hiding, global and per-site toggle in the page menu
- List of blocked links and requests for the current page; allowed/blocked redirect and popup list
- "Report an issue" opens the Fix this page flow
- Element-picker flow to create/edit/delete site rules; correction log
- Status: built. Ad-blocker, blocked list and redirect allow/block (D19); element picker, site rules, Site rules screen, correction log and "Report an issue" (D24).
- **Done when:** a site that heuristics fail on can be fixed in under 30 seconds by the user and stays fixed.

### M6 — Polish
- Performance pass (see budgets in `ARCHITECTURE.md`), accessibility pass, settings complete
- Status (D25): Menu → Browser settings screen (search engine, auto reader mode, recently read limit, ad-blocker and site rules, clear history / recently read); every main screen checked for overflows on small and large phones, tablets and landscape at text sizes 1.0 / 1.3 / 2.0 in light, dark and AMOLED (`tool/responsive_test.dart`, 0 layout errors); Android tap-target, label and contrast guidelines tested (`test/ui/accessibility_test.dart`); engine analysis ≤ 15 ms per fixture in desktop Chromium, bundle 46 KB. Cold start, scrolling fps and reader open time still need a device check.
- **Done when:** release APK is shareable with friends.

## Success criteria for v1

- Correct extraction on the large majority of manga/manhwa sites the user actually reads (tracked in `engine/fixtures/README.md`)
- No content lost because of ads placed between pages
- Reader opens in under 300 ms after tapping the chip (images then stream in)
- No crashes or jank in normal browsing
