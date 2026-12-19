# UI / UX Design

## Principles

1. **One screen, one job.** A screen does one thing well. Related options are grouped into their own screens or sheets; nothing is crammed into a mega-page.
2. **Content first.** Browser and reader chrome stay minimal and get out of the way (auto-hide on scroll, immersive reader).
3. **Progressive disclosure.** Common actions are one tap away; advanced options live one level deeper (sheet → sub-screen), never on the first screen.
4. **Contextual over global.** Options about *this page* live in the page sheet; options about *the app* live in Settings.
5. **Predictable navigation.** Bottom tabs keep their own back stack. Back always goes where the user expects. Sheets close with swipe-down or back.
6. **Thumb-friendly.** Primary actions in the bottom third. Touch targets ≥ 48 dp. Address bar at the bottom (option to move to top).
7. **Fast feels good.** Instant feedback (< 100 ms), skeletons instead of spinners, optimistic UI, no blocking dialogs for routine actions.
8. **Never surprise the user.** Auto-reader only when confident and enabled; otherwise a gentle chip. Destructive actions are undoable (snackbar Undo) rather than confirmed with dialogs.
9. **Explain, don't hide.** When the engine fails, tell the user why and offer "Fix this page" right there.
10. **Consistent system.** One design system (tokens, components) used everywhere; no one-off styles.
11. **Accessible by default.** Scalable text, TalkBack labels, sufficient contrast, reduced-motion respect.

## Navigation map

> **D35 (2026-12-19):** reader mode and History are removed. Four destinations: **Library · Updates · Browse · More**; the address pill's reader toggle is now *Add to library*; the search screen has All · Bookmarks · Library. Sections below that describe the reader, History or auto reader mode are kept for reference only.

Four destinations (DECISIONS.md D32, D35): **Library · Updates · Browse · More**. Phones show a bottom navigation bar; from 600 dp a side rail (labels beside the icons from 1200 dp). Each destination keeps its own back stack; tapping the open destination again goes back to its first screen. While a web page fills Browse on a phone, the bar steps aside and the page's top header (D16) takes over; its home button brings the bar back. Settings, the reader, bookmarks and the developer screen open above the shell.

```
Library
├── Tabs: All · Reading · Paused · Plan · Completed · Dropped (with counts)
├── Search · View sheet (sort: last read, new chapters, name, added;
│   layout: covers, small covers, list; only with new chapters)
└── Title screen: cover, site, progress · Continue · Folder · Tracking ·
    Migrate · Website · Fetch all chapters · chapter list (All/Unread/Read,
    newest or oldest first, new chapters marked) · ⋮ Edit, Remove
    └── Migrate: how it works · search the web · your sites
Updates
├── Summary (new chapters, tracked series, last check; Check now reads every tracked
│   series page one by one with progress and Stop; on the web it opens the tracked series sheet)
├── New chapters grouped by day; tap reads, cover opens the title
└── ⚙ → Update settings (check on start, how often, skip finished series)
Browse — the browser below
History — Reading · Browsing
More
├── Library and updates: Updates
├── Browsing: Browser · Ad-blocker and redirects · Bookmarks · Site rules
└── App: Appearance · Developer · About
```

The browser inside Browse:

```
Browse (destination)
├── Home page (new tab)
│   ├── Search pill · tab count · menu button
│   ├── Shortcuts grid (user-added sites and tools, + tile) → Shortcuts editor sheet
│   │   └── On your home (remove badges, hold and drag to reorder) · Tools ·
│   │       Add a site (typed address only; visited sites are never offered, D26)
│   └── Recently read (series only; continue in the reader; History button)
├── Web page with top header: back · forward (only when possible) ·
│   │   address pill with reader toggle · reload/stop · ⋮ page menu · home
│   ├── Address pill → Search screen, swipeable tabs: All · History · Bookmarks · Sites
│   │   (rows: site icon, title, domain, ↖ arrow fills the field)   [M4.5: Library]
│   ├── Reader chip (auto reader mode on) or reader toggle → Chapter sheet → Reader (M4)
│   ├── Page menu: reload/share/bookmark/copy · show reader mode · open tabs ·
│   │   open in external browser · desktop site · On <site>: auto reader mode,
│   │   ad-blocker, blocked on this page · Browser: auto reader mode,
│   │   ad-blocker and redirects (settings screen) ·
│   │   new tab · new private tab · Menu · Clear history · Clear cache and site data
│   └── Title sheet (M4.5): cover, last read, status, Chapters, Continue
├── Tab switcher (full screen grid; normal / private sections)
└── Menu sheet
    ├── Tool tiles: History · Bookmarks · Developer · Private tab · Shortcuts
    │   └── Developer: analysis overlay, Save page for testing, Recipes (Learn recipes from pages switch, learned sites with Forget, Share learned recipes), Recipe sources (added files: tap to update, ✕ to remove; Add a recipe source), overlay colours
    │   (later: Downloads, Statistics, Lists, Upcoming, Notes — v2)
    ├── Theme (System / Light / Dark / AMOLED) · Browser · Site rules
    └── About
```

The site icons on shortcuts are the favicons the WebView already loaded while browsing; NovelForge never downloads icons separately. The only built-in sites are a short list of official, licensed ones in the Shortcuts editor (D28).

## Screen notes

### Browser
- Top header (D16): back · forward (shown only when there is a page to go forward to) · address pill (lock or private icon, domain only) with the **reader toggle** at its end · reload/stop · ⋮ page menu · home. Always one tap away when a popup or redirect takes over the page.
- Header hides on scroll down, shows on scroll up. Loading progress is a thin line under the header, not a spinner.
- **Reader toggle**: filled on a tinted pill when the engine found chapter pages or text (any confidence); outlined when nothing was found, and tapping then says so. It opens the chapter sheet now and the reader in M4.
- **Auto reader mode**: global switch plus a per-site override in the page menu. When on, the **Reader chip** floats at the bottom when the engine detects a chapter: `Reader ready · Ch. 12 · 24 pages · 92%` (≥ 0.8) or `Open in reader?` (0.5–0.8). When off for a site, no chip; the toggle still works. Setting a site to the same value as the global switch clears the override. The chip can be swiped away for that page. Tapping it opens the chapter sheet: pages, uncertain and loading counts, confidence, next/previous links, what was left out and why, and the signals behind the decision.
- Address pill opens a full **search screen** with swipeable tabs (All · History · Bookmarks · Sites; underline indicator, no chip borders). All shows recent history when empty, then a search row, bookmark and history matches, and the clipboard URL. Each row has the site icon, title, domain and a ↖ arrow that puts the address in the field to edit.
- Long-press link → sheet: open in new tab, new private tab, copy, share.

### Tab switcher
- Grid of thumbnails, two columns; private tabs in a separate segment with distinct (dark) styling.
- Swipe to close, Undo snackbar. "Close all" behind an overflow menu.

### Page menu (⋮)
- Draggable sheet: site header, quick row (Reload/Stop · Share · Bookmark · Copy link), then Show reader mode (with "24 pages found"), Open tabs (count), Open in external browser, Desktop site.
- Sections: *On <site>* (auto reader mode; ad-blocker switch, which reloads the page; "Blocked on this page" with a count) · *Browser* (auto reader mode; recently read limit; "Ad-blocker and redirects" opens its screen) · *More* (new tab, new private tab, Menu) · *Clear* (browsing history with Undo; cache and site data after a confirm dialog).
- Switches apply in place; other rows close the sheet.

### Ad-blocker (M5)
- **Blocked on this page** (bottom sheet): redirects and new windows first, each with its reason and an *Allow* button; then requests, newest first (host, type, path; long-press copies the URL). Clears when the page changes.
- **Blocked redirect**: a prompt "Blocked a redirect to x" / "Blocked a new window to x" with *Always block* (remembers the pair; later ones are blocked silently), *Block this time* and *Allow this time* (continues there without remembering). It closes on its own after 8 seconds, which counts as blocking this time.
- **Add to shortcuts**: in the page menu (pins the site's home page; shows "On your shortcuts" when it is already there) and in a link's long-press menu. Shortcuts are never added from browsing.
- **Shortcuts editor** sections: On your home (drag to reorder, tap to remove) · Add a site (typed address; **Import links** opens a paste box, one site per host, sites already added are skipped) · Tools · Official sites (built-in licensed sites, hidden once added).
- **Ad-blocker screen**: switches for blocking ads and trackers and for stopping redirects; the filter lists (EasyList, EasyPrivacy) with when each was updated and "Update lists now"; the sites where the user turned it off, each with ✕ to turn it back on; a row to the redirects screen.
- **Redirects screen**: allowed and blocked site pairs; each row's menu can switch it or forget it.

### Element picker ("Fix this page")
- Opens from the page menu ("Fix this page", which is also "Report an issue"), the chapter sheet ("Pages or buttons wrong? Fix this page") and the "No chapter found" message.
- A floating card at the bottom (max 560 wide) replaces the Reader chip: steps 1 Pages → 2 Next (optional) → 3 Previous (optional); each step can be tapped. Taps in the page pick instead of following links.
- *Smaller* and *Larger* move to child/parent elements; a live line says "38 images selected" or the picked button's text. The primary button is *Next* (or *Skip* with nothing picked), *Save* on the last step; *Back* goes one step back; ✕ cancels.
- Save → snackbar "Rule saved for example.com" with Undo; the page re-analyses with the rule at once.
- **Site rules** (Menu → Site rules): one row per site with what it fixes (Pages · Next · Previous), when, and "No longer matches" in red for stale rules; swipe or ✕ deletes with Undo.

### Reader
- Opens from the reader toggle, the Reader chip, "Open reader" in the page menu or the engine details sheet, a "Recently read" row, or on its own when auto reader mode is on for the site and the engine is sure (≥ 0.8). It opens on its own once per page; after closing it, the chip stays.
- Immersive: system bars hidden. Controls show when a chapter opens and hide by the "Hide controls" setting (never / on move / on first move, the default / on load); a center tap toggles them.
- Overlay: top has back, a chapter pill (opens the series' chapter list from the library) and previous / next chapter. Bottom has a page pill "12 / 42 ▾" (opens a Go-to-page slider) and round buttons for the library, settings and auto-scroll (play/pause). A thin progress line runs along the bottom.
- Styles: **Long strip** (pages sized from the engine's width/height until each loads, so resume lands on the right page; gap 0–5 px; zoom 50–200% of the screen width, sideways scroll above 100%), **Single page** and **Double page** (spreads of two). Pages turn left-to-right, right-to-left or vertically.
- Tap zones: Default (thirds across for pages, down for the strip), None, L shaped, Kindle-ish (left quarter back), Edge (narrow sides). Right-to-left flips them. Pinch and double-tap zoom can be turned off; double-tap delays single taps by the system double-tap time.
- Auto-scroll: 60 px/s × play speed in the strip, a page every 6 s ÷ speed in page styles; a drag stops it. "Auto-scroll when a chapter opens" starts it in the strip.
- **Reader settings sheet**: tabs **This series** and **Default** (series settings win; until the user changes one, a series follows the defaults, and "Use defaults" clears them). Style, direction, gap, progress line, next chapter automatically (off, 1–5 s), hide controls, play speed, zoom, tap zones, background, orientation (portrait / landscape / follow the phone), auto-scroll on open, pinch and double-tap zoom, open original page. Changes apply live. A site's older reading mode still applies when neither is set.
- Next chapter automatically: at the end of a chapter a "Next in N" button counts down next to "Hide".
- Next/previous load in the tab itself; the reader shows "Loading chapter…" until the engine finds the new chapter's pages (25 s, then "Open page"). A redirect the user did not ask for never replaces the chapter.
- End of chapter: card with *Next chapter* (primary), *Previous*, *Back to page*.
- Errors per page: placeholder with Retry and "Open original page".
- Text chapters open in **reader mode** (D33) instead: the chapter text in one centered column, drawn natively from the engine's sanitized HTML. The top bar shows the chapter and "N min read" and slides away while scrolling down; a thin progress line follows the scroll. The end has *Previous* and *Next chapter*. The **reader mode settings sheet** has theme (app, paper, sepia, night, black), font, text size, line height, width (narrow, medium, wide) and justify; changes apply live and hold for every site. Text can be selected and copied. A chapter too long for the bridge says so and points back to the page.

### Recently read (home)
- Only series: chapters opened in the reader, or chapter pages of a named series the engine is sure about (opened in a normal tab). Plain pages, home pages and listings are only in History (the History button on the section header). Up to the limit set in the page menu (5, 10, 20 or 50; default 10), one row per title: site icon, title, "Chapter · page N of M · time ago", a thin progress bar and a play icon. Tapping loads the chapter and opens the reader as soon as its pages are found. "Clear recently read" in the page menu, with Undo. Private tabs record nothing.

### Library (destination)
- Library has swipeable tabs without borders: **All**, **Reading**, **Paused**, **Plan**, **Completed**, **Dropped**. Each status tab is a cover grid with the last chapter and time under each cover and a thin progress bar; empty tabs say how titles get there.
- **Series bar**: on a series page a floating bar has **Add to library** (then the folder name, which opens the title sheet) and **Read first** (oldest chapter) or **Continue Episode N** (from the library or reading progress on the site). The reader has an add button too. Reading done before adding still counts.
- **Add to library sheet**: cover, name and site; **Migrate** (move a library title from another site here, keeping folder, score, tags and progress by chapter number); Folder (Reading, Paused, Plan, Completed, Dropped); Translated language (None, English, Japanese, Korean, Other ▾); Progress (None, Mark all read, Read up to… ▾); Started (None, Today, Yesterday, Select date); Score (None, 1–10); Tags (from the page's genre links, removable, plus Add tag with suggestions); a sticky "Add to Reading" button. The title sheet's tune button opens the same sheet to edit.
- **Title sheet** (bottom sheet): cover, name, site, last read ("Episode 110 · page 1 of 42 · just now"), status menu, **Continue** (resume the started chapter, else the next one), **Chapters** (opens the series page), the stored chapter list with read / next / page badges (one row per chapter number when the site lists two uploads), and Remove with Undo.
- Search has a Library tab. Private tabs never add to or update the library.

### History
- Top tabs inside the screen (Reading / Browsing) — related views, one place.
- Reading entries show thumbnail (first page), site, chapter, "Resume".

### Settings
- Hub with grouped list → each group is its own screen. No screen has more than ~8–10 settings; split further if it grows.
- Every setting has a one-line description.
- **Browser** (Menu → Browser): Search (search engine: DuckDuckGo, Google, Bing, Brave Search) · Reading (auto reader mode, recently read limit) · Blocking and fixes (Ad-blocker and redirects, Site rules) · Clear (browsing history, recently read; both with Undo). Theme stays on the menu itself; reader settings stay in the reader.

### Layout on any screen
- Grids (library shelves, tab switcher) pick their column count from the width and their tile height from the text size, so large text never clips.
- Floating bars (Reader chip, series bar, picker) shrink their labels with an ellipsis instead of overflowing; button rows wrap.
- The long strip is a readable column on wide screens (at most 0.9 × the screen height wide, never under 600 dp); zoom scales that column.
- The address pill is 48 dp tall so the reader toggle has a full 48 × 48 tap target.

## Visual design

- **Material 3** with NovelForge's own palette (`app/lib/ui/theme/palette.dart`): **Ember** (warm orange-red, primary actions, progress, the Reader chip), **Tide** (teal, secondary accents and success), **Plum** (private browsing only), warm paper neutrals for light and cool ink neutrals for dark. Colour schemes are written out by hand, not seeded, so every role is chosen. Dynamic color stays an opt-in setting for later.
- Themes: Light, Dark, **AMOLED black** (default suggestion for readers), and **Private** (plum night) for the whole chrome while a private tab is on screen.
- Typography: **Sora** for display and titles, **Manrope** for body and labels, both bundled as variable fonts (OFL). Reader text settings are separate (v2 novel reader).
- Brand: the mark (open book with a spark on an ember tile) and the "NovelForge" wordmark are drawn in code (`ui/components/brand_mark.dart`). Sites are shown with a monogram tile whose hue comes from the host, never with fetched favicons.
- Shape: 16 dp cards, 20 dp grouped cards, 28 dp sheets; buttons, chips, the address bar and search fields fully rounded.
- Spacing scale: 4 / 8 / 12 / 16 / 24 / 32.
- Motion: 150–400 ms (`Motion` tokens), ease-out curves; fade-forward page transitions; content enters with a short fade and lift (start page, empty states, staggered tab cards); respect system "remove animations" through `Motion.of`.
- Icons: Material Symbols Rounded, one weight across the app.

## Interaction patterns

| Need | Pattern |
|---|---|
| Contextual actions for a page/item | Bottom sheet |
| Choose one of few options | Segmented button / radio in sheet |
| Navigate to deeper settings | List tile → new screen |
| Related views of same data | Top tabs inside a screen |
| Destructive action | Do it + Undo snackbar |
| Long operation (load all images) | Inline progress with cancel, never a modal |
| First-time hints | One-time coach mark, dismissible, never repeated |

## Empty, loading and error states

- Every list has a designed empty state with one action (e.g. History empty → "Start browsing").
- Skeleton placeholders for lists and reader pages.
- Errors say what happened and what to do next, in plain language.

## Accessibility

- All icons have semantic labels; reader pages announce "Page 4 of 38".
- Respects system font scale (UI) and has its own reader scale.
- Contrast ≥ 4.5:1 for text.
- Configurable tap zones and volume-key navigation for one-handed use.
- Reduced motion honoured.

## Performance UX budgets

See `ARCHITECTURE.md` → Performance budgets. UI work must not regress them; CI keeps a simple frame-timing integration test for the reader.
