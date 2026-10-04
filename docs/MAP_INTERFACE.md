# Map interface

The map UI never calculates anything. It asks the backend for **values, colours and legends**
and draws them. The player map (`ui/game/map_view.gd`) colours each of the 15 Bezirke; the test bench
uses a schematic map (circles at region centroids). A different map replaces only the drawing, not the calls.

## Calls

```gdscript
game.map_modes()        # -> [{id, name}, ...]   (for the mode selector)
game.map_mode(id)       # -> result below
game.factory_markers()  # -> [{id, name, region, bezirk, kombinat, good, coords: [lon, lat], output, tech}, ...]
game.deposit_markers()  # -> [{id, name, resource, bezirk, coords (Bezirk centroid), reserves}, ...]
game.bezirk_metrics()   # -> {bezirk_id: {name, region, output, capacity, workers, productivity, plan, tech, wear,
                        #                 logistics, pollution, population, satisfaction, flats, energy, western,
                        #                 projects, project_value, dominant_good, by_good, factories, deposits, main_resource}}
game.region_metrics()   # -> {region_id: the same values, added up over its Bezirke (levels population-weighted)}
game.bezirk_options(id) # -> build menu of a Bezirk (projects, works actions, new works, projects under way)
game.factories_by_region()  # -> works with their values, grouped by region
```

`map_mode(id)` returns:

```gdscript
{
  "mode": "logistics", "name": "Logistics & supply", "kind": "numeric",   # or "categorical"
  "bezirke": {
    "COT": {"value": 63.7, "label": "64", "t": 0.64, "color": Color(...)},   # t = 0..1 position on the scale
    ...
  },
  "regions": {"LAU": {...}, ...},   # same format; the scale is the Bezirke's, regions only label
  "legend": {"min": 0, "max": 100, "min_label": "0", "max_label": "100", "colors": [Color, Color], "higher_is_good": true}
  # categorical: "legend": {"categories": {"MACH": "#1565c0", ...}}
}
```

Numeric modes are scaled over the Bezirke (`"auto"`) or a fixed range. Refresh the map on `game.state_changed`.

## Adding a map mode
1. If the value exists in `bezirk_metrics()`, only add an entry to `data/map_modes.json`:
   ```json
   {"id": "tech", "name": "Modernisation", "metric": "tech", "format": "%.0f",
    "scale": "auto", "palette": ["#f3eef8", "#6a3d9a"], "higher_is_good": true}
   ```
   `scale`: `"auto"` (min–max over the Bezirke) or `[min, max]`.
2. If it is a new value, compute it in `IndustrySystem.bezirk_metrics()` first, and add it up in
   `IndustrySystem.region_metrics()` so region labels have it too.
3. Give it a map button in `hud.gd` (`MAP_BUTTONS`, `MODE_TITLES`).

Current modes: plan fulfilment, energy & fuels, industrial output, modernisation, productivity, logistics,
pollution, population, satisfaction, dominant industry, main resource deposits, construction under way
(value of unpaid projects), wear of plants, Western machinery installed.

## Geometry
`data/regions.json` has 7 regions (`id`, `name`, `bezirke`, `centroid` [lon, lat]) and the 15 **Bezirke**
(`id`, `name`, `region`, `centroid`, `population_1970`, `pollution_offset`). Every work and deposit references a
Bezirk. The player map finds the Bezirk under the mouse from a Bezirk-ID mask (see `docs/UI.md`, Map) and emits
`bezirk_clicked(id)`; the HUD opens the Bezirk window, whose actions go through
`game.execute({"type": "build", ...})` and `game.execute({"type": "order_machinery", ...})`.
Works founded during the game get coordinates next to their Bezirk's centroid.
On the zoomed-out Europe map a country mask (`art/map/europe_countries_mask.png`) makes the Federal Republic clickable:
`country_clicked("FRG")` opens its window, which reads `game.frg_view()` (comparison, government, relations, mood report).

## Bezirk values and the game
A Bezirk's logistics (national value + region offset + Bezirk offset from rail & road and power stations)
drives the growth of its works; power stations also add a growth bonus. Bezirk mood (housing estates,
Kaufhallen, filters) feeds national satisfaction, population-weighted. Bezirk satisfaction and pollution on the
map are national values plus local deviations.
