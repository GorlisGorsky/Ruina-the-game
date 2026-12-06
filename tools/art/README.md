# Графіка гри

Статичні зображення в `ui/art/` згенеровано скриптами, їх не малюють руками.

```
python3 tools/art/map_geo.py data/map.json data/regiments.json   # межі полків, міста, річки
python3 tools/art/render_art.py                                   # PNG/JPG у ui/art/
```

Потрібні Python 3 (numpy, scipy, shapely, Pillow) і Node з Playwright (Chromium).
Координати міст, річок і зсуви підписів — у `map_geo.py`. Кольори й вигляд — у `render_art.py`.
Динамічну частину карти (штрихування полків, столиця, підписи) малює `scripts/ui/map_view.gd`.

Знімки екранів гри: `xvfb-run godot --path . --script res://tools/screenshots.gd -- /тека`.
