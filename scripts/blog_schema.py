"""Structured data for the published bilingual Sidey blog; facts shared with blog generation."""
from html import unescape, escape
import json
import re
from pathlib import Path

HOST = 'https://sidey.ct106.com'
ICON = HOST + '/assets/share-icon.png'
PUBLICATION_DATES = {
    'bug-report-from-error-message': '2027-01-02',
    'a-shorter-reply': '2026-12-21',
    'save-the-instructions-not-the-chat': '2026-12-28',
    'translate-without-losing-details': '2027-01-01',
}
# Author identity is the same public creator identity used by the website's
# existing SoftwareApplication schema and the project's public repository.
AUTHOR = {'@type': 'Person', 'name': 'chentao1006', 'url': 'https://github.com/chentao1006'}

def headline(page):
    m = re.search(r'<h1[^>]*>(.*?)</h1>', page, re.S)
    assert m, 'Blog heading missing'
    return unescape(re.sub(r'<[^>]+>', '', m[1])).strip()

def blog_structured_data(page, path, lang, metadata):
    """Use actual visible titles, publication dates, paired languages, and canonical URLs."""
    locale = 'zh-hans' if lang == 'zh-Hans' else lang
    assert locale in ('en', 'zh-hans')
    brand, home, blog = ('旁白', '首页', '博客') if locale == 'zh-hans' else ('Sidey', 'Home', 'Blog')
    slug = '' if path.count('/') == 3 else path.rstrip('/').split('/')[-1]
    name = headline(page)
    url = HOST + path
    blog_url = HOST + f'/blog/{locale}/'
    home_url = HOST + ('/zh-hans/' if locale == 'zh-hans' else '/')
    breadcrumbs = [('Home' if locale == 'en' else home, home_url), (blog, blog_url)]
    if slug:
        breadcrumbs.append((name, url))
    breadcrumb_id = url + '#breadcrumb'
    page_id = url + '#webpage'
    breadcrumb = {
        '@type': 'BreadcrumbList',
        '@id': breadcrumb_id,
        'itemListElement': [
            {'@type': 'ListItem', 'position': i, 'name': label, 'item': link}
            for i, (label, link) in enumerate(breadcrumbs, 1)
        ],
    }
    webpage = {
        '@type': 'WebPage' if slug else 'CollectionPage',
        '@id': page_id,
        'url': url,
        'name': name,
        'description': metadata[slug][1],
        'inLanguage': lang,
        'breadcrumb': {'@id': breadcrumb_id},
        'mainEntity': {'@id': url + ('#article' if slug else '#blog')},
    }
    def posting(article_slug, title):
        article_url = blog_url + article_slug + '/'
        return {
            '@type': 'BlogPosting',
            '@id': article_url + '#article',
            'headline': title,
            'description': metadata[article_slug][1],
            'url': article_url,
            'datePublished': PUBLICATION_DATES[article_slug],
            'inLanguage': lang,
            'author': AUTHOR,
            'image': ICON,
            'isPartOf': {'@id': blog_url + '#blog'},
            'mainEntityOfPage': {'@id': article_url + '#webpage'},
        }
    if slug:
        assert f'datetime="{PUBLICATION_DATES[slug]}"' in page
        graph = [webpage, posting(slug, name), breadcrumb]
    else:
        cards = re.findall(r'<section class="story-card"><time class="story-date" datetime="([^"]+)">[^<]*</time><h2><a href="/blog/'+locale+r'/([^/]+)/">([^<]+)</a>', page)
        assert {s for _,s,_ in cards} == set(PUBLICATION_DATES), 'Blog list articles missing from structured data'
        posts = []
        for published, article_slug, title in cards:
            assert published == PUBLICATION_DATES[article_slug]
            posts.append(posting(article_slug, unescape(title)))
        graph = [webpage, {
            '@type': 'Blog',
            '@id': blog_url + '#blog',
            'name': brand + ' - ' + blog,
            'description': metadata[''][1],
            'url': blog_url,
            'inLanguage': lang,
            'author': AUTHOR,
            'blogPost': [{'@id': p['@id']} for p in posts],
        }, *posts, breadcrumb]
    return {'@context': 'https://schema.org', '@graph': graph}

def with_blog_schema(page, path, lang, metadata):
    """Insert exactly one idempotent JSON-LD graph and product-first title; no UI changes."""
    data = blog_structured_data(page, path, lang, metadata)
    brand = '旁白' if lang == 'zh-Hans' else 'Sidey'
    title = brand + ' - ' + headline(page)
    page = re.sub(r'<title>.*?</title>', '<title>'+escape(title)+'</title>', page, count=1, flags=re.S)
    page = re.sub(r'\n?<script type="application/ld\+json" id="blog-structured-data">.*?</script>', '', page, flags=re.S)
    serialized = json.dumps(data, ensure_ascii=False, separators=(',', ':')).replace('<','\\u003c')
    return page.replace('</head>', '<script type="application/ld+json" id="blog-structured-data">'+serialized+'</script>\n</head>', 1)
