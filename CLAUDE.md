# CLAUDE.md — Working rules for NovelForge

Read this first, then the doc relevant to your task:
- Scope and milestones: `docs/PLAN.md`
- Stack, modules, bridge, data model: `docs/ARCHITECTURE.md`
- Detection/extraction logic: `docs/ENGINE.md`
- Screens and interaction rules: `docs/UI_UX.md`
- Why things are the way they are: `docs/DECISIONS.md`

## What we are building

An Android-first browser with a website engine that turns manga/manhwa chapter pages on arbitrary sites into a clean, ordered page list for a native reader. v1 = browser + engine + a basic library (M4.5). Reader mode and browsing history were removed (D35): comics are added to the library by hand from the header, and only their chapters are tracked. Downloads, sync and the full library model are **out of scope for v1** — do not build them unless asked. Sunny asked for update tracking, fetching whole chapter lists and migration (D32); a web preview of the same app ships first, the APK last.

## Repository layout (target)

```
app/        Flutter application (Dart)
engine/     TypeScript website engine (bundled to dist/engine.js)
scripts/    build helpers (e.g. copy engine bundle into app/assets/engine/)
docs/       plans and design docs
.github/    CI workflows
```

## Working rules

1. **Work milestone by milestone** (`docs/PLAN.md`). Finish a milestone's "Done when" before starting the next. Keep each milestone shippable as an APK.
2. **Engine changes need tests.** Any change in `engine/` comes with a Vitest unit test and/or a fixture in `engine/fixtures/` with `expected.json`. Every real-site bug becomes a fixture first.
3. **Never lose pages.** In image extraction, when unsure whether an image is an ad or a page, keep it and mark it `uncertain`. Never stop collecting at the first non-page image.
4. **Bridge is a contract.** `engine/src/protocol.ts` is the single source of truth. When it changes, update the Dart mirror in `app/lib/engine_host/bridge/` and bump the protocol version in both.
5. **Validate everything from the page** in Dart (types, sizes, nonce). Pages are untrusted.
6. **Respect module boundaries** (see ARCHITECTURE.md). `features/*` do not import each other. Only `engine_host` knows about JavaScript.
7. **UI follows `docs/UI_UX.md`.** One screen, one job; contextual actions in bottom sheets; settings split into sub-screens; use the shared design system in `app/lib/ui/`, no one-off styles.
8. **Performance budgets** in ARCHITECTURE.md are requirements. Decode images at display size, keep the engine bundle small, keep analysis off the main path.
9. **Lightweight dependencies.** Before adding a package, check it is maintained and actually needed. Prefer the platform/SDK.
10. **Privacy.** No analytics, no network calls except page loads, filter-list updates and recipe sources the user added (D31). The engine must never read form fields, passwords or cookies.
11. **No circumvention.** Do not implement DRM, paywall, login or anti-bot bypasses.
12. **Record decisions.** Significant choices get an entry in `docs/DECISIONS.md`.

## Code style

- Dart: `flutter_lints` + stricter rules in `analysis_options.yaml`; Riverpod with code generation; immutable models (`freezed`); no logic in widgets beyond presentation.
- TypeScript: `strict: true`, no `any`, small pure functions for scoring so they are unit-testable; DOM access isolated in thin adapters.
- Names: descriptive, no abbreviations except common ones (url, id, dom).

## Commands (fill in as the project grows)

```bash
# engine
cd engine && npm ci && npm test          # unit tests
cd engine && npm run typecheck           # tsc --noEmit
cd engine && npm run e2e                 # build + Playwright fixture tests
                                         # (PLAYWRIGHT_CHROMIUM_PATH=... to use a preinstalled Chromium)
cd engine && npm run build               # → dist/engine.js (+ dist/engine.test.js for e2e)
python3 engine/scripts/generate_synthetic_fixtures.py   # rewrite synthetic fixtures
./scripts/sync_engine.sh [--build]       # copy bundle into app/assets/engine/

# app
cd app && flutter pub get
cd app && dart run build_runner build
cd app && flutter analyze && flutter test
cd app && flutter build apk --release

# web preview (D32, docs/DEPLOY.md)
./scripts/fetch_web_assets.sh            # sqlite3.wasm + drift worker into app/web/
cd app && flutter build web --release --no-web-resources-cdn
```

## Definition of done (any task)

- Builds, analyzer clean, tests pass (app and engine)
- Docs updated if behaviour, protocol or scope changed
- No new performance regression on the reader or engine
