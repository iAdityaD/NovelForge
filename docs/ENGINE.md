# Website Engine

The engine is the heart of NovelForge. It runs inside every page and answers three questions:

1. **What is this page?** (classification)
2. **What is the content, in order, without junk?** (extraction)
3. **Where are the previous/next chapters?** (navigation)

Resolution order on every analysis:

```
1. User site rule for this domain/path (if it still matches the DOM)
2. Heuristic engine (generic)
3. Ask the user (picker) when confidence is low
```

Built-in per-site adapters (data-only JSON) are a later addition and slot in between 1 and 2.

---

## 1. Lifecycle

As built in M3 (`src/index.ts`, `src/boot.ts`, `src/live/`):

- Injected at `DOCUMENT_START`, main frame only, right after the app's `__NF_CONFIG__ = { tabNonce, apiName }`. Boot reads and deletes the config, captures `flutter_inappwebview.callHandler`, and posts `READY`. If the WebView defines the bridge a moment later, boot finishes on the `flutterInAppWebViewPlatformReady` event.
- Triggers, each debounced through one scheduler (`live/scheduler.ts`): document ready (0 ms), window `load` (50 ms), image `load` events captured at document level (120 ms), `MutationObserver` on the whole document for child changes and the attributes lazy loaders touch (`src`, `srcset`, `data-src`, `data-lazy-src`, `data-original`, `data-url`, `style`, `class`) (250 ms), and SPA navigation through wrapped `history.pushState/replaceState`, `popstate` and `hashchange` (200 ms). A steady stream of changes still runs at least every 800 ms.
- After three runs in a row with no change, mutation-driven runs back off (up to 8 times slower), so pages with busy ads or carousels don't keep the engine busy. Image loads and navigation are never slowed.
- Each run is a full `analyzePage` (typically 2 to 10 ms on fixtures in Chromium). Only changes are posted: a fingerprint of kind, rounded confidence, page list, pending count, navigation and metadata decides. The first result on a URL, or a change of kind, is `PAGE_ANALYZED`; later changes that only touch the extraction are `EXTRACTION_UPDATED`. Every message carries an increasing `seq`.
- A new URL (SPA navigation) resets the state and always sends a fresh `PAGE_ANALYZED`.
- The app → engine API is a function on a random, non-enumerable, non-writable global (`apiName`) that ignores calls without the nonce. Commands: `analyze`, `devOverlayOn`, `devOverlayOff`.

## 2. Classification

Weighted heuristic scorer. Each page gets a score per kind: `chapter_images`, `chapter_text`, `title_details`, `listing`, `other`. Scores are normalized to confidences.

### Signals (features)

| Group | Signal |
|---|---|
| URL | keywords (`chapter`, `ch-`, `episode`, `ep`, `read`, `viewer`, `manga`, `manhwa`, `webtoon`, `novel`), trailing numbers, numeric query params |
| Images | count of "large" images (natural width ≥ 400 or rendered width ≥ 60% of viewport), share of viewport-width images, vertical stacking ratio, common parent, width consistency |
| Text | main-block text length, paragraph count, link density (text vs. links), average paragraph length |
| Navigation | presence of next/prev links (text, `rel=next`, arrows, `chapter` in href), chapter `<select>` dropdowns |
| Metadata | JSON-LD types (`ComicIssue`, `Chapter`, `Book`, `CreativeWorkSeries`), Open Graph type, `<title>` patterns like "Chapter 12" |
| Structure | chapter links grouped by series (§2.1) → `title_details` / `listing` / chapter |

### 2.1 Chapter links by series (rebuild step 2, D27)

A chapter link is a same-site link whose URL names a chapter (`chapter-12`, `/chapter/ab12`, `ep-3`, `c12`), or whose text is a chapter label. Its **series** is its URL path cut before the chapter part (`/manga/x/chapter-12` → `/manga/x`). Then:

- **Series page**: one series has most of the chapter links (≥ 12 for full weight), and the page's own URL is that series' path or shares its last segment (`/manga/x` ↔ `/chapter/x`). A long summary does not make it a chapter.
- **Site home / updates list**: chapter links spread over many series (3+), unless one series has nearly all of them (a sidebar of other series next to a long list).
- **Chapter**: the page's own URL is one of that series' chapters.

Checked on real pages saved by the user with `scripts/check_captures.mjs` (9 of 9 right on MangaFire, MangaHub and NovelFull home, series and chapter pages; the old scorer got 6). Fixtures: `home-latest-chapters`, `title-details-novel-summary`.

Weights live in one config file (`classify/weights.ts`) so they are easy to tune and later replace with a trained model.

### Thresholds (initial, tunable)

- `≥ 0.80` → chip shows "Reader ready"; auto-open if the user enabled auto-reader for this site
- `0.50–0.80` → chip shows "Open in reader?"
- `< 0.50` → nothing shown (user can still force reader from the page sheet)

## 3. Image extraction (manga / manhwa)

### 3.1 Find the content container

1. Collect all `<img>`, `<picture>`, `<canvas>` (flag only), and elements with CSS `background-image` that are large.
2. Group candidates by ancestor. Score each ancestor by: number of large descendant images × width consistency × vertical stacking, minus penalties for being `header/nav/aside/footer`, having high link density or being inside comment sections.
3. Pick the **lowest common ancestor that contains the dominant sequence** (not simply `<body>`).

### 3.2 Resolve URLs

For each image, in order of preference:
lazy attributes (`data-src`, `data-original`, `data-lazy-src`, `data-url`, …) → widest `data-srcset`/`srcset` candidate → `currentSrc` → other `data-*` attributes that look like image URLs → `src` (skipping tiny placeholders, `data:` GIFs and spinner images).

Lazy attributes come first because `src`/`currentSrc` is usually still the placeholder the lazy loader will replace; the widest srcset candidate beats `currentSrc` because the reader wants the largest image, not the one picked for the page's layout.

**Large image:** with layout, an image is large when its rendered width is at least 400 px or 60% of the viewport, whichever is smaller (thumbnails are often big files shown small). Without layout (unit tests), attribute or natural width ≥ 400 counts, and an unknown size is treated as possible content.

**Container:** the deepest element that holds at least 80% of the best ancestor score (large, non-ad images; images inside page chrome count a quarter). This keeps a few large images in comments or a related-titles grid from pulling the container up to `<body>`.

All URLs are made absolute against `document.baseURI`.

### 3.3 Separate real pages from ads and junk — without losing content

This is the key requirement: **ads in the middle of a chapter must be dropped, and everything after them must be kept.**

The engine never "stops at the first non-page". It builds a **profile of the dominant sequence**, then classifies every candidate against it:

Dominant profile (computed from the majority of large images in the container):
- typical rendered width (median)
- image host / path prefix (most common)
- filename pattern (e.g. numeric `001.jpg`, `p_12.webp`)
- tag/class signature of the image and its parent

A candidate is **dropped** (with a reason recorded) if any strong ad signal is present:
- Inside `<iframe>`, `<ins class="adsbygoogle">`, elements matching cosmetic ad selectors, or elements with ids/classes like `ad-`, `ads`, `banner`, `sponsor`, `promo`
- Host is on the ad/tracker blocklist
- Exact standard ad sizes (IAB: 300×250, 728×90, 320×50, 320×100, 336×280, 160×600, 300×600, 970×250 …) while the dominant sequence is not that size
- Wrapped in a link to an external domain (pages are rarely links to other sites)

A candidate is **kept** if it fits the profile, even if it sits after junk:
- similar width to the median (± tolerance) **or** same host/path prefix **or** fits the filename numbering sequence

Weak-evidence candidates (neither clearly ad nor clearly page) are kept but marked `uncertain`; the developer overlay highlights them and the reader still shows them. False negatives (lost pages) are worse than a stray ad, so the tie-breaker is **keep**.

Duplicates (same resolved URL or same URL minus resizing query params) are removed.

### 3.4 Ordering

1. DOM order is the default.
2. If explicit page numbers exist (`data-page`, `alt="Page 12"`, filename numbers that form a consistent sequence), verify DOM order against them; use the explicit order when they disagree and the sequence is complete.
3. Filename sorting uses **natural numeric sort** (1, 2, 10 — never 1, 10, 2).
4. Never sort alphabetically without evidence.

### 3.5 Lazy loading

- Prefer reading `data-*` attributes (no scrolling needed).
- If many images are still placeholders, report `pendingCount` and let the user tap "Load all" (or auto when entering the reader): the engine scrolls the **container** in steps with `IntersectionObserver` feedback, waits for `load`, and restores the original scroll position. Bounded by a step count and timeout. No aggressive full-page scrolling by default.

### 3.6 Canvas / scrambled images

Some readers draw pages on `<canvas>` or scramble tiles. v1 detects this and reports `unsupported_reason: "canvas"`; the in-page reader fallback (clean layout around the site's own rendering) is offered instead. No attempt to bypass protection.

### 2.2 Chapter numbers and a series' own list (step 4)

Row labels that start with the number (`#390 - Page 390`, `C157 - Title`) are read before the URL, because some sites put an id in the URL. In URLs, `chapter-10-5` is 10.5 but `chapter-157-157-title` is 157. A series page's chapter list keeps only the series with most of its chapter links (a sidebar of other series' latest chapters is dropped).


Step 5: a link with no chapter in its URL that points at *another* series' own page beside this one (same parent path, like `/title/other` next to `/title/this`) is dropped from the list: recommendation cards that say "Chapter 174" (MangaFire). Fixture `title-details-recommendation-cards`. Icon-only next / previous buttons named by `aria-label` ("Next chapter (158)") are pressed with `clickNext` / `clickPrev`; fixture `nav-icon-buttons-aria`.
### 3.5 Page boxes that load on approach (v7)

Some readers put one sized box per page in the strip and create the image only when the box nears the screen. When at least two kept pages sit in boxes of one kind (tag + first class) directly under the container, boxes of that kind with no image count as pending. Command `loadPending` scrolls the first such box (or the first image still on a placeholder) into view; the reader sends it every 0.7 s while pages are pending and stops after 15 tries without progress. Images that render no box (`display: none`) are not candidates when the page has layout. E2E: "page boxes without images…", "a hidden reader left in the page…".

## 4. Navigation detection

Candidates: `<a>` and `<button>` elements, `rel="next|prev"` links, `<select>` chapter dropdowns.

Score each by:
- text/aria-label/title (`next`, `prev`, `previous`, `›`, `»`, `→`, `次`, `다음`, `下一`, `siguiente`, …) — multilingual list in `extract/nav/lexicon.ts`
- href similarity to current URL (same path with chapter number ± 1)
- position (near top/bottom of the content container)
- duplicate links pointing to the same href (strong signal)

Also derive candidates by **incrementing/decrementing the chapter number in the URL** and only accept if a link to that URL exists on the page (no blind URL guessing).

Output: `next`, `prev`, `chapterList` (link to the title page) with confidences.

When neither link is found, `<button>`/`[role=button]` controls are scored by the same lexicon (texts about "page" score lower, disabled ones are skipped) and the engine reports `nextClick`/`prevClick`. The app then sends `clickNext`/`clickPrev` and the engine clicks that control; the new chapter arrives as a normal analysis.

### 4.1 Pagination (split chapters and paged chapter lists)
Numbered links (`1`, `2`, `Page 3`, `3/12`) are grouped by URL pattern (the URL with that number replaced). The pattern most links share wins, if it has at least two pages and stays on the page's own path. On chapter pages a pattern whose number is the chapter number in the URL is rejected (that is a chapter list, not parts). Pages run from 1 to the highest of the linked numbers, the current page and an "of N" total; numbers the links skip are filled in from the pattern. Chapter pages report `pagination { current, urls }` (≤ 500) and lose "next" links that point to their own parts; series pages report `title.listPages` (the other pages, ≤ 100). Fixtures: `chapter-split-pages`, `title-details-paged`, `nav-buttons-only`.

**List page buttons without links (v6).** When a series page has no list page links, numbered buttons (`a`, `button`, `[role=button]`, `li`, `span`, `div` whose whole text is 1–3 digits, without a same-site URL of their own and outside `aside`, `header`, `footer`, menus and tab lists) are grouped by the parent of their list item. A group needs at least two numbers starting at 1 or 2 and must sit near the chapter list (common ancestor at most three levels above it). The current page is the active / selected / disabled button, or the missing number. Reported as `title.pager { count, current }` (count ≤ 100). Command `collectChapters` presses the smallest unvisited number, waits up to 6 s for the chapter links to change, merges by URL, repeats, then presses the starting page again and answers `CHAPTER_LIST { url, chapters, complete }` (newest first). While pressing through, the buttons may slide (1–5, then 3–7): any window counts after the first look. Fixture: `title-details-button-pager`; e2e "…list buttons that slide". Chapter link text is read with a space between elements so a time span next to the number does not join it.

## 5. Text chapters (v1 minimal)

v1 classifies text chapters and extracts the main block using text-density scoring (paragraph length, link density, depth). Output is sanitized HTML (only `p, h1–h4, em, strong, br, img, blockquote, hr`). The full novel reader and Mozilla Readability integration come in v2.

## 6. Metadata

- Title name: JSON-LD → Open Graph `og:title` → breadcrumbs → `<h1>` → `<title>` minus site name and chapter part.
- Chapter label/number: from headings, `<title>`, URL, selected `<option>` in chapter dropdowns. Parse `Chapter 10.5`, `Ch. 10 Part 2`, `Episode 3`, `第10話`, `10화`.


Search-engine wording around a name is dropped (`withoutSeoWords`): "Read Black Clover Manga Online for Free" → "Black Clover". A leading "Read" goes only together with such a tail, so "Read or Die" stays. Fixture `title-details-seo-title` (MangaHub).
### 6.1 Series (title) pages
When the page is classified `title_details`, the engine adds `title` (protocol v3):
- **Name**: same chain as above.
- **Cover**: the best-scoring image: portrait aspect, `cover`/`poster`/`thumb` hints, alt text matching the title, earlier in the page; images inside links (other series in sidebars) score lower. Lazy placeholders ≤ 16 px are ignored. Falls back to `og:image`.
- **Chapters**: same-host links whose text or URL carries a chapter number, one per URL, newest (highest number) first, capped at 2,000.
- **Tags** (v4): same-site links to one genre or tag listing (`/genres/action`, `/manga-genre/x/`, `?genre=drama`), outside menus, sidebars, headers and footers; at most 20, else none (a genre directory, not this series).
Fixtures: `title-details`, `title-details-sidebar`.

### 6.2 Series layouts and the full chapter list (D36)
`src/series/` reads a comic's home page the way downloaders that reach hundreds of sites do: by trying known layouts in order, not by guessing from images. It is pure and tested (`tests/unit/series.test.ts`) and not wired into the bridge yet.
- **Layout** (`layout.ts`): data only. Title (+ noise to strip), cover, chapter rows, link and label inside a row, number from an attribute or a URL pattern, locked rows, how to reach the series page from a chapter (a link or a path pattern), optional host list and detect marks, and `fullList`: how to get the complete list.
- **Matching** (`read.ts`): the first layout that applies (host, detect marks) and finds a title and at least one same-site chapter row wins. A themed layout with a list that loads after the page (Madara's empty holder) fits with zero rows and reports `partial`.
- **Full list** (`full_list.ts`): split like small reader plugins. `planFullList` says which request to make: `visible`, `paged` (`?page=2, 3...` until a page adds nothing, ≤ 100 pages) or `request` (a path template such as `{path}/ajax/chapters/` or `$1/full-chapter-list`, with an optional form body and an id read from the page). The app makes the request from the series page's own tab; `readFullListReply` parses the reply and `mergeChapters` merges by URL. Requests to another origin, ids that are not plain tokens and invalid patterns are dropped.
- **Generic fallback** (`generic.ts`): the longest run of same-site links that share one path pattern with the numbers taken out and carry at least three distinct chapter numbers. A sidebar of other comics has a different slug per link, so it never wins; a chapter page (whose own path is in the run) is not a home page. A page with no run is not a comic home page, however many images it has.
- **Own chapters only**: `chapterPath` says what the comic's chapter addresses start with (`{path}/`, `/chapter/{slug}/`), so "latest from other comics" links never join the list. `homePath` keeps a site layout off pages that are not a comic's home page. `skip` drops rows such as "Upcoming".
- **JSON lists** (`json` in `fullList`): many sites draw the list by script from their own API. The layout says the address, where the array is, and which fields hold the address, name and number. Replies are untrusted: wrong shapes give nothing, and addresses on other sites are dropped.
- **Walk** (`walk.ts`): `fetchFullList` tries the plans in order with a request function the caller supplies, and reports `incomplete` when a page of the list failed, so the app never treats a partial list as the whole one.
- **Bank** (`bank.ts`): 19 site or family layouts, then the shared themes Madara, MangaThemesia, Keyoapp and the older Manganato-style markup. What is covered, and what was checked on the live site, is in [SITE_RECIPES.md](SITE_RECIPES.md).
- **Web simulation** (`scripts/browse.mjs`, `npm run browse -- <address>...`): opens comic pages in a phone-size Chromium, runs the layouts and fetches the full list from inside the page, as the app's WebView will.

## 7. Site rules (user-assisted)

When heuristics fail or are uncertain, the user opens **Fix this page**:
1. Engine enters picker mode: tapping highlights elements; a slider expands the selection to parent containers.
2. User confirms "This is the chapter content". Optionally picks next/prev buttons.
3. Engine generates **robust selectors**: prefers stable ids/classes, avoids hashed class names (e.g. `css-1x2y3z`), avoids `nth-child` when possible, and verifies the selector matches exactly one container.
4. Rule saved per domain (optional path pattern). Next visit, the rule is tried first; if it no longer matches, the engine falls back to heuristics and flags the rule as stale.

Every fix is also logged in `corrections` (engine output vs. user fix) for future model training. Private tabs save the rule but log nothing.

As built (protocol v5, D24):
- `src/picker/`: the picker swallows taps in the page (no link is followed while picking) and outlines the selection in a closed shadow root. *Larger* / *Smaller* walk to the parent / back to the child. For the next and previous steps a tap snaps to the nearest link or button.
- `src/picker/selector.ts` builds the selector: the element's own `#id` or `tag.class` when unique, else scoped by up to six ancestors (`scope > target` or `scope target`), else a positional path. Class names that look generated (`css-…`, `sc-…`, hex runs, `__hash` suffixes, long digit runs) are skipped.
- `src/rules/site_rule.ts`: a selector counts only when it matches exactly one element. With a matching content selector the page's images come from that element only and the page is a chapter (confidence 0.99); rule next/prev win over the heuristics (a link, or a click on the element). Analysis reports `rule: applied` or `stale`; the app shows stale rules in Site rules.
- Rules are keyed by host without `www.` (path patterns: later, if a site needs them).

### 7.1 Recipes (built-in themes, step 6)

A recipe is the same idea as a site rule, written ahead of time for a layout many sites share. It is **data only**: CSS selectors, never code, so a recipe from a list or a recipe source cannot run anything in the page (`src/recipes/recipe.ts`).

- `detect`: selectors that only the theme leaves (its folder in stylesheet links, its reader ids). The first recipe with any match is used.
- `chapter`: `pages` (container), `heading`, `next`, `prev`. Selectors match the **first** element, since themes repeat the nav at top and bottom.
- `series`: `chapters` (the series' own list) and `name`.

Order of trust: the user's site rule, then a recipe, then heuristics. A recipe's page container counts only when it holds an image; then the page is a chapter (confidence at least 0.95). A recipe's chapter list makes a series page (at least 0.95) only when the page is not a chapter and the list is this series' own (when its links name a series, it is the page's; a learned selector can also match a sidebar of other series on another page), its chapters come from that list only and its name replaces the page title, which on these sites is often an SEO line. Recipe next/prev must be a real link to another page: themes keep a disabled `#/next/` button on the newest chapter. When a recipe finds nothing, heuristics run as before. Analysis adds the signal `recipe:<id>`.

Built in (`src/recipes/themes.ts`): **Madara** (WordPress, the most common theme) and **MangaThemesia** (also sold as MangaReader / MangaStream). Selectors follow the themes' markup as used by community readers (D29). Fixtures: `recipe-madara-new-series`, `recipe-themesia-new-series`, `recipe-madara-one-strip` (all fail without recipes) and `recipe-themesia-last-chapter`.

### 7.2 Learned recipes (protocol v8)

When the heuristics alone are sure about a page (chapter at least 0.9, series list at least 0.8), `src/recipes/learn.ts` writes down stable selectors for what they found and `PAGE_ANALYZED` carries them as `learned`:
- `pages`: the image container, only with at least two sure pages;
- `next` / `prev`: a selector whose first match links to the same URL (themes repeat these buttons);
- `chapters`: the deepest element holding every chapter link of a series page (not `body`, `html` or `main`).

Only selectors built on ids or stable class names are kept (the picker's rules, §7, never `:nth-of-type`). Pages decided by a rule or recipe teach nothing: that is already written down.

Each page counts once toward agreement (re-analyses of the same URL do not). The app keeps one recipe per host (`learned_recipes`, schema v9), only while **Developer → Learn recipes from pages** is on and never from private tabs. A recipe is used after **two** pages taught the same one; it goes back to the engine with `setRecipe` after every `READY`, ahead of the theme recipes (user rule → learned → themes → heuristics).

**Self-repair:** when a site changes, its old selectors find nothing, the heuristics decide again, and sure pages start teaching a new recipe. Once two pages agree on it, it replaces the old one. A page that still agrees with the old recipe clears the newcomer. Nothing but selectors is stored: no copies of pages, no URLs beyond the host.

### 7.3 Recipe files and recipe sources

Recipes travel as a **recipe file**: JSON `{"novelforge_recipes": 1, "name": "…", "recipes": [{"hosts": ["site.example"], "pages": "…", "next": "…", "prev": "…", "chapters": "…"}]}` (`app/lib/data/recipes/recipe_file.dart`). Only hosts and the four selectors are read; anything else in the file is ignored, so a file can never carry code. At most 5000 recipes and 2 MB per file, selectors up to 512 characters.

- **Share learned recipes** (Developer → Recipes) writes the recipes in use as one file.
- **Recipe sources** (Developer → Recipe sources): the user adds the https address of a recipe file; a GitHub `…/blob/…` link is fetched from `raw.githubusercontent.com`. It is downloaded when added and when the user taps it, never in the background. A failed update keeps the last good copy. At most 20 sources.

The app sends a host's recipe with `setRecipe`: what this phone learned (§7.2) wins over a source; between sources the first one added wins. Built-in theme recipes still come after either.

## 8. Developer overlay

Toggle in More → Developer (`src/devtools/`). Drawn inside a closed shadow root that never takes pointer events and that the observers ignore. It shows:
- every image found on the page, outlined and labelled: `page N` (teal), `page N (kept, uncertain)` (amber), `dropped: <reason>` (red), `waiting for the real image URL` (purple), or `outside the chapter area` / `canvas` (grey)
- a panel with the page kind, confidence, analysis time, and counts of pages, uncertain, dropped and pending images

Next and previous links, signals and drop reasons also appear in the app's chapter sheet (tap the Reader chip).

## 9. Testing strategy

- **Fixtures:** `engine/fixtures/<name>/page.html` (saved with assets stripped or stubbed) + `expected.json` (kind, ordered page URLs, next/prev). Use synthetic pages too: ads between pages, lazy loading, nested containers, RTL, numbered filenames out of DOM order, SPA chapter switch.
- **Unit tests (Vitest):** scoring functions, URL resolution, natural sort, selector generation, chapter-number parsing.
- **E2E (Playwright, Chromium):** load each fixture, inject `dist/engine.js`, assert messages.
- **Regression rule:** every bug found on a real site becomes a fixture before the fix.
- Fixture pages are for local testing only; keep them minimal and do not commit copyrighted page images (replace with placeholder images of the same dimensions).

## 10. Machine learning — later, not now

v1 ships no model. Reasons: heuristics + profile-based outlier filtering already handle ads between pages; models add size, latency and opaque failures.

Planned path, driven by data from the `corrections` table:

| Stage | Model | Where it runs | Size |
|---|---|---|---|
| v2 | Gradient-boosted trees (LightGBM / XGBoost) on per-image + per-page features, exported to plain JSON trees evaluated in TypeScript | Inside the engine | a few KB |
| v3 (optional) | Small image classifier (MobileNet-class, int8, TFLite or ONNX) for "comic page vs ad/banner", run **only on uncertain images** | Native side (Dart/Kotlin), not in the page | a few MB |
| Research only | Markup models (e.g. MarkupLM) | Too heavy for real-time on mobile | 100M+ params |

Training happens offline on the developer's machine with data the user explicitly exports. Nothing is uploaded automatically.
