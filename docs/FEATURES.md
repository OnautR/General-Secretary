# Feature notes: trade, industry, Politbüro

## Goods and stockpiles
Three goods, all measured in bn M of domestic value: **machines** (kept by origin DOM/EAST/WEST because
quality differs: 1.0 / 0.9 / 2.4), **raw materials & energy**, **consumer goods**. Start stock: 0.5 machines, 2.0 raw.

Sources: trade, and the lever `r_mach` (share of domestic machine output put into the reserve instead of
being installed evenly across all factories). Uses: factory upgrades, regional projects, `release_raw`
(eases this year's bottlenecks), selling. Consumer goods in stock are released to the shops at the next tick
(more consumption, sales revenue for the budget, lower purchasing-power overhang).

## Markets (separate tabs)
`data/markets.json` – one entry per market, each with its own currency and rules:

| | West | RGW / East |
|---|---|---|
| currency | Valutamark (VM) | transfer roubles (XTR) |
| payment | reserves first, then new debt | clearing balance (may go negative) |
| limit | no new credit during a credit freeze | balance ≥ −3 XTR |
| side effect | debt ratio | deficit beyond 1 XTR strains Moscow relations |
| machines | Western (quality 2.4) | Soviet/RGW (quality 0.9) |

Prices rise when buying and fall when selling, relative to each good's reference `volume` per year;
they reset every year. `game.market_view(id)` gives everything one tab needs.

Extension ideas: COCOM embargo (block high-tech machines by year/negotiating power), RGW five-year delivery
contracts (fixed quotas), world oil price in the RGW price formula, more goods (grain, electronics).

## Kombinate and works
18 Kombinate, each producing one good (machines, raw materials & energy, consumer goods), grouped where
it makes sense: steel (EKO, Brandenburg/Hennigsdorf, Maxhütte), chemicals (Leuna, Buna/Bitterfeld),
lignite & energy (Lusatia, Central German field), cars (Sachsenring, Eisenach), textiles (Cottbus, Saxony),
heavy machinery (SKET, Bergmann-Borsig), potash (Werra, Zielitz) and single-site combines (Zeiss, Robotron,
PCK Schwedt, shipyards, …). Each Kombinat has:
- **resource inputs** per bn M of output, some marked *critical* (a shortage hits them fully, others at 30%),
- a **modernisation effect** (Zeiss/Robotron ×1.4, steel ×0.9, mining ×0.6–0.7) that scales factory upgrades.

Each work has a Bezirk, coordinates and a workforce. Every work stands for its whole branch, so the
industry workforce is ~2.3 m (residual economy ~5.9 m). Productivity (thousand M per worker, 1970):
refinery ~350, steel ~115, machines ~80, textiles ~55, residual economy ~22. It changes with growth,
modernisation, expansions (+8% output, +4% workers) and shortages.

## Resources and deposits
7 resources in physical units: lignite (Mt), hard coal & coke (Mt), iron ore (Mt), crude oil (Mt),
natural gas (bn m³), copper (kt), potash (Mt). 8 deposits, each in a Bezirk, with reserves and a maximum
yearly extraction (e.g. Lusatian lignite – Cottbus, Zwickau hard coal – Karl-Marx-Stadt,
Mansfeld copper – Halle, Werra potash – Suhl, Altmark gas – Magdeburg). Mining works extract from their deposit.

Yearly balance per resource (`ResourceSystem.balance`):
1. demand = Σ work capacity × Kombinat input coefficient
2. domestic production, limited by deposit capacity and reserves (reserves deplete)
3. **plan imports** (RGW contracts) = the 1970 deficit, growing with the economy – free
4. surplus → state stock (above 25% of demand it is exported under the plan)
5. deficit → stock first, then **extra RGW deliveries** paid in XTR (up to 15% of demand), rest = **shortage**
6. shortage → works that use the resource lose output this year (critical input: fully, other: 30%)

Without player action demand, domestic output and plan imports grow in step, so there is never a
shortage (calibration stays exact). Shortages arise from player decisions (expanding steel needs more
iron ore) or depletion. Resources can be bought and sold on both markets (Trade tab, in lots).
Rough 1970 values: lignite 261 Mt produced, oil 12 Mt imported, iron ore 3.2 Mt imported, hard coal 1.5 Mt
domestic + 5.5 Mt imported, potash 2.4 Mt (mostly exported).

Extension ideas: link the oil re-export module to the oil balance; energy (electricity) as its own
resource; transport capacity per region; deposits that can be opened by investment.

## Industry actions
Upgrades per work (`upgrade_types` in `factories.json`):
- **Modernise:** machines 6% + raw 2% of the factory's output, 1 year; tech points = machines (quality-weighted)
  relative to the factory's value added, × the Kombinat's modernisation effect. Raises that factory's growth for years.
- **Expand:** machines 15% + raw 10%, 2 years; output +8%.
Region project **rail & road**: raw 0.3 + machines 0.1, 1 year; +6 regional logistics (decays 5%/yr).

Extension ideas: factory wear per unit, workforce limits per region, closing works or moving them to
another Kombinat, new works, environment per region affecting regional satisfaction.

## Politbüro (hook for the later feature)
`data/politburo.json`: 4 factions with seats and a stance per policy kind (−2..+2).
`game.politburo_support(key, level, is_module)` → seats for/against per faction; the UI shows it on every row.
Set `params.politburo_gate = true` to enforce votes (commands then fail with the vote result).
The later feature (members, relations, sessions, deals) extends `core/politburo.gd`; the Game only calls
`support()` and `passes()`.

## Balance status
Magnitudes of trade prices, upgrade costs/effects and Politbüro stances are first guesses.
Tests check mechanics (direction, limits, determinism), not balance.


## Cold War, military and Eastern bloc (`core/systems/coldwar_system.gd`, `data/coldwar.json`)
Everything is a deviation from the historical baseline (defence level 2, border level 2, historical tension,
bloc relations at their start values), so the calibration stays exact. `Game.new(dir, {"calibration_mode": true})`
switches the whole layer off (used by `tests/test_calibration.gd`).

- **Cold War tension** = historical curve 1971–89 (détente, Helsinki, Double-Track, 1983 war scare, Gorbachev)
  + your offset (decays 30 %/yr). Offset → Western interest rate (+0.06 pp per point) and negotiating power.
- **Defence budget** (levels 0–3, ≈6 % of NI at level 2): reduced frees resources for investment but costs
  Moscow relations, Politbüro backing and angers the security faction; build-up does the opposite and raises tension.
- **Border regime** (levels 0–3): eased = more emigration (+35 %), more negotiating power and satisfaction, lower tension;
  hermetic = less emigration, costs money, negotiating power; triggers border incidents.
- **Soviet intervention** (failure state, before 1985): pressure grows when Moscow relations < 40 while you run a
  reform course (autonomy, performance pay, price reform, travel easing, self-financing, private firms); bloc influence
  softens it; at 100 → status "Soviet intervention". Moscow warns first (event). From 1985 Moscow rewards reforms.
- **Eastern bloc**: Poland, ČSSR, Hungary, Romania, Bulgaria with relation, influence and political line
  (orthodox / independent / unstable / reformist). Reforms warm reformist and cool orthodox regimes.
  Relations above their base lower RGW prices and raise Moscow relations. Actions per country and year:
  economic cooperation (XTR), party & cultural exchange (backing), technology aid (machines).
- **Crisis events**: Double-Track Decision 1979, Poland 1980, war scare 1983, border incidents (hermetic border),
  Moscow's warning letter (high intervention pressure). New effect types: `coldwar`, `bloc`, `border`, `defence`.

Hooks for the later Eastern Europe feature: country state lives in `state.coldwar.bloc`; add fields
(stability, leadership changes, joint projects) in `coldwar.json` and `ColdWarSystem.end_year`.


## Arms works and arms exports
- **Arms & ammunition combine** (good `ARMS`): Ernst Thälmann arms works Suhl (Bezirk Suhl) and the explosives &
  ammunition works Schönebeck (Bezirk Magdeburg). Upgradable like every work; needs copper (critical).
- Each year part of their output goes into the **arms export stock** – the rest equips the NVA. The share depends on
  the defence level: reduced 55 %, pact minimum 45 %, standard 30 %, build-up 15 % (`coldwar.json`, `arms_export_share`).
- **Non-aligned & Third World market** (third trade tab, VM, only buys from us): arms, machines, consumer goods.
  Selling arms earns hard currency but costs negotiating power (−6 per bn M, fades 30 %/yr), raises Cold War tension
  (+1.5 per bn M) and pleases Moscow (+1 per bn M).
