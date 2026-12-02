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
