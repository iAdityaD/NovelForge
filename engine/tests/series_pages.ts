/**
 * Made-up comic home pages in the markup each site layout expects
 * (selectors and list addresses from open-source readers, no saved pages).
 * They prove a layout reads the markup it was written for; whether the live
 * site still looks like this is tracked in docs/SITE_RECIPES.md.
 */

export interface SeriesPage {
  readonly layout: string;
  readonly url: string;
  readonly html: string;
  /** Chapter numbers of the complete list, in the order expected. */
  readonly numbers: readonly number[];
  /** Address of the first chapter in the list. */
  readonly first: string;
  /** Replies to list requests by path and query. */
  readonly replies?: Readonly<Record<string, string>>;
}

const TITLE = 'Solo Hero';
/** Another comic's chapter on the page, which must never join the list. */
const other = (href: string): string => `<aside><a href="${href}">Other Comic Chapter 99</a></aside>`;
const each = (numbers: readonly number[], row: (n: number) => string): string => numbers.map(row).join('');
const apiChapters = (numbers: readonly number[]): object[] =>
  numbers.map((n) => ({ chapter_name: `Chapter ${n}`, chapter_slug: `chapter-${n}`.replace('.', '-'), chapter_num: n }));

const webtoonRow = (n: number): string =>
  `<li><a href="/en/action/solo-hero/ep-${n}/viewer?title_no=95&episode_no=${n}"><span class="subj"><span>Ep. ${n}</span></span><span class="date">May 1</span></a></li>`;
const webtoonPage = (rows: string): string =>
  `<meta property="og:image" content="/c.jpg"><h1 class="subj">${TITLE}</h1><ul id="_listUl">${rows}</ul>`;
const releaseRow = (n: number): string => `<a class="release-row" href="/webtoon/solo-hero/chapter-${n}"><strong>Chapter ${n}</strong><time>May 1</time></a>`;
const manhwazPage = (rows: string): string => `<section class="profile-manga"><h1>${TITLE}</h1></section>${rows}`;

export const SERIES_PAGES: readonly SeriesPage[] = [
  {
    layout: 'mangapill',
    url: 'https://mangapill.com/manga/2/solo-hero',
    html: `<h1>${TITLE}</h1><div id="chapters"><div>${each([3, 2, 1], (n) => `<a href="/chapters/2-${n}/solo-hero-chapter-${n}">Chapter ${n}</a>`)}</div></div>${other('/chapters/9-99/other-chapter-99')}`,
    numbers: [3, 2, 1],
    first: 'https://mangapill.com/chapters/2-3/solo-hero-chapter-3',
  },
  {
    layout: 'mangatown',
    url: 'https://www.mangatown.com/manga/solo_hero/',
    html: `<div class="article_content"><h1>${TITLE}</h1><ul class="chapter_list">${each([10.5, 10, 9], (n) => `<li><a href="/manga/solo_hero/c${String(n).padStart(3, '0')}/">Solo Hero ${n}</a><span class="time">May 1</span></li>`)}</ul></div>`,
    numbers: [10.5, 10, 9],
    first: 'https://www.mangatown.com/manga/solo_hero/c10.5/',
  },
  {
    layout: 'mangahere',
    url: 'https://www.mangahere.cc/manga/solo_hero/',
    html: `<span class="detail-info-right-title-font">${TITLE}</span><ul class="detail-main-list">${each([12, 11], (n) => `<li><a href="/manga/solo_hero/c0${n}/1.html"><div class="detail-main-list-main"><p class="title3">Ch.0${n}</p><p class="title2">May 1</p></div></a></li>`)}</ul>`,
    numbers: [12, 11],
    first: 'https://www.mangahere.cc/manga/solo_hero/c012/1.html',
  },
  {
    layout: 'mangakatana',
    url: 'https://mangakatana.com/manga/solo-hero.1',
    html: `<h1 class="heading">${TITLE}</h1><table>${each([2, 1], (n) => `<tr><td><div class="chapter"><a href="/manga/solo-hero.1/c${n}">Chapter ${n}</a></div></td><td class="update_time">May 1</td></tr>`)}</table>`,
    numbers: [2, 1],
    first: 'https://mangakatana.com/manga/solo-hero.1/c2',
  },
  {
    layout: 'mangafreak',
    url: 'https://ww3.mangafreak.me/Manga/Solo_Hero',
    html: `<div class="manga_series_data"><h5>${TITLE}</h5></div><div class="manga_series_list"><table><tr><th>Chapter</th></tr>${each([1, 2], (n) => `<tr><td>Chapter ${n} - Start</td><td>2026/05/01</td><td><a href="/Read1_Solo_Hero_${n}">Read</a></td></tr>`)}</table></div>`,
    numbers: [1, 2],
    first: 'https://ww3.mangafreak.me/Read1_Solo_Hero_1',
  },
  {
    layout: 'mangademon',
    url: 'https://demonicscans.org/manga/Solo-Hero',
    html: `<div id="manga-info-container"><h1 class="big-fat-titles">${TITLE}</h1></div><div id="chapters-list">${each([2, 1], (n) => `<a class="chplinks" href="/chaptered.php?manga=1&chapter=${n}">Chapter ${n}<span>2026-05-01</span></a>`)}</div>`,
    numbers: [2, 1],
    first: 'https://demonicscans.org/chaptered.php?manga=1&chapter=2',
  },
  {
    layout: 'tcbscans',
    url: 'https://tcbonepiecechapters.com/mangas/5/solo-hero',
    html: `<div class="order-1"><img src="/c.jpg"><h1>${TITLE}</h1></div><div class="grid">${each([2, 1], (n) => `<a href="/chapters/${70 + n}/solo-hero-chapter-${n}"><div class="font-bold">${TITLE} Chapter ${n}</div><div class="text-gray-500">Start</div></a>`)}</div>`,
    numbers: [2, 1],
    first: 'https://tcbonepiecechapters.com/chapters/72/solo-hero-chapter-2',
  },
  {
    layout: 'manhwaz',
    url: 'https://manhwaz.cc/webtoon/solo-hero',
    html: manhwazPage(each([5, 4], releaseRow)),
    replies: {
      '/webtoon/solo-hero?chapterPage=2': manhwazPage(each([3, 2], releaseRow)),
      '/webtoon/solo-hero?chapterPage=3': manhwazPage(releaseRow(1)),
      '/webtoon/solo-hero?chapterPage=4': manhwazPage(''),
    },
    numbers: [5, 4, 3, 2, 1],
    first: 'https://manhwaz.cc/webtoon/solo-hero/chapter-5',
  },
  {
    layout: 'manhuatop',
    url: 'https://manhuatop.org/manhua/solo-hero/',
    html: `<h1 id="manga-title">${TITLE}</h1><a href="/manhua/solo-hero/chapter-3/">Chapter 3</a>${other('/manhua/other/chapter-99/')}`,
    replies: {
      '/api/reader?resource=chapters&path=/manhua/solo-hero/%3Ftab%3Dchapters%26chapter_page%3D1': JSON.stringify({
        items: [
          { title: 'Chapter 3', path: '/manhua/solo-hero/chapter-3/' },
          { title: 'Chapter 2', path: null },
        ],
        total: 3,
      }),
      '/api/reader?resource=chapters&path=/manhua/solo-hero/%3Ftab%3Dchapters%26chapter_page%3D2': JSON.stringify({
        items: [{ title: 'Chapter 1', path: '/manhua/solo-hero/chapter-1/' }],
        total: 3,
      }),
      '/api/reader?resource=chapters&path=/manhua/solo-hero/%3Ftab%3Dchapters%26chapter_page%3D3': '{"items":[],"total":3}',
    },
    numbers: [3, 1],
    first: 'https://manhuatop.org/manhua/solo-hero/chapter-3/',
  },
  {
    layout: 'webtoons',
    url: 'https://www.webtoons.com/en/action/solo-hero/list?title_no=95',
    html: webtoonPage(each([4, 3], webtoonRow)),
    replies: {
      '/en/action/solo-hero/list?title_no=95&page=2': webtoonPage(each([2, 1], webtoonRow)),
      // Past the end the site shows the last page again.
      '/en/action/solo-hero/list?title_no=95&page=3': webtoonPage(each([2, 1], webtoonRow)),
    },
    numbers: [4, 3, 2, 1],
    first: 'https://www.webtoons.com/en/action/solo-hero/ep-4/viewer?title_no=95&episode_no=4',
  },
  {
    layout: 'mangabox',
    url: 'https://www.natomanga.com/manga/solo-hero',
    html: `<div class="manga-info-top"><h1>${TITLE}</h1></div>${other('/manga/other/chapter-99')}`,
    replies: {
      '/api/manga/solo-hero/chapters?limit=-1': JSON.stringify({ success: true, data: { chapters: apiChapters([3, 2.5, 1]) } }),
    },
    numbers: [3, 2.5, 1],
    first: 'https://www.natomanga.com/manga/solo-hero/chapter-3',
  },
  {
    layout: 'zinmanga',
    url: 'https://www.zinmanga.net/manga/solo-hero',
    html: `<div class="post-title"><h1>${TITLE}</h1></div><li class="wp-manga-chapter"><a href="/manga/solo-hero/chapter-3">Chapter 3</a></li>`,
    replies: {
      '/api/comics/solo-hero/chapters?per_page=100&order=desc&page=1': JSON.stringify({ data: { chapters: apiChapters([3, 2]), last_page: 2 } }),
      '/api/comics/solo-hero/chapters?per_page=100&order=desc&page=2': JSON.stringify({ data: { chapters: apiChapters([1]), last_page: 2 } }),
      '/api/comics/solo-hero/chapters?per_page=100&order=desc&page=3': JSON.stringify({ data: { chapters: [], last_page: 2 } }),
    },
    numbers: [3, 2, 1],
    first: 'https://www.zinmanga.net/manga/solo-hero/chapter-3',
  },
  {
    layout: 'mangafire',
    url: 'https://mangafire.to/title/solo-hero.x7k2',
    html: `<h1>${TITLE}</h1>`,
    replies: {
      '/api/v2/titles/x7k2/chapters?language=en&order=desc&page=1&limit=200': JSON.stringify({
        data: [
          { id: 'b2', number: 2, name: 'The Gate' },
          { id: 'a1', number: 1, name: null },
        ],
      }),
      '/api/v2/titles/x7k2/chapters?language=en&order=desc&page=2&limit=200': '{"data":[]}',
    },
    numbers: [2, 1],
    first: 'https://mangafire.to/title/solo-hero.x7k2/chapter/b2',
  },
  {
    layout: 'atsumaru',
    url: 'https://atsu.moe/manga/Ab3x',
    html: `<h1>${TITLE}</h1>`,
    replies: {
      '/api/manga/allChapters?mangaId=Ab3x': JSON.stringify({
        chapters: [
          { id: 'q9', number: 2, title: 'Chapter 2' },
          { id: 'q8', number: 1, title: 'Chapter 1' },
        ],
      }),
    },
    numbers: [2, 1],
    first: 'https://atsu.moe/read/Ab3x/q9',
  },
  {
    layout: 'asurascans',
    url: 'https://asurascans.com/comics/solo-hero-1a2b3c4d',
    html: `<h1>${TITLE}</h1>${each([2, 1], (n) => `<a href="/comics/solo-hero-1a2b3c4d/chapter/${n}">Chapter ${n}</a>`)}${other('/comics/other-1a2b3c4d/chapter/99')}`,
    numbers: [2, 1],
    first: 'https://asurascans.com/comics/solo-hero-1a2b3c4d/chapter/2',
  },
  {
    layout: 'iken',
    url: 'https://vortexscans.org/series/solo-hero',
    html: `<h1>${TITLE}</h1>${each([2, 1], (n) => `<a href="/series/solo-hero/chapter-${n}">Chapter ${n}</a>`)}${other('/series/other/chapter-99')}`,
    numbers: [2, 1],
    first: 'https://vortexscans.org/series/solo-hero/chapter-2',
  },
  {
    layout: 'mangahub',
    url: 'https://mangahub.io/manga/solo-hero',
    html: `<h1>${TITLE}</h1>${each([2, 1.5], (n) => `<a href="/chapter/solo-hero/chapter-${n}">#${n}</a>`)}${other('/chapter/other/chapter-99')}`,
    numbers: [2, 1.5],
    first: 'https://mangahub.io/chapter/solo-hero/chapter-2',
  },
  {
    layout: 'mangacatalog',
    url: 'https://readberserk.com/manga/solo-hero/',
    html: `<div class="container"><h1>${TITLE}</h1></div><div class="w-full"><div class="bg-bg-secondary">${each([2, 1], (n) => `<div class="grid"><div class="col-span-4"><a href="/chapter/solo-hero-chapter-${n}/">Chapter ${n}</a></div></div>`)}</div></div>`,
    numbers: [2, 1],
    first: 'https://readberserk.com/chapter/solo-hero-chapter-2/',
  },
  {
    layout: 'mangacatalog',
    url: 'https://ww9.readfairytail.com/series/solo-hero/',
    html: `<section class="series-overview"><h1>${TITLE}</h1></section><ul id="chapter-entries">${each([2, 1], (n) => `<li data-chapter-entry><a href="/chapters/solo-hero-chapter-${n}/"><span class="chapter-row-copy">Chapter ${n}</span><time>May 1</time></a></li>`)}</ul>`,
    numbers: [2, 1],
    first: 'https://ww9.readfairytail.com/chapters/solo-hero-chapter-2/',
  },
  {
    layout: 'keyoapp',
    url: 'https://keyo.test/series/solo-hero/',
    html: `<div class="grid"><h1>${TITLE}</h1></div><div id="chapters"><a href="/chapter/s-4/"><div class="text-sm"><span>Chapter 4</span><span>Upcoming</span></div></a>${each([3, 2], (n) => `<a href="/chapter/s-${n}/"><div class="text-sm">Chapter ${n}</div><div class="text-xs">May 1</div></a>`)}</div>`,
    numbers: [3, 2],
    first: 'https://keyo.test/chapter/s-3/',
  },
  {
    layout: 'row-content',
    url: 'https://rows.test/webtoon/solo-hero',
    html: `<div class="post-title"><h1>${TITLE}</h1></div><ul class="row-content-chapter">${each([2, 1], (n) => `<li><a class="chapter-name" href="/webtoon/solo-hero/chapter-${n}">Chapter ${n}</a><span class="chapter-time">May 1</span></li>`)}</ul>`,
    numbers: [2, 1],
    first: 'https://rows.test/webtoon/solo-hero/chapter-2',
  },
];
