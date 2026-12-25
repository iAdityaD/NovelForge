/**
 * The built-in layout bank (ENGINE.md §6.2). Order matters: site-specific
 * layouts come before the shared themes they resemble, so a theme layout
 * never shadows them. Selectors and list addresses are facts about the
 * sites' markup, checked against what open-source readers and downloaders
 * use (DECISIONS D36, D37); no code is copied. Which ones were checked on the
 * live site is recorded in docs/SITE_RECIPES.md.
 */

import type { SeriesLayout } from './layout';

/** WeebCentral shows the newest chapters; the rest come from /series/ID/full-chapter-list. */
const weebCentral: SeriesLayout = {
  id: 'weebcentral',
  hosts: ['weebcentral.com'],
  title: 'section[x-data] h1, h1',
  cover: "img[alt$='cover']",
  rows: 'a[href*="/chapters/"]',
  label: 'span.grow > span, span.flex > span',
  seriesPath: '^(/series/[^/]+(?:/[^/]+)?)',
  seriesLink: 'a[href*="/series/"]',
  fullList: [{ kind: 'request', method: 'GET', from: '^(/series/[^/]+)', path: '$1/full-chapter-list' }],
};

/**
 * Madara (WordPress), the most common scanlation theme. Newer installs
 * load the list from {series}/ajax/chapters/, older ones from admin-ajax.
 */
const madara: SeriesLayout = {
  id: 'madara',
  detect: [
    'link[href*="/themes/madara"]',
    'script[src*="/themes/madara"]',
    'script#wp-manga-js-extra',
    '#manga-chapters-holder',
    'li.wp-manga-chapter',
  ],
  title: '.post-title h1, #manga-title > h1, .post-title h3',
  titleNoise: '.manga-title-badges, span.badge',
  cover: '.summary_image img',
  rows: 'li.wp-manga-chapter',
  link: 'a[href]',
  locked: '.premium, .premium-block',
  seriesLink: '.c-breadcrumb .breadcrumb li:nth-last-child(2) a',
  seriesPath: '^((?:/[^/]+)*?/(?:manga|manhwa|manhua|webtoon|comic|series)/[^/]+/)',
  fullList: [
    { kind: 'request', method: 'POST', path: '{path}/ajax/chapters/' },
    {
      kind: 'request',
      method: 'POST',
      path: '/wp-admin/admin-ajax.php',
      body: 'action=manga_get_chapters&manga={id}',
      idFrom: [
        { selector: '#manga-chapters-holder[data-id]', attribute: 'data-id' },
        { selector: 'input.rating-post-id', attribute: 'value' },
      ],
    },
    { kind: 'visible' },
  ],
};

/** MangaThemesia (sold as MangaReader / MangaStream): the whole list is on the page. */
const mangaThemesia: SeriesLayout = {
  id: 'mangathemesia',
  detect: [
    'link[href*="/themes/mangareader"]',
    'script[src*="/themes/mangareader"]',
    'link[href*="/themes/mangastream"]',
    '#chapterlist',
    '.eplister',
  ],
  title: 'h1.entry-title',
  cover: '.thumb img, .thumbook img',
  rows: '#chapterlist li, .eplister li',
  link: 'a[href]',
  label: '.chapternum, .epl-num',
  numberAttribute: 'data-num',
  seriesLink: '.allc a, .ts-breadcrumb li:nth-child(2) a',
  fullList: [{ kind: 'visible' }],
};

const VISIBLE = [{ kind: 'visible' }] as const;

const mangapill: SeriesLayout = {
  id: 'mangapill',
  hosts: ['mangapill.com'],
  title: 'h1',
  cover: 'div.container > div:first-child > div:first-child > img',
  rows: '#chapters a[href]',
  fullList: VISIBLE,
};

const mangatown: SeriesLayout = {
  id: 'mangatown',
  hosts: ['mangatown.com'],
  title: 'div.article_content h1',
  cover: 'div.detail_info img',
  rows: 'ul.chapter_list li',
  numberPattern: '/c(\\d+)(?:\\.(\\d+))?/?$',
  fullList: VISIBLE,
};

/** MangaHere and MangaFox share one design. */
const mangahere: SeriesLayout = {
  id: 'mangahere',
  hosts: ['mangahere.cc', 'fanfox.net'],
  title: '.detail-info-right-title-font',
  cover: 'img.detail-info-cover-img',
  rows: 'ul.detail-main-list > li',
  label: '.title3, .detail-main-list-main p',
  numberPattern: '/c(\\d+)(?:\\.(\\d+))?/',
  fullList: VISIBLE,
};

const mangakatana: SeriesLayout = {
  id: 'mangakatana',
  hosts: ['mangakatana.com'],
  title: 'h1.heading',
  cover: 'div.media div.cover img',
  rows: 'tr .chapter a[href]',
  fullList: VISIBLE,
};

const mangafreak: SeriesLayout = {
  id: 'mangafreak',
  hosts: ['mangafreak.me'],
  title: 'div.manga_series_data h5',
  cover: 'div.manga_series_image img',
  rows: 'div.manga_series_list tr',
  label: 'td',
  fullList: VISIBLE,
};

const mangaDemon: SeriesLayout = {
  id: 'mangademon',
  hosts: ['demonicscans.org'],
  title: 'h1.big-fat-titles',
  cover: 'div#manga-page img',
  rows: 'div#chapters-list a.chplinks',
  labelNoise: 'span',
  fullList: VISIBLE,
};

const tcbScans: SeriesLayout = {
  id: 'tcbscans',
  hosts: ['tcbonepiecechapters.com'],
  title: 'div.order-1 h1',
  cover: 'div.order-1 img',
  rows: 'div.grid a[href]',
  label: 'div.font-bold:not(.flex)',
  fullList: VISIBLE,
};

const manhwaz: SeriesLayout = {
  id: 'manhwaz',
  hosts: ['manhwaz.cc'],
  title: 'section.profile-manga h1',
  cover: 'div.series-cover-frame img',
  rows: 'a.release-row',
  label: 'strong',
  fullList: [{ kind: 'paged', param: 'chapterPage' }],
};

/** ManhuaTop left the Madara theme; its list comes 30 at a time from its own API. */
const manhuaTop: SeriesLayout = {
  id: 'manhuatop',
  hosts: ['manhuatop.org'],
  homePath: '^/manhua/[^/]+/?$',
  title: 'h1#manga-title',
  cover: '.detail-cover img',
  rows: 'a[href*="/manhua/"]',
  chapterPath: '{path}/',
  fullList: [
    {
      kind: 'json',
      path: '/api/reader?resource=chapters&path={path}/%3Ftab%3Dchapters%26chapter_page%3D{page}',
      items: 'items',
      chapterUrl: '{:path}',
      label: 'title',
    },
  ],
};

/** WEBTOON: a few episodes per page, the rest behind ?page=N. */
const webtoons: SeriesLayout = {
  id: 'webtoons',
  hosts: ['webtoons.com'],
  homePath: '/list/?$',
  title: 'h1.subj, h3.subj',
  cover: 'meta[property="og:image"]',
  rows: '#_listUl li',
  label: '.subj',
  numberPattern: '[?&]episode_no=(\\d+)',
  fullList: [{ kind: 'paged', param: 'page' }],
};

/** The Mangakakalot / Manganato family: a list drawn by script from /api/manga/SLUG/chapters. */
const mangaBox: SeriesLayout = {
  id: 'mangabox',
  hosts: [
    'mangakakalot.gg',
    'mangagoku.com',
    'mangakakalove.com',
    'natomanga.com',
    'nelomanga.net',
    'manganato.gg',
    'mangabats.com',
    'saiyanmanga.com',
  ],
  homePath: '^/manga/[^/]+/?$',
  title: 'div.manga-info-top h1, div.panel-story-info h1, div.relative.overflow-hidden h1',
  cover: 'div.manga-info-pic img, span.info-image img, div.relative.overflow-hidden img',
  rows: 'a[href*="/manga/"]',
  chapterPath: '{path}/',
  fullList: [
    {
      kind: 'json',
      path: '/api/manga/{slug}/chapters?limit=-1',
      items: 'data.chapters',
      chapterUrl: '{path}/{:chapter_slug}',
      label: 'chapter_name',
      number: 'chapter_num',
    },
  ],
};

/** Madara lookalikes that serve the list as JSON, 100 chapters a page. */
const zinManga: SeriesLayout = {
  id: 'zinmanga',
  hosts: [
    'zinmanga.net',
    'zinmanga.art',
    'harimanga.us.com',
    'harimanga.co.uk',
    'kunmanga.co.uk',
    'kunmanga.online',
    'manhwafan.com',
    'clanmanhwa.com',
  ],
  homePath: '^/manga/[^/]+/?$',
  title: 'div.post-title h1',
  cover: '.summary_image img',
  rows: 'a[href*="/manga/"]',
  chapterPath: '{path}/',
  fullList: [
    {
      kind: 'json',
      path: '/api/comics/{slug}/chapters?per_page=100&order=desc&page={page}',
      items: 'data.chapters',
      chapterUrl: '{path}/{:chapter_slug}',
      label: 'chapter_name',
      number: 'chapter_num',
    },
  ],
};

/** /title/name.ID or /title/ID-name; English chapters. */
const mangaFire: SeriesLayout = {
  id: 'mangafire',
  hosts: ['mangafire.to'],
  homePath: '^/title/[^/]+/?$',
  title: 'h1',
  cover: 'meta[property="og:image"]',
  rows: 'a[href*="/chapter/"]',
  chapterPath: '{path}/chapter/',
  fullList: [
    {
      kind: 'json',
      from: '^/title/(?:[^/]*\\.)?([^/.-]+)',
      path: '/api/v2/titles/$1/chapters?language=en&order=desc&page={page}&limit=200',
      items: 'data',
      chapterUrl: '{path}/chapter/{:id}',
      label: 'name',
      number: 'number',
    },
  ],
};

const atsumaru: SeriesLayout = {
  id: 'atsumaru',
  hosts: ['atsu.moe'],
  homePath: '^/manga/[^/]+/?$',
  title: 'h1',
  cover: 'meta[property="og:image"]',
  rows: 'a[href*="/read/"]',
  chapterPath: '/read/{slug}/',
  fullList: [
    {
      kind: 'json',
      path: '/api/manga/allChapters?mangaId={slug}',
      items: 'chapters',
      chapterUrl: '/read/{slug}/{:id}',
      label: 'title',
      number: 'number',
    },
  ],
};

const asuraScans: SeriesLayout = {
  id: 'asurascans',
  hosts: ['asurascans.com', 'asuracomic.net'],
  homePath: '^/(?:comics|series)/[^/]+/?$',
  title: 'h1',
  cover: 'meta[property="og:image"]',
  rows: 'a[href*="/chapter/"]',
  chapterPath: '{path}/chapter/',
  numberPattern: '/chapter/(\\d+)(?:[.-](\\d+))?',
  fullList: VISIBLE,
};

/** Iken sites (Hive, Vortex, Nyx...): chapters live right under the series address. */
const iken: SeriesLayout = {
  id: 'iken',
  hosts: ['hivetoons.org', 'vortexscans.org', 'nyxscans.com', 'azorafly.com', 'orion-scans.com', 'sanascans.com'],
  homePath: '^/series/[^/]+/?$',
  title: 'h1',
  cover: 'meta[property="og:image"]',
  rows: 'a[href*="/series/"]',
  chapterPath: '{path}/',
  fullList: VISIBLE,
};

/** The MangaHub network: series at /manga/SLUG, chapters at /chapter/SLUG/chapter-N. */
const mangaHub: SeriesLayout = {
  id: 'mangahub',
  hosts: [
    'mangahub.io',
    '1manga.co',
    'mangafox.fun',
    'mangahere.onl',
    'mangakakalot.fun',
    'manganel.me',
    'mangaonline.fun',
    'mangapanda.onl',
    'mangareader.site',
    'mangatoday.fun',
    'onemanga.info',
  ],
  homePath: '^/manga/[^/]+/?$',
  title: 'h1',
  cover: 'meta[property="og:image"]',
  rows: 'a[href*="/chapter/"]',
  chapterPath: '/chapter/{slug}/',
  numberPattern: '/chapter-(\\d+)(?:\\.(\\d+))?',
  fullList: VISIBLE,
};

/** Single-series sites (readberserk.com and siblings), old and new design. */
const mangaCatalog: SeriesLayout = {
  id: 'mangacatalog',
  hosts: [
    'readberserk.com',
    'readblackclover.com',
    'thetowerofgod.com',
    'tokyoghoulre.com',
    'readonepiece.com',
    'readsnk.com',
    'readichithewitch.com',
    'readkagurabachimanga.com',
    'bluelockread.com',
    'readsakadays.com',
    'readsololeveling.org',
    'readkingdom.com',
    'readchainsawman.com',
    'readjujutsukaisen.com',
    'readopm.com',
    'read7deadlysins.com',
    'readbleachmanga.com',
    'readfairytail.com',
  ],
  title: 'section.series-overview h1, div.container > h1',
  cover: '.series-cover img, div.flex > img',
  rows: '#chapter-entries li[data-chapter-entry] > a, div.w-full > div.bg-bg-secondary > div.grid',
  link: '.col-span-4 > a',
  label: '.chapter-row-copy, .col-span-4 > a',
  fullList: VISIBLE,
};

/** Keyoapp, a hosted theme for scanlation groups. */
const keyoapp: SeriesLayout = {
  id: 'keyoapp',
  detect: ['#chapters > a[href]', '#chapters > div'],
  title: 'div.grid > h1',
  cover: 'img[alt$=" cover"], meta[property="og:image"]',
  rows: '#chapters > a, #chapters > div',
  label: '.text-sm',
  locked: 'img[alt~="Coin"]',
  skip: { selector: '.text-sm span', pattern: 'upcoming' },
  fullList: VISIBLE,
};

/** Sites built on the old Manganato and Manhwa18 markup. */
const rowContent: SeriesLayout = {
  id: 'row-content',
  detect: ['ul.row-content-chapter', 'h1.main-info-title', '.manga-detail .list-items'],
  title: 'h1.main-info-title, .post-title h1, .manga-detail .info h1, .panel-story-info h1',
  cover: 'img.img-cover, .summary_image img, .manga-detail .poster img, .info-image img',
  rows: 'ul.row-content-chapter li, ul.chapter-list li, .list-items li.item',
  label: '.chapter-name, .item a > span:first-child',
  fullList: VISIBLE,
};

/** Layouts of one site or family, tried before the shared themes. */
const SITE_LAYOUTS: readonly SeriesLayout[] = [
  weebCentral,
  mangapill,
  mangatown,
  mangahere,
  mangakatana,
  mangafreak,
  mangaDemon,
  tcbScans,
  manhwaz,
  manhuaTop,
  webtoons,
  mangaBox,
  zinManga,
  mangaFire,
  atsumaru,
  asuraScans,
  iken,
  mangaHub,
  mangaCatalog,
];

export const SERIES_LAYOUTS: readonly SeriesLayout[] = [...SITE_LAYOUTS, madara, mangaThemesia, keyoapp, rowContent];
