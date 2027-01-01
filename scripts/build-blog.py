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
BADGE_PATTERN = r'<a class="appstore-link"[^>]*><img[^>]*></a>'
CTA_PATTERN = r'<section class="story-download" aria-labelledby="story-download-heading">.*?</section>'
OLD_BADGE_PATTERN = r'<a href="https://apps\.apple\.com/[^"]+"[^>]*><img[^>]+></a>'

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
        index_html = index.read_text()
        for article in articles:
            slug = article.parent.name
            summary = SUMMARIES[slug][lang]
            count = len(re.findall(r'[\u3400-\u9fff]', summary)) if lang == 'zh-hans' else len(re.findall(r"\b\w+(?:['’-]\w+)*\b", summary))
            assert count >= (200 if lang == 'zh-hans' else 150), (lang, slug, count)
            card = re.compile(r'(<section class="story-card"><h2><a href="/blog/' + re.escape(lang + '/' + slug) + r'/">.*?</a></h2><p>).*?(</p></section>)',re.S)
            index_html,matches = card.subn(lambda m:m[1]+html.escape(summary)+m[2],index_html)
            assert matches == 1, (lang,slug)
            original = article.read_text()
            text = re.sub(CTA_PATTERN,'',original,flags=re.S)
            def strip_old_badge(match):
                return re.sub(OLD_BADGE_PATTERN,'',match[0])
            text = re.sub(r'<div class="story-more">.*?</div>',strip_old_badge,text,flags=re.S)
            assert text.count('</article>') == 1
            text = text.replace('</article>',cta+'</article>',1)
            yield article,text
        yield index,index_html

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
