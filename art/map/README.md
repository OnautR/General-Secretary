# Map assets
Generated from `source/` by `python3 tools/generate_map_assets.py`:

| File | Use |
|---|---|
| `gdr_map.png` | detail map (Bezirk + Kreis borders), shown when zoomed in |
| `gdr_bezirke_mask.png` | red channel = Bezirk index (1–15) per pixel – colouring by map mode (shader) and clicking |
| `europe_map.png` | overview map, shown when zoomed out |
| `europe_countries_mask.png` | red channel = country index on the overview map (`country_index` in the layout; 1 = FRG) – hover and click. Only the mask: `python3 tools/generate_map_assets.py countries` |
| `map_layout.json` | Bezirk indices, label positions, lon/lat → pixel fit, Europe placement, zoom thresholds |

To replace a map with final art: keep the same outline for the GDR map (or redraw the mask),
put the new file into `source/`, adjust `SEEDS` / `EUROPE_GDR_BOX` in the generator if needed, run it.
