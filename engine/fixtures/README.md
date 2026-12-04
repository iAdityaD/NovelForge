# Engine fixtures

Each fixture is a folder with:

- `page.html`: a saved or synthetic page. Strip or stub assets, and never commit copyrighted page images (use placeholders of the same size).
- `expected.json`: what the engine must report for that page. M0 checks the message types; M2 adds `kind`, ordered page URLs and next/prev links.

Every bug found on a real site becomes a fixture before it is fixed.

## Site tracker

Sites checked against the engine, and how they did. Add a row per real site you read.

| Site (domain) | Layout | Fixture | Status |
|---|---|---|---|
| _none yet_ | | | |
