/**
 * The built-in layout bank (ENGINE.md §6.2). Order matters: site-specific
 * layouts come before the shared themes they resemble, so a theme layout
 * never shadows them. Selectors and list addresses are facts about the
 * sites' markup, checked against what open-source readers and downloaders
 * use (DECISIONS D35); no code is copied.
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

export const SERIES_LAYOUTS: readonly SeriesLayout[] = [weebCentral, madara, mangaThemesia];
