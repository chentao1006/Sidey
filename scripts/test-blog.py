#!/usr/bin/env python3
"""Blog regression checks: content length, reciprocal links, final localized store badges."""
from pathlib import Path
from html.parser import HTMLParser
import re
import runpy
import xml.etree.ElementTree as ET

ROOT=Path(__file__).resolve().parents[1]
generator=runpy.run_path(str(ROOT/'scripts/build-blog.py'))
for path,want in generator['updated_pages']():
    assert path.read_text()==want, path

class Tags(HTMLParser):
    def __init__(self,text):
        super().__init__()
        self.links=[]
        self.images=[]
        self.feed(text)
    def handle_starttag(self,tag,attrs):
        attrs=dict(attrs)
        if tag=='a': self.links.append(attrs)
        if tag=='img': self.images.append(attrs)
locs={n.text for n in ET.parse(ROOT/'sitemap.xml').iter('{http://www.sitemaps.org/schemas/sitemap/0.9}loc')}
for lang,other in [('en','zh-hans'),('zh-hans','en')]:
    index=(ROOT/'blog'/lang/'index.html').read_text()
    assert f'<h1>{("博客" if lang=="zh-hans" else "Blog")}</h1>' in index
    assert 'class="story-content story-list"' in index
    assert f'/blog/site.css?v={generator["CSS_VERSION"]}' in index
    assert 'class="language-globe"' in index
    assert f'href="/blog/{other}/"' in index
    homepage=(ROOT/lang/'index.html').read_text()
    badges=re.findall(generator['BADGE_PATTERN'],homepage)
    assert badges
    for slug in generator['SUMMARIES']:
        url=f'https://sidey.ct106.com/blog/{lang}/{slug}/'
        alternate=f'https://sidey.ct106.com/blog/{other}/{slug}/'
        article=(ROOT/'blog'/lang/slug/'index.html').read_text()
        publication=generator["PUBLICATION_DATES"][slug]
        assert index.count(f'<time class="story-date" datetime="{publication}">') == 1
        assert article.count(f'<time class="story-date" datetime="{publication}">') == 1
        assert '<main class="story-content story-article">' in article
        assert f'href="/blog/{other}/{slug}/"' in article
        assert url in locs and alternate in locs
        assert f'rel="canonical" href="{url}"' in article
        assert alternate in article
        assert index.count(f'href="/blog/{lang}/{slug}/"') == 1
        card=re.search(r'<section class="story-card"><time class="story-date" datetime="[^"]+">[^<]+</time><h2><a href="/blog/'+lang+'/'+slug+r'/">.*?</a></h2><p>(.*?)</p></section>',index,re.S)
        assert card and card[1]
        count = len(re.findall(r'[\u3400-\u9fff]',card[1])) if lang=='zh-hans' else len(re.findall(r"\b\w+(?:['’-]\w+)*\b",card[1]))
        assert count >= (200 if lang=='zh-hans' else 150)
        cta=re.findall(generator['CTA_PATTERN'],article,flags=re.S)
        assert len(cta)==1 and cta[0]+'</article>' in article
        assert set(re.findall(generator['BADGE_PATTERN'],cta[0])) == set(badges)
        assert 'github.com' not in cta[0]
        for img in Tags(cta[0]).images:
            assert (ROOT/img['src'].lstrip('/')).exists()
            assert int(img['width'])<=160 and int(img['height'])==40
            assert img['alt']
        assert re.search(r'<meta name="description" content="[^"]{20,185}">',article)
        print(f'{lang}/{slug}: {count} summary characters or words, final localized badge OK')
stylesheet=(ROOT/'blog/site.css').read_text()
assert re.search(r"\.story-download-links\s*\{[^}]*display:\s*flex;[^}]*flex-wrap:\s*wrap", stylesheet)
assert re.search(r'max-width:\s*100%', stylesheet)
print('PASS: blog pages, all summary lengths, article CTA, assets and metadata')
