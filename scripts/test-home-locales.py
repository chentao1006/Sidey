#!/usr/bin/env python3
"""Verify the generated static homepages without JavaScript or a network."""
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit
import hashlib
import json
import re
import runpy
import subprocess
import xml.etree.ElementTree as ET
ROOT = Path(__file__).resolve().parent.parent
HOST = 'https://sidey.ct106.com'
STORE = runpy.run_path(str(ROOT/'scripts/localize-store-badges.py'))
ROUTES = {'en':'/', 'zh-Hans':'/zh-hans/', 'de':'/de/', 'fr':'/fr/', 'es':'/es/', 'it':'/it/', 'ja':'/ja/', 'ko':'/ko/'}
class Page(HTMLParser):
    def __init__(self, text):
        super().__init__()
        self.tags = []
        self.feed(text)
    def handle_starttag(self, tag, attrs):
        self.tags.append((tag, dict(attrs)))
    def attrs(self, tag):
        return [attrs for name, attrs in self.tags if name==tag]
paths = [ROOT/'index.html', ROOT/'en/index.html', *(ROOT / path.lstrip('/') / 'index.html' for path in list(ROUTES.values())[1:])]
for p in paths:
    text=p.read_text()
    page=Page(text)
    code=page.attrs('html')[0]['lang']
    assert code in ROUTES, p
    assert len(page.attrs('h1'))==1, p
    assert [x['href'] for x in page.attrs('link') if x.get('rel')=='canonical']==[HOST+ROUTES[code]], p
    links = {x['hreflang']:x['href'] for x in page.attrs('link') if x.get('rel')=='alternate'}
    assert links=={**{k:HOST+v for k,v in ROUTES.items()},'x-default':HOST+'/'}, p
    for tag,key in [('a','href'),('img','src'),('link','href')]:
        for a in page.attrs(tag):
            dest=urlsplit(a.get(key,'')).path
            if a.get(key,'').startswith('/'):
                target=ROOT/dest.lstrip('/')
                assert target.exists(),(p,target)
    download_buttons=[a for a in page.attrs('a') if 'appstore-link' in a.get('class','').split()]
    assert len([a for a in page.attrs('img') if a.get('src')==STORE['art']('zh' if code=='zh-Hans' else code)[0]])==2,p
    assert len(download_buttons)==2 and all(a.get('href')=='https://apps.apple.com/app/sidey/id6760834274' for a in download_buttons),p
    assert not any('github.com/chentao1006/sidey' in a.get('href','').lower() for a in page.attrs('a')),p
    assert not any(value in text for value in ('Mac App Store (paid)', 'Mac App Store（付费）', 'Free direct download', '免费下载', 'The direct-download edition', '官网下载版')),p
    assert 'carouselTrack' not in text and 'const translations =' not in text
    assert len([a for a in page.attrs('img') if '/assets/site/' in a.get('src','')])==4
    assert len([a for a in page.attrs('a') if 'data-home-locale' in a])==8
    menu=re.search(r'<details class="locale-menu">(.*?)</details>',text,re.S)[1]
    summary=re.search(r'<summary[^>]*>(.*?)</summary>',menu,re.S)[1]
    assert 'class="language-globe"' in summary and '▾' not in summary and '▼' not in summary,p
    assert '/assets/website-language.js?v=20261231-manual-v2' in text,p
    js=(ROOT/'assets/website-language.js').read_text()
    assert 'dismissLanguageMenu' in js and 'pointerdown' in js and 'Escape' in js and 'sidey-language-manual-v2' in js,p
    data=json.loads(re.search(r'<script type="application/ld\+json">(.*?)</script>',text,re.S)[1])
    assert data['url']==HOST+ROUTES[code] and data['inLanguage']==code and data['@type']=='SoftwareApplication'
    assert 'offers' not in data
    hero=text.split('<section class="hero">',1)[1].split('</section>',1)[0]
    faq=text.split('<section class="faq"',1)[1].split('</section>',1)[0]
    assert 'macOS 13' not in hero and 'macOS 13' in faq,p
    assert data['operatingSystem']=='macOS 13 or later',p
urls=[n.text for n in ET.parse(ROOT/'sitemap.xml').findall('.//{*}loc')]
assert len(urls)==len(set(urls))
assert all(HOST+path in urls for path in ROUTES.values())
assert all((ROOT/urlsplit(url).path.lstrip('/')).exists() for url in urls)
assert 'https://sidey.ct106.com/sitemap.xml' in (ROOT/'robots.txt').read_text()
articles=list((ROOT/'guides').rglob('index.html'))+list((ROOT/'blog').rglob('index.html'))
for p in articles:
    lang=p.relative_to(ROOT).parts[1]
    lang='zh' if lang=='zh-hans' else lang
    page=p.read_text()
    art,width,height=STORE['art'](lang)
    for m in re.finditer(r'<a\b[^>]*href="https://apps\.apple\.com/app/id6760834274\?mt=12"[^>]*>(.*?)</a>',page,re.S):
        img=Page(m[1]).attrs('img')
        assert len(img)==1 and img[0].get('src')==art,p
        assert img[0]['alt']==STORE['LABELS'][lang],p
        assert img[0]['width']==str(width) and img[0]['height']==str(height),p
tracked=paths+articles+[ROOT/'sitemap.xml']
before={p:hashlib.sha256(p.read_bytes()).digest() for p in tracked}
subprocess.run(['python3',str(ROOT/'scripts/build-home-locales.py')],check=True)
assert all(hashlib.sha256(p.read_bytes()).digest()==sha for p,sha in before.items())
print(f'{len(paths)} static homepages, {len(urls)} sitemap URLs, deterministic rebuild: OK')
