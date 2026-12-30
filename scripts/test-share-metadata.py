#!/usr/bin/env python3
"""Verify square app-icon previews are emitted on every public page in this site."""
from collections import defaultdict
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlparse
import re
import struct
from share_metadata import HOST, ICON, COPY, BLOG, with_share_metadata

ROOT = Path(__file__).resolve().parent.parent

class Meta(HTMLParser):
    def __init__(self, text):
        super().__init__()
        self.data = defaultdict(list)
        self.feed(text)

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag == 'meta':
            self.data[a.get('name') or a.get('property') or a.get('itemprop')].append(a.get('content'))
        elif tag == 'link':
            self.data[a.get('rel')].append(a.get('href'))

langs = [code.lower() for code in COPY]
paths = [ROOT/'index.html', ROOT/'privacy.html',
    *(ROOT/code/'index.html' for code in langs),
    *sorted((ROOT/'guides').glob('**/index.html')),
    *sorted((ROOT/'blog').glob('**/index.html'))]
for lang, stories in BLOG.items():
    folder = ROOT/'blog'/lang.lower()
    actual = {str(p.parent.relative_to(folder)) if p.parent != folder else ''
              for p in folder.glob('**/index.html')}
    assert actual == set(stories), (lang,actual,stories)
    assert len({v[0] for v in stories.values()}) == len(stories), lang
    assert len({v[1] for v in stories.values()}) == len(stories), lang
icon = (ROOT/urlparse(ICON).path.lstrip('/')).read_bytes()
assert icon[:8] == b'\x89PNG\r\n\x1a\n'
assert struct.unpack('>II',icon[16:24]) == (512,512)
assert len(icon) < 500000
for file in paths:
    text = file.read_text()
    path = '/'+str(file.relative_to(ROOT)).replace('index.html','')
    head = text.split('</head>')[0]
    data = Meta(head).data
    for key, value in (('og:image',ICON),('og:image:secure_url',ICON),('twitter:image',ICON),
        ('og:image:width','512'),('og:image:height','512'),('og:image:type','image/png'),
        ('twitter:card','summary'),('image_src',ICON),('image',ICON),('apple-touch-icon',ICON)):
        assert data[key] == [value], (file,key,data[key])
    assert len(data['description']) == 1 and 20 <= len(data['description'][0]) <= 260, file
    assert data['canonical'] == [HOST+('/' if path == '/en/' else path)], file
    assert data['og:url'] == data['canonical'],file
    assert len(data['og:title']) == 1 and data['twitter:title'] == data['og:title'],file
    assert len(data['og:description']) == 1 and data['twitter:description'] == data['og:description'],file
    assert len(data['og:title'][0]) <= 65, file
    assert len(data['og:description'][0]) <= 185, file
    assert len(data['og:locale']) == 1,file
    assert len(data['og:site_name']) == 1 and data['og:title'][0].startswith(data['og:site_name'][0]),file
    assert len(data['og:image:alt']) == 1 and data['twitter:image:alt'] == data['og:image:alt'],file
    assert head.index('property="og:image"') < 3000,file
    assert with_share_metadata(text, path) == text, ('Non-idempotent metadata',file)
print(f'PASS: {len(paths)} public pages incl. privacy, all locale + guide/blog metadata; icon PNG 512×512, no duplicates, early crawler tags, idempotence')
