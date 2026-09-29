# Map interface

The map UI never calculates anything. It asks the backend for **values, colours and legends**
and draws them. The current test bench uses a schematic map (circles at region centroids);
a real map replaces only the drawing, not the calls.

## Calls

```gdscript
game.map_modes()        # -> [{id, name}, ...]   (for the mode selector)
game.map_mode(id)       # -> result below
game.factory_markers()  # -> [{id, name, region, bezirk, kombinat, good, coords: [lon, lat], output, tech}, ...]
game.deposit_markers()  # -> [{id, name, resource, bezirk, coords (Bezirk centroid), reserves}, ...]
game.region_metrics()   # -> {region_id: {output, workers, productivity, tech, logistics, pollution, population,
                        #                 satisfaction, dominant_good, by_good, factories, deposits, main_resource}}
game.factories_by_region()  # -> for the region panel when a region is clicked
```

`map_mode(id)` returns:

```gdscript
{
  "mode": "logistics", "name": "Logistics & supply", "kind": "numeric",   # or "categorical"
  "regions": {
    "LAU": {"value": 63.7, "label": "64", "t": 0.64, "color": Color(...)},   # t = 0..1 position on the scale
    ...
  },
  "legend": {"min": 0, "max": 100, "min_label": "0", "max_label": "100", "colors": [Color, Color], "higher_is_good": true}
  # categorical: "legend": {"categories": {"MACH": "#1565c0", ...}}
}
```

Refresh the map on `game.state_changed`.

## Adding a map mode
1. If the value exists in `region_metrics()`, only add an entry to `data/map_modes.json`:
   ```json
   {"id": "tech", "name": "Modernisation", "metric": "tech", "format": "%.0f",
    "scale": "auto", "palette": ["#f3eef8", "#6a3d9a"], "higher_is_good": true}
   ```
   `scale`: `"auto"` (min–max over regions) or `[min, max]`.
2. If it is a new value, compute it in `IndustrySystem.region_metrics()` first.

Current modes: output, modernisation, productivity, logistics, pollution, population, satisfaction,
dominant industry, main resource deposits.

## Geometry (for the real map)
`data/regions.json` has 7 regions (`id`, `name`, `bezirke`, `centroid` [lon, lat]) and the 15 **Bezirke**
(`id`, `name`, `region`, `centroid`). Every work and deposit references a Bezirk, so a map can be drawn
at Bezirk level (15 shapes) or region level (7 shapes). Plan for the real map:
- Draw region shapes as `Polygon2D` (or one texture with a region-ID colour mask).
- Store the outline per region as `"shape": [[lon, lat], ...]` in `regions.json`; the backend ignores it.
- Project lon/lat with one shared function in the UI (the test bench uses a simple linear projection over lon 9.8–15.2, lat 50.1–54.8).
- Factories are placed by `coords` from `factory_markers()`.
- Clicking a region → `game.factories_by_region()[id]` and `game.region_metrics()[id]` for the side panel;
  region actions go through `game.execute({"type": "region_project", ...})`.

## Regional values and the game
Region logistics already affects the growth of the factories in that region.
Regional satisfaction and pollution are display values for now (national value + local deviation);
when they should affect gameplay, add it in `IndustrySystem` / `SocietySystem` and keep the national
value as the population-weighted average.
