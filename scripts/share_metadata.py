#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""App-icon social metadata for static pages; run after editing hand-authored guides, stories or privacy pages."""
import re
from html import escape
from html.parser import HTMLParser
from pathlib import Path
from blog_schema import PUBLICATION_DATES, with_blog_schema

ROOT = Path(__file__).resolve().parent.parent
HOST = 'https://sidey.ct106.com'
ICON = HOST + '/assets/share-icon.png'
PRODUCT = 'Sidey'
COPY = {'en': [('Sidey – AI assistant for Mac',
         'Rewrite, summarize and explain text from the menu bar or cursor popover, with app-aware assistants and your '
         'preferred AI service.'),
        ('Sidey – Mac text editing guide',
         'Use selected text, clipboard context and app-specific assistants to make quick edits without leaving your '
         'Mac app.'),
        ('Sidey – Rewrite selected text on Mac',
         'Copy, open Sidey, paste and rewrite a short passage in a focused popover. Keep your original app open.')],
 'zh-Hans': [('旁白 - Mac 快捷 AI 助手', '通过菜单栏或光标浮窗改写、总结和解释文字，支持按应用配置助手、自定义 AI 服务。'),
             ('旁白 - Mac 使用指南', '从菜单栏或光标旁调用助手，快速处理选中文字与剪贴板内容，并按应用选择助手。'),
             ('旁白 - Mac 选中文字改写', '复制、打开旁白、粘贴并改写短文，无需离开正在使用的 Mac 应用。')],
 'de': [('Sidey – KI-Assistent für Mac',
         'Texte über Menüleiste oder Cursor-Popover umschreiben, zusammenfassen und erklären. Mit Assistenten je App '
         'und frei wählbaren KI-Diensten.'),
        ('Sidey – Leitfaden für Mac',
         'Markierten Text und die Zwischenablage mit passenden Assistenten bearbeiten, ohne die aktuelle Mac-App zu '
         'verlassen.'),
        ('Sidey – Markierten Text umschreiben',
         'Kurzen Text kopieren, Sidey öffnen, einfügen und umformulieren. Die ursprüngliche Mac-App bleibt geöffnet.')],
 'fr': [('Sidey – Assistant IA pour Mac',
         'Reformulez, résumez ou expliquez du texte via la barre des menus ou près du curseur, avec des assistants par '
         'app et des services IA au choix.'),
        ('Sidey – Guide pour Mac',
         'Utilisez le texte sélectionné, le presse-papiers et des assistants adaptés à votre app sans quitter votre '
         'travail.'),
        ('Sidey – Reformuler du texte sur Mac',
         'Copiez un court passage, ouvrez Sidey, collez et reformulez le texte sans quitter votre application.')],
 'es': [('Sidey – Asistente de IA para Mac',
         'Reescribe, resume y explica texto desde la barra de menús o junto al cursor, con asistentes por app y '
         'servicios de IA a tu elección.'),
        ('Sidey – Guía para Mac',
         'Usa texto seleccionado, el portapapeles y asistentes específicos de cada app sin salir de la aplicación.'),
        ('Sidey – Reescribir texto en Mac',
         'Copia un pasaje breve, abre Sidey, pégalo y reescríbelo sin cerrar tu aplicación original.')],
 'it': [('Sidey – Assistente IA per Mac',
         'Riscrivi, riassumi e spiega testi dalla barra dei menu o vicino al cursore, con assistenti per app e servizi '
         'IA a scelta.'),
        ('Sidey – Guida per Mac',
         'Usa testo selezionato, appunti e assistenti specifici senza lasciare l’app Mac in uso.'),
        ('Sidey – Riscrivere testo su Mac',
         'Copia un breve passaggio, apri Sidey, incollalo e riscrivilo senza lasciare l’app originale.')],
 'ja': [('Sidey – Mac の AI アシスタント', 'メニューバーやカーソル付近から文章を改稿・要約・解説。アプリ別のアシスタントと好みの AI サービスを使えます。'),
        ('Sidey – Mac の使い方', '選択テキストやクリップボードを使い、作業中のアプリに合わせたアシスタントで文章をすばやく整えます。'),
        ('Sidey – Mac の選択テキストを改稿', '短い文章をコピーして Sidey を開き、貼り付けて書き直す方法。作業中のアプリはそのままです。')],
 'ko': [('Sidey – Mac용 AI 도우미', '메뉴 막대나 커서 팝오버에서 글을 다시 쓰고 요약하고 설명하세요. 앱별 도우미와 원하는 AI 서비스를 이용할 수 있습니다.'),
        ('Sidey – Mac 사용 가이드', '선택한 텍스트와 클립보드, 앱별 도우미를 활용해 작업 중인 Mac 앱에서 글을 빠르게 다듬으세요.'),
        ('Sidey – Mac에서 선택한 글 다시 쓰기', '짧은 글을 복사하고 Sidey를 열어 붙여넣고 다시 쓰는 방법입니다. 원래 앱은 그대로 둡니다.')]}
BLOG = {'en': {'bug-report-from-error-message': ('Sidey – Turn an error message into a bug report', 'Organize a sanitized error message into a useful Mac bug report with Sidey, separating observations from unknown causes.'),
        '': ('Sidey – Blog', 'Practical ideas for quick text work and everyday productivity on your Mac.'),
        'translate-without-losing-details': ('Sidey – Translate without losing the details', 'Translate short Mac text with Sidey while preserving names, numbers and units, and flag unclear wording instead of guessing.'),
        'a-shorter-reply': ('Sidey – The two-sentence reply',
                            'Make a small wording edit without opening a new tab or passing over the whole email.'),
        'save-the-instructions-not-the-chat': ('Sidey – Save instructions, not the chat',
                                               'Turn a recurring Mac text task into a reusable assistant: save its '
                                               'instructions and associate it with the apps you use.')},
 'zh-Hans': {'bug-report-from-error-message': ('旁白 - 把报错整理成问题报告', '用旁白整理脱敏的 Mac 故障记录，把复现步骤、预期和实际结果与未知原因分开。'),
             '': ('旁白 - 博客', '从日常使用出发，聊聊 Mac 上的文字处理与效率。'),
             'translate-without-losing-details': ('旁白 - 翻译时保留关键细节', '用旁白翻译 Mac 上的短文本，保留产品名、数字和单位，对歧义单独标注而不擅自推断。'),
             'a-shorter-reply': ('旁白 - 两句话的回复', '小修改就留在手边，保留原文，只修改需要调整的几句话。'),
             'save-the-instructions-not-the-chat': ('旁白 - 把规则存下来，不必重写提示词', '为反复出现的 Mac 文字任务创建固定助手，保存系统指令，并关联常用应用。')}}
PRIVACY = ('Sidey – Privacy policy', 'How Sidey handles usage analytics, AI service requests, local and cloud storage, and system permissions.')
LOCALE = {'en':'en_US','zh-Hans':'zh_CN','de':'de_DE','fr':'fr_FR','es':'es_ES','it':'it_IT','ja':'ja_JP','ko':'ko_KR'}
ALT = {'en':'app icon','zh-Hans':'应用图标','de':'App-Symbol','fr':"icône de l’application",'es':'icono de la aplicación','it':'icona dell’app','ja':'アプリアイコン','ko':'앱 아이콘'}
ZH_NAME = {'Sidey':'旁白','Dark Light':'暗光'}[PRODUCT]

class Head(HTMLParser):
    def __init__(self, page):
        super().__init__()
        self.title = ''
        self.in_title = False
        self.lang = 'en'
        self.canonical = None
        self.alternates = []
        self.description = None
        self.feed(page)

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == 'html': self.lang = attrs.get('lang', 'en')
        if tag == 'title': self.in_title = True
        if tag == 'link':
            if attrs.get('rel') == 'canonical':
                if self.canonical is not None: raise ValueError('Duplicate canonical')
                self.canonical = attrs['href']
            if attrs.get('rel') == 'alternate' and 'hreflang' in attrs:
                self.alternates.append(attrs['hreflang'])
        if tag == 'meta' and attrs.get('name') == 'description':
            if self.description is not None: raise ValueError('Duplicate description')
            self.description = attrs.get('content')

    def handle_endtag(self, tag):
        if tag == 'title': self.in_title = False

    def handle_data(self, data):
        if self.in_title: self.title += data

def with_share_metadata(page, path):
    """Replace only social metadata, preserving existing canonical, hreflang, and page body."""
    end = page.index('</head>')
    head, tail = page[:end], page[end:]
    parsed = Head(head)
    lang = {'zh':'zh-Hans','zh-hans':'zh-Hans'}.get(parsed.lang,parsed.lang)
    brand = ZH_NAME if lang == 'zh-Hans' else PRODUCT
    alt = brand + ('' if lang == 'zh-Hans' else ' ') + ALT[lang]
    url = parsed.canonical or HOST + path
    if not url.startswith(HOST+'/'):
        raise ValueError('Unexpected canonical: ' + url)
    # Homepage language metadata; explicit page-specific copy for current guides and stories.
    if path == '/privacy.html':
        title, summary = PRIVACY
    elif path.startswith('/guides/'):
        title, summary = COPY[lang][1 if path.count('/') == 3 else 2]
    elif path.startswith('/blog/'):
        story = '' if path.count('/') == 3 else path.rstrip('/').split('/')[-1]
        title, summary = BLOG[lang][story]
    else:
        title, summary = COPY[lang][0]
    # Keep existing home SEO copy, but give each guide/blog page a meaningful search summary.
    description = summary if path.startswith(('/guides/','/blog/')) or not parsed.description else parsed.description
    head = re.sub(r'\s*<link\s+rel="canonical"\s+href="[^"]*"\s*/?>','',head)
    head = re.sub(r'\s*<meta\s+name="description"\s+content="[^"]*"\s*/?>','',head)
    # All tags are emitted together; no old screenshot or large-card declaration remains.
    head = re.sub(r'\s*<meta\s+(?:name|property)="(?:og:|twitter:|article:)[^"]+"\s+content="[^"]*"\s*/?>', '', head)
    head = re.sub(r'\s*<link\s+rel="image_src"\s+href="[^"]*"\s*/?>','',head)
    head = re.sub(r'\s*<meta\s+itemprop="image"\s+content="[^"]*"\s*/?>','',head)
    head = re.sub(r'\s*<link\s+rel="apple-touch-icon"[^>]*>','',head)
    def meta(key, value, attr):
        return f'<meta {attr}="{key}" content="{escape(str(value),quote=True)}">'
    pairs = {'type':'article' if path.startswith(('/guides/','/blog/')) and path.count('/') > 3 else 'website',
        'site_name':brand,'title':title,'description':summary,'url':url,'image':ICON,
        'image:secure_url':ICON,'image:type':'image/png','image:width':512,'image:height':512,
        'image:alt':alt,'locale':LOCALE[lang]}
    lines = [f'<link rel="canonical" href="{escape(url,quote=True)}">',meta('description',description,'name')]
    lines += [meta('og:'+k,v,'property') for k,v in pairs.items()]
    if path.startswith('/blog/') and path.count('/') > 3:
        lines.append(meta('article:published_time',PUBLICATION_DATES[story],'property'))
    lines += [meta('og:locale:alternate',LOCALE[l],'property')
              for l in dict.fromkeys(parsed.alternates) if l in LOCALE and l != lang]
    lines += [meta('twitter:'+k,v,'name') for k,v in {
        'card':'summary','title':title,'description':summary,'image':ICON,'image:alt':alt}.items()]
    lines += [f'<link rel="image_src" href="{ICON}">',meta('image',ICON,'itemprop'),
              f'<link rel="apple-touch-icon" href="{ICON}" sizes="512x512">']
    # Put previews before CSS, font declarations or scripts. Limited crawlers can read
    # the first few KB and the charset remains the first declaration.
    anchor = re.search(r'<meta\s+name="viewport"[^>]*>',head)
    if anchor is None:
        raise ValueError('Missing viewport metadata for '+path)
    point = anchor.end()
    result = head[:point]+'\n'+'\n'.join(lines)+'\n'+head[point:].lstrip('\n')+tail
    if path.startswith('/blog/'):
        result = with_blog_schema(result,path,lang,BLOG[lang])
    return result

def static_pages():
    paths=[ROOT/'privacy.html', *sorted((ROOT/'guides').glob('**/index.html')),
           *sorted((ROOT/'blog').glob('**/index.html'))]
    for file in paths:
        path = '/'+str(file.relative_to(ROOT)).replace('index.html','')
        page=file.read_text()
        result=with_share_metadata(page,path)
        if result != page:
            file.write_text(result)

if __name__ == '__main__':
    static_pages()
