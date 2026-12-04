# NovelForge

A browser-first manga, manhwa, webtoon and novel reader for Android (iOS later).

**The user chooses the website. NovelForge understands the website. The reader gives a consistent experience.**

Instead of a fixed catalogue or per-site extensions, NovelForge ships a real browser with a built-in **website engine** that detects chapter pages on (almost) any reading site, extracts the content cleanly (ads and junk removed), and hands it to a fast native reader.

> Status: **M2 (engine core)**. The browser (M1) is in place, and the engine's classifier, image extraction, ad filtering, ordering and navigation pass 35 fixtures in happy-dom and Chromium. Wiring the engine into the browser (M3) is next. The docs below are the source of truth for the build.

## Documents

| Doc | What it covers |
|---|---|
| [`docs/PLAN.md`](docs/PLAN.md) | v1 scope, non-goals, milestones and acceptance criteria |
| [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) | Tech stack, modules, bridge protocol, data model, repo layout |
| [`docs/ENGINE.md`](docs/ENGINE.md) | The website engine: detection, extraction, ad handling, site rules, ML roadmap |
| [`docs/UI_UX.md`](docs/UI_UX.md) | UI/UX principles, navigation map, screen-by-screen design |
| [`docs/ROADMAP.md`](docs/ROADMAP.md) | What comes after v1 |
| [`docs/DECISIONS.md`](docs/DECISIONS.md) | Decision log (why we chose what we chose) |
| [`CLAUDE.md`](CLAUDE.md) | Working rules for Claude Code when building this repo |
| [`docs/REFERENCE_SPEC.md`](docs/REFERENCE_SPEC.md) | Original full-vision spec (Moe Browser–inspired); v1 is a subset |

## v1 in one paragraph

A fast Android browser (tabs, history, ad blocking) plus the website engine: it classifies every page, extracts manga/manhwa chapter images in the correct order while dropping ads in between, finds next/previous chapter links, and opens a native reader. When detection fails, the user can point at the right container once and the app remembers it for that site. A developer overlay shows exactly what the engine saw and why.

## Stack (summary)

Flutter · `flutter_inappwebview` · Riverpod · go_router · Drift (SQLite) · TypeScript engine bundled with esbuild · Vitest + Playwright fixture tests. No backend in v1.

## Scope note

Personal-use first, Android first. NovelForge is a browser: it reads what the user has opened with the user's own session. It does not host content, bypass DRM, paywalls or logins.
