#!/usr/bin/env python3
"""Use the official Mac App Store badge for every published page's language."""
from html import escape
from pathlib import Path
import re
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
LABELS = {
    'en': 'Download on the Mac App Store',
    'zh': '从 Mac App Store 下载',
    'de': 'Im Mac App Store laden',
    'es': 'Descargar en el Mac App Store',
    'fr': 'Télécharger sur le Mac App Store',
    'it': 'Scarica dal Mac App Store',
    'ja': 'Mac App Store から入手',
    'ko': 'Mac App Store에서 다운로드',
}

def art(lang):
    suffix = '-zh-hans' if lang == 'zh' else '' if lang == 'en' else f'-{lang}'
    url = f'/assets/store/mac-app-store{suffix}.svg'
    svg = ET.parse(ROOT/url.lstrip('/')).getroot()
    return url, round(float(svg.attrib['width'])), round(float(svg.attrib['height']))

def localize_home(page, lang):
    path, width, height = art(lang)
    return re.sub(r'(<img src=")/assets/store/mac-app-store[^"]*\.svg(" alt="[^"]*" width=")\d+(" height=")\d+(")',
                  lambda m:f'{m[1]}{path}{m[2]}{width}{m[3]}{height}{m[4]}',page)

def localize_articles():
    """The download link in a guide footer or blog navigation uses the same badge."""
    pattern=re.compile(r'<a\b(?P<attr>[^>]*href="https://apps\.apple\.com/app/id6760834274\?mt=12"[^>]*)>.*?</a>', re.S)
    for p in sorted((ROOT/'guides').rglob('index.html'))+sorted((ROOT/'blog').rglob('index.html')):
        lang=p.relative_to(ROOT).parts[1]
        lang='zh' if lang=='zh-hans' else lang
        if lang not in LABELS: continue
        label=escape(LABELS[lang],quote=True)
        path,width,height=art(lang)
        def replace(m):
            a=re.sub(r'\s+(?:style|aria-label)="[^"]*"', '', m['attr'])
            return f'<a{a} style="border:0;padding:0;display:inline-block;vertical-align:middle" aria-label="{label}"><img src="{path}" width="{width}" height="{height}" alt="{label}" style="display:block"></a>'
        old=p.read_text()
        new=pattern.sub(replace,old)
        if old!=new:p.write_text(new)

if __name__=='__main__':
    localize_articles()
