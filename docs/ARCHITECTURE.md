# Architecture

The backend is plain GDScript without nodes. The UI (and later AI, scripting, modding)
only talks to **`core/game.gd`**. Everything tunable lives in **`data/*.json`**.

```
data/            static definitions (JSON) – numbers, policies, factories, markets, map modes
core/
  game.gd        facade: commands, yearly tick, queries, save/load, signals
  registry.gd    loads + validates data (read-only at runtime)
  state.gd       creates / serialises the mutable state (one Dictionary tree)
  scenario_runner.gd   replays lever scenarios (tests, test bench)
  politburo.gd   faction votes on policy changes (simple gate)
  politics.gd    Politbüro & law-making: members, bills in stages, lobbying, Central Committee, cadres
  map_modes.gd   region values, colours, legends, factory markers for the map
  systems/       stateless functions that transform the state, one per domain
    policy_system.gd      simple reforms: build-up → buff channels
    industry_system.gd    regions, Kombinate and works, projects, productivity, region metrics
    resource_system.gd    deposits per Bezirk, resource balance, plan imports, shortages
    economy_system.gd     growth, national income, resources, budget, debt
    society_system.gd     population, housing, satisfaction, loyalty, emigration
    politics_system.gd    plan, Politbüro backing, Moscow, negotiating power, status
    trade_system.gd       markets, quotes, buy/sell, yearly reset
    stock_system.gd       stockpiles (machines by origin, raw, consumer goods)
  modules/       structural decisions, one class per module (see module_base.gd)
ui/              test bench (tabs) – consumes only game.gd
tests/           headless tests – run_tests.sh runs all
```

## Rules
1. **One way in.** Callers change the game only via `game.execute(command)`. They may read `game.state`, but never write it.
2. **Plain state.** `game.state` is a JSON-serialisable Dictionary: no objects, no node references, string keys only. `save_game()` / `load_game()` are therefore trivial and tested.
3. **Deterministic.** Same state + same commands = same result. No randomness yet; when events need it, add a seeded RNG to the state (`state.rng_seed`) and draw only through it.
4. **Data over code.** New factories, markets, policies, map modes, factions: JSON only. New *kinds* of mechanics: a new system or module.
5. **Level 0 = no effect.** Every structural module must be neutral at level 0 so the historical calibration (`tests/test_calibration.gd`) keeps passing.

## Yearly tick (`Game.advance_year`)
Order matters; each step writes into a per-year context `t` and finally into `state.macro`.

| # | Step | Reads | Writes |
|---|---|---|---|
| 1 | `PolicySystem.update` | policy intensities | `t.buffs` (channel sums) |
| 2 | `module.apply_buffs` (each module) | module levels | `t.buffs`, module state |
| 3 | `IndustrySystem.begin_year` | projects | factory tech/output, region offsets |
| 4 | `TradeSystem.begin_year` | stock | `t.trade` (goods released to shops) |
| 5 | `EconomySystem.production` | last year, buffs | work capacities grow → `ResourceSystem.balance` (inputs vs. deposits/imports, shortages) → actual output, `t.GO`, `t.NI` |
| 6 | `module.flows` (each module) | `t.NI` | `t.flows` (money/goods) |
| 7 | `EconomySystem.allocation` | levers, flows, trade | consumption, investment, modernisation, logistics, budget, debt |
| 8 | `SocietySystem.update` | allocation | population, satisfaction, loyalty, emigration |
| 9 | `PoliticsSystem.update` | all above | Politbüro, Moscow, negotiating power, status |
| 10 | `TradeSystem.end_year` | – | yearly market volumes reset |

Then `state.macro` = this year's values, a snapshot goes to `state.history`, events to `state.events`,
and the signals `year_advanced`, `event_raised`, `state_changed` fire.

## Production: bottom-up
**Kombinate** (18) are organisations: one good, own resource inputs, own modernisation effect.
**Works** (26 + one residual unit per region for agriculture, construction and services) belong to a
Kombinat and sit in a **Bezirk** (15, grouped into 7 regions) with coordinates and a workforce.
Each work has a *capacity* (`factories.<id>.output`) and an *actual* output (`.actual`) after resource
shortages. Gross output is the **sum of actual outputs**. Each work's capacity grows by

```
national common growth (base, capital, policies, wear, happiness, loyalty, events)
+ its own modernisation (tech level and last year's gain)
+ its region's logistics (national level + regional offset)
```

With identical works and no shortages this equals the national model exactly (tested to 1e-14).
Productivity = actual output / workforce (thousand M per worker), per work, Kombinat, good and region.
Differences appear only through player actions: factory upgrades, regional projects.
The national modernisation index is the output-weighted average of factory tech levels.

## Commands (`game.execute`)
Every command returns `{ok: bool, error?: String, ...}` and emits `state_changed` on success.

| type | fields | effect |
|---|---|---|
| `set_lever` | `key` (c, h, X, q, m, j, r_mach), `value` | core allocation lever, clamped |
| `set_policy_level` | `key`, `level` 0–3 | simple reform (Politbüro vote if gate on) |
| `set_policy_intensity` | `key`, `value` 0–1 | raw intensity (scenarios, tests) |
| `set_module_level` | `key`, `level` 0–3 | structural decision (Politbüro vote if gate on) |
| `buy` | `market`, `good`, `amount` | buys into state stock; pays VM (reserves → debt) or XTR (clearing) |
| `sell` | `market`, `good`, `amount`, `source` = stock/production | sells from stock, or consumer goods from this year's production |
| `release_raw` | `amount` | raw materials from stock ease this year's bottlenecks |
| `upgrade_factory` | `factory`, `upgrade` (modernise/expand), `origin` (best/cheapest/DOM/EAST/WEST) | starts a project; costs machines + raw |
| `region_project` | `region`, `project` | e.g. rail & road upgrade → regional logistics bonus |

## Queries (read-only)
`year()`, `macro()`, `history()`, `is_failed()`, `policy_level(key)`, `module_level(key)`,
`politburo_support(key, level, is_module)`, `map_modes()`, `map_mode(id)`, `factory_markers()`,
`region_metrics()`, `factories_by_region()`, `market_view(market)`, `quote(market, good, amount, side)`,
`upgrade_cost(factory, upgrade)`, `stock()`, `machines_total()`, `kombinate()`, `productivity_by_good()`,
`resource_view()`, `deposit_markers()`.

## Adding things
- **Policy:** entry in `data/policies.json` (`effects` per channel). UI picks it up.
- **Structural module:** entry in `data/modules.json` with `script`, plus `core/modules/<script>.gd` extending `module_base.gd`. Neutral at level 0.
- **Kombinat / work / Bezirk / deposit / resource:** edit `tools/generate_industry_data.py` and run it
  (writes `regions.json`, `factories.json`, `resources.json`). Output shares must sum to 1 and every
  reference must exist (validated at load). Deposit capacities must not bind on the historical path,
  or the calibration test fails.
- **Upgrade type / region project:** `upgrade_types` / `region_projects` in `factories.json`; effect handling in `IndustrySystem.begin_year`.
- **Market or good:** `data/markets.json`, `data/goods.json`. A market with a new currency needs an account in `state.accounts` and a branch in `TradeSystem.buy/sell`.
- **System:** new file in `core/systems/`, called from `Game.advance_year` at the right step. Document the step in the table above.
