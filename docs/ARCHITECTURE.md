# Architecture

The backend is plain GDScript without nodes. The UI (and later AI, scripting, modding)
only talks to **`core/game.gd`**. Everything tunable lives in **`data/*.json`**.

```
data/            static definitions (JSON) – numbers, policies, factories, markets, map modes
core/
  game.gd        facade: commands, yearly tick, queries, save/load, signals
  registry.gd    loads + validates data (read-only at runtime)
  state.gd       creates / serialises the mutable state (one Dictionary tree)
  politburo.gd   faction votes on policy changes (simple gate)
  politics.gd    Politbüro & law-making: members, bills in stages, lobbying, Central Committee, cadres
  rival.gd       the rival in the Politbüro (owned by politics.gd): archetype, power, conspirators, moves, showdown
  events.gd      weekly events and their effects
  map_modes.gd   Bezirk and region values, colours, legends, factory markers for the map
  systems/       stateless functions that transform the state, one per domain
    policy_system.gd        simple reforms: build-up → buff channels
    budget_system.gd        budget settings (set_budget), their mood/science/price effects, budget view
    construction_system.gd  building in the Bezirke (build): fund, overrun, works actions, new works, Bezirk projects
    machinery_system.gd     Western machinery imports (order_machinery): financing, KoKo/COCOM, spare parts
    industry_system.gd      Kombinate and works, wear, growth, productivity, Bezirk and region metrics
    resource_system.gd      deposits per Bezirk, resource balance, plan imports, shortages, breakdowns
    economy_system.gd       growth, national income, the year-end settlement (budget, Valuta, consumption)
    society_system.gd       population, housing, satisfaction, loyalty, emigration
    politics_system.gd      plan, Politbüro backing, Moscow, negotiating power, status
    coldwar_system.gd       tension, defence, border, Eastern bloc, Soviet intervention
    trade_system.gd         markets, quotes, buy/sell, yearly reset
    stock_system.gd         stockpiles (machines by origin, raw, consumer goods)
    principle_system.gd     core laws (data/principles.json): options in force, phase-in, caps, German unification
    plan_system.gd          five-year plans (data/plans.json): plan path, congress promises, verdicts
    race_system.gd          race with the West (data/race.json): 13 countries, 5 categories, Summer Games, prestige, trophies
  modules/       structural decisions, one class per module (see module_base.gd)
ui/              test bench (tabs) – consumes only game.gd
tests/           headless tests – run_tests.sh runs all
```

## Rules
1. **One way in.** Callers change the game only via `game.execute(command)`. They may read `game.state`, but never write it.
2. **Plain state.** `game.state` is a JSON-serialisable Dictionary: no objects, no node references, string keys only. `save_game()` / `load_game()` are therefore trivial and tested.
3. **Deterministic.** Same state + same commands = same result. No randomness yet; when events need it, add a seeded RNG to the state (`state.rng_seed`) and draw only through it.
4. **Data over code.** New factories, markets, policies, map modes, factions: JSON only. New *kinds* of mechanics: a new system or module.
5. **Level 0 = no effect.** Every structural module must be neutral at level 0.

## Yearly tick (`Game.advance_year`)
Order matters; each step writes into a per-year context `t` and finally into `state.macro`.
The economy steps are explained in `docs/ECONOMY.md`.

| # | Step | Reads | Writes |
|---|---|---|---|
| 1 | `PolicySystem.update` | policy intensities | `t.buffs` (channel sums) |
| 2 | `module.apply_buffs` (each module) | module levels | `t.buffs`, module state |
| 2 | `ColdWarSystem.apply_buffs` (not in calibration mode) | defence, border, tension offset, bloc | `t.buffs`, interest surcharge |
| 2 | `BudgetSystem.apply_buffs` | budget settings | `t.buffs` (social → mood/loyalty, science → modernisation, prices → mood) |
| 2 | `PrincipleSystem.apply_buffs` | core laws in force (phase-in) | `t.buffs` |
| 2 | `RaceSystem.apply_buffs` (not in calibration mode) | last year's prestige | `t.buffs` (SAT, LOY, VK, MB) |
| 2 | `ConstructionSystem.apply_buffs` | Bezirk moods, shop supply | `t.buffs` |
| 2 | `MachinerySystem.apply_buffs` | KoKo exposure | `t.buffs.VK`, heat cools, news → events |
| 3 | `IndustrySystem.begin_year` | – | region and Bezirk logistics offsets and Bezirk mood decay |
| 4 | `TradeSystem.begin_year` | stock | `t.trade` (goods released to shops) |
| 5 | `EconomySystem.production` | last year, buffs | works grow (tech, logistics, wear, Bezirk bonus) → `ResourceSystem.balance` (inputs vs. deposits/imports, shortages, breakdowns) → actual output, `t.GO`, `t.NI` |
| 6 | `module.flows` (each module) | `t.NI` | `t.flows` (money/goods) |
| 7 | `EconomySystem.allocation` | budget settings, flows, trade | Western deliveries (`MachinerySystem.year_end`), construction fund (`ConstructionSystem.fund`, finished projects take effect), modernisation, state budget, Valuta account, debt, consumption, wear and technology, logistics |
| 8 | `SocietySystem.update` | allocation | population, housing, satisfaction, loyalty, emigration |
| 9 | `PoliticsSystem.update` | all above | Politbüro, Moscow, negotiating power, status |
| 9 | `ColdWarSystem.end_year` (not in calibration mode) | all above | tension, bloc relations, intervention pressure |
| 9 | `PrincipleSystem.end_year` | all above | core-law phase-in, German unification pressure and status |
| 9 | `PlanSystem.end_year` | all above | adds the year to the running plan (adopts an unproclaimed draft); at its end (1989 for the last) judges every promise → backing |
| 9 | `RaceSystem.end_year` | all above | Games of the year (if not yet decided), our race values, prestige vs. the baseline, sport strength, trophies |
| 10 | `TradeSystem.end_year` | – | yearly market volumes reset |

Then `state.macro` = this year's values, a snapshot goes to `state.history`, events to `state.events`,
and the signals `year_advanced`, `event_raised`, `state_changed` fire.

## Production: bottom-up
**Kombinate** (18) are organisations: one good, own resource inputs, own modernisation effect.
**Works** (26 + one residual unit per region for agriculture, construction and services) belong to a
Kombinat and sit in a **Bezirk** (15, grouped into 7 regions) with coordinates and a workforce.
Each work has a *capacity* (`factories.<id>.output`), an *actual* output (`.actual`) after resource
shortages and breakdowns, a technology level (`.tech`), a wear level (`.wear`, % worn out) and a
workforce. Gross output is the **sum of actual outputs**. Each work's capacity grows by

```
national common growth (base, policies, happiness, loyalty, events, general investment)
+ its own modernisation (tech level and last year's gain)
+ its Bezirk's logistics (national level + region offset + Bezirk offset)
− its wear above the 1970 average
+ its Bezirk's growth bonus (power stations)
```

Works founded during the game live in `state.works_extra` and behave like the historical ones:
iterate with `IndustrySystem.works(st, reg)` and look them up with `work_def(st, reg, id)`.
Productivity = actual output / workforce (thousand M per worker), per work, Kombinat, good, Bezirk and region.
The national modernisation index MG / wear index VG are the output-weighted averages of the works' values.

## Commands (`game.execute`)
Every command returns `{ok: bool, error?: String, ...}` and emits `state_changed` on success.

| type | fields | effect |
|---|---|---|
| `set_budget` | `key` (see `data/economy.json` settings), `value` | budget setting, clamped and snapped to its step |
| `set_policy_level` | `key`, `level` 0–3 | simple reform (Politbüro vote if gate on) |
| `set_policy_intensity` | `key`, `value` 0–1 | raw intensity (tests) |
| `set_module_level` | `key`, `level` 0–3 | structural decision (Politbüro vote if gate on) |
| `buy` | `market`, `good`, `amount` | buys into state stock; pays VM (reserves → debt) or XTR (clearing) |
| `sell` | `market`, `good`, `amount`, `source` = stock/production | sells from stock, or consumer goods from this year's production |
| `release_raw` | `amount` | raw materials from stock ease this year's bottlenecks |
| `build` | `project`, plus `factory` (expand/modernise/overhaul/install, `origin` for install) or `bezirk` (+ `kombinat` for new_works) | starts a building project, paid from the construction fund |
| `prioritise_project` | `id` | moves a project to the front of the funding queue |
| `cancel_project` | `id` | stops a project; money already paid is lost |
| `order_machinery` | `package`, `factory`, `financing` (cash/credit/compensation) | orders a Western machinery package |
| `set_defence` / `set_border` | `level` 0–3 | Cold War settings |
| `bloc_action` | `country`, `action` | Eastern bloc action (once per country and year) |
| `proclaim_plan` | `targets` {growth: 0–2, up to two promises: 0–2} | proclaim the five-year plan before the party congress (`docs/FEATURES.md`) |
| `set_principle` | `category`, `option` | put a core-law option in force directly (scenarios, tests; the player goes through the Politbüro) |

## Queries (read-only)
`year()`, `macro()`, `history()`, `weekly()`, `is_failed()`, `policy_level(key)`, `module_level(key)`,
`politburo_support(key, level, is_module)`, `map_modes()`, `map_mode(id)`, `factory_markers()`, `deposit_markers()`,
`bezirk_metrics()`, `region_metrics()`, `factories_by_region()`, `market_view(market)`, `quote(market, good, amount, side)`,
`budget_view()`, `works()`, `work_def(id)`, `works_cost(factory, action)`, `bezirk_options(bezirk)`,
`construction_view()`, `project_progress(project)`, `build_catalogue()`, `build_sites(project, kombinat)`, `build_targets(action)`, `build_blocker(cmd)`, `machinery_view()`, `machinery_options(factory)`,
`machinery_quote(package, factory, financing)`, `stock()`, `machines_total()`, `kombinate()`,
`productivity_by_good()`, `resource_view()`, `coldwar_view()`.

## Adding things
- **Policy:** entry in `data/policies.json` (`effects` per channel). UI picks it up.
- **Structural module:** entry in `data/modules.json` with `script`, plus `core/modules/<script>.gd` extending `module_base.gd`. Neutral at level 0.
- **Kombinat / work / Bezirk / deposit / resource:** edit `tools/generate_industry_data.py` and run it
  (writes `regions.json`, `factories.json`, `resources.json`). Output shares must sum to 1 and every
  reference must exist (validated at load). Deposit capacities should not bind on the default path
  (`tests/test_resources.gd` checks there are no shortages without player action).
- **Budget setting / budget line:** `settings`, `revenue_lines`, `spending_lines`, `valuta_lines` in `economy.json`;
  the amounts are computed in `EconomySystem.allocation`.
- **Works action / Bezirk project:** `works_actions` / `bezirk_projects` in `construction.json`; effect handling in `ConstructionSystem._complete`.
- **Western machinery package:** `packages` in `machinery.json` (Kombinate it fits, price, lead time, effects, COCOM flags).
- **Race with the West:** countries (with `flag`), categories (historical anchors per country), Summer Games and trophies
  in `data/race.json`. After any change to the economy's default path run `godot --headless --path . -s tools/generate_race_baseline.gd`
  (writes `data/race_baseline.json`; `tests/test_race.gd` fails while it is stale).
- **Market or good:** `data/markets.json`, `data/goods.json`. A market with a new currency needs an account in `state.accounts` and a branch in `TradeSystem.buy/sell`.
- **System:** new file in `core/systems/`, called from `Game.advance_year` at the right step. Document the step in the table above.
