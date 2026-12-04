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

Bottom navigation (4 destinations). v1 ships **Browse, History, More** until M4.5 adds a basic **Library** tab (saved titles, resume, chapter state); categories and sort/filter arrive in v2. No dead tab before then.

```
Bottom nav
├── Browse ──────────────── Browser (active tab)
│   ├── Tab switcher (full screen grid; normal / private sections)
│   ├── Page sheet (bottom sheet, contextual to current page)
│   │   ├── Reader status + confidence → Open reader
│   │   ├── Fix this page → Element picker flow
│   │   ├── Site settings for <domain> → Site settings screen
│   │   ├── Ad blocking for this site (toggle, N blocked)
│   │   ├── Desktop site (toggle) · Find in page · Share · Bookmark
│   └── Reader (full-screen route, pushed above the shell)
│       ├── Reader controls overlay (tap center)
│       ├── Reader settings sheet (mode, direction, fit, background)
│       └── Chapter end card (next / previous / back to page)
│
├── Library (v2) ────────── category tabs, sort/filter sheets, title details
│
├── History ─────────────── Tabs at top: [Reading] [Browsing]
│   ├── Reading: chapters opened in reader, resume buttons
│   └── Browsing: grouped by day, search, swipe to delete, clear range sheet
│
└── More ────────────────── hub list (no settings directly here)
    ├── Bookmarks
    ├── Site rules → Rule list → Rule editor
    ├── Settings
    │   ├── Appearance (theme, AMOLED, dynamic color, address bar position)
    │   ├── Browser (search engine, homepage, desktop mode default, tabs restore, private)
    │   ├── Reader (default modes per media type, tap zones, auto-reader, preload count)
    │   ├── Ad blocking (lists, update, global toggle, allowlist)
    │   ├── Privacy & data (clear data, cookies, cache)
    │   └── Storage (cache size, clear)
    ├── Developer (overlay, engine logs, export corrections)
    └── About
```

## Screen notes

### Browser
- Bottom bar: back · address field (shows domain only; full URL when focused) · tab count · page-sheet button.
- Bar hides on scroll down, shows on scroll up.
- **Reader chip** floats above the bar when the engine detects a chapter: `Reader ready · Ch. 12 · 24 pages · 92%` (≥ 0.8) or `Open in reader?` (0.5–0.8). Chip does not cover content and can be swiped away for that page. Tapping it opens the chapter sheet: pages, uncertain and loading counts, confidence, next/previous links, what was left out and why, and the signals behind the decision.
- Address-field focus opens a full **search/suggest screen**: history and bookmark matches, recent sites, clipboard URL.
- Long-press link → sheet: open in new tab, new private tab, copy, share.
- Loading progress as a thin line on the bar, not a spinner.

### Tab switcher
- Grid of thumbnails, two columns; private tabs in a separate segment with distinct (dark) styling.
- Swipe to close, Undo snackbar. "Close all" behind an overflow menu.

### Page sheet
- Half-height bottom sheet, sections with headers: *Reader*, *This site*, *Page*.
- Shows engine status in plain words: "Chapter detected (92%)", "No chapter found — Fix this page?".

### Element picker ("Fix this page")
- Step header: 1 Content → 2 Next (optional) → 3 Previous (optional) → Save.
- Tap selects; a bottom slider "Smaller ⟷ Larger" moves to child/parent elements; live preview count: "38 images selected".
- Save → toast "Rule saved for example.com" with Undo.

### Reader
- Immersive by default; tap center toggles controls.
- Top controls: back, title + chapter label, settings.
- Bottom controls: page slider (paged) or progress bar (vertical), prev/next chapter.
- Tap zones (configurable, visual guide shown once): left/right thirds for paged; vertical mode uses top/bottom.
- Settings sheet tabs: **Mode** (vertical / paged LTR / paged RTL / double page later), **Display** (fit width/height/original, background, brightness), **Behavior** (preload, keep screen on, volume-key paging).
- End of chapter: card with *Next chapter* (primary), *Previous*, *Back to page*. Vertical mode can auto-continue into next chapter (setting).
- Errors per page: placeholder with Retry and "Open original page".

### History
- Top tabs inside the screen (Reading / Browsing) — related views, one place.
- Reading entries show thumbnail (first page), site, chapter, "Resume".

### Settings
- Hub with grouped list → each group is its own screen. No screen has more than ~8–10 settings; split further if it grows.
- Every setting has a one-line description.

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
