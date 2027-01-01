#!/usr/bin/env python3
"""Audit every indexable bilingual blog page and its published structured-data facts."""
from pathlib import Path
from html.parser import HTMLParser
import json
import re
import xml.etree.ElementTree as ET
from blog_schema import PUBLICATION_DATES, AUTHOR, HOST, ICON, headline
from share_metadata import BLOG, with_share_metadata

ROOT=Path(__file__).resolve().parents[1]
NS='{http://www.sitemaps.org/schemas/sitemap/0.9}'
sitemap={u.findtext(NS+'loc'):u.findtext(NS+'lastmod') for u in ET.parse(ROOT/'sitemap.xml').getroot()}
assert 'User-agent: *' in (ROOT/'robots.txt').read_text()
assert 'Allow: /' in (ROOT/'robots.txt').read_text()
assert f'Sitemap: {HOST}/sitemap.xml' in (ROOT/'robots.txt').read_text()

class Metadata(HTMLParser):
    def __init__(self,text):
        super().__init__()
        self.html_lang=None; self.meta=[]; self.links=[]; self.schema=[]; self.ld=False
        self.feed(text)
    def handle_starttag(self,tag,attrs):
        a=dict(attrs)
        if tag=='html': self.html_lang=a['lang']
        elif tag=='meta': self.meta.append(a)
        elif tag=='link': self.links.append(a)
        elif tag=='script' and a.get('type')=='application/ld+json':
            self.ld=True
    def handle_endtag(self,tag):
        if tag=='script': self.ld=False
    def handle_data(self,data):
        if self.ld: self.schema.append(json.loads(data))

def verify(page,path):
    parts=path.strip('/').split('/')
    locale=parts[1]
    lang='zh-Hans' if locale=='zh-hans' else 'en'
    brand='旁白' if locale=='zh-hans' else 'Sidey'
    slug=parts[2] if len(parts)>2 else ''
    url=HOST+path
    blog_url=HOST+f'/blog/{locale}/'
    metadata=Metadata(page)
    assert metadata.html_lang==lang
    assert [a['href'] for a in metadata.links if a.get('rel')=='canonical']==[url]
    alternate={a['hreflang']:a['href'] for a in metadata.links if a.get('rel')=='alternate'}
    tail=slug+'/' if slug else ''
    assert alternate=={'en':HOST+'/blog/en/'+tail,'zh-Hans':HOST+'/blog/zh-hans/'+tail}
    assert all(a in sitemap for a in alternate.values())
    assert sitemap[url]=='2027-01-01' or re.fullmatch(r'\d{4}-\d{2}-\d{2}',sitemap[url] or '')
    tags={a.get('property') or a.get('name'):a.get('content') for a in metadata.meta}
    assert tags['description']==BLOG[lang][slug][1]
    assert len(tags['description'])<=185
    assert tags['og:title']==tags['twitter:title'] and tags['og:title'].startswith(brand)
    assert tags['og:type']==('article' if slug else 'website')
    assert tags['og:description']==tags['twitter:description']==tags['description']
    assert tags['og:url']==url and tags['twitter:image']==tags['og:image']==ICON
    assert 'noindex' not in (tags.get('robots') or '').lower()
    assert re.search(r'<title>'+brand+r' - [^<]+</title>',page)
    assert len(metadata.schema)==1
    schema=metadata.schema[0]
    assert schema['@context']=='https://schema.org'
    graph=schema['@graph']; nodes={x['@id']:x for x in graph}
    assert len(nodes)==len(graph)
    webpage=nodes[url+'#webpage']
    assert webpage['url']==url and webpage['inLanguage']==lang and webpage['name']==headline(page)
    assert webpage['description']==tags['description']
    breadcrumb=nodes[url+'#breadcrumb']
    assert breadcrumb['@type']=='BreadcrumbList' and webpage['breadcrumb']=={'@id':breadcrumb['@id']}
    elems=breadcrumb['itemListElement']
    assert [e['position'] for e in elems]==list(range(1,len(elems)+1))
    assert len(elems)==(3 if slug else 2) and elems[-1]['item']==url
    if slug:
        assert webpage['@type']=='WebPage'
        article=nodes[url+'#article']
        assert article['@type']=='BlogPosting'
        assert article['headline']==headline(page)
        assert article['description']==tags['description'] and article['url']==url
        assert article['inLanguage']==lang and article['author']==AUTHOR and article['image']==ICON
        assert article['mainEntityOfPage']=={'@id':webpage['@id']}
        assert article['datePublished']==tags['article:published_time']==PUBLICATION_DATES[slug]
        assert f'datetime="{article["datePublished"]}"' in page
    else:
        assert webpage['@type']=='CollectionPage'
        blog=nodes[blog_url+'#blog']
        assert blog['@type']=='Blog' and blog['inLanguage']==lang
        assert {p['@id'] for p in blog['blogPost']}=={blog_url+s+'/#article' for s in PUBLICATION_DATES}
        for s in PUBLICATION_DATES:
            post=nodes[blog_url+s+'/#article']
            assert post['@type']=='BlogPosting' and post['datePublished']==PUBLICATION_DATES[s]
            assert post['inLanguage']==lang and post['author']==AUTHOR and post['url'] in sitemap
    assert with_share_metadata(page,path)==page

if __name__=='__main__':
    pages=sorted((ROOT/'blog').glob('**/index.html'))
    for p in pages:
        path='/'+str(p.relative_to(ROOT)).removesuffix('index.html')
        verify(p.read_text(),path)
    assert len(pages)==2*(len(PUBLICATION_DATES)+1)
    print(f'PASS: {len(pages)} canonical blog pages: language, reciprocal hreflang, short titles/descriptions, app-icon OG/Twitter, sitemap/robots, BlogPosting/Blog/CollectionPage/BreadcrumbList and real dates')
