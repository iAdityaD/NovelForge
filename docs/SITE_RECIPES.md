# Site recipes

What the series layout bank (`engine/src/series/bank.ts`, ENGINE.md §6.2) covers and how far each recipe has been checked.

**Made-up page** means the recipe reads a page we wrote in the markup its source describes, in Chromium. **Live site** means it was run on the real site with the web simulation. No recipe has been checked on a live site yet: the cloud machine that built them could not open these sites (2026-12-25).

| Layout | Sites | Full list from | Made-up page | Live site |
|---|---|---|---|---|
| weebcentral | weebcentral.com | `/series/ID/full-chapter-list` | yes (page and address only) | no |
| mangapill | mangapill.com | the page | yes | no |
| mangatown | mangatown.com | the page | yes | no |
| mangahere | mangahere.cc, fanfox.net | the page | yes | no |
| mangakatana | mangakatana.com | the page | yes | no |
| mangafreak | mangafreak.me | the page | yes | no |
| mangademon | demonicscans.org | the page | yes | no |
| tcbscans | tcbonepiecechapters.com | the page | yes | no |
| manhwaz | manhwaz.cc | `?chapterPage=N` | yes | no |
| manhuatop | manhuatop.org | JSON, 30 a page | yes | no |
| webtoons | webtoons.com | `?page=N` | yes | no |
| mangabox | mangakakalot.gg, natomanga.com, nelomanga.net, manganato.gg, mangabats.com and 3 more | JSON | yes | no |
| zinmanga | zinmanga.net, harimanga.us.com, kunmanga.co.uk and 5 more | JSON, 100 a page | yes | no |
| mangafire | mangafire.to | JSON, 200 a page, English | yes | no |
| atsumaru | atsu.moe | JSON | yes | no |
| asurascans | asurascans.com, asuracomic.net | the page | yes | no |
| iken | hivetoons.org, vortexscans.org, nyxscans.com and 3 more | the page | yes | no |
| mangahub | mangahub.io and 10 sister sites | the page | yes | no |
| mangacatalog | readberserk.com, readonepiece.com and 16 more single-series sites | the page | yes | no |
| madara | any site on the theme (224 in keiyoushi) | `ajax/chapters`, then `admin-ajax` | yes (page and address only) | no |
| mangathemesia | any site on the theme (107 in keiyoushi) | the page | yes | no |
| keyoapp | any site on the theme (16 in keiyoushi) | the page | yes | no |
| row-content | sites on the old Manganato / Manhwa18 markup | the page | yes | no |

**Least certain.** keiyoushi reads these through an API, so the title and chapter-row selectors for the page itself are our own reading of their addresses, not something it confirms: asurascans, iken, mangahub, mangafire, atsumaru, the chapter rows of webtoons, and the title of mangapill. Asura and the iken sites may also show only part of a long list. Check these first.

**Not covered yet:** MangaDex (its list comes from another host, api.mangadex.org), Comix, Flame Comics, BatCave and MangaK (their lists are inside scripts). The generic run-of-links reader still tries them.

## Checking a recipe on the live site

On a machine that can open the site:

```bash
cd engine && npm ci && npx playwright install chromium
npm run browse -- https://site/manga/some-comic https://other/series/some-comic
```

It prints the layout, title and chapter count for each address and saves a screenshot and `results.json` in `browse-results/`. Compare the count with the site. Then set *Live site* to the date. When a recipe is wrong, fix the made-up page in `engine/tests/series_pages.ts` to match the real markup first, then the recipe.

- `ok`: read. Check the count and the `incomplete` note.
- `bot-check` or `refused`: the site turned the visit away. Nothing gets around that; try the page in the app instead.
- `not-recognized`: no recipe or run of chapter links fitted.
