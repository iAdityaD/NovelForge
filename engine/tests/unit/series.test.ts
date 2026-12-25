import { Window } from 'happy-dom';
import { describe, expect, it } from 'vitest';
import {
  findSeries,
  mergeChapters,
  pagedRequest,
  pagedWalkDone,
  planFullList,
  readFullListReply,
  seriesUrlFor,
  SERIES_LAYOUTS,
  type SeriesLayout,
} from '../../src/series';
import { pathPattern, readGenericSeries } from '../../src/series/generic';

function documentOf(html: string, url: string): Document {
  const window = new Window({ url });
  window.document.write(html);
  return window.document as unknown as Document;
}

const layout = (id: string): SeriesLayout => {
  const found = SERIES_LAYOUTS.find((candidate) => candidate.id === id);
  if (found === undefined) throw new Error(id);
  return found;
};

const madaraRow = (n: number, extra = ''): string =>
  `<li class="wp-manga-chapter ${extra}"><a href="https://scans.test/manga/solo-hero/chapter-${n}/">Chapter ${n}</a><span class="chapter-release-date">2 days ago</span></li>`;

const madaraSeries = (rows: string): string => `
  <link rel="stylesheet" href="/wp-content/themes/madara/style.css">
  <div class="post-title"><h1><span class="manga-title-badges hot">HOT</span> Solo Hero </h1></div>
  <div class="summary_image"><img data-src="/covers/solo.jpg" src="data:,"></div>
  <div id="manga-chapters-holder" data-id="4521">${rows}</div>
  <div class="sidebar">${[1, 2, 3].map((n) => `<a href="/manga/other-${n}/chapter-9/">Other ${n}</a>`).join('')}</div>`;

describe('series layouts', () => {
  it('reads a Madara home page: title without badges, cover, numbered rows, locked rows', () => {
    const url = 'https://scans.test/manga/solo-hero/';
    const document = documentOf(madaraSeries(madaraRow(12, 'premium') + madaraRow(11) + madaraRow(10.5)), url);
    const result = findSeries(document, url);
    expect(result?.layout?.id).toBe('madara');
    const listing = result?.listing;
    expect(listing?.title).toBe('Solo Hero');
    expect(listing?.cover).toBe('https://scans.test/covers/solo.jpg');
    expect(listing?.chapters.map((chapter) => chapter.number)).toEqual([12, 11, 10.5]);
    expect(listing?.chapters.map((chapter) => chapter.locked)).toEqual([true, false, false]);
    expect(listing?.chapters[0]?.label).toBe('Chapter 12');
    expect(listing?.partial).toBe(true);
  });

  it('plans Madara full-list requests on the same site, newest endpoint first', () => {
    const url = 'https://scans.test/manga/solo-hero/';
    const document = documentOf(madaraSeries(''), url);
    expect(findSeries(document, url)?.listing.chapters).toEqual([]);
    const plans = planFullList(layout('madara'), document, url);
    expect(plans).toEqual([
      { kind: 'request', request: { url: 'https://scans.test/manga/solo-hero/ajax/chapters/', method: 'POST' } },
      {
        kind: 'request',
        request: {
          url: 'https://scans.test/wp-admin/admin-ajax.php',
          method: 'POST',
          body: 'action=manga_get_chapters&manga=4521',
        },
      },
      { kind: 'visible' },
    ]);
  });

  it('parses a full-list reply and merges it after what the page showed', () => {
    const url = 'https://scans.test/manga/solo-hero/';
    const reply = documentOf(`<ul>${[12, 11, 10, 9, 8].map((n) => madaraRow(n)).join('')}</ul>`, url);
    const all = readFullListReply(reply, layout('madara'), url);
    expect(all).toHaveLength(5);
    const shown = all.slice(0, 2);
    expect(mergeChapters(shown, all).map((chapter) => chapter.number)).toEqual([12, 11, 10, 9, 8]);
  });

  it('does not take an image-heavy page without a chapter list for a home page', () => {
    const url = 'https://scans.test/';
    const covers = Array.from({ length: 30 }, (_, n) => `<a href="/manga/s${n}/"><img src="/c/${n}.jpg" width="600" height="900"></a>`);
    expect(findSeries(documentOf(`<h1>Latest</h1>${covers.join('')}`, url), url)).toBeNull();
  });

  it('reads MangaThemesia numbers from data-num and needs no request', () => {
    const url = 'https://themesia.test/manga/blade/';
    const rows = [30, 29, 28]
      .map((n) => `<li data-num="${n}"><a href="/blade-chapter-${n}/"><span class="chapternum">Chapter ${n}</span><span class="chapterdate">May 1</span></a></li>`)
      .join('');
    const document = documentOf(`<h1 class="entry-title">Blade</h1><div class="eplister" id="chapterlist"><ul>${rows}</ul></div>`, url);
    const result = findSeries(document, url);
    expect(result?.layout?.id).toBe('mangathemesia');
    expect(result?.listing.chapters.map((chapter) => [chapter.number, chapter.label])).toEqual([
      [30, 'Chapter 30'],
      [29, 'Chapter 29'],
      [28, 'Chapter 28'],
    ]);
    expect(result?.listing.partial).toBe(false);
    expect(planFullList(layout('mangathemesia'), document, url)).toEqual([{ kind: 'visible' }]);
  });

  it('keeps site layouts to their hosts and builds WeebCentral full-list addresses', () => {
    const html = `<section x-data><section></section><section><h1>Dandadan</h1></section></section>
      <div x-data><a href="/chapters/01J0A"><span class="grow"><span>Chapter 171</span></span></a></div>`;
    const url = 'https://weebcentral.com/series/01HZX/Dandadan';
    const result = findSeries(documentOf(html, url), url);
    expect(result?.layout?.id).toBe('weebcentral');
    expect(result?.listing.chapters[0]?.number).toBe(171);
    expect(planFullList(layout('weebcentral'), documentOf(html, url), url)).toEqual([
      { kind: 'request', request: { url: 'https://weebcentral.com/series/01HZX/full-chapter-list', method: 'GET' } },
    ]);
    const elsewhere = 'https://other.test/series/01HZX/Dandadan';
    expect(findSeries(documentOf(html, elsewhere), elsewhere)?.layout?.id).not.toBe('weebcentral');
  });
});

describe('series safety', () => {
  const base: SeriesLayout = { id: 't', detect: ['#list'], title: 'h1', rows: '#list a', fullList: [] };

  it('never plans a request to another origin', () => {
    const url = 'https://site.test/comic/x/';
    const document = documentOf('<h1>X</h1><div id="list"></div>', url);
    const evil: SeriesLayout = {
      ...base,
      fullList: [
        { kind: 'request', method: 'GET', path: '//evil.test/steal' },
        { kind: 'request', method: 'GET', path: 'https://evil.test/{path}' },
        { kind: 'request', method: 'GET', path: '{path}/all' },
      ],
    };
    expect(planFullList(evil, document, url)).toEqual([
      { kind: 'request', request: { url: 'https://site.test/comic/x/all', method: 'GET' } },
    ]);
  });

  it('drops ids that are not plain tokens, and bad patterns and params', () => {
    const url = 'https://site.test/comic/x/';
    const document = documentOf('<h1>X</h1><div id="list" data-id="1&action=delete"></div>', url);
    const odd: SeriesLayout = {
      ...base,
      numberPattern: '([',
      fullList: [
        { kind: 'request', method: 'POST', path: '/list', body: 'id={id}', idFrom: [{ selector: '#list', attribute: 'data-id' }] },
        { kind: 'request', method: 'GET', from: '([', path: '$1/all' },
        { kind: 'paged', param: 'page=1&x' },
      ],
    };
    expect(planFullList(odd, document, url)).toEqual([]);
  });

  it('ignores chapter links to other sites', () => {
    const url = 'https://site.test/comic/x/';
    const document = documentOf(
      '<h1>X</h1><div id="list"><a href="https://ads.test/chapter-1">Chapter 1</a><a href="/comic/x/chapter-2">Chapter 2</a></div>',
      url,
    );
    expect(findSeries(document, url, [base])?.listing.chapters.map((chapter) => chapter.url)).toEqual([
      'https://site.test/comic/x/chapter-2',
    ]);
  });
});

describe('generic chapter runs', () => {
  it('takes the longest numbered run, not a sidebar of other comics', () => {
    const url = 'https://comics.test/title/moon-knight';
    const own = [5, 4, 3, 2, 1].map((n) => `<a href="/title/moon-knight/ep-${n}">Episode ${n}</a>`).join('');
    const sidebar = ['a', 'b', 'c', 'd', 'e', 'f'].map((slug) => `<a href="/title/${slug}/ep-40">Episode 40</a>`).join('');
    const listing = readGenericSeries(documentOf(`<h1>Moon Knight</h1>${own}<aside>${sidebar}</aside>`, url), url);
    expect(listing?.chapters.map((chapter) => chapter.number)).toEqual([5, 4, 3, 2, 1]);
    expect(listing?.title).toBe('Moon Knight');
  });

  it('is not fooled by a chapter page that links its neighbours', () => {
    const url = 'https://comics.test/title/moon-knight/ep-3';
    const links = [1, 2, 4, 5].map((n) => `<a href="/title/moon-knight/ep-${n}">Episode ${n}</a>`).join('');
    expect(readGenericSeries(documentOf(`<h1>Episode 3</h1>${links}`, url), url)).toBeNull();
  });

  it('turns every number in a path into #', () => {
    expect(pathPattern('https://a.test/manga/x/chapter-10.5/')).toBe('a.test/manga/x/chapter-#');
    expect(pathPattern('https://a.test/manga/x/')).toBeNull();
  });
});

describe('series page from a chapter', () => {
  it('rewrites a Madara chapter path to its series', () => {
    const url = 'https://scans.test/manga/solo-hero/chapter-12/';
    const document = documentOf('<link href="/wp-content/themes/madara/x.css" rel="stylesheet"><p>x</p>', url);
    expect(seriesUrlFor(document, url, SERIES_LAYOUTS)).toBe('https://scans.test/manga/solo-hero/');
  });

  it('follows a MangaThemesia "all chapters" link, but never to another site', () => {
    const url = 'https://themesia.test/blade-chapter-30/';
    const own = documentOf('<div id="chapterlist"></div><div class="allc"><a href="/manga/blade/">Blade</a></div>', url);
    expect(seriesUrlFor(own, url, SERIES_LAYOUTS)).toBe('https://themesia.test/manga/blade/');
    const away = documentOf('<div id="chapterlist"></div><div class="allc"><a href="https://evil.test/manga/blade/">Blade</a></div>', url);
    expect(seriesUrlFor(away, url, SERIES_LAYOUTS)).toBeNull();
  });
});

describe('paged lists', () => {
  it('builds page addresses and stops when a page adds nothing', () => {
    expect(pagedRequest('https://a.test/manga/x?sort=asc#top', 'page', 3)).toEqual({
      url: 'https://a.test/manga/x?sort=asc&page=3',
      method: 'GET',
      page: 3,
    });
    expect(pagedWalkDone(2, 40, 40)).toBe(true);
    expect(pagedWalkDone(2, 40, 80)).toBe(false);
    expect(pagedWalkDone(100, 40, 80)).toBe(true);
  });
});
