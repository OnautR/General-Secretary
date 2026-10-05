# Player UI (`ui/game/`)

Main scene: `ui/game/game_main.tscn` (the old test bench `ui/test_bench.tscn` still runs with F6).

```
GameMain (Node)                 game_main.gd – creates Game + Politics, wires everything
├─ World (Node2D)               world space
│  ├─ MapView (Node2D)          map_view.gd – Europe map (zoomed out) + GDR map (zoomed in, coloured by map mode)
│  └─ Camera (Camera2D)         map_camera.gd – drag (right/middle mouse), wheel zoom to cursor, WASD/arrows
└─ HUD (CanvasLayer, layer 10)  everything drawn above the map
   └─ Root (Control)            hud.gd – top/left/right/bottom bars, screen host, Kombinat / Bezirk windows
```

The HUD follows the UI prototype **"DDR Strategiespiel – UI Papier"** (claude.ai design canvas,
1920×1080). The base resolution is therefore 1920×1080 (`project.godot`, stretch `canvas_items`/`expand`,
window opens at 1600×900); every HUD position in `hud.gd` is the prototype's pixel position.
Screenshot of the prototype scene: `docs/screenshots/game_main.png`.

| Area (prototype name) | Content |
|---|---|
| Top bar (Kopfleiste) | paper strip (72 px, enlarged from the prototype's 62), ragged lower edge. Left: menu cog · **state budget** (brass M centred on the value and its bar; this year's balance; gold bar = surplus, red bar = deficit, scale 10 % of revenue; change vs. last year) · **Western debt** (red bar = debt ratio of the credit freeze at 1.5; change this year) · date field with 40 year ticks · mood (Plattenbau). Right of centre: national income (M in wreath) + growth · plan fulfilment (plan "5") · Moscow · Politbüro. All values: weekly estimate. **Hover cards**: resting the mouse on a figure shows a card with its breakdown and chart (`hover_cards.gd`, see *Tooltips & hints*); a click opens the matching screen (`STAT_LINKS` in hud.gd). |
| Coat of arms | centred, reaching over the bar (not clickable) |
| Commander's clock | top right (scaled 1.1× from the prototype) = game speed: pause · normal · fast (click again: very fast). Active button has an amber ring. |
| Left bar | eight 72 px buttons (prototype: 62 px): Kombinate · Economy · Politbüro · Foreign affairs · Defence (→ Foreign/military) · Trade · Population (→ Economy/living) · Race with the West (trophy). Red badges: works below capacity, Politbüro demands (+1 while a plot against you is under way), tension ≥ 70, credit freeze. Hover shows the paper bubble with a live line. |
| Build ring | lower left: the big BUILD button opens the **build menu** (below) and switches the map to "Construction under way". BUILD again (or Esc) closes it and returns to the plan map. |
| Build menu | `build_menu.gd`, 1240 px paper window right of the left bar: **what first, then where**. Header tiles: construction fund, what the projects under way need, free this year, under way, late, machine stockpile; *Construction plan ›* opens Economy → Construction. Left: catalogue in three groups – **New works** (one card per Kombinat, grouped by good) · **Bezirk** (rail & road, housing, Kaufhalle, filters, power station, mining field) · **Upgrades** (expand, modernise, overhaul, install stockpiled machines). Middle: the chosen building – description, cost, yearly need from the fund, build time, domestic machines, effects on completion; a new works also shows its capacity, workers and technology and its Kombinat today (output, plan, technology & wear, output per worker, its works, last year's input shortages); *Under way* lists where it is being built with progress. Right: **Where to build** – every Bezirk (project slots, logistics, pollution, mood and the figure that matters: labour pool, deposit and years left, people & flats) or, for upgrades, every works (capacity, technology, wear, price, shortfall), sorted best first (e.g. lowest mood first for housing), unavailable rows greyed with the reason, *Build* per row. A map click while the menu is open highlights that Bezirk's row. **Choose on map** hides the menu and tints the Bezirke (green = can start, grey = not), names them, a banner shows the building and the Bezirk under the mouse; a click builds there and returns to the menu, Esc / *Cancel* goes back. Data: `game.build_catalogue()`, `build_sites(project, kombinat)`, `build_targets(action)`, all using `ConstructionSystem.blocker` – the same rules as the `build` command. Screenshot: `docs/screenshots/game_build.png`. |
| Hints | round buttons bottom centre: plot against you / rival gaining power, resource shortage, bill demanded, credit freeze, plan fulfilled / behind, projects stalled or over budget, bad status. Click opens the matching screen. |
| Notifications | paper cards under the clock (max. 6, newest on top); `hud.notify(title, text, kind, action)`, kind = bad · good · politburo · info. |
| Map modes | panel lower right: "Map: …", legend (swatches or categories), eight buttons: Plan fulfilment · Industry (output → leading industry → modernisation → productivity) · Resources · Energy (energy & fuels → pollution) · Transport · Population · Security (mood) · Construction (construction under way → wear of plants → Western machinery). Clicking the active button again switches to its next mode. Numeric modes colour each Bezirk. Construction sites show a crane badge (with the number of projects) at the Bezirk's centre. |
| Kombinat window | `kombinat_window.gd`, prototype "Fenster: Kombinat" (560 px, right of centre). Tabs Overview · Production · Workforce · Expansion. Overview: output + change per year, plan fulfilment, workforce bar (= capacity in use), demand per input (covered / from reserves / short), project under way with striped progress and its expected finish, actions **Expand** (largest free works) and **Modernise** (most outdated free works), paid from the construction fund, ✓ closes. Expansion tab: Modernise / Expand / Overhaul per works with tech and wear. Opened from Industry → Details and from the Bezirk window. |
| Bezirk window | `bezirk_window.gd`, same frame; opens on a map click when the build menu is closed (`hud.show_bezirk(id, tab)`). Tabs: **Overview** (output, plan, workforce, population & mood & flats, transport and pollution, wear and technology, works → Kombinat window) · **Build** (Bezirk projects with cost, years and machine share: rail & road, housing estate, Kaufhalle, filters, power station, mining field; new works of a Kombinat) · **Works** (expand / modernise / overhaul per works; *Western…* opens the machinery offers of that works with Credit / Cash / Compensation, COCOM tag, price, arrival, effects, spare parts, Order) · **Projects** (everything under way in the Bezirk: progress, paid / cost, overrun, years left, *First* = pay first, *Cancel*; Western orders). Commands: `build`, `prioritise_project`, `cancel_project`, `order_machinery`. |
| Screens | modal (centred) and side panels (slide in right of the left bar, between top bar and build ring); opening one closes the build menu. Esc closes the top-most window (placement first, then screen, info window, build menu, side panel). |

### Tooltips & hints
- **Delayed tooltips** everywhere (Godot's tooltip delay, paper `TooltipPanel` from the theme): buttons, bars, tabs and
  page buttons explain themselves. Page / tab tips come from `help.gd` `PAGES` (keyed by the screen's `icon_name`).
- **Hover cards** of the top bar (`hover_cards.gd`, shown through `proto/tip_area.gd`, whose `builder` returns a Control):
  state budget (revenue and expenditure lines, overhang, state debt, revenue & spending chart) · Western debt (debt now and
  at year end, debt ratio, reserves, hard-currency income and spending, debt-ratio chart) · date (days to settlement, speed,
  status) · mood (loyalty, living conditions vs. expectations, emigration, housing, satisfaction chart) · national income
  (consumption/investment, NI chart, sources of last year's growth) · plan (Kombinate furthest behind, plan chart) ·
  Moscow (pressure, tension, chart) · Politbüro (faction discontent and demands, bills, backing chart). The charts are the
  same weekly `chart.gd` charts as on the Economy screen.
- **The little "i"** (`proto/info_dot.gd`, `T.info(text)`) marks things that need an explanation: tile captions
  (`T.tile` looks the caption up in `help.gd` `TERMS`, or takes `tip`), section heads (`section(parent, text, tip)`),
  budget columns, key rows of the Kombinat / Bezirk windows (`key_row(…, tip)`), the map-mode title (`help.gd` `MAP_MODES`).
  `T.with_tip(control, text)` adds a plain tooltip to a label or bar.
- While time runs, the weekly refresh skips a window under the mouse (it refreshes when the mouse leaves), so tooltips
  inside screens stay readable; commands still refresh at once.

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
estimate. Budget changes therefore show up within a week (the budget pages even at once). The year is settled on 31 December as before.
The top-bar statistics show the latest sample, trend arrows compare with four weeks earlier.
All charts plot the weekly samples over real time (`chart.gd`): the line grows from the left,
the axis spans at least five years and extends as the game runs, a red line marks "now".

## Events (`core/events.gd`, `data/events.json`, `ui/game/event_popup.gd`)
Checked weekly. Trigger by date (`year/month/day`) and/or by condition (`stat < value`), once or with a cooldown.
Each event has options with effects: `macro` (added to current values), `budget` (added to a budget setting), `stock`, `accounts`,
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

- **Industry** (side): tabs Kombinate (filter by good, cards with colour stripe per good, works folded per Kombinat with tech, wear, Western installations and Expand / Modernise / Overhaul / Install / Western…), Bezirke (cards with logistics / pollution / wear / mood bars and projects under way; Open → Bezirk window), Stockpiles (machines by origin, which machines to install first, raw release).
- **Resources** (side): tabs Balance (one stacked bar per resource: domestic, plan import, extra RGW, from stock, shortage) and Deposits (grouped by resource, reserves bar, years left, Bezirk).
- **Trade** (side): one tab per market; account tiles (debt/reserves or clearing balance), trade size in lots, goods and resources as cards with Buy/Sell (+ Export from production for consumer goods). Prices in tooltips.

- **Politbüro** (`screens/politburo_screen.gd`, logic `core/politics.gd`): opens from the left bar **or a click on the
  coat of arms**. Pages: Chamber · Laws · Cadres · Rival · Pledges & demands · Bill history.
  - *Chamber*: seat diagram (`proto/hemicycle.gd`) – the 20 Politbüro members in the two inner rings (initials,
    clickable), the 150 Central Committee seats in six outer rings, one wedge per faction (Economists, Ideologues,
    your cadres, Moscow loyalists, Security; left → right), you on the podium with the tally. With a bill:
    filled seat = for, hollow = against; gold dot = won over, black tag = Stasi file, red cross = enemy.
    Key figures (backing, climate of fear, Stasi capacity, Moscow, your ZK cadres), faction legend, the bill card
    (stage track `proto/stage_track.gd`, expected tally, ZK forecast, session date, convene / postpone / withdraw,
    faction deals) and the member card of the clicked seat (projected vote with reasons, lobbying with chances and costs).
  - *Laws*: a board of the 7 core laws (card: area, option in force, phase-in, reforms in force, pending bill) and the
    German unification meter. A card opens that core law's screen: its options listed vertically (the one in force
    marked; closed rows show who is for/against and the unification push) and below them **only the reforms that
    exist under the option in force**. *Propose* / *Change* unfolds a row in place into the bill: chips (factions,
    break with the current line, unification, Moscow, phase-in), what the option allows / abolishes, target level,
    framing, the vote preview in a small seat diagram, *Table the bill*. The unfolded row is scrolled into view.
    The board opens with the *Public opinion* panel (four grievances with bars, what the people want, the causes, and
    how much the people's voice counts now); option rows and the bill preview say how the people receive a law and how
    many votes that moves.
    A law being passed has a gold outline with a glow – on its board card (with a stage track) and on its option or
    reform row (stage track, next phase and date, momentum bar, *Follow it in the chamber*). The chamber shows bills
    in all phases; law events and the *Law proclaimed* popup (coat of arms, seal, votes) use the event popup.
  - *Bill history*: every bill with its log, and the Politbüro log.
  - *Cadres*: ZK seats as a stacked bar, promote cadres against a faction, retire members "for health reasons".
  - *Rival* (`screens/rival_page.gd`, logic `core/rival.gd`): the dossier (portrait, invented name, office, archetype and
    epithet, chips: heir · moves on <date> · watched · Stasi file · Moscow's friend), his power as a bar (a hatched range
    unless watched), what feeds him per month (conspirators "?" unless watched), known conspirators with *Win back* and
    its chance, "If it came to a vote today" (exact under a watch, else "at least"), his moves; right: your moves as cards
    (Stasi watch, kompromat, send abroad, heir, strike first, rally) with cost, text and why not. Without a rival: where
    pressure is building (one card per archetype with a bar and what feeds it) and the rivals who fell. In the chamber the
    rival's seat has a red ring and a dagger badge, known conspirators a red dot; a plot shows a banner above the chamber.
    Rival events use the event popup. Screenshot: `tools/screenshot.gd -- out.png rival <archetype|none> [days] [watched|chamber]`.
- **Race with the West** (`screens/race_screen.gd`, logic `core/systems/race_system.gd`, modal; pieces in `proto/race_widgets.gd`,
  `proto/flag.gd`, `race_chart.gd`). Pages:
  - *Scoreboard*: the duel with the Federal Republic (flags, categories won as a big count-up score, a red/blue segment bar,
    a verdict line) · overall rank as a big medal with ribbons that pops in (gold/silver/bronze for 1–3), change since last year,
    place in the Eastern bloc · prestige on a dial that swings in, its effects next year and where it comes from · one tile per
    category (rank medal, ▲▼ change, value, gap to the FRG in green/red, GDR–FRG sparkline drawing in, leader; a click opens
    its chart) · the last Games on a podium with flags, the next Games with a day countdown and our expected medals · the trophy shelf.
  - *League table*: all 13 countries sorted by points (13 for first … 1 for last per category): rank medal, change, flag, bloc,
    a rank medal per category, points bar; our row gold with a glow. A click pins a country into the charts.
  - *Charts*: pin chips (flags) + East / West / Clear; one race chart per category and prestige. Emphasis instead of a rainbow:
    GDR red (thick, glow, end dot), FRG blue, every other country quiet grey (West solid, East dotted); pinned and hovered
    countries turn dark with an end label next to their last point. Hover: crosshair and a ranked tooltip of all 13. Axis
    1970–1990 – the race runs to the end. Colours validated for colour blindness (dataviz validator).
  - *Olympics*: sports programme (strength bar, funding −/+ = `set_budget sport`, sports medicine status), golds per Games
    (GDR · USSR · USA · FRG, labelled bars), one medal table card per Games (stamp with our place, top 8 with flags and medal
    discs, boycott notes; future Games show our expected medals).
  - *Trophies*: 14 trophies, won ones gold with sparkles and the year.
  - Popups: the Summer Games on their day (a stamp "SECOND IN THE WORLD!", three big medals counting up, the top five
    with flags) – `event_popup.gd` `_olympics`; trophies as gold notification cards (kind `trophy`). Events: Sparwasser 1974,
    State Plan 14.25 (1974), Sigmund Jähn 1978, Moscow's boycott 1984, the megabit chip 1988.
  - Screenshots: `tools/screenshot.gd -- out.png race <page> [days] [years] [focus]`, `racegames <year>`.
- **Foreign & Defence** (modal): Overview (tension tiles + chart) · Military & border (four levels each, effects shown) ·
  Moscow (intervention risk, Gorbachev switch) · Eastern bloc (country cards with relation/influence bars and actions).
- **Economy** (modal, the State Planning Commission; see `docs/ECONOMY.md`). Budget and hard-currency pages show this year's estimate (`game.budget_view()`), so every −/+ change shows up at once.
  - *Overview*: tiles (national income, growth, satisfaction, budget, Western debt, wear) and four charts.
  - *State budget*: revenue and expenditure lines with share of NI, −/+ steppers for every setting (profit levy, price policy, social, housing, transport & energy, science, maintenance, modernisation, construction fund), balance, overhang and state debt.
  - *Hard currency*: Valuta income and spending lines (export drive and consumer imports adjustable), debt, debt ratio, reserves, balance; credit-freeze warning.
  - *Western machinery*: catalogue of packages (COCOM · via KoKo marked), works picker, Credit / Cash / Compensation buttons with price and conditions in the tooltip; orders, installations, compensation deals; KoKo heat.
  - *Construction*: fund vs. what the projects need, domestic machines used, construction / maintenance / modernisation steppers, projects in queue order with progress, overrun, *Bezirk* / *First* / *Cancel*.
  - *Growth & output*: output, consumption vs. investment, technology & wear, plan fulfilment, growth sources as bars.
  - *Five-Year Plan* (`screens/plan_page.gd`): before a party congress the draft – growth (modest / as planned / bold) and
    up to two promises, every level with what it means today, the congress's reaction, *Proclaim the plan*; the running plan's
    promises with progress bars (on track / behind); past plans with verdict stamps. A HUD hint and a popup at the start of a
    congress year lead here; a judged plan shows a popup with every promise kept or broken.
  - *Population & living*: population, emigration, living conditions vs. expectations, housing (with housing and social steppers).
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
  its own map-mode colour (palette texture, one colour per Bezirk; categorical modes too) and highlights the Bezirk
  under the mouse. Clicking reads the mask → exact Bezirk → Bezirk window. Works and deposits are placed by lon/lat (rough fit).
- **Zoomed out** (mouse wheel back): the Europe overview. Not clickable; the GDR map fades out.
- **Camera** (`map_camera.gd`): the wheel zooms towards the cursor. Zoom-out stops where the view still fills the
  Europe map (no map edge visible). The camera centre stays over the GDR (+300 world units); that area shrinks as you
  zoom out, so zooming in at one spot and out at another cannot walk the view across the map. Drag / WASD still pan.
  Both maps are aligned, so zooming is continuous. The faded Europe map also frames the GDR when zoomed in.
Signals: `region_clicked(id)`, `region_hovered(id)`, `bezirk_clicked(id)`. Assets: `art/map/README.md`.
