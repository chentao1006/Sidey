#!/usr/bin/env python3
"""Refresh story summaries and article-download sections from the maintained content and homepage badge."""
import html
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
SUMMARIES = json.loads((ROOT / 'scripts/blog-summaries.json').read_text())
LOCALES = {
    'en': ('Try Sidey on your Mac', 'Download Sidey from the Mac App Store and try the workflow described above with a short passage of your own.'),
    'zh-hans': ('在 Mac 上体验旁白', '从 Mac App Store 下载旁白，选一段自己的文字，试试文章中的工作方式。'),
}
from blog_schema import PUBLICATION_DATES
from share_metadata import with_share_metadata
CSS_VERSION = '20270101-blog-v3'
BADGE_PATTERN = r'<a class="appstore-link"[^>]*><img[^>]*></a>'
CTA_PATTERN = r'<section class="story-download" aria-labelledby="story-download-heading">.*?</section>'
OLD_BADGE_PATTERN = r'<a href="https://apps\.apple\.com/[^"]+"[^>]*><img[^>]+></a>'

def publication_date(slug, lang):
    from datetime import date
    value = PUBLICATION_DATES[slug]
    d = date.fromisoformat(value)
    label = f'{d.year}年{d.month}月{d.day}日' if lang == 'zh-hans' else f'{d.strftime("%b")} {d.day}, {d.year}'
    return f'<time class="story-date" datetime="{value}">{label}</time>'

def layout(text, homepage, lang, slug=''):
    chinese = lang == 'zh-hans'
    other = 'zh-hans' if lang == 'en' else 'en'
    tail = f'{slug}/' if slug else ''
    base = f'/blog/{lang}/{tail}'
    alternate = f'/blog/{other}/{tail}'
    brand,home_label,guide_label,blog_label = ('旁白','首页','指南','博客') if chinese else ('Sidey','Home','Guides','Blog')
    raw_menu = re.search(r'<details class="locale-menu">.*?</details>',homepage,re.S)
    assert raw_menu
    # Use exactly the homepage globe artwork and language-picker styling; blog only offers its two real language versions.
    summary = re.search(r'<summary.*?</summary>',raw_menu[0],re.S)[0]
    menu = ('<details class="locale-menu">'+summary+'<div class="locale-options">'
        f'<a href="{base}" lang="{("zh-Hans" if chinese else "en")}" hreflang="{("zh-Hans" if chinese else "en")}" aria-current="page">{("中文" if chinese else "English")}</a>'
        f'<a href="{alternate}" lang="{("en" if chinese else "zh-Hans")}" hreflang="{("en" if chinese else "zh-Hans")}">{("English" if chinese else "中文")}</a>'
        '</div></details>')
    badges = list(dict.fromkeys(re.findall(BADGE_PATTERN, homepage)))
    nav = ('<header class="story-nav"><div class="story-shell">'
        f'<a class="story-brand" href="/{lang}/"><img src="/Resources/AppIcon.png" alt="" width="34" height="34">{brand}</a>'
        f'<nav class="story-links" aria-label="{("主导航" if chinese else "Main navigation")}">'
        f'<a href="/{lang}/">{home_label}</a><a href="/guides/{lang}/">{guide_label}</a>'
        f'<a aria-current="page" href="/blog/{lang}/">{blog_label}</a>'
        + ''.join(badges) + '</nav>'+menu+'</div></header>')
    text,count=re.subn(r'<header class="story-nav">.*?</header>',lambda _:nav,text,flags=re.S)
    assert count==1
    text=re.sub(r'<p class="story-language">.*?</p>\s*','',text,flags=re.S)
    text=re.sub(r'<main class="story-content(?: story-(?:list|article))?">',f'<main class="story-content story-{("article" if slug else "list")}">',text)
    text=re.sub(r'<link rel="stylesheet" href="/blog/site\.css(?:\?v=[^"]+)?">',f'<link rel="stylesheet" href="/blog/site.css?v={CSS_VERSION}">',text)
    text=re.sub(r'<p class="story-kicker">.*?</p>\s*','',text,flags=re.S)
    if slug:
        text=re.sub(r'<time class="story-date"[^>]*>.*?</time>\s*','',text,flags=re.S)
        text=text.replace('<article>', '<article>'+publication_date(slug,lang),1)
    else:
        text=re.sub(r'<h1>.*?</h1>',f'<h1>{blog_label}</h1>',text,count=1)
        text=re.sub(r'<title>.*?</title>',f'<title>{brand} - {blog_label}</title>',text,count=1)
    text=re.sub(r'>(?:Sidey|旁白) · (?:首页|Home)</a>',f'>{brand} · {home_label}</a>',text)
    return text

def updated_pages():
    for lang, (heading, guidance) in LOCALES.items():
        homepage = (ROOT / lang / 'index.html').read_text()
        badges = list(dict.fromkeys(re.findall(BADGE_PATTERN, homepage)))
        assert badges, f'Missing official homepage download badges: {lang}'
        cta = (
            '<section class="story-download" aria-labelledby="story-download-heading">'
            f'<h2 id="story-download-heading">{html.escape(heading)}</h2>'
            f'<p>{html.escape(guidance)}</p>'
            '<div class="story-download-links">'
            + ''.join(badges) + '</div></section>'
        )
        folder = ROOT / 'blog' / lang
        articles = sorted(folder.glob('*/index.html'))
        assert {p.parent.name for p in articles} == set(SUMMARIES), lang
        index = folder / 'index.html'
        index_html = layout(index.read_text(),homepage,lang)
        for article in articles:
            slug = article.parent.name
            summary = SUMMARIES[slug][lang]
            count = len(re.findall(r'[\u3400-\u9fff]', summary)) if lang == 'zh-hans' else len(re.findall(r"\b\w+(?:['’-]\w+)*\b", summary))
            assert count >= (200 if lang == 'zh-hans' else 150), (lang, slug, count)
            card = re.compile(r'(<section class="story-card">)(?:<time class="story-date"[^>]*>[^<]*</time>)?(<h2><a href="/blog/' + re.escape(lang + '/' + slug) + r'/">.*?</a></h2><p>).*?(</p></section>)',re.S)
            index_html,matches = card.subn(lambda m:m[1]+publication_date(slug,lang)+m[2]+html.escape(summary)+m[3],index_html)
            assert matches == 1, (lang,slug)
            original = layout(article.read_text(),homepage,lang,slug)
            text = re.sub(CTA_PATTERN,'',original,flags=re.S)
            def strip_old_badge(match):
                return re.sub(OLD_BADGE_PATTERN,'',match[0])
            text = re.sub(r'<div class="story-more">.*?</div>',strip_old_badge,text,flags=re.S)
            assert text.count('</article>') == 1
            text = text.replace('</article>',cta+'</article>',1)
            yield article,with_share_metadata(text, f"/blog/{lang}/{slug}/")
        yield index,with_share_metadata(index_html, f"/blog/{lang}/")

def main():
    check = '--check' in sys.argv
    count = 0
    for page,text in updated_pages():
        count += 1
        if check:
            assert page.read_text() == text, f'Out-of-date: {page.relative_to(ROOT)}'
        elif text != page.read_text():
            page.write_text(text)
    print(f'{count} story pages: localized long summaries and official homepage badges verified')

if __name__ == '__main__':
    main()
