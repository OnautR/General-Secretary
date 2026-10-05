# GDR Strategy – Core (Godot 4.3+)

Backend for the GDR strategy game plus a test bench UI.
Open the folder in Godot 4.3 or newer and press Play.

- **Architecture, tick order, commands:** `docs/ARCHITECTURE.md`
- **Economy (budget, hard currency, construction, Western machinery):** `docs/ECONOMY.md`
- **Map interface (map modes, markers, geometry plan):** `docs/MAP_INTERFACE.md`
- **Trade, industry, Politbüro, Cold War:** `docs/FEATURES.md`
- **Player UI:** `docs/UI.md`

## Test bench tabs
- **Economy** – budget settings, 18 key numbers with trend arrows, growth breakdown, 6 graphs.
- **Policies** – structural decisions and reforms with Off/1/2/3, plain-language arrows, expected Politbüro vote.
- **Industry** – Kombinate with their works (Bezirk, workforce, productivity), expand / modernise / overhaul / install, Bezirk projects.
- **Resources** – yearly balance per resource (domestic, demand, plan and extra imports, shortage, stock) and deposits per Bezirk.
- **Trade** – one tab per market (Western markets / RGW) with goods and resources in lots, prices, account and buy/sell.
- **Map** – schematic map with all map modes and factory markers.
- Top bar: advance year (or five), new game, save/load (`user://save.json`).

## Tests
```
./run_tests.sh [path-to-godot]   # or single: godot --headless --path . -s tests/test_economy.gd
```
| Test | Checks |
|---|---|
| test_economy | 1971–80 baseline, budget and Valuta lines add up, every budget setting's effect, budget view is an estimate, save/load |
| test_construction | construction fund pays cost ÷ years, overrun without money, queue & prioritise, cancel, expand / modernise / overhaul / install, new works, housing estate, mining field, limits per Bezirk, build menu queries (catalogue, sites, works targets agree with the command) |
| test_machinery | quotes and conditions, cash / credit / compensation, credit freeze, KoKo price, delay, heat and exposure, spare parts missing, save/load |
| test_modules | every structural decision at levels 1–3 |
| test_trade | payments, stock, price response, no Western machines on the market, RGW limit, Moscow reaction, goods reaching shops |
| test_industry | costs scale with capacity, modernisation, wear and breakdowns, Bezirk logistics, Bezirke add up to regions |
| test_resources | no shortages without player action, productivity by Kombinat, extra imports, depletion → shortage, market purchase fixes it |
| test_coldwar | tension, defence (spending, consumption, balance), border, intervention, Eastern bloc, arms exports |
| test_save_load | save mid-game (with projects, new works, machinery orders), load, continue → identical |
| test_politburo | framing, lobbying, deals & pledges, unanimity → acclamation, split vote → Central Committee, sessions, Stasi & kompromat, cadres, retirement, congress, save/load |
| test_principles | core laws: historical defaults, phase-in, caps on reforms, defence doctrine cost, bills with per-option support and break penalty, Gorbachev's Moscow, German unification, Soviet intervention, save/load |
| test_law_passage | phases take time (Politbüro → Central Committee 35 days → Volkskammer 21 days → 1 January), proclamation, momentum, Volkskammer balks, law events fit the bill, choices move momentum |
| test_rival | nobody rises at once, someone by 1975, never a real person; the archetype follows your decisions (Moscow, plan, reforms, grumbling); power grows with failures and grudges; conspirators vote against bills; Stasi watch, win back, recruitment; showdown lost → Ousted for good, won → he falls; send abroad, heir, strike first, kompromat; events and their options; determinism, save/load |
| test_plan | without plans the historical path; draft open in a congress year, adopted as drafted on the congress day; invalid proclamations refused; a modest plan: lower path, better plan fulfilment, the congress disappointed, a kept promise; a bold plan: backing and expectations now, broken growth promise angers the economists and feeds a rival; the last plan judged in 1989 |
| test_race | 13 countries × 5 categories; default game: prestige zero, values match race_baseline.json, historical medals and the 1984 boycott; ranks, overall table, duel; trophies at baseline; sports funding → golds and prestige → mood and negotiating power, cuts the opposite; Games decided on their day, once; sports medicine and the boycott through events; deterministic scandals; view; save/load |
| test_public_opinion | grievances follow the state with causes, laws answer them, only realistic factions listen, discontent raises the weight, votes and Volkskammer move |
| test_map_modes | every mode colours every region and Bezirk; construction, wear and Western machinery modes react |
| test_ui | test bench loads, every tab works |
| test_hud | player HUD: bars, map buttons, Kombinat window, Bezirk window tabs, build menu (groups, Build per Bezirk / works, map pick, placement on the map), machinery order, Economy pages, Industry tabs, Politbüro, clock, top-bar hover cards and their click links, tile tooltips |

## Data generation
Kombinate, works, Bezirke and resources are generated by `tools/generate_industry_data.py` (edit there, then run it).

## Notes for AI-assisted work
- Target **Godot 4.x** syntax (tested with 4.3). Never name a method `_set` / `_get` (reserved).
- Do not use `:=` on values read from a Dictionary (type cannot be inferred) – declare the type.
- Change the game only via `game.execute()`; keep `core/` free of nodes and UI.
- After changing formulas, run `./run_tests.sh`. The tests check mechanics and direction, not exact values.
