# Homepage locale pages
Edit `build-home-locales.tmpl` and `homepage-extra-locales.json` rather than the generated landing pages. Keep source strings and locale entries aligned. From the checkout root run:

```sh
python3 scripts/build-home-locales.py
```

Commit the generated root, all locale directories and sitemap with the source change. Each homepage language has one canonical URL; `/en/` is a stable English compatibility URL that points at the canonical English root. The root checks explicit `?lang=`, the saved selection, then the ordered browser languages. Fixed locale pages never switch based on browser preferences. Choosing a language from the navigation stores only the selected language code. Guide pages and their own language variants are managed separately.
