# Economy

The national economy: production, the state budget, the hard-currency (Valuta) account, construction in
the Bezirke and Western machinery imports. Money is in bn M (Mark), hard currency in bn VM (Valutamark).
All numbers live in `data/economy.json`, `data/construction.json` and `data/machinery.json`.

| File | Job |
|---|---|
| `core/systems/economy_system.gd` | growth, national income, the year-end settlement (`production`, `allocation`) |
| `core/systems/budget_system.gd` | budget settings, `set_budget`, their mood/science/price effects, `budget_view()` |
| `core/systems/construction_system.gd` | the `build` command, the construction fund, project effects, new works |
| `core/systems/machinery_system.gd` | the `order_machinery` command, KoKo/COCOM, deliveries, spare parts |
| `core/systems/industry_system.gd` | works, wear, Bezirk and region metrics |

## Production (tick step 5, `EconomySystem.production`)
Every works grows its capacity by a common rate plus its own terms (`IndustrySystem.grow`):

```
common    = enterprise investment + policies (TFP) + mood + loyalty + events
own       = technology level and last year's technology gain
          + logistics of its Bezirk (national LS + region offset + Bezirk offset)
          − wear above the 1970 average
          + Bezirk growth bonus (power stations)
```

`ResourceSystem.balance` then limits each works to what its inputs allow and removes the output lost to
**breakdowns** in worn plants (from 60 % wear, 1.2 % output per point, at most 50 %).
Gross output GO = Σ actual output; national income NI = GO × (1 − material intensity).
`macro.growth_parts` keeps every term (output-weighted), shown on Economy → Growth & output.

**There is no growth for free.** The economy grows only from investment:
- *Enterprise investment* – works invest the part of their profit the state leaves them: growth =
  `ent_invest_growth` (0.4) × last year's enterprise investment ÷ NI (`macro.ent_share`). At the default profit levy
  (80 %) that is about +1.3 % a year; a lower levy means more growth but less state revenue.
- *Your buildings* – new works, expansions, overhauls, modernisation, power stations, railways (`docs/ECONOMY.md`,
  "What a building brings").
- *Budget choices* – maintenance above the default lowers wear, modernisation above upkeep raises technology,
  infrastructure raises logistics, science makes modernisation work better.

The budget line *Technology upkeep (domestic machines)* is upkeep: at the default 3.5 % it just holds technology
against its 5 % yearly decay. Without any player action growth starts near +1 % and sinks below zero as plants
wear out, logistics decay and the events of the 1970s hit.

## Settings (`state.budget`, command `set_budget`)
`{"type": "set_budget", "key": …, "value": …}` clamps to `min`/`max` and snaps to `step`
(`data/economy.json` → `settings`). Shares are shares of NI.

| key | default | range | effect |
|---|---|---|---|
| `levy` | 80 % | 50–95 % | profit transferred to the state; the rest stays with the Kombinate (60 % repairs, 40 % small upgrades) |
| `prices` | 0 | 0–3 | consumer price policy: turnover tax up, subsidies cut, purchasing-power overhang absorbed – mood down, and every rise costs mood once more |
| `social` | 19 % | 14–26 % | pensions, health, education: mood and loyalty (±1.2 / ±0.3 per point from 19 %) |
| `housing` | 7 % | 3–12 % | nationwide flat building |
| `infrastructure` | 2.5 % | 1–5 % | national logistics |
| `science` | 2 % | 1–5 % | modernisation effect (+12 % per point) and a little growth |
| `maintenance` | 4.5 % | 2–9 % | repairs against wear (with the Kombinate's own repairs) |
| `modernisation` | 3.5 % | 1–8 % | domestic machines installed across all works – limited by machine-building output |
| `construction` | 4 % | 0–12 % | the construction fund for your projects (below) |
| `cons_imports` | 0.5 VM | 0–4 VM | Western consumer goods: each VM puts 2.5 bn M of goods into the shops |
| `export_push` | 0 % | 0–6 % | extra exports to the West at 80 % of the price: VM in, goods out |

`BudgetSystem.apply_buffs` (tick step 2) turns social spending, science and the price level into buff channels.

## Year-end settlement (tick step 7, `EconomySystem.allocation`)
In this order:

1. **Western machinery** – `MachinerySystem.year_end`: deliveries, credit payments due, spare parts,
   compensation goods. Deliveries raise export profitability (Rent).
2. **Domestic machines and construction** – machine supply = 25 % of the machine-building works' output – the ceiling on how much can be built and modernised a year.
   The construction fund (`construction` × NI) pays the projects first (`ConstructionSystem.fund`); what they do
   not use stays in the budget (`macro.fund_unused`) – an idle fund is no cost, but no growth either.
   Modernisation gets what machines are left (0.8 bn M machines per bn M); a shortfall raises an event.
3. **State budget**
   - Spending lines: subsidies (grow 6.5 % a year unless the price policy cuts them), social, housing,
     defence (Cold War defence level), administration (plus reform costs), infrastructure, science,
     maintenance, modernisation, construction.
   - Revenue lines: profit transfers (levy × margin × NI; the margin falls with wear and rises with technology),
     turnover tax (on consumption, higher with the price policy), taxes & social insurance, production fund levy
     (on capacity), other (reserves sold, private firms, module income).
   - Balance = revenue − spending. A deficit is money without goods: the **purchasing-power overhang** (KU)
     grows, and the state's internal debt with it.
4. **Hard-currency account** (bn VM)
   - Income: plan exports (share of NI × Rent), export drive, special deals (modules), world-market sales.
   - Spending: plan imports, consumer imports, Western machinery on credit, spare parts, interest on the debt
     (historical rate + Cold War tension).
   - A surplus repays debt, then fills the reserves. A deficit draws the reserves, then adds debt.
   - **Credit freeze** (debt ÷ export earnings ≥ 1.5 last year): no new debt. The gap is closed by cutting
     consumer imports, then spare parts (installed Western machines decay), then plan imports (production suffers).
5. **Consumption** C = NI − productive uses (housing, infrastructure, science, defence, administration,
   maintenance, modernisation, construction, enterprise repairs and upgrades)
   − export drive − compensation goods − consumer goods exported + goods released from stock + consumer imports.
6. **Wear and technology** (`IndustrySystem.update_capital`): every works' wear moves by
   `1.0 − 0.6 × repairs ÷ (8.5 % of NI)` points (kept between 5 and 95); technology gains the nationwide
   modernisation points and depreciates 5 %. MG / VG = output-weighted technology / wear.

The snapshot in `macro` (and `history`) keeps every line: `rev_lines`, `exp_lines`, `vm_in`, `vm_out`,
`vm_balance`, `vm_reserves`, `internal_debt`, `machines` {supply, construction, modernisation, wanted},
`construction_spent`, `ent_share`, `fund_unused`, `flats_extra`, `compensation_goods`.

`game.budget_view()` simulates the running year on a copy (`project_year`) and returns the settings with
their ranges plus this year's estimate of every line – the Economy screen shows changes at once.

## Construction (`data/construction.json`, command `build`)
Ordered from the build panel (BUILD: pick the building, then click the Bezirk or works on the map) or from a
Bezirk's window (click it on the map). At most 4 projects per Bezirk, one of each kind. `ConstructionSystem.blocker`
holds these rules for the command and the menu alike.

```
{"type": "build", "project": "expand" | "modernise" | "overhaul", "factory": id}
{"type": "build", "project": "modernise", "factory": id, "stock": true}   # stock: false = always pay from the fund
{"type": "build", "project": "install", "factory": id, "origin": "best" | "cheapest" | "DOM" | "EAST" | "WEST"}   # kept for scripts
{"type": "build", "project": "new_works", "bezirk": id, "kombinat": id}
{"type": "build", "project": <Bezirk project>, "bezirk": id}
{"type": "prioritise_project", "id": n}     # pay it first
{"type": "cancel_project", "id": n}         # money already paid is lost
```

| Project | Cost | Years | Effect on completion |
|---|---|---|---|
| Expand | 10 % of capacity (min 0.15) | 2 | capacity +10 %, workers +5 % (from the region's residual economy), wear −4 |
| Modernise | 6 % of capacity (min 0.08) – or free from the stockpile | 1 | technology + 2 × cost ÷ value added × 100 × the Kombinat's modernisation gain × (1 + science). When the machine stockpile covers 6 % of the works' capacity, the machines are taken from it instead (best quality first, no money): technology from quality-weighted machines (Western ×2.4, Soviet ×0.9) |
| General overhaul | 5 % of capacity (min 0.06) | 1 | wear −20 |
| New works | 2.0 bn M | 3 | a new works of the Kombinat: capacity 1.5 bn M, wear 15, technology = Kombinat average + 10; not for mining and energy |
| Rail & road | 0.8 | 2 | Bezirk logistics +20 (decays 3 %/yr) – pays off only where logistics fall below 50 |
| Housing estate | 1.5 | 2 | flats (1.5 × the budget housing rate), Bezirk mood +6 |
| Kaufhalle & services | 0.8 | 1 | Bezirk mood +3, shop supply |
| Filters & sewage | 0.7 | 2 | Bezirk pollution −10, national environment +1.5, mood +3 |
| Heating power station | 2.2 | 3 | logistics +5, growth +0.8 %/yr for the Bezirk's works, pollution +4 |
| New mining field | 2.0 | 3 | needs a deposit: extraction capacity +20 %, reserves +15 % |

**Funding.** Every year-end the fund pays the projects in queue order, each at most cost ÷ years, and each
also needs its `machine_share` of the payment as domestic machines. A project that gets less than half of what it
needs **overruns**: its cost rises by 4 % of itself. A project is finished when it is fully paid; modernisations
from the stockpile finish after one year. Progress, years left and the yearly need are in `game.construction_view()`.
Bezirk mood decays 10 % a year and feeds national satisfaction (population-weighted).

**What a building brings** – `game.build_estimate(cmd)` (`ConstructionSystem.estimate`) applies the finished
effect to a copy of the industry state and lets both copies grow 15 years by the game's own rules (offset decay,
`IndustrySystem.grow`, ageing). It returns the average extra national income a year (`gain`), the years after
completion until that repays the cost (`payback`, −1 = not within 15 years), and the Bezirk mood and flats. The
build panel and the map show these numbers. Buildings are the engine of growth (there is no base growth), so they pay back fast: modernise ~3 years,
expand ~3, overhaul ~4, new works 4–7 (by Kombinat), power station 7–13; rail & road only once logistics fall
below 50. Domestic machines limit how much can be built at once. Simulated 1971–85 (19 years, no events or
Politbüro sessions): doing nothing grows +0.5 % a year on average and is ousted in 1981; an active builder at the
default fund grows +3.0 %, raising the fund to ~9 % +3.9 %, fund plus a gently lower profit levy +4.4 % (accelerating
to 5–6 % in the 1980s) – all three survive to 1989. The plan expects +3 % a year (`plan_g`).

## Western machinery (`data/machinery.json`, command `order_machinery`)
`{"type": "order_machinery", "package": id, "factory": id, "financing": "cash" | "credit" | "compensation"}`

- **Packages** fit certain Kombinate (CNC tools, microelectronics, computers, chemical plant, rolling mill,
  engine licence, textile machinery, mining equipment, printing & packaging). Price in bn VM =
  `base_vm + vm_per_output × capacity`, × 0.8–1.3 with negotiating power. Delivered after the lead time: Balanced so a package bought on credit is repaid from the extra exports only after 10–12 years: a decade of extra
  debt for lasting technology.
  technology (× modernisation gain), capacity and less wear. One order per package and works at a time.
- **Financing** – *cash*: paid at once from the reserves. *Credit*: paid on delivery with new debt; impossible
  during a credit freeze (a credit order arriving in a freeze is paid from reserves or held back a year).
  *Compensation*: no hard currency – the works pays back goods worth price × 1.3 over 4 years (they leave
  consumption); only packages whose supplier takes goods, never KoKo deals.
- **COCOM and KoKo** – COCOM-listed packages, and "sensitive" ones while tension ≥ 70, only come through
  Kommerzielle Koordinierung: price × 1.5, one year slower, and each deal adds **heat** = 0.3 × tension ÷ 50.
  Heat halves every year. At heat 1 the deal is **exposed**: heat resets, tension +6, negotiating power −12
  (fading 40 %/yr), pending KoKo deliveries slip a year.
- **Spare parts** – every installation costs 9 % of its price in VM a year. Parts cut in a credit freeze cost
  each installation up to 3 technology points a year.

`game.machinery_quote(package, factory, financing)`, `game.machinery_options(factory)` and
`game.machinery_view()` feed Economy → Western machinery.

## Tests
`tests/test_economy.gd` (baseline, accounting identities, every setting's reaction, save/load),
`tests/test_construction.gd` (funding, overrun, queue, works actions, installs, new works, housing, limits),
`tests/test_machinery.gd` (quotes, all three financing types, KoKo heat and exposure, spare parts, save/load).
They check mechanics and direction, not balance: the magnitudes are first guesses.
