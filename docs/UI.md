# Player UI (`ui/game/`)

Main scene: `ui/game/game_main.tscn` (the old test bench `ui/test_bench.tscn` still runs with F6).

```
GameMain (Node)                 game_main.gd – creates Game + Politics, wires everything
├─ World (Node2D)               world space
│  ├─ MapView (Node2D)          map_view.gd – Europe map (zoomed out) + GDR map (zoomed in, coloured by map mode)
│  └─ Camera (Camera2D)         map_camera.gd – drag (right/middle mouse), wheel zoom to cursor, WASD/arrows
└─ HUD (CanvasLayer, layer 10)  everything drawn above the map
   └─ Root (Control)            hud.gd – top/left/right/bottom bars, screen host, region info
```

The HUD follows the UI prototype **"DDR Strategiespiel – UI Papier"** (claude.ai design canvas,
1920×1080). The base resolution is therefore 1920×1080 (`project.godot`, stretch `canvas_items`/`expand`,
window opens at 1600×900); every HUD position in `hud.gd` is the prototype's pixel position.
Screenshot of the prototype scene: `docs/screenshots/game_main.png`.

| Area (prototype name) | Content |
|---|---|
| Top bar (Kopfleiste) | paper strip (72 px, enlarged from the prototype's 62), ragged lower edge. Left: menu cog · **state budget** (brass M centred on the value and its bar; this year's balance; gold bar = surplus, red bar = deficit, scale 10 % of revenue; change vs. last year) · **Western debt** (red bar = debt ratio of the credit freeze at 1.5; change this year) · date field with 40 year ticks · mood (Plattenbau). Right of centre: national income (M in wreath) + growth · plan fulfilment (plan "5") · Moscow · Politbüro. All values: weekly estimate; tooltips explain. |
| Coat of arms | centred, reaching over the bar (not clickable) |
| Commander's clock | top right (scaled 1.1× from the prototype) = game speed: pause · normal · fast (click again: very fast). Active button has an amber ring. |
| Left bar | seven 72 px buttons (prototype: 62 px): Kombinate · Economy · Politbüro · Foreign affairs · Defence (→ Foreign/military) · Trade · Population (→ Economy/living). Red badges: works below capacity, Politbüro demands, tension ≥ 70, credit freeze. Hover shows the paper bubble with a live line. |
| Build ring | lower left: the big BUILD button (→ Industry/Kombinate). The prototype's four lens buttons were removed – the left bar opens the same screens. |
| Hints | round buttons bottom centre: resource shortage, bill demanded, credit freeze, plan fulfilled / behind, bad status. Click opens the matching screen. |
| Notifications | paper cards under the clock (max. 6, newest on top); `hud.notify(title, text, kind, action)`, kind = bad · good · politburo · info. |
| Map modes | panel lower right: "Map: …", legend (14 swatches or categories), seven buttons: Plan fulfilment · Industry (output → leading industry → modernisation → productivity) · Resources · Energy (energy & fuels → pollution) · Transport · Population · Security (mood). Clicking the active button again switches to its next mode. |
| Kombinat window | `kombinat_window.gd`, prototype "Fenster: Kombinat" (560 px, right of centre). Tabs Overview · Production · Workforce · Expansion. Overview: output + change per year, plan fulfilment, workforce bar (= capacity in use), demand per input (covered / from reserves / short), expansion under way with striped progress, actions **Expand** (largest free works) and **Modernise** (most outdated free works), ✓ closes. Opened from Industry → Details and from the region window. |
| Region window | `region_window.gd`, same frame; opens on a map click: output, plan, workforce, population & mood, transport bar, Kombinate (click → Kombinat window), regional projects. |
| Screens | modal (centred) and side panels (slide in right of the left bar, between top bar and build ring); Esc closes the top-most window. |

### Prototype building blocks (`ui/game/proto/`)
- `paper_box.gd` – StyleBox: tiled paper (`art/ui/paper.jpg`), ragged edge, hard shadow 2/4 px, rim, inner glow. Theme default for PanelContainer, Panel, tooltips, popups.
- `field_box.gd` – StyleBox for fields, tabs and buttons (1.2 px border, top highlight). Gold = active/primary (`#fde3aa`/`#e3a13a`).
- `proto_bar.gd` – Vic3-style bar (dark trough, glossy gold/red/green fill, centred text).
- `frame_button.gd` – button drawn from a rendered prototype frame + icon, with badge.
- `build_ring.gd`, `legend.gd`, `proto_window.gd` (base of the info windows).
- Colour tokens in `game_theme.gd` (PAPER, PAPER_DARK, PAPER_LINE, RULE, INK, ACCENT, BAND, GOLD, GOLD_FILL, GOOD, BAD …). Gains are always green, losses red.

### Assets from the prototype (`art/ui/`)
Pictures: `paper.jpg`, `money_m.png`, `national_income.png`, `plan.png` / `plan_disc.png`, `plattenbau.png` / `plattenbau_tile.png`,
`warning.png`, `wappen.png`, `clock.png`. Symbols `art/ui/icons/*.png` (rendered from the prototype's SVGs, 128 px).
Button frames `art/ui/frames/*.png` (rendered from the prototype CSS at 2×, 8 px padding). All with mipmaps.
Screenshots: `tools/screenshot.gd` (needs a display, e.g. `xvfb-run`), see its header.

## Menu & settings (`ui/game/screens/settings_screen.gd`, `ui/game/settings.gd`)
Opens centred via the MENU button or Esc (when no other window is open); pauses the game and resumes on close
(speed from the Gameplay setting). Pages: Game (resume, quick save/load, new game, quit) · Save & Load
(slots 1–3 + autosave, with in-game date and save time) · Interface (UI scale 80–125 %, notifications panel,
region names) · Display (fullscreen, VSync) · Audio (master/music/effects, stored for later) · Gameplay
(pause on events, yearly autosave, speed after menus). Stored in `user://settings.cfg`; saves in `user://save_slot_N.json`.

## Game time (`ui/game/game_clock.gd`)
Time runs in days; on 31 December the backend simulates the finished year (`game.advance_year()`).
The game starts paused. Speeds: ❚❚ pause, ▶ ~36 s per year, ▶▶ ~18 s, ▶▶▶ ~7 s (`SECONDS_PER_DAY`).
Keys: Space = pause/resume, 1/2/3 = speed. The day of the year is stored in `game.state["clock_day"]`
and saved with the game. Signals: `day_passed(date)`, `speed_changed(speed)` – hook monthly events here later.

## Weekly updates
Every 7 game days `game.sample_week(progress)` simulates the current year on a copy of the state
(`game.project_year()`, nothing is changed) and stores a sample in `game.state["weekly"]`:
levels (national income, debt, population, satisfaction …) move from last year's value toward the
projection; annual rates (growth, budget, revenue/spending, emigration, flats built) show this year's
estimate. Lever changes therefore show up within a week. The year is settled on 31 December as before.
The top-bar statistics show the latest sample, trend arrows compare with four weeks earlier.
All charts plot the weekly samples over real time (`chart.gd`): the line grows from the left,
the axis spans at least five years and extends as the game runs, a red line marks "now".

## Events (`core/events.gd`, `data/events.json`, `ui/game/event_popup.gd`)
Checked weekly. Trigger by date (`year/month/day`) and/or by condition (`stat < value`), once or with a cooldown.
Each event has options with effects: `macro` (added to current values), `lever`, `stock`, `accounts`,
`module`/`policy` (set level), `growth` (one-off growth this year), `faction_discontent`.
The pop-up appears in the middle of the screen (picture area for art, text, one big button per option
showing its effects) and pauses the clock; the previous speed resumes after the choice.
Test events: harsh winter (Jan 1971), VIII. Party Congress (Jun 1971), nationalisation (Feb 1972),
oil price shock (Oct 1973), queues and grumbling (whenever satisfaction < 44, every 3 years at most).

## Screens
Two window types (`kind` in `SCREENS`, hud.gd):

| Type | Base | Behaviour | Used for |
|---|---|---|---|
| **modal** | `screens/screen_base.gd` | centred over the dimmed map, submenu on the left | Politbüro, Economy |
| **side** | `screens/side_panel_base.gd` | slides in from the left next to the button bar (600 px), map stays visible and usable, sections as tabs along the top, fixed summary tiles under the tabs | Industry, Resources, Trade |

Modal: `add_page(id, title, fn)`; side: `add_tab(id, title, fn)` + `build_header(box)` for the tiles.
Open from anywhere with `hud.open(screen_id, page_id)`. Clicking the same side button again closes the panel; Esc closes the top-most window.
Side panels run commands through `run(cmd, ok_text)`, which shows the result at the top of the panel.

- **Industry** (side): tabs Kombinate (filter by good, cards with colour stripe per good, works folded per Kombinat with Modernise/Expand), Regions (cards with logistics/pollution/satisfaction bars, rail & road project), Stockpiles (machines by origin, which machines to use, machine reserve lever, raw release).
- **Resources** (side): tabs Balance (one stacked bar per resource: domestic, plan import, extra RGW, from stock, shortage) and Deposits (grouped by resource, reserves bar, years left, Bezirk).
- **Trade** (side): one tab per market; account tiles (debt/reserves or clearing balance), trade size in lots, goods and resources as cards with Buy/Sell (+ Export from production for consumer goods). Prices in tooltips.

- **Politbüro** (`screens/politburo_screen.gd`, logic `core/politics.gd`): opens from the left bar **or a click on the
  coat of arms**. Pages: Chamber · Draft a bill · Cadres · Pledges & demands · Laws.
  - *Chamber*: seat diagram (`proto/hemicycle.gd`) – the 20 Politbüro members in the two inner rings (initials,
    clickable), the 150 Central Committee seats in six outer rings, one wedge per faction (Economists, Ideologues,
    your cadres, Moscow loyalists, Security; left → right), you on the podium with the tally. With a bill:
    filled seat = for, hollow = against; gold dot = won over, black tag = Stasi file, red cross = enemy.
    Key figures (backing, climate of fear, Stasi capacity, Moscow, your ZK cadres), faction legend, the bill card
    (stage track `proto/stage_track.gd`, expected tally, ZK forecast, session date, convene / postpone / withdraw,
    faction deals) and the member card of the clicked seat (projected vote with reasons, lobbying with chances and costs).
  - *Draft a bill*: category → policy → target level → framing, with a live preview of the vote in the diagram.
  - *Cadres*: ZK seats as a stacked bar, promote cadres against a faction, retire members "for health reasons".
- **Foreign & Defence** (modal): Overview (tension tiles + chart) · Military & border (four levels each, effects shown) ·
  Moscow (intervention risk, Gorbachev switch) · Eastern bloc (country cards with relation/influence bars and actions).
- **Economy** (modal): Overview (tiles + national income, growth, satisfaction/loyalty with unrest line, debt ratio with credit-freeze line) · Income & growth (output, consumption vs. investment, modernisation & logistics, plan fulfilment, growth sources as bars) · Budget & debt (revenue vs. spending, balance & overhang, debt vs. export earnings, subsidies) · Population & living (population, emigration, living conditions vs. expectations, housing) · Plan & levers (the six core levers with explanations).
  Charts use `ui/game/chart.gd` (several series, axes, year labels, legend, optional reference line).

## Art & style
Paper UI after the prototype (reference: Workers & Resources, Victoria 3): paper only for bars, menus and windows
(never the map), dark red title bands, red captions, hard shiny colours for income/efficiency, Oswald headings.
- **Fonts** (`art/fonts/`, OFL): Oswald (headings, `T.head`), PT Sans (body), PT Sans Narrow Bold (numbers, `T.num`).
- **Icons** (`art/icons/`, game-icons.net, CC BY 3.0 – see CREDITS.md): badge style (red square, gold rim, cream glyph),
  goods badges in their good colour (`good_MACH` …), plain glyphs in `art/icons/glyph/`.
  Built by `python3 tools/generate_icons.py` – add an entry to `ICONS` and rerun.
- **Building blocks** in `game_theme.gd`: `title_band`, `section_head`, `tile(…, icon)`, `card(stripe)`, `bar`,
  `button(…, icon)`, `dark_button` (for the bars), `icon(name, size)`.
- Colours and styles live in `game_theme.gd` (`build()` returns a Theme). Replace it with a `.tres` theme later.
- Screens use only theme types (PanelContainer, Button, Label, ProgressBar), so a new theme restyles everything.
- Reusable pieces in `game_theme.gd`: `tile()` (caption + big value), `card(stripe)` (card with colour stripe), `bar()`, colours per good (`GOOD_COLORS`).
- Map: `art/map/gdr_map.png` + bounds in `map_view.gd`.

## Map
Two layers, cross-faded by zoom (thresholds in `art/map/map_layout.json`):
- **Layers (bottom → top):** political Europe map (zoomed out) · natural Europe map (zoomed in: paper-toned land,
  slightly cooler West / warmer East, soft blue sea, printed names removed) · GDR drop shadow + West Berlin fill ·
  GDR Bezirke map · GDR outline · labels (regions, neighbour countries, Baltic Sea, West Berlin in Oswald).
  Zooming out cross-fades smoothly (smoothstep); the background colour blends from the natural to the political sea.
- **Zoomed in:** the GDR map with all Bezirk and Kreis borders. A Bezirk-ID mask (`gdr_bezirke_mask.png`)
  tells for every pixel which Bezirk it belongs to. The shader `map_region.gdshader` tints each Bezirk with
  its region's map-mode colour (palette texture, one colour per Bezirk) and highlights the Bezirk under the mouse.
  Clicking reads the mask → exact Bezirk → region. Works and deposits are placed by lon/lat (rough fit).
- **Zoomed out** (mouse wheel back): the Europe overview. Not clickable; the GDR map fades out.
- **Camera** (`map_camera.gd`): the wheel zooms towards the cursor. Zoom-out stops where the view still fills the
  Europe map (no map edge visible). The camera centre stays over the GDR (+300 world units); that area shrinks as you
  zoom out, so zooming in at one spot and out at another cannot walk the view across the map. Drag / WASD still pan.
  Both maps are aligned, so zooming is continuous. The faded Europe map also frames the GDR when zoomed in.
Signals: `region_clicked(id)`, `region_hovered(id)`, `bezirk_clicked(id)`. Assets: `art/map/README.md`.
