# Feature notes: trade, industry, Politbüro

The economy itself – state budget, hard currency, construction in the Bezirke and Western machinery – is
described in `docs/ECONOMY.md`.

## Goods and stockpiles
Goods measured in bn M of domestic value: **machines** (kept by origin DOM/EAST/WEST because
quality differs: 1.0 / 0.9 / 2.4), **raw materials & energy**, **consumer goods**, **arms** (export stock).

Sources: trade (RGW market) and aid (Eastern bloc technology aid). Uses: *Install stockpiled machines* in a
works (`build` with `project: "install"`), `release_raw` (eases this year's bottlenecks), selling. Consumer goods in
stock are released to the shops at the next tick (more consumption, sales revenue for the budget, lower
purchasing-power overhang). Domestic machine-building output is not stockpiled: it goes to construction projects
and nationwide modernisation (`docs/ECONOMY.md`).

## Markets and trading partners
`data/markets.json` – one entry per market (West, RGW, non-aligned), each with its own currency and rules:

| | West | RGW / East |
|---|---|---|
| currency | Valutamark (VM) | transfer roubles (XTR) |
| payment | reserves first, then new debt | clearing balance (may go negative) |
| limit | no new credit during a credit freeze | balance ≥ −3 XTR |
| side effect | debt ratio | deficit beyond 1 XTR strains Moscow relations |
| machines | not sold – Western machinery comes as packages (`order_machinery`, `docs/ECONOMY.md`) | Soviet/RGW (quality 0.9) |

**Market pressure (separate per market).** Buying a good in a market adds to its pressure there, selling
takes from it; the price moves by `elasticity × pressure / volume` (bounded by `min_sell_mult` … `max_mult`)
and the pressure fades with the market's `half_life_days` (West 90, RGW 150, non-aligned 120) – there is no
yearly reset. `volume` is the market's depth: per lot bought, bulk goods move the world market ~1 % (oil 0.8 %,
coal/ore 1 %), consumer goods and machines 2.5–3 %, copper/potash 3–3.5 %; the RGW is shallower (3–5 %).
Buying in the East leaves Western prices untouched. `game.market_view(id)` gives one market's plain prices.

**Long-run price history.** On top of everything, each good has a real price level relative to 1971
(markets.json `history`, dampened from the historical record): the world market follows the first oil crisis
(oil ×2.6 from 1974), the second (×3.0 in 1979, ×3.7 with the Iran–Iraq war), OPEC's cut (1983), the 1986
collapse (×1.4) and the Gulf crisis (1990); coal, gas and raw materials follow oil more mildly, copper has its
1974 and 1989 booms, Western consumer goods and machines slowly get cheaper. The RGW follows by the **Bucharest
formula**: prices fixed until 1974, from 1975 the average world price of the previous five years – so Eastern
oil is cheap after each shock and dearer than the world market after 1986. Non-aligned buyers follow the world
market (arms with their own war booms). `TradeSystem.history_factor/history_note`; the Trade panel shows the level
("West ×3.4 · RGW ×2.7") with what drives it. Exploit probes stay clean in 1971, 1981 and 1987 (no round trips,
no currency pump); re-exporting Eastern goods pays most around 1981 (~1.4 VM per XTR) until the clearing limit.

**Monthly contracts.** Everything except machines is traded as standing monthly contracts
(`set_contract`, `trade.contracts`, one per good and side, 0–`contract_max_lots` lots a month): imports go
into the reserves, exports come from the reserves – consumer goods and resources out of production when the
reserves are empty (resources: `trade.export_due`, counted as demand in the yearly balance, so exporting
what the country lacks causes shortages). Each finished month runs every contract at that month's prices
(by default with the best partner of that month, or a pinned one); the clock calls `game.tick_month()` on the
1st and `advance_year` delivers the rest of the year, so headless simulations behave the same. Failed
deliveries (credit freeze, clearing limit, nothing in stock) are reported as notifications. Monthly repeats
build up market and country pressure, so big contracts get dearer. Machines raise productivity and stay
one-time purchases. `game.resource_month_view()` gives the monthly balance per resource (last year ÷ 12 plus
the contracts).

**Trading partners.** Every trade goes to one country of a market (`countries` in markets.json: West Germany,
Netherlands (Rotterdam), Austria, Sweden · Soviet Union, Poland, Czechoslovakia, Hungary · Yugoslavia, India, Syria).
A partner's price = market price × its leaning (`prices`: per good, `all` = default) × its own pressure ×
a drift. Country pressure works like market pressure but scaled by `country_elasticity / size`
(`country_half_life_days` 60): per lot of oil the USSR (size 4) moves ~1 %, Hungary (0.6) ~8 %. The drift of up to
±`swing` / √size (8 % for size 1; big countries steadier, small ones jumpier) is value noise between monthly values
from a seeded RNG (`trade.seed`). All of it is deterministic and survives save/load (`trade.pressure`,
`trade.country_pressure`). **No round trips:** no partner pays more than the cheapest partner in the same currency
asks, minus `arbitrage_margin` (4 %).

*Balance* (greedy exploit probes over one year): same-currency round trips 0 trades; buying in the East and
selling in the West converts clearing credit into hard currency at ~1.1 VM per XTR until the clearing limit
(−3 XTR, ~3.3 VM once – the old yearly-reset system allowed about the same over three years), and the clearing
deficit then costs Moscow relations every year; refilling the clearing account and repeating loses hard currency. `game.trade_offers(good, amount)` lists every
partner's offer and the best one to buy from (cheapest; RGW prices ranked at `compare_vm_per_xtr`; blocked offers
last) and to sell to (highest). `buy`/`sell` take an optional `country`; `trade.partners` logs this year's trade
per partner (`partners_prev` last year) – the map draws the routes from `game.trade_partners()`.

Extension ideas: RGW five-year delivery contracts (fixed quotas), world oil price in the RGW price formula,
more goods (grain, electronics).

## Kombinate and works
20 Kombinate, each producing one good (machines, raw materials & energy, consumer goods), grouped where
it makes sense: steel (EKO, Brandenburg/Hennigsdorf, Maxhütte), chemicals (Leuna, Buna/Bitterfeld),
lignite & energy (Lusatia, Central German field), cars (Sachsenring, Eisenach), textiles (Cottbus, Saxony),
heavy machinery (SKET, Bergmann-Borsig), potash (Werra, Zielitz) and single-site combines (Zeiss, Robotron,
PCK Schwedt, shipyards, …). Each Kombinat has:
- **resource inputs** per bn M of output, some marked *critical* (a shortage hits them fully, others at 30%),
- a **modernisation effect** (Zeiss/Robotron ×1.4, steel ×0.9, mining ×0.6–0.7) that scales factory upgrades.

Each work has a Bezirk, coordinates and a workforce. Every work stands for its whole branch, so the
industry workforce is ~2.3 m (residual economy ~5.9 m). Productivity (thousand M per worker, 1970):
refinery ~350, steel ~115, machines ~80, textiles ~55, residual economy ~22. It changes with growth,
modernisation, expansions (+10 % capacity, +5 % workers), wear and shortages. Every works has a **wear** level
(1970: 34–54 % by sector, `economy.json` → `wear_1970`); repairs from the state budget and the Kombinate's own
funds hold it down, worn plants grow slower and lose output to breakdowns.

## Resources and deposits
12 resources in physical units: lignite (Mt), hard coal & coke (Mt), iron ore (Mt), crude oil (Mt),
natural gas (bn m³), copper (kt), potash (Mt), alumina & aluminium (kt: cars, electronics, heavy machinery,
lighting), pulp & timber (Mt: construction & services, viscose, film), cotton (kt: textiles, critical), raw
coffee (kt: food) and uranium (t: mined by the SDAG Wismut, no domestic use). 9 deposits, each in a Bezirk, with
reserves and a maximum yearly extraction (e.g. Lusatian lignite – Cottbus, Zwickau hard coal – Karl-Marx-Stadt,
Mansfeld copper – Halle, Werra potash – Suhl, Altmark gas – Magdeburg, Wismut uranium – Gera). Mining works
extract from their deposit. Cotton, coffee, timber and alumina are imported in full (plan imports in 1970).

**Prices: realistic in relation, readable in display.** Western list prices are 1971 world prices × 3.4 (DM/VM
per dollar): oil 70 VM/t, hard coal 50, iron ore 34, lignite 10, potash 135, pulp & timber 340, copper 3,700,
coffee 3,400 VM/t; RGW prices keep their usual discount (oil 40 XTR/t, gas 37 XTR per 1,000 m³, uranium
45,000 XTR/t). Internally prices stay in bn currency per unit; the UI shows them per tonne (gas per 1,000 m³,
goods as "VM per 100 M", the Devisenertragskennziffer), money in mio/bn and quantities in t/kt/Mt – never in
fractions of a tonne (`T.unit_price`, `T.cash`, `T.qty`).

**Bloc-exclusive trade.** A market good can name its `partners` (markets.json): uranium is sold only to the
Soviet Union; coffee comes only from the West (Rotterdam, Hamburg) and India – never from the RGW; cotton from
the Soviet Union or India/Syria; pulp & timber from Sweden or the Soviet Union; alumina from Hungary or
Yugoslavia. Non-aligned partners now also sell (cotton, coffee, alumina) for hard currency. Coffee has its own
history (the 1977 coffee crisis), as do cotton, timber, alumina and uranium.

Yearly balance per resource (`ResourceSystem.balance`):
1. demand = Σ work capacity × Kombinat input coefficient
2. domestic production, limited by deposit capacity and reserves (reserves deplete)
3. **plan imports** (RGW contracts) = the 1970 deficit, growing with the economy – free
4. surplus → state stock (above 25% of demand it is exported under the plan)
5. deficit → stock first, then **extra RGW deliveries** paid in XTR (up to 15% of demand), rest = **shortage**
6. shortage → works that use the resource lose output this year (critical input: fully, other: 30%)

Without player action demand, domestic output and plan imports grow in step, so there is never a
shortage. Shortages arise from player decisions (expanding steel needs more iron ore) or depletion.
A new mining field (Bezirk project) raises a deposit's extraction capacity and reserves. Resources can be bought and sold on both markets (Trade tab, in lots).
Rough 1970 values: lignite 261 Mt produced, oil 12 Mt imported, iron ore 3.2 Mt imported, hard coal 1.5 Mt
domestic + 5.5 Mt imported, potash 2.4 Mt (mostly exported).

Extension ideas: link the oil re-export module to the oil balance; energy (electricity) as its own
resource; transport capacity per region.

## Industry actions
All building is ordered per Bezirk and paid from the construction fund of the state budget
(`build` command, `data/construction.json`): expand, modernise, general overhaul, install stockpiled
machines, new works, and Bezirk projects (rail & road, housing estate, Kaufhalle, filters, power station,
mining field). Western machinery packages are ordered per works (`order_machinery`). Costs, effects,
funding and overrun: `docs/ECONOMY.md`.

Extension ideas: workforce limits per Bezirk, closing works or moving them to another Kombinat,
Bezirk pollution affecting health and emigration.

## Politbüro & law-making (`core/politics.gd`)
Data: `data/politburo_members.json` (21 members with traits, faction agendas, framings, Central Committee seats,
party congress years, all tuning in `params`), `data/personality_traits.json`, `data/politburo.json` (stance per policy kind).
State: `game.state["laws"]` (version 2; saved with the game; random rolls seeded).

**Stages of a bill**
1. *Draft* – topic, target level and a **framing** (Economic necessity · Socialist principle · State security ·
   The Soviet example · plain). A framing wins one faction (+1) and irritates its rival (−0.5); only 40 % of the
   effect if the policy kind does not fit the argument.
2. *Consultation* – the bill is put on the next Politbüro session (every 4th Tuesday, at least 10 days ahead;
   max. 3 bills). Until then you lobby (below). Convene an extraordinary session now (−4 backing), postpone (−2) or withdraw.
3. *Politbüro* – 21 votes, majority needed. Members vote by stance × step + framing + loyalty − faction discontent
   (+ deal); disciplined members follow their faction leader when they are undecided.
   **Unanimity culture:** a unanimous vote is carried by acclamation. A split vote exposes the dissenters
   (−3 loyalty) and goes to the Central Committee.
4. *Central Committee* – 150 seats; each faction's block votes like its Politbüro members; your own cadres always vote for you.
5. *Volkskammer* – unanimous; the law is in force on 1 January.
Defeat costs backing (−4 in the Politbüro, −8 in the Central Committee).

**Influence on members** (once per member and bill): *Persuade* (backing; harder against the member's line and in a
fearful climate) · *Favours* (Western goods paid in hard currency; ambitious members cost more) · *Call from Moscow*
(members close to Moscow; once per bill; Moscow relations) · *Kompromat* (needs a Stasi file; near-certain; −10 loyalty,
climate of fear +12, may backfire and make an enemy). *Stasi investigation* uses capacity (+1 a year, more with repression);
never on real people; a disloyal Mielke may warn the target.
**Deals** with a faction leader: the faction backs the bill, you pledge one of its agenda items by the end of next
year. Kept: loyalty up, discontent down. Broken: discontent +25. Deals for withdrawn or failed bills are void.

**Power over time**: *climate of fear* (0–100, −10 a year) · *cadre policy* (3 ZK seats of a faction → your cadres,
−5 backing, once per faction and year) · *retirement for health reasons* (a loyal successor, −10 backing, climate +15,
once a year, not faction leaders) · *party congresses* 1976 / 1981 / 1986 re-elect the ZK (your cadres ∝ backing,
restless factions mobilise) · demands from discontented factions and coup risk as before.
`core/politburo.gd` (the simple faction gate for `set_policy_level` with `params.politburo_gate`) is unchanged.

## Balance status
Magnitudes of budget lines, trade prices, building costs/effects, machinery packages and Politbüro stances are
first guesses. Tests check mechanics (direction, limits, determinism), not balance.


## Cold War, military and Eastern bloc (`core/systems/coldwar_system.gd`, `data/coldwar.json`)
Everything is a deviation from the historical baseline (defence level 2, border level 2, historical tension,
bloc relations at their start values). `Game.new(dir, {"calibration_mode": true})` switches the whole layer off;
`tests/test_coldwar.gd` checks that the historical settings then give the identical economy.
Cold War tension also decides which Western machinery is embargoed (`docs/ECONOMY.md`).

- **Cold War tension** = historical curve 1971–89 (détente, Helsinki, Double-Track, 1983 war scare, Gorbachev)
  + your offset (decays 30 %/yr). Offset → Western interest rate (+0.06 pp per point) and negotiating power.
- **Defence budget** (levels 0–3, ≈6 % of NI at level 2): a line of the state budget. Reduced leaves more for
  consumption and improves the budget balance but costs Moscow relations, Politbüro backing and angers the security
  faction; build-up does the opposite and raises tension.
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
