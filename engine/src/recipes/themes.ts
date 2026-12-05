/**
 * Recipes for site themes that many sites share (ENGINE.md §7.1). The
 * selectors follow the themes' own markup, as also used by the community
 * readers listed in DECISIONS D29. Detection looks for marks only the
 * theme leaves, like its folder in stylesheet links.
 */

import type { Recipe } from './recipe';

/** Madara, the WordPress manga theme with the most sites. */
const madara: Recipe = {
  id: 'madara',
  detect: [
    'link[href*="/themes/madara"]',
    'script[src*="/themes/madara"]',
    'script#wp-manga-js-extra',
    'img.wp-manga-chapter-img',
    '#manga-chapters-holder',
    'li.wp-manga-chapter',
  ],
  chapter: {
    pages: '.reading-content',
    heading: '#chapter-heading',
    next: '.nav-next a, a.next_page',
    prev: '.nav-previous a, a.prev_page',
  },
  series: {
    chapters: '#manga-chapters-holder, .listing-chapters_wrap, ul.version-chap',
    name: '.post-title h1, .post-title h3, #manga-title > h1',
  },
};

/** MangaThemesia (also sold as "MangaReader" and "MangaStream" themes). */
const mangaThemesia: Recipe = {
  id: 'mangathemesia',
  detect: [
    'link[href*="/themes/mangareader"]',
    'script[src*="/themes/mangareader"]',
    'link[href*="/themes/mangastream"]',
    '.ts-breadcrumb',
    '#readerarea',
    '#chapterlist',
    '.eplister',
  ],
  chapter: {
    pages: '#readerarea',
    heading: '.headpost .entry-title',
    next: 'a.ch-next-btn',
    prev: 'a.ch-prev-btn',
  },
  series: {
    chapters: '#chapterlist, div.eplister, div.bxcl, div.cl',
    name: '.entry-title',
  },
};

export const THEME_RECIPES: readonly Recipe[] = [madara, mangaThemesia];
