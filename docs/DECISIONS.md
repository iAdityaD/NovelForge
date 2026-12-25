# Decision Log

Short records of decisions and why. Add new entries at the bottom; never rewrite old ones (supersede instead).

## D1 — Fresh start (2026-12-02)
The previous Kotlin/Gradle multi-module codebase and its git history were permanently removed. The project restarts from the plan in `docs/`.

## D2 — Flutter over native Kotlin
Android first, iOS later. Flutter gives one codebase with good performance; `flutter_inappwebview` covers the required WebView features (document-start scripts, JS handlers, cookies, content blockers) on both platforms. Native Kotlin would give slightly more WebView control but doubles work for iOS.

## D3 — Engine as a standalone TypeScript package
The engine is the product's core and runs inside web pages. Building it as its own package lets us test against saved pages on desktop (Vitest + Playwright) with a fast feedback loop, independent of the app.

## D4 — Heuristics first, no ML in v1
Profile-based outlier filtering handles ads between pages cheaply and transparently. Corrections are logged from day one so that a small tree model can be trained later on real failures. Neural models (markup or vision) are too heavy for real-time per-page use in v1.

## D5 — No backend in v1
Local-first. Sync and accounts are v4. Spring Boot is acceptable then, but a managed backend will be evaluated first.

## D6 — Reader fetches images with the page's session
Use WebView cookies + Referer + User-Agent for native image loading; fall back to an in-page reader layout when a site refuses outside requests. No bypassing of DRM, paywalls or logins.

## D7 — Bottom-tab shell with per-tab stacks
`go_router` `StatefulShellRoute`. Contextual page options in a bottom sheet; app settings split into focused sub-screens.

## D8 — Private tabs and the shared cookie store (2026-12-04)
Android WebView keeps one cookie store per app process. The original plan cleared cookies when a private tab closed, which would also sign the user out of every normal tab. Private tabs therefore skip history and progress writes in v1, and get separate cookies only once a separate WebView profile (`androidx.webkit.Profile`) is wired up, probably through a small native plugin. Until then, the UI must not promise cookie isolation.

## D9 — M0 toolchain choices (2026-12-04)
- Flutter stable 3.50 (pinned in CI). Its templates import `package:material_ui`, the Material library published separately from the SDK; the app follows that.
- Generated Dart code (`*.g.dart`, `*.freezed.dart`) is not committed; CI and developers run `build_runner`.
- The engine bundle is a build output: CI builds it once and hands it to the app job; locally `scripts/sync_engine.sh` copies it into `app/assets/engine/`.
- The engine receives its per-page config through a `__NF_CONFIG__` global that it deletes at boot (see ARCHITECTURE.md, Bridge protocol).
- A Dart test reads `engine/src/protocol.ts` and fails if the Dart mirror's version, names, limits or message types drift.
- TypeScript 7, esbuild, Vitest with happy-dom, Playwright (Chromium). Bundle size budget (60 KB) is enforced by `engine/build.mjs`.

## D10 — M1 browser choices (2026-12-04)
- **`flutter_inappwebview` 6.2.0-beta.3, pinned.** The last stable (6.1.5, Oct 2024) does not build with Android Gradle Plugin 9 (its Android module uses `proguard-android.txt`). The beta fixes that. Upgrade to the next stable release when it ships, and re-check that the package is still maintained before M3; if it is not, the fallback is `webview_flutter` plus a small native plugin for document-start scripts.
- **Only the active tab's WebView widget is built.** Other tabs keep their page natively through `InAppWebViewKeepAlive`, so switching is instant without stacking ten platform views. Closing a tab destroys its WebView; Undo reloads the page.
- **Address bar:** bare domains get `https://` (`http://` for localhost and IPs); everything else is a search on DuckDuckGo (no account, no tracking; a search-engine setting comes with the settings screens). Typed `javascript:`, `file:` and `intent:` input is searched, never opened. Inside pages, only web schemes navigate; app links (`intent:`, `market:`, `mailto:`) are blocked for now.
- **History merging:** visits to the same URL within 30 minutes update one row, so reloads and SPA re-renders do not flood History.
- **Hand-written providers for Drift rows.** riverpod_generator cannot resolve Drift's generated row types in the same build step, so the two stream providers that return Drift rows are written by hand. Everything else uses code generation.
- **Not in M1:** handing file downloads to Android's DownloadManager, find in page, and tab thumbnails. They stay in v1 scope and land with M6 polish unless needed earlier.

## D11 — Basic library in v1, compared with the reference app (2026-12-04)
Sunny compared NovelForge with the app it is modelled on and chose to add a small library right after the reader (M4.5): Add to library, a Library tab, resume, and read / next ready / started chapter states. The full library (categories, tags, update checks, several sources per title) stays in v2. Not planned for now: anime episode tracking, importing a library from trackers (v4 only pushes progress), and a desktop browser extension (possible later because the engine is plain TypeScript). NovelForge keeps its own name, art and wording; it matches features, not branding. The app never ships a list of sites: it stays a general browser.

## D12 — M2 engine choices (2026-12-04)
- **Synthetic fixtures only.** The 35 fixtures in `engine/fixtures/` are generated by `engine/scripts/generate_synthetic_fixtures.py`. They copy the structure of common reader layouts (WordPress manga themes, reader-area themes, webtoon-style viewers, SPA readers) and the traps seen on real sites (ads between pages, lazy loading, shuffled files, canvas readers), with made-up hosts and no real images. Pages from third-party sites are not saved into the repo; real-site fixtures come from sites the user reads, saved stripped of images.
- **Same expectations in two environments.** Each fixture runs in happy-dom (Vitest, sizes from attributes) and in Chromium (Playwright, real layout, placeholder images sized like the originals).
- **The analyser is not in the shipped bundle yet.** `dist/engine.js` still only boots and says READY; M3 wires analysis, observers and `PAGE_ANALYZED`. The build also makes `dist/engine.test.js` (analyser exposed for Playwright, never shipped) and checks it against the 60 KB budget; it is about 24 KB.
- **Protocol unchanged.** Result types live in `src/model.ts`; they join `protocol.ts` (with a version bump and the Dart mirror) in M3.

## D13 — Visual identity (2026-12-04)
Sunny asked for a richer design with a real colour palette. NovelForge gets its own identity rather than the reference app's: an **Ember / Tide / Plum** palette with warm paper and cool ink neutrals, **Sora + Manrope** (variable fonts, SIL OFL, bundled so the app never downloads fonts), a code-drawn brand mark, and host-coloured site monograms instead of favicons (favicons would mean extra network requests, CLAUDE.md rule 10). Colour schemes are written by hand instead of `ColorScheme.fromSeed`, so contrast is chosen per role. Private browsing turns the whole chrome plum, so a private tab can't be mistaken for a normal one. Material You dynamic colour is postponed to an opt-in Appearance setting, because it would replace the palette by default. The two fonts add about 280 KB to the APK.

## D14 — M3 engine-in-browser choices (2026-12-04)
- **The nonce is per tab, not per page load.** `flutter_inappwebview` sets user scripts when the WebView is created, and tabs keep their WebView alive natively, so swapping the script on every navigation would race with the page load. Pages cannot read the nonce either way: the engine deletes the config before any page script runs. New tabs, and tabs restored after a restart, get new credentials.
- **The app → engine API is a random, hidden global that also needs the nonce** (it closes the M3 open item in ARCHITECTURE.md).
- **Re-analyse in full instead of diffing incrementally.** A full run costs a few milliseconds, and one code path is easier to trust than an incremental one. The engine sends only what changed (fingerprint), and backs off on pages that keep mutating without changing the result.
- **The Reader chip follows UI_UX.md:** "Reader ready" from 80% confidence, "Open in reader?" from 50%, and nothing below that. Image chapters also need at least two readable pages, and canvas readers get no chip until a fallback exists. Swiping the chip away hides it for that page.
- **The chip opens a chapter sheet for now.** It shows what was found and why, and has the Open reader button disabled until M4 builds the reader.
- **The developer overlay is in memory** like the theme setting, until the settings repository lands.

## D15 — Home page and menu instead of a bottom tab bar (2026-12-04)
Sunny shared screenshots of the reference app and chose "Menu instead of tab bar". The browser is now the only root screen. A new tab shows a home page with a search pill, the tab count, a menu button, user-added shortcuts and recently visited pages. History, Bookmarks and Developer open from the menu on top of the browser. This replaces the Browse/History/More tabs in UI_UX.md and gives pages the full screen height.
- **Shortcuts are only what the user adds**, from their own history or by typing an address. The app still ships no list of sites (D11).
- **Site icons come from the WebView's own favicon callback** (`onFaviconChanged`) while the user browses normal tabs. They are checked to be PNGs of at most 64 KB and stored by host. Nothing is downloaded just for icons (CLAUDE.md rule 10), and private tabs store none. Sites without an icon use the monogram tile.
- **Tools can be shortcuts too** (History, Bookmarks, Developer), stored as `novelforge:` URLs.
- From the screenshots, these are planned later: Recently read (M4), status tabs, the Library grid and the title sheet with Continue (M4.5). Downloads, Upcoming, Lists, Notes and Statistics are v2. Premium and community links are not planned.

## D16 — Top browsing header, reader toggle and per-site auto reader mode (2026-12-04)
Sunny asked for the reference app's top header ("when a popup or redirect ad comes up, the user can go back"), a manual reader-mode switch, a ⋮ menu with per-site "auto reader mode", and an ad-blocker with a list of blocked links.
- **The header moves to the top on web pages** and replaces the bottom bar: back, forward, address pill with the reader toggle, reload/stop, ⋮ and home. Forward only appears when it can be used, so the domain stays readable on a 360 dp phone. Tabs move into the page menu ("Open tabs") and stay on the home page.
- **The reader toggle opens whatever the engine found**, below the chip's confidence threshold too (`manualReaderOfferFor`). The automatic chip is now governed by **auto reader mode**: a global switch (on by default) and a per-site override in a new `site_prefs` table; global switches live in a small `app_settings` key/value table (schema v3). In M4 "auto" will open the reader itself instead of showing the chip.
- **Share and open in external browser use `share_plus` and `url_launcher`.** Both are maintained by the Flutter team or the Flutter Community, are small, and replace hand-written platform channels we could not test without a device (rule 9).
- **Clear cache and site data** clears the WebView cache, cookies and web storage only. History, bookmarks, shortcuts and site icons are app data and stay; history has its own row with Undo.
- **Ad-blocker, blocked-links list and redirect allow/block list are M5**, shown as "Coming soon" rows so the menu's shape is final. Popups opened without a tap are already refused (`javaScriptCanOpenWindowsAutomatically: false`).

## D17 — The reader follows the tab (M4, 2026-12-04)
- **Pages come from the tab's engine results**, not from a separate fetch of the chapter page. Lazy pages that appear later join the open chapter, and Next/Previous load in the tab itself (through the same open-URL mailbox History uses), so the site's own session, redirects and scripts apply. The reader takes the first readable chapter at a new URL only while it is waiting for one, so an ad redirect never replaces what the user reads.
- **Images are fetched natively** with the WebView's cookies for the image host, the chapter page as Referer and the tab's user agent (D6), checked by magic bytes, capped at 30 MB and decoded at screen width. Our own small `ImageProvider` replaces `extended_image`/`cached_network_image` (rule 9); there is no disk cache yet. The in-page fallback from ARCHITECTURE.md is still to do for sites that refuse outside image requests.
- **Vertical mode sizes every page before it loads** from the engine's width/height (else 1.42), then corrects when the image decodes, keeping the view still when a page above changes. That gives exact resume and slider jumps without a positioned-list package.
- **Auto reader mode opens the reader on its own** at ≥ 0.8 confidence, once per page, never while the reader is open, and not again for the page the user closed it on.
- **Progress** (`reading_progress`, schema v4) is saved per chapter URL after 0.8 s on a page and when leaving; private tabs write nothing (and don't remember the reading mode). "Recently read" shows one row per title.
- **Not verified on a device yet:** whether Android throttles the hidden WebView while the reader covers it (the engine's re-analysis of the next chapter depends on it), and image loading against real CDNs.


## D18 — Basic library (M4.5, 2026-12-04)
- **One entry per site and title**, keyed by host (without `www.`) plus the lowercased name with punctuation folded. Two sites with the same series are two entries; merging sources is v2.
- **Only titles the user added are tracked.** The reader writes reading progress for everything (as in M4), but the library row updates only for added titles. A title added after reading picks up the latest saved progress, and reading a "Plan to read" title moves it to Reading.
- **Chapter lists come from the series page the user opens**, through the engine's new `title` payload (protocol v3). Opening an added title's series page in a normal tab refreshes its cover and chapters. Nothing is fetched in the background (rule 10); update checks are v2.
- **The library feature is reached through `LibraryHooks`**, a provider in `core/navigation` that `app.dart` overrides, so `features/browser` shows shelves and the title sheet without importing `features/library` (rule 6). The reader image loader moved to `core/images` so covers reuse it.
- **Covers** load like reader pages: natively, with the series page as Referer. There is no disk cache yet.

## D19 — Ad-blocker and redirect guard (M5, 2026-12-04)
- **Filter lists are downloaded, not bundled.** EasyList and EasyPrivacy come from easylist.to on first start and weekly after that, with conditional requests that send nothing about the user. This is the only network call besides page loads (rule 10). The lists are GPL/CC BY-SA, and not shipping them keeps the APK small and avoids redistributing them.
- **Matching is in Dart for now.** `shouldInterceptRequest` costs a platform round trip per request. The matcher itself takes about 25 µs. The plugin's built-in `contentBlockers` were ruled out: on Android they loop over every rule per request and can re-fetch a resource to learn its type. If the device check shows page loads slowing down, a small native matcher replaces the Dart path (ARCHITECTURE.md).
- **Pages first (rule 3).** Images are blocked only by rules that name their host. The site's own images and data requests and the engine's chapter image hosts are never blocked. Hiding CSS uses `display:none`, which the engine sees through: it falls back to natural and attribute sizes.
- **Redirects**: cross-site navigations without a tap, new windows to other sites, and destinations on the lists are stopped with an Allow snackbar. Allowing remembers the site pair, and server redirects and tapped links pass. This is how "the user can go back" from ad redirects without the page getting there first.
- **Left out on purpose**: scriptlets and procedural hiding rules (they would run list code in pages), `$redirect`/`$csp`/`$removeparam` rules (half-applying them breaks sites), regex rules, and anti-adblock circumvention (rule 11).
- **Not verified on a device yet**: interception cost, the timing of hiding CSS (ads may flash before load start), and `hasGesture` behaviour on real redirect ads.

## D20 — Split chapters, paged chapter lists and button navigation (protocol v4, 2026-12-04)
- **Problem**: on some sites a chapter's images are spread over several page URLs (`?page=2`, `/2`), a series' chapter list has several pages, and next/previous are JavaScript buttons with no link. NovelForge read only the first page and its next/previous did nothing.
- **Engine**: `findPagination` reads numbered page links that stay on the same path and differ only in one number (ENGINE.md §4.1). Chapter pages report `pagination` (all part URLs in order), series pages report `listPages`. When a chapter is paginated, "next" links that point to its own parts are dropped. When there is no next/previous link, the engine reports `nextClick`/`prevClick` and the app can ask it to press the site's own button (`clickNext`/`clickPrev` commands).
- **App**: the reader loads the other parts off screen with a headless WebView (`PageAnalyzer`, same cookies as the tab) and joins their pages into one chapter, later parts first. A part that fails is counted, never treated as the end (rule 3). Adding or refreshing a series reads every list page the same way and merges the lists; if a page fails, stored chapters stay. Only same-site URLs that the engine reported on the user's own page are loaded (checked in Dart), so this is not crawling.
- **Next/previous order**: the page's link, then the library's chapter list (by chapter number), then the page's button.
- **No model**: the problem is following links the page already has, which heuristics do exactly and testably. A Hugging Face model (for example a MarkupLM-class page model) would be 100M+ parameters, slow on a phone and opaque when wrong. ENGINE.md §10's plan stands: a small on-device model is considered only for "page or ad" decisions on uncertain images, once correction data exists.

## D21 — Reader settings, add-to-library sheet and series bar (2026-12-04)
- **Feature parity, own look.** Built from the user's reference screenshots, in NovelForge's design system (shared `OptionChips` in `ui/components`), names and copy.
- **Reader settings live in two places**: defaults as JSON in `app_settings`, per-series overrides in `reader_prefs` (schema v7), keyed by the library title key so they work before a title is added. JSON (not columns) because the set of options will keep growing; unknown or broken values fall back field by field. Private tabs keep no series settings.
- **Hide controls defaults to "on first move"**: controls are visible when a chapter opens, which makes next/previous discoverable.
- **Double-tap zoom is on by default** even though it delays single taps by the double-tap time; it can be turned off.
- **Progress from the sheet** is stored as `read_through_url`: chapters at or below it count as read without writing a progress row per chapter. Migrate carries progress over by chapter number.
- **Tags come from the page** (engine, protocol v4 `title.tags`); no tag lists are shipped.

## D22 — The home page lists series, not sites (2026-12-04)
- "Recently visited" (the last five sites from history) is gone from the home page: the user expects that space for what they read. History stays one tap away from the "Recently read" header.
- "Recently read" now also counts chapters of a named series opened in a normal tab without the reader (engine confidence ≥ 0.8). This stores a page-0 position only if none exists; a position saved by the reader is kept and only its time moves. Entries without a series name are never listed.
- Text (novel) chapters are not tracked yet: the engine does not name their series. To do with the novel reader.

## D23 — One release signing key (2026-12-04)
- CI used to sign release APKs with each runner's throwaway debug key, so every new APK needed an uninstall (and lost data). Release builds are now signed with one RSA-4096 key (alias `novelforge`, PKCS12, valid ~27 years), read by Gradle from `android/key.properties`, which CI writes from two repository secrets: `ANDROID_KEYSTORE_BASE64` and `ANDROID_KEYSTORE_PASSWORD`. Without them (forks, local builds) release builds fall back to the debug key, with a CI warning.
- The keystore and password are backed up in the project's files (`signing/`); losing them means users must uninstall to update. The key and password never go in the repository.
- CI passes `--build-number=<run number>` so each APK has a higher version code than the last.
- Installing the first key-signed APK still needs one uninstall of debug-signed builds.

## D24 — Fix this page: one selector per part, per host (2026-12-04)
- **Protocol v5.** Commands now take an optional JSON argument (`setRule`, `pickerStart`); the engine answers the picker with `PICKER_RESULT` and marks analyses `rule: applied | stale`.
- **One selector, not candidates.** The picker sends the single most robust selector it can verify (exactly one match). Several candidates would push a choice onto the user that they can't judge; Smaller/Larger already let them pick the element.
- **Rules are per host** (without `www.`), stored in `site_rules` (schema v8) with a `stale` flag the app updates from each analysis. Path patterns wait until a real site needs them.
- **A rule wins over heuristics but never hides them.** If the content selector stops matching, heuristics run as before and the rule is flagged stale instead of breaking the page.
- **Corrections stay on the device** in `corrections` (engine verdict + saved rule) for tuning heuristics later; private tabs log nothing. Nothing is uploaded (rule 10).
- "Report an issue" is the same flow (PLAN M5): there is no server to report to.

## D25 — Polish for v1: settings, any screen size, accessibility (2026-12-04)
- **Browser settings screen** collects the browser-wide choices that were only in the page menu, plus a search engine choice (four common engines; DuckDuckGo stays the default). This is not a list of sites to read on (no content sites are shipped).
- **Responsiveness is checked by a tool, not by eye only.** `tool/responsive_test.dart` walks 26 screens in 19 setups with real fonts and records every layout error; it found overflows in six places (library grid, series bar, Reader chip, reader settings header, title sheet buttons, tab switcher cards), all fixed. Grids now size tiles from the text scale instead of a fixed aspect ratio.
- **Long strip on wide screens** is a column of at most 0.9 × the height (min 600 dp) instead of the full width: a full-width page on a landscape tablet is several screens tall and hard to read. Zoom still scales it, and sideways scroll appears above the screen width.
- **48 dp address pill**: the reader toggle needed a 48 × 48 target (Android guideline); the pill grew from 40 to 48 dp, which also matches the header buttons.
- Guideline tests (tap targets, labels, text contrast) run in CI for the home page, menu, web page header, page menu and every settings screen.

## D26 — Feedback from the phone: whole chapter lists, popup prompt, hand-picked shortcuts (2026-12-05)
- **Chapter lists behind numbered buttons (protocol v6).** Some sites swap the chapter list in place when "1 2 3" is pressed; there are no links to follow, so the library only knew the page the user had open. The engine now reports these buttons as `title.pager {count, current}` and, on command `collectChapters`, presses each one in an off-screen copy of the series page, waits for the list to change (≤ 6 s per page, ≤ 100 pages), merges by URL and answers `CHAPTER_LIST`. The app runs it for library titles only, at most once per 10 minutes per series, and keeps known chapters when a page does not load. This is the same as the user pressing the buttons: no hidden API calls, no scraping of other pages.
- **Two uploads of one chapter** are stored as they are (each has its own URL and pages), but the title sheet shows one row per chapter number: the upload the user read, else the first listed.
- **Chapter link text is read with spaces between elements**, so "Ch. 27" next to "2 months ago" is not read as chapter 272.
- **Blocked window / redirect prompt** offers *Always block* (saves a block rule; later ones are blocked without asking), *Block this time* and *Allow this time* (no rule saved). It closes on its own after 8 s: snackbars with an action no longer stick. *Allow* in the "Blocked on this page" sheet still remembers the pair.
- **Shortcuts are only what the user adds.** The editor no longer offers visited sites (they included ad pages a popup had opened). Sites are added by typing an address, from the page menu (*Add to shortcuts*, the site's home page) or from a link's menu. The app still ships no list of sites, including directories the user shares: those stay a page to browse, and each site can be pinned from there.


## D27 — Rebuild the engine on real pages, captured by the user (2026-12-05)
- The engine was tuned on synthetic fixtures and fails on real sites (series page taken for a chapter after a back navigation, "no chapter" on found chapters, sliding list buttons, short chapters). It is rebuilt step by step, each step tested on real pages.
- Real pages come from the user, not from fetching sites ourselves. Sunny allowed fetching, but this environment's network blocks those sites, and we would not get past bot checks in any case (rule 11). **Save page for testing** (page menu, while the developer overlay is on) shares a copy of the rendered page: DOM after scripts, no scripts, no typed form values, no cookies or storage, each image's real and shown size written on it, plus a header with the URL, screen size and what the engine decided. Nothing is uploaded; the user picks where to share it.
- Fixtures made from these keep the page structure and replace image and site URLs, so the repository holds no site content.
- **Step 3 (pages):** page boxes without an image yet (MangaFire creates the `<img>` only near the screen) count as pending; protocol v7 adds `loadPending`, which the reader sends while pages are pending, so the site loads them. Images that render no box (`display: none`, a single-page site's old reader after going back) are not candidates. Snackbars with a button no longer stay on screen (Flutter keeps them by default).
- **Later:** self-repairing site recipes (re-find a stale selector by similarity to the old element) and a small trained classifier on the engine's features once ~100 labelled pages are saved. No large language model on the phone or in the cloud (size, speed, privacy rule 10).

## D28 — Official sites and imported links in the Shortcuts editor (2026-12-05)

Sunny wanted both a ready list and their own list. The editor now offers a built-in list of official, licensed sites (Webtoon, Manga Plus, Viz, K Manga, Tapas, Tappytoon, Lezhin, Webnovel, J-Novel Club) and an **Import links** box that takes any pasted text, keeps http(s) links and bare domains, reduces each to its site root and adds one shortcut per new host. Nothing is added without a tap, visited sites are still never offered (D26), and no list is downloaded. The list lives in `features/browser/state/site_lists.dart`.

## D29 — Recipes are data, starting with two shared themes (2026-12-05)

Sunny asked for per-site plugins. Other readers use compiled code per site (Mihon, Kotatsu) or in-page scripts (MangaOnlineViewer, Venera). NovelForge keeps recipes as CSS selectors only: they can be learned, repaired, shared and downloaded without ever running someone else's code in the page, and they plug into the same path as Fix this page (user rule first, then recipe, then heuristics).

The first two recipes cover the themes most scanlation sites use: Madara (about 546 sites in the nyora-data-driven catalogue) and MangaThemesia (about 260). Their selectors were taken from the themes' markup as read by keiyoushi's lib-multisrc and MangaOnlineViewer (MIT). Recipes never read cookies or call site APIs, unlike some of MangaOnlineViewer's. No protocol change: recipes are bundled in the engine for now. Learning recipes from pages the user opens and recipe sources come next and will add them to the protocol.

## D30 — Learn recipes from sure pages, repair by agreement (protocol v8, 2026-12-05)

Sunny asked for recipes that build and fix themselves from the sites they visit, by saving pages in the background and deleting them after. Instead the engine learns from the live page while it is open: when its heuristics are sure, it sends stable selectors (`learned`), and the app keeps them per host once two pages agree. When a site changes, the same rule (two agreeing pages) replaces the old recipe. This needs no page copies, no crawling and no background work, and stays on the phone. It is a developer option, off by default, and private tabs never teach. A learned recipe helps exactly where heuristics are unsure on later pages of the same site (a one-strip chapter, a series with three chapters next to a busy sidebar).

## D31 — Recipe files and opt-in recipe sources (2026-12-05)

Sunny asked whether recipes could come from the community on GitHub. Recipes travel as a small JSON file of hosts and CSS selectors, which the app cleans on reading (anything that is not a host or one of four selectors is dropped), so a shared file cannot run code. A phone can share what it learned as such a file; the user can put it on GitHub and add its address as a recipe source on any phone.

This adds a third kind of network call to the privacy rule (CLAUDE.md rule 10): a recipe source the user added, fetched only when added or when the user taps Update, with no cookies and nothing about the user. There is no built-in source and no background download. What a phone learned itself wins over a source. Community Mihon/Kotatsu extensions are compiled code and cannot be read as recipes; converting their theme lists (nyora-data-driven) into a recipe file is possible later, as a file the user adds.

## D32 — Five destinations, and a web build first (2026-12-17)

Sunny asked to build "slowly": the UI first, published on GitHub Pages and Firebase Hosting, the APK at the end (Firebase was dropped in D34), with each feature on its own screen instead of everything on the browser's home page. Two changes follow.

- **App shell with five destinations** (replaces D15's menu-only navigation): **Library · Updates · Browse · History · More**, a bottom navigation bar on phones and a side rail from 600 dp (labels beside icons from 1200 dp). Each destination keeps its own back stack, so the browser and its tabs stay alive. While a web page fills Browse on a phone, the bar steps aside; the page header's home button brings it back. Library moved off the browser's home page to its own destination, with a full **title screen** (Continue, folder, track updates, migrate, website, *Fetch all chapters*, the chapter list with filters) instead of only a sheet. **Updates** lists chapters that a later look at a series page found (`library_chapters.found_at`, schema v11; the first list stored is not counted), and titles can stop tracking (`library_titles.track_updates`). **More** is the settings hub; every group is its own screen. Settings and the reader open above the shell.
- **Web build of the same Flutter app**, not a separate web app, so nothing is rebuilt for the APK. The database runs in the browser through SQLite compiled to WebAssembly (`scripts/fetch_web_assets.sh` fetches `sqlite3.wasm` and drift's worker). The renderer is bundled (`--no-web-resources-cdn`) so the app calls no Google CDN. On the web, Browse shows pages in a sandboxed `<iframe>`; sites that refuse being framed stay blank, and a notice offers to open them in a browser tab. The ad-blocker, the engine (reader mode, chapter lists) and update checks need the Android WebView: a web page can neither read nor filter another site, and getting around that with a proxy server would break privacy rule 10 and invite bot checks (rule 11). The web build starts with eight made-up sample titles on example domains, tagged *Sample*, so every screen has something to show.
- Deploys: `.github/workflows/web.yml` publishes to GitHub Pages (`docs/DEPLOY.md`). Firebase Hosting was planned too and dropped (D34).

## D33 — Reader mode for novels, and real update checks (protocol v9, 2026-12-17)

Sunny reads mostly online in reader mode and does not need downloads, so this round makes reading and tracking work instead of storing chapters.

- **Reader mode for text chapters.** The engine already found novel text (`chapterText`); protocol v9 sends it to the app as `PageAnalyzed.text`: the sanitized chapter HTML (at most 600 000 characters, otherwise `tooLong` and no HTML), the paragraph count, series and chapter names, and next/previous links. Dart validates it like every other field. The app parses the HTML into paragraphs, headings, quotes, rules and http(s) images itself and draws them natively, so no page script or style reaches the reader. Reader mode has its own settings (theme: app, paper, sepia, night, black; font; size; line height; width; justify), stored in `app_settings` under `text_reader.*`. Progress is saved in tenths of the chapter, never for private tabs. Next/previous load in the tab, like the image reader.
- **Update checks** read each tracked series page off screen with the same headless analyzer the title screen's *Fetch all chapters* uses, one series at a time, and store new chapters (`found_at`). They run from *Check now* on Updates and when the app starts if the chosen interval (6, 12, 24 or 48 hours) has passed; finished and dropped series can be skipped. Wi-Fi only and notifications were removed from the settings until checks run in the background, since they did nothing yet. The web build cannot read other sites, so there *Check now* shows the tracked series to open by hand.
- **Downloads stay out of scope** (CLAUDE.md), now by Sunny's choice as well.

## D34 — An APK release on every merge, no Firebase (2026-12-17)

Sunny gave up on Firebase Hosting and asked for an APK built on every merge. The Firebase job, `firebase.json` and its setup steps are gone; the web preview stays on GitHub Pages only. CI already built a signed APK on `main` but kept it as a workflow artifact, which needs a GitHub login to download and expires after 90 days. Now a `release` job publishes each merge's APK as a GitHub Release (`build-<run number>`, marked Latest, release notes from the merged pull requests) under a fixed file name, so `releases/latest/download/NovelForge.apk` always points at the newest build and can be opened straight on a phone. Only the 10 newest build releases are kept. Runs on `main` are grouped by commit instead of by branch, so a quick second merge no longer cancels the first one's build. Signing is unchanged (D23).

## D36 — Know the layout, fetch the whole list (2026-12-19)

Sunny asked for a look at 14 reader and downloader projects (Mihon forks, Suwayomi, Aidoku, Suwatte, manga-downloader and others) to find what the idea lacks. The full write-up is the "NovelForge rethink" doc in the project thread. The finding: none of them guesses what a page is from its images, and none reads only the chapter links drawn on screen. They match the page against known layouts (manga-downloader reaches 606 sites with 53 selector layouts tried in order plus ~50 handlers), and they read the complete list from where the site keeps it (Madara's `ajax/chapters`, WeebCentral's `/full-chapter-list`, `?page=N`).

- **Engine:** a series layout bank with a generic run-of-links fallback (ENGINE.md §6.2). It replaces image-based guessing for home pages and is not wired into the bridge yet.
- **Full-list requests replace D26** ("no hidden API calls"): Sunny said the project has no such rule (2026-12-19). The request is the one the site's own list script or "show all" button makes, from the series page's own tab and origin.
- **Licences:** manga-downloader is AGPL and Aidoku, Suwatte, OpenManga and copymanga are GPL, so only facts (class names, list addresses) are taken, never code.
- **Optional later:** a link to a Suwayomi server on Sunny's PC, which runs the ~1,000 keiyoushi parsers, as Aidoku does with its built-in Suwayomi source.

## D37 — Site recipes from open-source readers, checked in a web simulation (2026-12-25)

Sunny asked for recipes for the manga sites, built by running the app on the web and browsing them.

- **Where the recipes come from:** the page markup and list addresses that the open-source keiyoushi extensions (Apache-2.0) use, read on 2026-12-25. Only facts are taken (class names, addresses, field names), no code.
- **The simulation is a real browser with the engine in it** (`npm run browse`), not the Flutter web build: a web page cannot read another site (D32), but Chromium with the engine injected is what the Android WebView does.
- **Two kinds of proof, kept apart.** Every layout has a made-up page it must read, in happy-dom and in Chromium. That proves the recipe is consistent with its source, not that the live site still looks that way. A recipe counts as checked only after a visit to the live site, recorded in `docs/SITE_RECIPES.md`.
- **JSON lists stay on the series page's own origin**, like the other list requests (D36). Sites whose list comes from another host (MangaDex) are not covered yet.
- **No way around bot checks** (rule 11): the simulation reports a site that shows one, and stops there.
- The bank names sites so the engine can recognize them. The app still doesn't suggest or list sites (D15).
