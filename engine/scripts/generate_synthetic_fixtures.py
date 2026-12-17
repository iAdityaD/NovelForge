#!/usr/bin/env python3
"""Writes the synthetic engine fixtures (engine/fixtures/<name>/).

Each fixture is a small page that reproduces one real-world layout or
trap, plus expected.json. Images are never real comic pages: URLs point at
hosts that do not exist and tests serve placeholders.

Run from the repo root:  python3 engine/scripts/generate_synthetic_fixtures.py
Real-site fixtures are added by hand next to these and are not touched.
"""
import json
import pathlib
from html import escape

ROOT = pathlib.Path(__file__).resolve().parent.parent / "fixtures"
SITE = "https://mangasite.test"
CDN = "https://cdn.mangasite.test"


def page_urls(n, chapter=12, ext="jpg", start=1, prefix=None):
    base = prefix or f"{CDN}/manga/hero/ch-{chapter}"
    return [f"{base}/{i:03d}.{ext}" for i in range(start, start + n)]


def imgs(urls, w=800, h=1200, attr="src", extra=""):
    return "\n".join(
        f'<img {attr}="{u}" width="{w}" height="{h}" alt="" {extra}>' for u in urls
    )


def chrome_top(title="Hero Academy Chapter 12 - MangaSite"):
    return f"""<header class="site-header">
  <a href="/"><img src="{SITE}/static/logo.png" alt="logo" width="120" height="40"></a>
  <nav class="menu"><a href="/latest">Latest</a> <a href="/popular">Popular</a> <a href="/genres">Genres</a> <a href="/genres/romance">Romance</a></nav>
</header>"""


def chrome_bottom():
    avatars = "\n".join(
        f'<div class="comment"><img src="{SITE}/avatars/u{i}.png" width="40" height="40" alt="avatar"><p>Great chapter {i}!</p></div>'
        for i in range(1, 4)
    )
    return f"""<section id="comments" class="comments">{avatars}</section>
<footer class="site-footer"><p>© MangaSite</p><img src="{SITE}/static/badge.png" width="88" height="31" alt=""></footer>"""


def nav_links(chapter=12, series="hero"):
    return f"""<div class="chapter-nav">
  <a class="prev" href="{SITE}/manga/{series}/chapter-{chapter-1}">Previous Chapter</a>
  <a href="{SITE}/manga/{series}">All chapters</a>
  <a class="next" href="{SITE}/manga/{series}/chapter-{chapter+1}">Next Chapter</a>
</div>"""


def doc(title, body, head=""):
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>{escape(title)}</title>
{head}
</head>
<body>
{body}
</body>
</html>
"""


def standard(reader, chapter=12, title="Hero Academy Chapter 12 - MangaSite", head="", extra_after=""):
    body = f"""{chrome_top()}
<main>
<h1>Hero Academy Chapter {chapter}</h1>
{nav_links(chapter)}
{reader}
{nav_links(chapter)}
</main>
{extra_after}
{chrome_bottom()}"""
    return doc(title, body, head)


def nav_expect(chapter=12, series="hero"):
    return {
        "next": f"{SITE}/manga/{series}/chapter-{chapter+1}",
        "prev": f"{SITE}/manga/{series}/chapter-{chapter-1}",
        "chapterList": f"{SITE}/manga/{series}",
    }


def chapter_expect(pages, **more):
    expected = {
        "url": f"{SITE}/manga/hero/chapter-12",
        "kind": "chapter_images",
        "pages": pages,
        **nav_expect(),
        "titleName": "Hero Academy",
        "chapterLabel": "Chapter 12",
        "chapterNumber": 12,
    }
    expected.update(more)
    return expected


FIXTURES = {}


def fixture(name, description):
    def register(builder):
        FIXTURES[name] = (description, builder)
        return builder
    return register


@fixture("basic-vertical", "Plain vertical reader, numbered pages, header/footer noise.")
def _():
    pages = page_urls(8)
    return standard(f'<div id="reader">{imgs(pages)}</div>'), chapter_expect(pages)


@fixture("ads-between-pages", "AdSense, ad-host banner and ad-slot div between pages; everything after them is kept.")
def _():
    p = page_urls(9)
    reader = f"""<div id="reader">
{imgs(p[:3])}
<ins class="adsbygoogle" style="display:block"><img src="https://googleads.g.doubleclick.net/pagead/x.jpg" width="728" height="90"></ins>
{imgs(p[3:6])}
<div class="ad-slot"><img src="{SITE}/promo/banner-casino.jpg" width="300" height="250"></div>
{imgs(p[6:])}
<div class="banner"><img src="{SITE}/img/discord-invite.png" width="800" height="200"></div>
</div>"""
    return standard(reader), chapter_expect(p, mustDrop=[
        "https://googleads.g.doubleclick.net/pagead/x.jpg",
        f"{SITE}/promo/banner-casino.jpg",
        f"{SITE}/img/discord-invite.png",
    ])


@fixture("ad-same-width-as-pages", "An ad host image as wide as the pages, wrapped in a sponsor block.")
def _():
    p = page_urls(6)
    reader = f"""<div id="reader">{imgs(p[:2])}
<div class="sponsor-box"><img src="https://tpc.googlesyndication.com/simgad/123.jpg" width="800" height="1200"></div>
{imgs(p[2:])}</div>"""
    return standard(reader), chapter_expect(p, mustDrop=["https://tpc.googlesyndication.com/simgad/123.jpg"])


@fixture("iab-size-same-cdn", "A 300x250 image from the same CDN but another folder is dropped as an ad size.")
def _():
    p = page_urls(6)
    reader = f"""<div id="reader">{imgs(p[:3])}
<img src="{CDN}/creatives/rect-77.jpg" width="300" height="250" alt="">
{imgs(p[3:])}</div>"""
    return standard(reader), chapter_expect(p, mustDrop=[f"{CDN}/creatives/rect-77.jpg"])


@fixture("external-link-ad", "A page-sized image linking to another site is dropped; pages linking to the next chapter are kept.")
def _():
    p = page_urls(5)
    linked = "\n".join(
        f'<a href="{SITE}/manga/hero/chapter-13"><img src="{u}" width="800" height="1200" alt=""></a>' for u in p
    )
    reader = f"""<div id="reader">{linked}
<a href="https://casino.example/?ref=manga"><img src="{SITE}/uploads/spin-to-win.jpg" width="800" height="1000" alt=""></a>
</div>"""
    return standard(reader), chapter_expect(p, mustDrop=[f"{SITE}/uploads/spin-to-win.jpg"])


@fixture("lazy-data-src", "Lazy images with a placeholder src and the real URL in data-src.")
def _():
    p = page_urls(7)
    lazy = "\n".join(
        f'<img class="lazyload" src="data:image/gif;base64,R0lGODlhAQABAAAAACw=" data-src="{u}" width="800" height="1200" alt="">'
        for u in p
    )
    return standard(f'<div class="reading-content">{lazy}</div>'), chapter_expect(p)


@fixture("lazy-mixed-attributes", "data-original, data-lazy-src and data-srcset on the same page.")
def _():
    p = page_urls(6)
    tags = [
        f'<img src="{SITE}/img/loading.gif" data-original="{p[0]}" width="800" height="1200">',
        f'<img src="{SITE}/img/loading.gif" data-lazy-src="{p[1]}" width="800" height="1200">',
        f'<img data-srcset="{p[2]}?w=400 400w, {p[2]} 800w" width="800" height="1200">',
        f'<img src="{SITE}/img/loading.gif" data-original="{p[3]}" width="800" height="1200">',
        f'<img src="{p[4]}" width="800" height="1200">',
        f'<img src="{SITE}/img/spinner.svg" data-url="{p[5]}" width="800" height="1200">',
    ]
    return standard(f'<div id="chapter-images">{"".join(tags)}</div>'), chapter_expect(p)


@fixture("srcset-best-candidate", "srcset with several widths: the widest wins.")
def _():
    p = page_urls(5)
    tags = "\n".join(
        f'<img src="{u}?w=480" srcset="{u}?w=480 480w, {u} 1080w, {u}?w=720 720w" width="800" height="1200">' for u in p
    )
    return standard(f'<div id="reader">{tags}</div>'), chapter_expect(p)


@fixture("picture-element", "Pages inside <picture> with a WebP <source>.")
def _():
    p = page_urls(5, ext="webp")
    tags = "\n".join(
        f'<picture><source type="image/webp" srcset="{u}"><img width="800" height="1200" alt=""></picture>' for u in p
    )
    return standard(f'<div id="reader">{tags}</div>'), chapter_expect(p)


@fixture("pending-placeholders", "Only some pages have real URLs yet; the rest are counted as pending.")
def _():
    p = page_urls(4)
    pending = "\n".join(f'<img src="{SITE}/img/loading.gif" width="800" height="1200">' for _ in range(5))
    return standard(f'<div id="reader">{imgs(p)}{pending}</div>'), chapter_expect(p, pendingCount=5)


@fixture("filename-order-shuffled", "DOM order disagrees with a complete file-number sequence: file order wins.")
def _():
    p = page_urls(10)
    shuffled = [p[2], p[0], p[1], p[4], p[3], p[5], p[9], p[6], p[7], p[8]]
    return standard(f'<div id="reader">{imgs(shuffled)}</div>'), chapter_expect(p)


@fixture("data-page-order", "Explicit data-page numbers in reverse DOM order (RTL layout).")
def _():
    p = page_urls(6, prefix=f"{CDN}/hash")
    hashed = [f"{CDN}/hash/{h}.jpg" for h in ["f3a9", "0b12", "77cd", "a001", "9e4f", "c5d0"]]
    tags = "\n".join(
        f'<div class="page" data-page="{6 - i}"><img src="{u}" width="800" height="1200"></div>' for i, u in enumerate(hashed)
    )
    return standard(f'<div id="reader" dir="rtl">{tags}</div>'), chapter_expect(list(reversed(hashed)))


@fixture("alt-page-numbers", "alt='Page N' in DOM order and hashed file names: DOM order is kept.")
def _():
    hashed = [f"{CDN}/p/{h}.jpg" for h in ["zz9", "aa1", "mm5", "bb2", "kk4"]]
    tags = "\n".join(f'<img src="{u}" alt="Page {i + 1}" width="800" height="1200">' for i, u in enumerate(hashed))
    return standard(f'<div id="reader">{tags}</div>'), chapter_expect(hashed)


@fixture("nested-wrappers", "Each page wrapped in several divs and a figure.")
def _():
    p = page_urls(6)
    tags = "\n".join(
        f'<div class="page-wrap"><div class="page"><figure><img src="{u}" width="800" height="1200"></figure></div></div>' for u in p
    )
    return standard(f'<section id="reader"><div class="inner">{tags}</div></section>'), chapter_expect(p)


@fixture("split-containers", "Pages split across two sibling blocks; both halves are kept.")
def _():
    p = page_urls(8)
    reader = f'<div class="chapter"><div class="part">{imgs(p[:4])}</div><div class="part">{imgs(p[4:])}</div></div>'
    return standard(reader), chapter_expect(p)


@fixture("related-large-thumbnails", "A related-titles grid with big covers next to the reader.")
def _():
    p = page_urls(10)
    related = "\n".join(
        f'<a href="{SITE}/manga/other-{i}"><img src="{CDN}/covers/other-{i}.jpg" width="400" height="560"></a>' for i in range(6)
    )
    extra = f'<aside class="related"><h2>You may also like</h2>{related}</aside>'
    return standard(f'<div id="reader">{imgs(p)}</div>', extra_after=extra), chapter_expect(p)


@fixture("manhwa-long-strips", "Webtoon strips of the same width and very different heights.")
def _():
    p = page_urls(7)
    heights = [3000, 8000, 2400, 6500, 5000, 900, 4200]
    tags = "\n".join(f'<img src="{u}" width="720" height="{h}">' for u, h in zip(p, heights))
    return standard(f'<div class="viewer">{tags}</div>'), chapter_expect(p)


@fixture("credits-first-page", "A differently sized credits image from the same folder is kept (uncertain), not dropped.")
def _():
    p = page_urls(6)
    credits = f"{CDN}/manga/hero/ch-12/credits.jpg"
    reader = f'<div id="reader"><img src="{credits}" width="1000" height="500">{imgs(p)}</div>'
    return standard(reader), chapter_expect([credits] + p, uncertain=[credits])


@fixture("end-banner-same-site", "A same-site end-of-chapter banner after the pages is kept: never lose a page.")
def _():
    p = page_urls(5)
    banner = f"{SITE}/static/end-of-chapter.jpg"
    reader = f'<div id="reader">{imgs(p)}<img src="{banner}" width="780" height="300"></div>'
    return standard(reader), chapter_expect(p + [banner])


@fixture("background-image-pages", "Pages drawn as CSS background images on divs.")
def _():
    p = page_urls(5)
    tags = "\n".join(
        f'<div class="pg" style="background-image:url(\'{u}\');width:800px;height:1200px"></div>' for u in p
    )
    return standard(f'<div id="reader">{tags}</div>'), chapter_expect(p)


@fixture("canvas-reader", "Pages drawn on canvas: reported as unsupported, nothing extracted.")
def _():
    canvases = "\n".join('<canvas width="800" height="1200"></canvas>' for _ in range(6))
    return standard(f'<div id="viewer">{canvases}</div>'), chapter_expect([], unsupported="canvas")


@fixture("duplicate-images", "The same page twice and a resized copy: duplicates are removed.")
def _():
    p = page_urls(5)
    tags = imgs([p[0], p[1], p[1], p[2], p[3] + "?w=800", p[3], p[4]])
    expected = [p[0], p[1], p[2], p[3] + "?w=800", p[4]]
    return standard(f'<div id="reader">{tags}</div>'), chapter_expect(expected)


@fixture("spa-hashed-classes", "SPA reader with hashed CSS classes and no ids.")
def _():
    p = page_urls(6)
    tags = "\n".join(f'<div class="css-1x2y3z"><img class="sc-bdVaJa" src="{u}" width="800" height="1200"></div>' for u in p)
    body = f'<div id="root"><div class="css-9k8j7h"><div class="css-4f5g6h">{tags}</div></div></div>'
    return standard(body), chapter_expect(p)


@fixture("nav-rel-and-arrows", "Navigation only through <link rel> in head and arrow-only links.")
def _():
    p = page_urls(5)
    head = f'<link rel="next" href="{SITE}/manga/hero/chapter-13"><link rel="prev" href="{SITE}/manga/hero/chapter-11">'
    body = f"""{chrome_top()}<main><h1>Hero Academy Chapter 12</h1>
<div class="pager"><a href="{SITE}/manga/hero/chapter-11">‹</a> <a href="{SITE}/manga/hero">Back to manga</a> <a href="{SITE}/manga/hero/chapter-13">›</a></div>
<div id="reader">{imgs(p)}</div></main>{chrome_bottom()}"""
    return doc("Hero Academy Chapter 12 - MangaSite", body, head), chapter_expect(p)


@fixture("nav-multilingual", "Korean navigation words and a Japanese chapter label.")
def _():
    p = page_urls(5)
    body = f"""{chrome_top()}<main><h1>英雄学園 第12話</h1>
<div class="nav"><a href="{SITE}/manga/hero/chapter-11">이전화</a> <a href="{SITE}/manga/hero">목록</a> <a href="{SITE}/manga/hero/chapter-13">다음화</a></div>
<div id="reader">{imgs(p)}</div></main>"""
    return doc("英雄学園 第12話", body), chapter_expect(p, titleName="英雄学園", chapterLabel="第12話")


@fixture("nav-select-dropdown", "Only a chapter dropdown; next/prev come from its options by chapter number.")
def _():
    p = page_urls(5)
    options = "\n".join(
        f'<option value="{SITE}/manga/hero/chapter-{n}"{" selected" if n == 12 else ""}>Chapter {n}</option>'
        for n in range(15, 8, -1)
    )
    body = f"""{chrome_top()}<main><h1>Hero Academy</h1>
<select class="chapter-select">{options}</select>
<div id="reader">{imgs(p)}</div></main>"""
    expected = chapter_expect(p)
    del expected["chapterList"]
    return doc("Hero Academy - MangaSite", body), expected


@fixture("text-chapter", "A web novel chapter: classified as text, nothing extracted as images.")
def _():
    paragraphs = "\n".join(
        f"<p>Paragraph {i}. The rain had not stopped for three days, and Lin Wei was beginning to think the old sect master had lied about everything, the scrolls, the mountain, the promise.</p>"
        for i in range(1, 25)
    )
    body = f"""{chrome_top()}<main><h1>Sword Path Chapter 40</h1>
<div class="chapter-nav"><a href="{SITE}/novel/sword-path/chapter-39">Previous</a> <a href="{SITE}/novel/sword-path">Index</a> <a href="{SITE}/novel/sword-path/chapter-41">Next</a></div>
<div class="chapter-content">{paragraphs}</div></main>{chrome_bottom()}"""
    return doc("Sword Path Chapter 40 - NovelSite", body), {
        "url": f"{SITE}/novel/sword-path/chapter-40",
        "kind": "chapter_text",
        "minParagraphs": 20,
        "textNext": f"{SITE}/novel/sword-path/chapter-41",
        "textPrev": f"{SITE}/novel/sword-path/chapter-39",
    }


@fixture("title-details", "A series page with a cover and a long chapter list.")
def _():
    chapters = "\n".join(
        f'<li><a href="{SITE}/manga/hero/chapter-{n}">Chapter {n}</a> <span>2 days ago</span></li>' for n in range(40, 0, -1)
    )
    body = f"""{chrome_top()}<main><div class="info"><img src="{CDN}/covers/hero.jpg" width="300" height="420" alt="Hero Academy cover">
<h1>Hero Academy</h1><p>A boy with no powers enrolls in the academy for heroes.</p>
<div class="genres"><a href="/genres/action">Action</a>, <a href="/genres/school-life">School Life</a>, <a href="/genre/action">action</a> <a href="/tag/super-powers"># Super Powers</a> <a href="/genres">All genres</a></div></div>
<ul class="chapter-list">{chapters}</ul></main>{chrome_bottom()}"""
    return doc("Hero Academy - Read Manga Online - MangaSite", body), {
        "url": f"{SITE}/manga/hero",
        "kind": "title_details",
        "title": {
            "name": "Hero Academy",
            "coverUrl": f"{CDN}/covers/hero.jpg",
            "chapterCount": 40,
            "newestChapter": f"{SITE}/manga/hero/chapter-40",
            "tags": ["Action", "School Life", "Super Powers"],
        },
    }


@fixture(
    "title-details-sidebar",
    "A series page with relative chapter links, read-first/latest buttons that repeat chapters, "
    "a lazy cover, a sidebar of other series' covers and a link to another site.",
)
def _():
    chapters = "\n".join(
        f'<li class="wp-manga-chapter"><a href="/series/moon-river/ch-{n}/">Ch. {n} - The tide</a></li>' for n in range(12, 0, -1)
    )
    sidebar = "\n".join(
        f'<div class="popular"><a href="{SITE}/series/other-{i}/"><img src="{CDN}/covers/other-{i}.jpg" width="200" height="290" alt="Other {i}"></a></div>'
        for i in range(1, 6)
    )
    body = f"""{chrome_top()}<main><div class="summary_image"><img class="img-responsive" src="data:image/gif;base64,R0lGODlhAQABAAAAACw=" data-src="{CDN}/covers/moon-river.webp" width="193" height="278" alt="Moon River"></div>
<div class="post-title"><h1>Moon River</h1></div>
<div class="genres-content"><a href="/manga-genre/fantasy/" rel="tag">Fantasy</a>, <a href="/manga-genre/romance/" rel="tag">Romance</a></div>
<div class="buttons"><a href="/series/moon-river/ch-1/">Read first</a> <a href="/series/moon-river/ch-12/">Read last</a></div>
<a href="https://otherreader.test/series/moon-river/chapter-13">Chapter 13 on another site</a>
<ul class="main version-chap">{chapters}</ul>
<aside>{sidebar}</aside></main>{chrome_bottom()}"""
    return doc("Moon River - MangaSite", body), {
        "url": f"{SITE}/series/moon-river/",
        "kind": "title_details",
        "title": {
            "name": "Moon River",
            "coverUrl": f"{CDN}/covers/moon-river.webp",
            "chapterCount": 12,
            "newestChapter": f"{SITE}/series/moon-river/ch-12/",
            "tags": ["Fantasy", "Romance"],
        },
    }


@fixture(
    "title-details-paged",
    "A series page whose chapter list has pages (?page=N), with another list's pager in the sidebar.",
)
def _():
    chapters = "\n".join(
        f'<li><a href="{SITE}/manga/hero/chapter-{n}">Chapter {n}</a></li>' for n in range(40, 20, -1)
    )
    pager = (
        '<nav class="pagination"><span class="current">1</span> '
        f'<a href="{SITE}/manga/hero?page=2">2</a> <a href="{SITE}/manga/hero?page=3">3</a> '
        f'<a href="{SITE}/manga/hero?page=2">Next »</a></nav>'
    )
    sidebar = (
        '<aside><h3>Latest</h3><a href="/latest/title-1">Title 1</a> '
        f'<div class="pager"><a href="{SITE}/latest?page=2">2</a> <a href="{SITE}/latest?page=3">3</a></div></aside>'
    )
    body = f"""{chrome_top()}<main><div class="info"><img src="{CDN}/covers/hero.jpg" width="300" height="420" alt="Hero Academy cover">
<h1>Hero Academy</h1></div>
<ul class="chapter-list">{chapters}</ul>{pager}</main>{sidebar}{chrome_bottom()}"""
    return doc("Hero Academy - Read Manga Online - MangaSite", body), {
        "url": f"{SITE}/manga/hero",
        "kind": "title_details",
        "title": {
            "name": "Hero Academy",
            "coverUrl": f"{CDN}/covers/hero.jpg",
            "chapterCount": 20,
            "newestChapter": f"{SITE}/manga/hero/chapter-40",
            "listPages": [f"{SITE}/manga/hero?page=2", f"{SITE}/manga/hero?page=3"],
        },
    }


@fixture(
    "title-details-button-pager",
    "A series page whose chapter list pages load in place from numbered buttons (no page URLs), "
    "showing page 2 of 3, with some chapters uploaded twice and a ranking with numbered tabs in the sidebar.",
)
def _():
    pages = {
        1: [27, 26, 25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15],
        2: [14, 13, 12, 11, 11, 10, 10, 9, 9, 8, 8, 7, 7],
        3: [6, 5, 4, 3, 2, 1],
    }

    def items(n):
        rows = []
        seen = {}
        for number in pages[n]:
            seen[number] = seen.get(number, 0) + 1
            suffix = "" if seen[number] == 1 else "-v2"
            rows.append(
                f'<li class="item"><a href="{SITE}/read/hero/en/chapter-{number}{suffix}">'
                f'<span>Ch. {number}</span><span class="time">2 months ago</span></a></li>'
            )
        return "".join(rows)

    def pager(current):
        cells = []
        for n in (1, 2, 3):
            if n == current:
                cells.append(f'<li class="page-item active"><span class="page-link">{n}</span></li>')
            else:
                cells.append(f'<li class="page-item"><a class="page-link" href="#" data-page="{n}">{n}</a></li>')
        return "".join(cells)

    data = "{" + ",".join(f'{n}:{chr(39)}{items(n)}{chr(39)}' for n in pages) + "}"
    script = f"""<script>
(function () {{
  var pages = {data};
  var list = document.getElementById('chapters');
  var nav = document.getElementById('chapter-pager');
  function cell(n, current) {{
    return n === current
      ? '<li class="page-item active"><span class="page-link">' + n + '</span></li>'
      : '<li class="page-item"><a class="page-link" href="#" data-page="' + n + '">' + n + '</a></li>';
  }}
  nav.addEventListener('click', function (event) {{
    var target = event.target.closest('[data-page]');
    if (!target) return;
    event.preventDefault();
    var n = Number(target.getAttribute('data-page'));
    setTimeout(function () {{
      list.innerHTML = pages[n];
      nav.innerHTML = cell(1, n) + cell(2, n) + cell(3, n);
    }}, 150);
  }});
}})();
</script>"""
    sidebar = (
        '<aside class="sidebar"><h3>Ranking</h3><div class="tabs"><button>1</button><button>2</button>'
        '<button>3</button></div><a href="/manga/other">Other</a></aside>'
    )
    body = f"""{chrome_top()}<main><section class="info"><img src="{CDN}/covers/hero.jpg" width="300" height="420" alt="Hero Academy cover">
<h1>Hero Academy</h1></section>
<section class="chapter-section"><h2>Chapters</h2><ul id="chapters" class="list">{items(2)}</ul>
<nav><ul id="chapter-pager" class="pagination">{pager(2)}</ul></nav></section></main>{sidebar}{script}{chrome_bottom()}"""
    return doc("Hero Academy - Read Manga Online - MangaSite", body), {
        "url": f"{SITE}/manga/hero",
        "kind": "title_details",
        "title": {
            "name": "Hero Academy",
            "coverUrl": f"{CDN}/covers/hero.jpg",
            "chapterCount": 13,
            "newestChapter": f"{SITE}/read/hero/en/chapter-14",
            "pager": {"count": 3, "current": 2},
        },
    }


@fixture(
    "chapter-split-pages",
    "A chapter shown two images per page (?page=N), on page 2 of 5, with a page select, "
    "a 'Next page' link and next/previous chapter links.",
)
def _():
    p = page_urls(2, start=3)
    url = f"{SITE}/manga/hero/chapter-12"
    pager = " ".join(
        f'<a href="{url}?page={n}">{n}</a>' if n != 2 else '<span class="current">2</span>' for n in range(1, 6)
    )
    options = "".join(
        f'<option value="{url}?page={n}"{" selected" if n == 2 else ""}>{n}/5</option>' for n in range(1, 6)
    )
    body = f"""{chrome_top()}<main><h1>Hero Academy Chapter 12</h1>
{nav_links(12)}
<select class="page-select">{options}</select>
<div id="reader">{imgs(p)}</div>
<div class="pages">{pager} <a href="{url}?page=3">Next page</a></div>
</main>{chrome_bottom()}"""
    return doc("Hero Academy Chapter 12 - MangaSite", body), chapter_expect(
        p,
        url=f"{url}?page=2",
        parts=[f"{url}?page={n}" for n in range(1, 6)],
        partCurrent=2,
    )


@fixture("nav-buttons-only", "Next and previous chapter are script buttons with no links.")
def _():
    p = page_urls(5)
    body = f"""{chrome_top()}<main><h1>Hero Academy Chapter 12</h1>
<div class="reader-nav"><button type="button" class="btn btn-prev" aria-label="Previous chapter">‹</button>
<button type="button" class="btn btn-next">Next chapter</button></div>
<div id="reader">{imgs(p)}</div></main>"""
    expected = chapter_expect(p, nextClick=True, prevClick=True)
    for key in ("next", "prev", "chapterList"):
        del expected[key]
    return doc("Hero Academy Chapter 12 - MangaSite", body), expected


@fixture("listing", "A latest-updates grid of many titles with thumbnails.")
def _():
    cards = "\n".join(
        f'<div class="card"><a href="{SITE}/manga/title-{i}"><img src="{CDN}/covers/title-{i}.jpg" width="180" height="260"></a><h3><a href="{SITE}/manga/title-{i}">Title {i}</a></h3></div>'
        for i in range(1, 25)
    )
    body = f'{chrome_top()}<main><h1>Latest updates</h1><div class="grid">{cards}</div></main>{chrome_bottom()}'
    return doc("Latest updates - MangaSite", body), {"url": f"{SITE}/latest", "kind": "listing"}


@fixture("blog-article", "An ordinary article with two photos: classified as other.")
def _():
    body = f"""{chrome_top()}<main><article><h1>Our favourite anime of the season</h1>
<p>Short intro about the season.</p><img src="{SITE}/blog/photo1.jpg" width="800" height="450">
<p>Another short paragraph.</p><img src="{SITE}/blog/photo2.jpg" width="800" height="450"><p>The end.</p></article></main>{chrome_bottom()}"""
    return doc("Our favourite anime of the season - Blog", body), {"url": f"{SITE}/blog/favourite-anime", "kind": "other"}


@fixture("comments-with-images", "Readers post large images in comments under the chapter; they are not pages.")
def _():
    p = page_urls(6)
    comment_imgs = "\n".join(
        f'<div class="comment"><p>lol</p><img src="https://i.imgur.test/meme{i}.jpg" width="500" height="500"></div>' for i in range(3)
    )
    extra = f'<section class="comments-section">{comment_imgs}</section>'
    return standard(f'<div id="reader">{imgs(p)}</div>', extra_after=extra), chapter_expect(p)


@fixture("episode-url-no-nav-words", "Episode URL, next/prev only recognisable by URL numbers and classes.")
def _():
    p = page_urls(5)
    base = f"{SITE}/webtoon/hero/episode"
    body = f"""{chrome_top()}<main><h1>Hero Academy - Episode 12</h1>
<div class="episode-nav"><a class="btn-prev" href="{base}-11"><span class="icon"></span></a> <a class="btn-next" href="{base}-13"><span class="icon"></span></a></div>
<div id="reader">{imgs(p)}</div></main>"""
    expected = chapter_expect(p, url=f"{base}-12", next=f"{base}-13", prev=f"{base}-11", chapterLabel="Episode 12")
    del expected["chapterList"]
    return doc("Hero Academy - Episode 12", body), expected


@fixture("theme-wordpress-manga", "Common WordPress manga theme: page-break wrappers, lazy data-src with whitespace, Prev/Next buttons.")
def _():
    p = page_urls(7, prefix=f"{SITE}/wp-content/uploads/WP-manga/data/manga_5f1/ch12")
    tags = "\n".join(
        f'<div class="page-break no-gaps"><img id="image-{i}" data-src="\n\t\t\t{u} " src="{SITE}/wp-content/themes/x/images/dflazy.jpg" class="wp-manga-chapter-img lazyload" width="800" height="1200"></div>'
        for i, u in enumerate(p)
    )
    nav = f"""<div class="nav-links"><div class="nav-previous"><a href="{SITE}/manga/hero/chapter-11/" class="btn prev_page">Prev</a></div>
<div class="nav-next"><a href="{SITE}/manga/hero/chapter-13/" class="btn next_page">Next</a></div></div>"""
    body = f"""{chrome_top()}<div class="c-breadcrumb"><ol class="breadcrumb"><li><a href="{SITE}/">Home</a></li><li><a href="{SITE}/manga/hero/">Hero Academy</a></li><li class="active">Chapter 12</li></ol></div>
<div class="entry-header">{nav}</div>
<div class="reading-content">{tags}</div>
<div class="entry-footer">{nav}</div>{chrome_bottom()}"""
    expected = chapter_expect(p, url=f"{SITE}/manga/hero/chapter-12/", next=f"{SITE}/manga/hero/chapter-13/", prev=f"{SITE}/manga/hero/chapter-11/")
    del expected["chapterList"]
    return doc("Hero Academy - Chapter 12 - MangaSite", body), expected


@fixture("theme-reader-area", "Common reader theme: images inside paragraphs in #readerarea, chapter select, rel prev/next buttons.")
def _():
    p = page_urls(6, prefix=f"{CDN}/uploads/2026/12")
    tags = "".join(f'<p><img src="{u}" width="800" height="1200" class="ts-main-image"></p>' for u in p)
    options = "".join(f'<option value="{SITE}/hero-academy-chapter-{n}/"{" selected" if n == 12 else ""}>Chapter {n}</option>' for n in range(14, 9, -1))
    body = f"""{chrome_top()}<div class="headpost"><h1 class="entry-title">Hero Academy Chapter 12</h1></div>
<div class="chnav"><select id="chapter" name="chapter">{options}</select>
<a class="ch-prev-btn" rel="prev" href="{SITE}/hero-academy-chapter-11/">Prev</a> <a class="ch-next-btn" rel="next" href="{SITE}/hero-academy-chapter-13/">Next</a></div>
<div id="readerarea">{tags}</div>{chrome_bottom()}"""
    expected = chapter_expect(p, url=f"{SITE}/hero-academy-chapter-12/", next=f"{SITE}/hero-academy-chapter-13/", prev=f"{SITE}/hero-academy-chapter-11/")
    del expected["chapterList"]
    return doc("Hero Academy Chapter 12 - MangaSite", body), expected


@fixture("theme-webtoon-viewer", "Webtoon-style viewer: query-string episode URLs, data-url strips, Previous/Next Episode links.")
def _():
    p = [f"{CDN}/20261201_12/{i}_IMAG01_{i}.jpg?type=q90" for i in range(1, 8)]
    tags = "\n".join(f'<img src="{SITE}/static/bg_transparency.png" data-url="{u}" class="_images" width="800" height="1280" alt="image">' for u in p)
    base = f"{SITE}/en/action/hero/viewer?title_no=99&episode_no="
    body = f"""{chrome_top()}<div class="subj_info"><a href="{SITE}/en/action/hero/list?title_no=99" class="subj">Hero Academy</a><h1 class="subj_episode">Ep. 12 - The Test</h1></div>
<div class="paginate"><a href="{base}11" class="pg_prev"><span>Previous Episode</span></a><a href="{SITE}/en/action/hero/list?title_no=99">Episode list</a><a href="{base}13" class="pg_next"><span>Next Episode</span></a></div>
<div class="viewer_img" id="_imageList">{tags}</div>{chrome_bottom()}"""
    expected = chapter_expect(p, url=f"{base}12", next=f"{base}13", prev=f"{base}11", chapterList=f"{SITE}/en/action/hero/list?title_no=99", chapterLabel="Episode 12", titleName="Hero Academy")
    return doc("Ep. 12 - The Test | Hero Academy", body), expected


@fixture(
    "home-latest-chapters",
    "A site home: cards of many series, each with its latest chapter link (a few chapter links per series, "
    "not one series' list). Real-site case: a novel site's home taken for a series page.",
)
def _():
    cards = "\n".join(
        f'<div class="card"><a href="{SITE}/series-{i}.html"><img src="{CDN}/covers/series-{i}.jpg" width="200" height="280"></a>'
        f'<h3><a href="{SITE}/series-{i}.html">Series {i}</a></h3>'
        f'<a href="{SITE}/series-{i}/chapter-{100 + i}.html">Chapter {100 + i}</a> '
        f'<a href="{SITE}/series-{i}/chapter-{99 + i}.html">Chapter {99 + i}</a></div>'
        for i in range(1, 13)
    )
    body = f"""{chrome_top()}<main><h2>Latest updates</h2><div class="grid">{cards}</div></main>{chrome_bottom()}"""
    return doc("Read free novels online - MangaSite", body), {"url": f"{SITE}/", "kind": "listing"}


@fixture(
    "title-details-novel-summary",
    "A novel's series page: a long summary, a 'Read first' link and its chapter list with short labels "
    "(C40 - Title). Real-site case: taken for a novel chapter because of the summary.",
)
def _():
    summary = "".join(
        f"<p>{'The hero wakes in a world where time folds back on itself, and every ending is a new start. ' * 2}</p>"
        for _ in range(9)
    )
    chapters = "\n".join(
        f'<li><a href="{SITE}/lord-of-time/chapter-{n}.html">C{n} - The Turn {n}</a></li>' for n in range(40, 0, -1)
    )
    body = f"""{chrome_top()}<main><div class="info"><img src="{CDN}/covers/lord.jpg" width="300" height="420" alt="Lord of Time">
<h1>Lord of Time</h1><a class="btn" href="{SITE}/lord-of-time/chapter-1.html">Read first</a></div>
<div class="desc">{summary}</div><h2>Latest chapters</h2><ul class="list-chapter">{chapters}</ul></main>{chrome_bottom()}"""
    return doc("Lord of Time - Read Novel Online - MangaSite", body), {
        "url": f"{SITE}/lord-of-time.html",
        "kind": "title_details",
        "title": {
            "name": "Lord of Time",
            "coverUrl": f"{CDN}/covers/lord.jpg",
            "chapterCount": 40,
            "newestChapter": f"{SITE}/lord-of-time/chapter-40.html",
        },
    }


@fixture(
    "title-details-recommendation-cards",
    "A series page whose chapter list sits next to recommendation cards that say 'Chapter 174' but link to "
    "another series' own page. Real-site case (MangaFire): those cards were listed as chapters.",
)
def _():
    chapters = "\n".join(
        f'<li><a href="{SITE}/title/ro8-hero/chapter/{n:04d}x">Chapter {n}</a></li>' for n in range(20, 0, -1)
    )
    cards = "\n".join(
        f'<div class="card"><a href="{SITE}/title/k{i}-other-{i}"><img src="{CDN}/covers/o{i}.jpg" width="160" height="230" alt="Other {i}">'
        f'<span>Other {i}</span><span>Chapter {170 + i}</span></a></div>'
        for i in range(1, 7)
    )
    body = f"""{chrome_top()}<main><div class="info"><img src="{CDN}/covers/hero.jpg" width="300" height="420" alt="Hero">
<h1>Hero</h1></div><ul class="chapter-list">{chapters}</ul><section class="recommend">{cards}</section></main>{chrome_bottom()}"""
    return doc("Hero - MangaSite", body), {
        "url": f"{SITE}/title/ro8-hero",
        "kind": "title_details",
        "title": {
            "name": "Hero",
            "coverUrl": f"{CDN}/covers/hero.jpg",
            "chapterCount": 20,
            "newestChapter": f"{SITE}/title/ro8-hero/chapter/0020x",
        },
    }


@fixture(
    "nav-icon-buttons-aria",
    "Next / previous chapter as icon-only buttons named by aria-label, plus an end-of-chapter panel with "
    "'Previous Ch. 156' / 'Next Ch. 158' buttons. No links. Real-site case (MangaFire).",
)
def _():
    p = page_urls(6)
    svg = '<svg viewBox="0 0 24 24"><path d="M9 6l6 6-6 6"/></svg>'
    body = f"""{chrome_top()}<div class="reader-header"><button type="button" class="control control--icon" aria-label="Previous chapter (11)">{svg}</button>
<span>Chapter 12</span><button type="button" class="control control--icon" aria-label="Next chapter (13)">{svg}</button></div>
<div class="reader-strip">{imgs(p)}</div>
<section class="reader-end"><h2>End of Ch. 12</h2><div class="reader-end__nav">
<button type="button" class="reader-end__button">{svg}<span><span>Previous</span><span>Ch. 11</span></span></button>
<button type="button" class="reader-end__button reader-end__button--next">{svg}<span><span>Next</span><span>Ch. 13</span></span></button></div></section>{chrome_bottom()}"""
    expected = chapter_expect(p, nextClick=True, prevClick=True)
    for key in ("next", "prev", "chapterList"):
        del expected[key]
    return doc("Hero Academy Chapter 12 - MangaSite", body), expected


@fixture(
    "title-details-seo-title",
    "A series page whose og:title and <title> are a search-engine line ('Read Hero Manga Online for Free') "
    "and whose h1 holds the name plus a 'Hot' label and alternative names. Real-site case (MangaHub).",
)
def _():
    chapters = "\n".join(
        f'<li><a href="{SITE}/chapter/hero_77/chapter-{n}"><span>#{n}</span> <span>The fight</span></a></li>' for n in range(12, 0, -1)
    )
    body = f"""{chrome_top()}<main><img src="{CDN}/covers/hero.jpg" width="300" height="420" alt="Hero">
<h1 class="_3xnDj">Hero<a href="{SITE}/popular" class="label">Hot</a><small>ヒーロー; Héroe; Held</small></h1>
<ul class="list-group">{chapters}</ul></main>{chrome_bottom()}"""
    head = '<meta property="og:title" content="Read Hero Manga Online for Free">'
    return doc("Read Hero Manga Online for Free", body, head), {
        "url": f"{SITE}/manga/hero_77",
        "kind": "title_details",
        "title": {
            "name": "Hero",
            "coverUrl": f"{CDN}/covers/hero.jpg",
            "chapterCount": 12,
            "newestChapter": f"{SITE}/chapter/hero_77/chapter-12",
        },
    }


MADARA_HEAD = f'<link rel="stylesheet" href="{SITE}/wp-content/themes/madara/style.css">'
THEMESIA_HEAD = f'<link rel="stylesheet" href="{SITE}/wp-content/themes/mangareader/style.css">'


def latest_sidebar(count, path="manga"):
    """A "Popular" block: other series, each with its latest chapter link."""
    return "\n".join(
        f'<div class="popular-item"><a href="{SITE}/{path}/series-{i}/"><img src="{CDN}/covers/s{i}.jpg" width="75" height="106" alt="Series {i}"></a>'
        f'<h5><a href="{SITE}/{path}/series-{i}/">Series {i}</a></h5>'
        f'<span class="chapter"><a href="{SITE}/{path}/series-{i}/chapter-{100 + i}/">Chapter {100 + i}</a></span></div>'
        for i in range(1, count + 1)
    )


@fixture(
    "recipe-madara-new-series",
    "Madara theme series page with only 3 chapters next to a 'Popular' sidebar of 12 other series' latest "
    "chapters; the page title is an SEO line. The theme recipe reads the series' own list and name.",
)
def _():
    chapters = "\n".join(
        f'<li class="wp-manga-chapter"><a href="{SITE}/manga/moon-river/chapter-{n}/">Chapter {n}</a> <span class="chapter-release-date">2 days ago</span></li>'
        for n in range(3, 0, -1)
    )
    body = f"""{chrome_top()}<div class="profile-manga"><div class="post-title"><h1>Moon River</h1></div>
<div class="summary_image"><img src="{CDN}/covers/moon-river.webp" width="193" height="278" alt="Moon River"></div></div>
<div id="manga-chapters-holder" data-id="77"><div class="listing-chapters_wrap"><ul class="main version-chap">{chapters}</ul></div></div>
<div class="c-sidebar"><h4>Popular</h4>{latest_sidebar(12)}</div>{chrome_bottom()}"""
    return doc("Read Moon River Manga Online for Free - MangaSite", body, MADARA_HEAD), {
        "url": f"{SITE}/manga/moon-river/",
        "kind": "title_details",
        "title": {
            "name": "Moon River",
            "coverUrl": f"{CDN}/covers/moon-river.webp",
            "chapterCount": 3,
            "newestChapter": f"{SITE}/manga/moon-river/chapter-3/",
        },
    }


@fixture(
    "recipe-themesia-new-series",
    "MangaThemesia theme series page with 2 chapters and a 'Popular Today' grid of 10 other series' latest "
    "chapters. The theme recipe reads #chapterlist and the series name.",
)
def _():
    chapters = "\n".join(
        f'<li data-num="{n}"><div class="chbox"><div class="eph-num"><a href="{SITE}/lord-of-time-chapter-{n}/">'
        f'<span class="chapternum">Chapter {n}</span><span class="chapterdate">December 4, 2026</span></a></div></div></li>'
        for n in range(2, 0, -1)
    )
    popular = "\n".join(
        f'<div class="bsx"><a href="{SITE}/manga/series-{i}/"><img src="{CDN}/covers/s{i}.jpg" width="150" height="210" alt="Series {i}"></a>'
        f'<div class="adds"><a href="{SITE}/series-{i}-chapter-{200 + i}/"><div class="epxs">Chapter {200 + i}</div></a></div></div>'
        for i in range(1, 11)
    )
    body = f"""{chrome_top()}<div class="ts-breadcrumb"><ol><li><a href="{SITE}/"><span>Home</span></a></li><li><span>Lord of Time</span></li></ol></div>
<div class="bigcontent"><div class="thumb"><img src="{CDN}/covers/lord.jpg" width="200" height="285" alt="Lord of Time"></div>
<h1 class="entry-title">Lord of Time</h1></div>
<div class="bxcl epcheck"><div class="eplister" id="chapterlist"><ul class="clstyle">{chapters}</ul></div></div>
<div class="listupd"><h2>Popular Today</h2>{popular}</div>{chrome_bottom()}"""
    return doc("Lord of Time - MangaSite", body, THEMESIA_HEAD), {
        "url": f"{SITE}/manga/lord-of-time/",
        "kind": "title_details",
        "title": {
            "name": "Lord of Time",
            "coverUrl": f"{CDN}/covers/lord.jpg",
            "chapterCount": 2,
            "newestChapter": f"{SITE}/lord-of-time-chapter-2/",
        },
    }


@fixture(
    "recipe-madara-one-strip",
    "Madara theme chapter that is one long strip, next to a 'Related' grid of 6 big covers. "
    "The theme recipe reads .reading-content, #chapter-heading and the theme's Prev/Next buttons.",
)
def _():
    strip = f"{SITE}/wp-content/uploads/WP-manga/data/manga_77/ch5/01.jpg"
    related = "\n".join(
        f'<div class="related-reading-wrap"><a href="{SITE}/manga/series-{i}/"><img src="{CDN}/covers/s{i}.jpg" width="400" height="560" alt="Series {i}"></a></div>'
        for i in range(1, 7)
    )
    nav = f"""<div class="nav-links"><div class="nav-previous"><a href="{SITE}/manga/moon-river/chapter-4/" class="btn prev_page">Prev</a></div>
<div class="nav-next"><a href="{SITE}/manga/moon-river/chapter-6/" class="btn next_page">Next</a></div></div>"""
    body = f"""{chrome_top()}<h1 id="chapter-heading">Moon River - Chapter 5</h1>{nav}
<div class="reading-content"><div class="page-break no-gaps"><img id="image-0" src="{strip}" class="wp-manga-chapter-img" width="800" height="9000"></div></div>
{nav}<div class="related-manga">{related}</div>{chrome_bottom()}"""
    return doc("Moon River - Chapter 5 - MangaSite", body, MADARA_HEAD), {
        "url": f"{SITE}/manga/moon-river/chapter-5/",
        "kind": "chapter_images",
        "pages": [strip],
        "next": f"{SITE}/manga/moon-river/chapter-6/",
        "prev": f"{SITE}/manga/moon-river/chapter-4/",
        "chapterLabel": "Chapter 5",
        "chapterNumber": 5,
    }


@fixture(
    "recipe-themesia-last-chapter",
    "MangaThemesia theme chapter that is the newest: the Next button stays, pointing at '#/next/' and marked "
    "disabled. It must not be taken as a next chapter.",
)
def _():
    p = page_urls(5, prefix=f"{CDN}/uploads/2026/12/lord-2")
    tags = "".join(f'<img src="{u}" width="800" height="1200" class="ts-main-image">' for u in p)
    body = f"""{chrome_top()}<div class="headpost"><h1 class="entry-title">Lord of Time Chapter 2</h1></div>
<div class="nextprev"><a class="ch-prev-btn" rel="prev" href="{SITE}/lord-of-time-chapter-1/">Prev</a> <a class="ch-next-btn disabled" rel="next" href="#/next/">Next</a></div>
<div id="readerarea">{tags}</div>
<div class="nextprev"><a class="ch-prev-btn" rel="prev" href="{SITE}/lord-of-time-chapter-1/">Prev</a> <a class="ch-next-btn disabled" rel="next" href="#/next/">Next</a></div>{chrome_bottom()}"""
    return doc("Lord of Time Chapter 2 - MangaSite", body, THEMESIA_HEAD), {
        "url": f"{SITE}/lord-of-time-chapter-2/",
        "kind": "chapter_images",
        "pages": p,
        "prev": f"{SITE}/lord-of-time-chapter-1/",
        "next": None,
        "chapterLabel": "Chapter 2",
        "chapterNumber": 2,
    }


def main():
    for name, (description, builder) in FIXTURES.items():
        html, expected = builder()
        expected = {"description": description, **expected}
        folder = ROOT / name
        folder.mkdir(parents=True, exist_ok=True)
        (folder / "page.html").write_text(html, encoding="utf-8")
        (folder / "expected.json").write_text(json.dumps(expected, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"wrote {len(FIXTURES)} fixtures to {ROOT}")


if __name__ == "__main__":
    main()
