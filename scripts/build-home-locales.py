#!/usr/bin/env python3
"""Render root and locale landing pages from the tracked bilingual homepage template."""
from html import escape, unescape
from html.parser import HTMLParser
from pathlib import Path
import json
from share_metadata import ICON, with_share_metadata
import re

ROOT = Path(__file__).resolve().parent.parent
TEMPLATE = Path(__file__).with_suffix(".tmpl")


def tidy(text):
    return '\n'.join(line.rstrip() for line in text.splitlines()).rstrip()+'\n'
KIND = 'Sidey'
HOST = {'Sidey': 'https://sidey.ct106.com', 'DarkLight': 'https://darklight.ct106.com'}[KIND]
LANGS = {'en': ('en', '/en/', 'English'), 'zh': ('zh-Hans', '/zh-hans/', '中文')}
EXTRA = json.loads((Path(__file__).with_name('homepage-extra-locales.json')).read_text())
LANGS.update({code: (code, f'/{code}/', data['name']) for code,data in EXTRA.items()})
VOID = 'area base br col embed hr img input link meta param source track wbr'.split()

class OneLanguage(HTMLParser):
    def __init__(self, source, lang):
        super().__init__(convert_charrefs=False)
        self.source = source
        self.lang = lang
        self.lines = [0]
        self.lines.extend(m.end() for m in re.finditer(r'\n', source))
        self.stack = []
        self.removals = []
        self.feed(source)

    def position(self):
        line, column = self.getpos()
        return self.lines[line - 1] + column

    def handle_starttag(self, tag, attrs):
        foreign = dict(attrs).get('lang') in {'en','zh'} - {self.lang} and tag != 'html'
        if tag not in VOID:
            self.stack.append((tag,self.position(),foreign))
        elif foreign:
            self.removals.append((self.position(), self.position()+len(self.get_starttag_text())))

    def handle_endtag(self, tag):
        for i in range(len(self.stack)-1,-1,-1):
            k, pos, foreign = self.stack[i]
            if k == tag:
                self.stack = self.stack[:i]
                if foreign:
                    self.removals.append((pos,self.source.index('>',self.position())+1))
                return

    def render(self):
        source = self.source
        cursor=0
        out=[]
        for a,b in sorted(self.removals):
            if a >= cursor:
                out.append(source[cursor:a])
                cursor=b
        return ''.join(out)+source[cursor:]

def js_locale_block(script, lang):
    m=re.search(r'\b'+lang+r'\s*:\s*\{([^}]+)\}',script)
    if not m:
        raise ValueError('missing translation dictionary '+lang)
    return {k:json.loads(s) for k,s in re.findall(r'\b(\w+)\s*:\s*("(?:[^"\\]|\\.)*")', m[1])}

def dropdown(lang):
    choices = ''.join(f'<a href="{p}" data-home-locale="{c}" lang="{l}" hreflang="{l}"'+(' aria-current="page"' if c==lang else '')+f'>{n}</a>' for c,(l,p,n) in LANGS.items())
    return f'<details class="locale-menu"><summary aria-label="'+(EXTRA[lang]['choose'] if lang in EXTRA else ('选择语言' if lang=='zh' else 'Choose language'))+f'"><svg class="language-globe" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" aria-hidden="true" focusable="false"><circle cx="12" cy="12" r="9"/><ellipse cx="12" cy="12" rx="4" ry="9"/><path d="M3 12h18"/></svg>{LANGS[lang][2]}</summary><div class="locale-options">{choices}</div></details>'

MENU_CSS='''
    .locale-menu { position: relative; flex: none; color: var(--text); border: 0; padding: 0; background: transparent; }
    .locale-menu summary { display: flex; align-items: center; gap: .35em; cursor: pointer; list-style: none; font-size: .9rem; font-weight: 600; padding: 6px 9px; border-radius: 8px; border: 1px solid var(--border, var(--border-color)); line-height: 1.55; background: var(--surface); }
    .locale-menu summary::-webkit-details-marker { display: none; }
    .locale-menu summary::marker { content: ""; }
    .locale-menu summary .language-globe { flex: none; }
    .locale-options { position: absolute; top: calc(100% + .35rem); right: 0; min-width: 8rem; box-shadow: 0 8px 24px #0002; border: 1px solid var(--border, var(--border-color)); border-radius: 8px; padding: .3rem; background: var(--bg); z-index: 25; }
    .locale-menu .locale-options a { display: block; padding: .4rem .5rem; white-space: nowrap; color: var(--text); text-decoration: none; border-radius: 4px; }
    .locale-menu .locale-options a:hover, .locale-menu .locale-options a[aria-current] { background: var(--surface, var(--bg-alt)); }
    @media (max-width: 390px) { header .nav-links, header nav { gap: .6rem; } }
'''
LANGUAGE_SELECTOR='''
<script>
document.addEventListener('click', event => {
    const link = event.target.closest?.('a[data-home-locale]');
    if (link) { try { localStorage.setItem('homepage-language', link.dataset.homeLocale); } catch (_) {} }
});
const dismissLanguageMenu = event => {
    document.querySelectorAll('details.locale-menu[open]').forEach(menu => {
        if (!menu.contains(event.target)) menu.open = false;
    });
};
document.addEventListener("pointerdown", dismissLanguageMenu, true);
document.addEventListener("click", dismissLanguageMenu, true);
document.addEventListener("keydown", event => {
    if (event.key !== "Escape") return;
    document.querySelectorAll('details.locale-menu[open]').forEach(menu => {
        menu.open = false;
        menu.querySelector("summary")?.focus();
    });
});
</script>
'''
ROOT_REDIRECT='''
<script>
(() => {
    const url = new URL(location.href);
    const available = __LANGUAGE_ROUTES__;
    const supported = value => {
        const code = (value || '').toLowerCase().replace(/_/g, '-');
        const primary = code.split('-')[0];
        return Object.hasOwn(available,primary) ? primary : undefined;
    };
    const explicit = supported(url.searchParams.get('lang'));
    let saved;
    try {
        saved = supported(localStorage.getItem('homepage-language')) || supported(localStorage.getItem('lang'));
    } catch (_) {}
    const system = [...(navigator.languages || []), navigator.language].map(supported).find(Boolean);
    const selected = explicit || saved || system || 'en';
    if (selected !== 'en' || explicit) {
        url.pathname = available[selected];
        url.searchParams.delete('lang');
        if (url.href !== location.href) {
            location.replace(url.href);
        }
    }
})();
</script>
'''

def common_head(page, lang, title, desc):
    html_lang, path, _=LANGS[lang]; url=HOST+('/' if lang=='en' else path)
    page=re.sub(r'<html\s+lang="[^"]+">',f'<html lang="{html_lang}">',page,count=1)
    page=re.sub(r'<title>.*?</title>',f'<title>{escape(title)}</title>',page,count=1)
    page=re.sub(r'\s*<meta\s+(?:name|property)="description"\s+content="[^"]*"\s*/?>','',page)
    page=re.sub(r'\s*<link\s+rel="canonical"\s+href="[^"]+"\s*/?>','',page)
    lines=[f'<link rel="canonical" href="{url}">']
    for l,p,_ in LANGS.values(): lines.append(f'<link rel="alternate" hreflang="{l}" href="{HOST+("/" if l=="en" else p)}">')
    lines.append(f'<link rel="alternate" hreflang="x-default" href="{HOST}/">')
    lines.append(f'<meta name="description" content="{escape(desc,quote=True)}">')
    return page.replace('</head>','\n'.join(lines)+'\n</head>',1)

def render(lang, is_root=False):
    page=TEMPLATE.read_text()
    # These root-relative asset changes preserve the old layout at each nested URL.
    page=re.sub(r"""(?P<quote>['"])(?P<path>(?:Resources/|assets/|privacy\.html)[^'"]*)(?P=quote)""",r"\g<quote>/\g<path>\g<quote>",page)
    page=page.replace('</style>',MENU_CSS+'\n</style>',1)
    extra=EXTRA.get(lang)
    if KIND=='Sidey':
        dic=js_locale_block(page[page.index('const translations = '):],lang if not extra else 'en')
        title,desc=dic['title'],dic['description']
        page=re.sub(r'<button class="lang-switch"[^>]*>.*?</button>','<!-- locale-menu-slot -->',page,count=1,flags=re.S)
        page=OneLanguage(page,lang if not extra else 'en').render()
        if extra:
            def localize(m):
                value=m[3]
                key=unescape(value)
                if key.strip() and key not in extra['text']:
                    raise ValueError(f'Untranslated homepage string: {key}')
                return m[1]+escape(extra['text'].get(key,key))+m[4]
            page=re.sub(r'(<(?P<tag>[a-z][a-z0-9]*)\b[^>]*\blang="en"[^>]*>)([^<]*)(</(?P=tag)>)',localize,page)
            page=page.replace('lang="en"',f'lang="{lang}"').replace('/guides/en/',f'/guides/{lang}/')
        page=page.replace('<!-- locale-menu-slot -->',dropdown(lang),1)
        story_label={'en':'Stories','zh':'文章','zh-hans':'文章','zh-hant':'文章','de':'Artikel','es':'Artículos','fr':'Articles','it':'Articoli','ja':'読みもの','ko':'스토리','pt-br':'Artigos'}[lang]
        story_lang='zh-hans' if lang=='zh' else 'en'
        story_tag='zh-Hans' if lang=='zh' else 'en'
        story_link=f'<a class="guide-nav" href="/blog/{story_lang}/" hreflang="{story_tag}">{story_label}</a>'
        page=re.sub(r'(<a href="/guides/[^/]+/" class="guide-nav"[^>]*>[^<]+</a>)',lambda m:m[1]+'\n                    '+story_link,page,count=1)
        page=page.replace('<body class="lang-en">',f'<body class="lang-{lang}">',1)
        if lang != 'en':
            page=page.replace('<a href="/" class="brand"',f'<a href="{LANGS[lang][1]}" class="brand"',1)
        page=re.sub(r'<script>\s*const translations = .*?</script>','',page,count=1,flags=re.S)
        if lang=='zh':
            page=page.replace('/guides/en/','/guides/zh-hans/').replace('/Resources/AppStore/en-US/','/Resources/AppStore/zh-Hans/')
            page=page.replace(' lang="zh"',' lang="zh-Hans"').replace('Download on the Mac App Store','从 Mac App Store 下载')
        def jsonld(m):
            data=json.loads(m[1])
            if data['@type']=='FAQPage' and lang!='en': return ''
            if data['@type']=='SoftwareApplication':
                data.update(url=HOST+('/' if lang=='en' else LANGS[lang][1]),description=desc,inLanguage=LANGS[lang][0],image=ICON)
            return '<script type="application/ld+json">'+json.dumps(data,ensure_ascii=False).replace('<','\\u003c')+'</script>'
        page=re.sub(r'<script type="application/ld\+json">\s*(.*?)\s*</script>',jsonld,page,flags=re.S)
    else:
        dic=js_locale_block(page[page.index('const translations = '):],lang if not extra else 'en')
        title=re.search(r"\b"+(lang if not extra else 'en')+r":\s*'([^']+)'",page[page.index('const PAGE_TITLES = '):])[1]
        desc=dic['hero_p']
        if extra: dic=extra['text']
        page=re.sub(r'(<[a-z][^>]*\bdata-i18n="([^"]+)"[^>]*>)[^<]*',lambda m:m[1]+escape(dic[m[2]]),page)
        page=re.sub(r'<select id="langSelect"[^>]*>.*?</select>',lambda _:dropdown(lang),page,count=1,flags=re.S)
        page=page.replace('nav a:not(.guide-nav) { display: none; }','header nav > a:not(.guide-nav) { display: none; }')
        page=page.replace('href="/guides/en/" id="guideNav"',f'href="/guides/{LANGS[lang][1].strip("/")}/" id="guideNav"')
        page=re.sub(r'<script>\s*const translations = \{.*?</script>','',page,count=1,flags=re.S)
        page=page.replace('<div class="carousel-track" id="carouselTrack"></div>','<div class="carousel-track" id="carouselTrack"></div><noscript><img src="/assets/000001.jpg" alt="Dark Light · Safari" style="display:block;max-width:100%;max-height:540px;margin:auto"></noscript>',1)
    if extra:
        title,desc=extra['title'],extra['description']
        prev,nxt,nav,product=extra['controls']
        for a,b in [('Previous screenshot',prev),('Next screenshot',nxt),('Screenshot navigation',nav),('Previous slide',prev),('Next slide',nxt),('Download on the Mac App Store',extra['get']),('Download on the App Store',extra['get'])]:
            page=re.sub(r'((?:aria-label|alt)=")'+re.escape(a)+r'"',lambda m:m[1]+escape(b,quote=True)+'"',page)
    page=common_head(page,lang,title,desc).replace('</head>',LANGUAGE_SELECTOR+'</head>',1)
    if is_root:
        page=page.replace('</head>',ROOT_REDIRECT.replace('__LANGUAGE_ROUTES__',json.dumps({k:v[1] for k,v in LANGS.items()}))+'</head>',1)
    page=with_share_metadata(page, LANGS[lang][1] if not is_root else "/")
    return page.replace("<!DOCTYPE html>", "<!DOCTYPE html>\n<!-- Generated by scripts/build-home-locales.py; edit the .tmpl source. -->", 1)

for key,(_,p,_) in LANGS.items():
    f=ROOT/p.strip('/')/'index.html'
    f.parent.mkdir(exist_ok=True)
    f.write_text(tidy(render(key)))
(ROOT/'index.html').write_text(tidy(render('en',is_root=True)))

sitemap=ROOT/'sitemap.xml'
contents=sitemap.read_text()
contents=re.sub(r'<url>\s*<loc>'+re.escape(HOST)+r'/(?:'+'|'.join(re.escape(v[1].strip('/')+'/') for v in LANGS.values())+r')?</loc>\s*</url>','',contents)
contents=contents.replace('</urlset>',''.join(f'<url><loc>{HOST+p}</loc></url>' for p in ('/',*(v[1] for k,v in LANGS.items() if k!='en')))+'</urlset>')
sitemap.write_text(contents)
