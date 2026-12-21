# Homepage locale pages
Edit `build-home-locales.tmpl` rather than the generated landing pages. From the checkout root run:

```sh
python3 scripts/build-home-locales.py
```

Commit the generated root, `en/`, `zh-hans/` and sitemap with the source change. The English root and Chinese landing page are canonical; `/en/` is a stable English compatibility URL. The root still accepts explicit `?lang=` links, but fixed locale pages do not switch based on browser preferences. Guide pages and their own language variants are managed separately.
