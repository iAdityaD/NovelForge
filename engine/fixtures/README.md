# Engine fixtures

Each fixture is a folder with:

- `page.html`: a saved or synthetic page. Strip or stub assets, and never commit copyrighted page images (use placeholders of the same size).
- `expected.json`: what the engine must report for that page. M0 checks the message types; M2 adds `kind`, ordered page URLs and next/prev links.

Every bug found on a real site becomes a fixture before it is fixed.

The synthetic fixtures are generated: edit `engine/scripts/generate_synthetic_fixtures.py` and run `python3 engine/scripts/generate_synthetic_fixtures.py` from the repo root. Hand-made fixtures (real sites) live next to them and are never overwritten. Each fixture runs in happy-dom (`npm test`) and in Chromium (`npm run e2e`).

`expected.json` fields: `url` (where the page pretends to live), `kind`, and optionally `pages` (exact URLs in reading order), `mustDrop`, `uncertain`, `next`, `prev`, `chapterList`, `titleName`, `chapterLabel`, `chapterNumber`, `pendingCount`, `unsupported`, `minParagraphs`. The `smoke` fixture instead lists the bridge `messages` the boot code must send.

## Site tracker

Sites checked against the engine, and how they did. Add a row per real site you read.

| Site (domain) | Layout | Fixture | Status |
|---|---|---|---|
| _none yet: synthetic layouts only, see above_ | | | |
