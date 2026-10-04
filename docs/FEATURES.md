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

## Markets (separate tabs)
`data/markets.json` – one entry per market, each with its own currency and rules:

| | West | RGW / East |
|---|---|---|
| currency | Valutamark (VM) | transfer roubles (XTR) |
| payment | reserves first, then new debt | clearing balance (may go negative) |
| limit | no new credit during a credit freeze | balance ≥ −3 XTR |
| side effect | debt ratio | deficit beyond 1 XTR strains Moscow relations |
| machines | not sold – Western machinery comes as packages (`order_machinery`, `docs/ECONOMY.md`) | Soviet/RGW (quality 0.9) |

Prices rise when buying and fall when selling, relative to each good's reference `volume` per year;
they reset every year. `game.market_view(id)` gives everything one tab needs.

Extension ideas: RGW five-year delivery contracts (fixed quotas), world oil price in the RGW price formula,
more goods (grain, electronics).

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
modernisation, expansions (+10 % capacity, +5 % workers), wear and shortages. Every works has a **wear** level
(1970: 34–54 % by sector, `economy.json` → `wear_1970`); repairs from the state budget and the Kombinate's own
funds hold it down, worn plants grow slower and lose output to breakdowns.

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
shortage. Shortages arise from player decisions (expanding steel needs more iron ore) or depletion.
A new mining field (Bezirk project) raises a deposit's extraction capacity and reserves. Resources can be bought and sold on both markets (Trade tab, in lots).
Rough 1970 values: lignite 261 Mt produced, oil 12 Mt imported, iron ore 3.2 Mt imported, hard coal 1.5 Mt
domestic + 5.5 Mt imported, potash 2.4 Mt (mostly exported).

Extension ideas: link the oil re-export module to the oil balance; energy (electricity) as its own
resource; transport capacity per region.

## Industry actions
All building happens in a Bezirk and is paid from the construction fund of the state budget
(`build` command, `data/construction.json`). The build menu (BUILD button) lists every building with its data and
where it can go: expand, modernise, general overhaul, install stockpiled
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
   (+ deal + the bill's momentum); disciplined members follow their faction leader when they are undecided.
   A split vote exposes the dissenters (−3 loyalty).
4. *Central Committee* – plenum 35 days later, a fresh vote: 150 seats, each faction's block votes like its
   Politbüro members at that moment; your own cadres always vote for you. A unanimous Politbüro is carried by acclamation.
5. *Volkskammer* – 21 days later. Usually unanimous, but the bloc parties' delegates may balk
   (chance 88 % + 8 % per point of momentum, at least 40 %): −2 backing and a new reading 21 days later;
   the third refusal kills the bill. Then the law is in force on 1 January, proclaimed in the Gesetzblatt
   (popup), and core laws phase in over their years.

**Public opinion** (`core/public_opinion.gd`, `data/public_opinion.json`): four grievances (0–100) computed from the
state, each with its causes – *living standard* (expectations above the living standard, falling consumption),
*shortages* (logistics, purchasing-power overhang, raw materials short), *housing* (waiting list), *freedom* (climate of
fear, surveillance, terror/police/total control/cult, hermetic border, exit applications). Laws answer grievances
(`answers`: social programme and consumer socialism → living standard; autonomy, private firms, NÖS → shortages; travel
easing, rule of law, Glasnost → freedom; price reform, repression, the Stalinist line are resented). A member's score
shifts by his faction's sensitivity × grievance × answer × pressure: economists follow shortages, ideologues living
standard and housing, the security apparatus only calm – and the street hardens it a little on freedom. Pressure grows as
satisfaction falls (×0.3 … ×2). The Volkskammer is surer of a popular bill. In a 1988 crisis it moves e.g. NÖS +3 votes
and consumer socialism +5; radical laws stay out of reach.

**Law events** (`data/bill_events.json`): every week a bill under way may draw an event fitting its direction
(liberal / hardline) and kind – protests, West German TV, the Soviet ambassador, the church, a leak, a Planning
Commission memorandum, letters from the factories, a Stasi report. At most 2 per bill. Choices cost satisfaction,
Moscow, climate of fear … and move the bill's **momentum** (−3…+3), often only with a chance shown in the popup.
Momentum counts for every member in the Politbüro and Central Committee and for the Volkskammer.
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

## Core laws (`core/systems/principle_system.gd`, `data/principles.json`)
Laws come in two layers. **Core laws** define the regime: 7 areas with one option in force each. **Reforms and
amendments** (policies and modules, levels 0–3) work inside them and are grouped under their core law
(`core` field). Which reforms exist depends on the option in force (`requires`: e.g. autonomy, performance pay and
private firms only under planning, NÖS or the socialist market; centralisation only under planning or the Stalinist
line; surveillance build-up not under rule of law) – switching the option abolishes the others. Options can also cap
reforms of other core laws (`caps`: terror forbids travel easing).

| Core law | Options (historical first) |
|---|---|
| Economic order | Central planning · Command economy (Stalinist line) · NÖS · Socialist market economy · Social market economy |
| Social contract | Unity of economic and social policy · Investment first (austerity) · Consumer socialism |
| Party and state | Party rule in the National Front · Personality cult · Collective leadership · Free multi-party elections |
| Security | Quiet repression · Open terror and purges · Rule of law, Stasi reduced |
| Media and culture | Party press · Total control · Cultural thaw · Glasnost |
| German policy | Separation (Abgrenzung) · Hostile isolation · Change through rapprochement · Confederation talks |
| Defence doctrine | Conscript NVA · Professional NVA · People's militia · Militarised police · Expeditionary force |

- **Switching** is a Politbüro bill. Each faction backs or opposes each option (−2…+2). Options sit on a
  hardline–liberal axis (`pos`); every step beyond the first costs everyone 0.75 points, so the radical ends need a
  path (planning → NÖS → socialist market → social market) or heavy lobbying. From 1985 the Moscow loyalists back
  reform options (Gorbachev). A new option phases in over 1–3 years.
- **Defence doctrine** decides *how*, the defence budget *how much*: the doctrine multiplies the budget line
  (professional ×1.25, militia ×0.7, police ×0.9, expeditionary ×1.35) and has its own effects.
- **German unification** (failure state): democratic and market options push a pressure meter each year; once the
  country opens up, West German pull (expectations above living standard, emigration) adds to it. Before 1985 it
  grows at 40 % – Moscow intervenes first, because liberal options count as a reform course. At 50 a warning,
  at 100 the Volkskammer votes to join the Federal Republic. Hardline options hold it back but cost satisfaction,
  growth and negotiating power until unrest.
- Simulated (no other player action): free elections 1987 → unification 1989; elections 1978 → Soviet
  intervention 1983; social market economy 1975 → intervention 1983; Stalinist line + terror 1972 → national
  income 1989 −31 %, unrest 1985.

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


## Race with the West (`core/systems/rivalry_system.gd`, `data/rivalry.json`)
The Federal Republic is a **ghost opponent on its historical curve**: it does not play, but the GDR is always measured
against it. Click the Federal Republic on the zoomed-out Europe map for the comparison (window below). There is **no
prestige meter**: each moment acts, small and for that year, on the audience it really reached, through values the game
already has. `calibration_mode` (and `Game.new(dir, {"rivalry": false})`) switch the layer off.

- **People at home** – the mood of the year (`Z`): beating the FRG at the Games +1.5, behind it −1.5, Bonn's boycott +0.5;
  Sparwasser 1:0 +2 (semi-final +3, a lost match −1); Jähn +2; each chip +0.5, the megabit +1.
- **West German TV** – the yearly pull of Western growth on expectations (`SocietySystem`) is multiplied by
  0.47 ÷ (GDR consumption per head as a share of the FRG): neutral in the middle of the historical path (50 % in 1970 →
  45 % in 1989), stronger as the GDR falls behind, weaker as it catches up. A triumph over the West (Games won, Sparwasser,
  Jähn) damps it by 30 % the next year ("bread and circuses"). The living-standard grievance names it as a cause.
- **Bonn and the West** – negotiating power: recognition (below), a doping scandal −4.
- **Moscow** – Jähn +2, the megabit chip for Gorbachev +3; defying the 1984 boycott −15 (event). If Moscow passes the GDR
  over for Interkosmos, the Moscow loyalists' discontent rises.
- **Recognition 1971–75** – states with diplomatic relations (≈30 in 1971, 116 in 1975, 132 in 1989). The pace of new
  recognitions: German policy (hostile isolation −35 %, rapprochement +15 %), border (hermetic −10 %), Moscow relations below
  50 (−20 %), the Munich medal count. Milestones need conditions: Basic Treaty 1972 (not hostile isolation, Moscow ≥ 40),
  UN seat 1973 (Basic Treaty + 60 states), USA 1974, Helsinki 1975; each brings negotiating power, each overdue year costs it.
  States above / below history: ±0.05 negotiating power each. After 1975 a lag closes by 20 % a year.
- **Elite sport** (0–3, 2 = historical "diplomats in tracksuits"): cost (COST channel, ±0.2 % of NI), athletes' strength
  moves a third of the way to its target each year (0.6 … 1.15). Level 3 "medals before bananas" costs satisfaction and
  athletes may defect at the Games (security faction +5, climate of fear +3).
- **Doping** (0–2, 1 = State Plan 14.25, secret): medals ×0.78 / ×1.0 / ×1.12. Escalated doping risks exposure at each
  Games (30 %, seeded RNG in `state.rivalry`): −15 % medals, −4 negotiating power.
- **Olympic Games** (summer, real medal tables): 1972 Munich, 1976 Montreal, 1980 Moscow (Bonn boycotts), 1984 Los Angeles
  (the bloc boycotts; defy Moscow with `olympic_attendance` or the May 1984 event: about 105 medals), 1988 Seoul.
  Medals = historical × strength × doping (gold reacts more strongly).
- **World Cup 1974**: with strength ≥ 0.9 Sparwasser scores (historical); below, the match is lost; ≥ 1.1 the team reaches
  the semi-finals.
- **Sigmund Jähn 1978**: Moscow gives the Interkosmos seat only if relations were ≥ 45 the year before; otherwise the flight
  waits for better relations (after Ulf Merbold 1983 it is no longer the first German in space).
- **Microelectronics** (0–3, 1 = historical from 1977): progress per year 0.4 / 1.0 / 1.6 / 2.2 × √(science budget ÷ default);
  cost −0.4 / 0 / +0.6 / +1.2 % of NI. Milestones U880 (1980), U256 (1982), U2164 (1985), U61256 (1987), megabit U61000
  (1988). Never before the West has had a chip for a year (`copy_lag`).
- **Front pages**: the big moments (Games, Sparwasser, Jähn, UN seat, megabit, a scandal) open a *Press review* popup at
  year end – the same day in *Neues Deutschland* and in *BILD* (which still wrote "GDR" in quotation marks).
- **Stasi mood report**: every year end up to three voices (who, what they say) chosen from `reports.templates` by the year's
  context (Games, scandal, World Cup, Jähn, chips, recognition, consumption gap and its trend, supply, housing, mood,
  emigration), highest priority first; low-priority voices rest a year. The voices are invented, period-plausible texts.
  Comes as a notification; the full report is on the *Voices* tab of the Federal Republic window.
- **Events**: State Plan 14.25 (Oct 1974: approve / escalate / refuse), the microelectronics programme (Jun 1977), Bonn's
  1980 boycott, Los Angeles 1984. Effect types `rivalry {key: level}` and `olympics {year: bool}` (through the commands).
- **Federal Republic window** (`ui/game/frg_window.gd`, `game.frg_view()`): *Comparison* (population, income and
  consumption per head, growth, emigration, Olympic gold, the last Games, the 1974 match, Germans in space, best memory chip,
  the TV pull) · *Government* (Chancellor Brandt → Schmidt 1974 → Kohl 1982, coalition, foreign minister, president,
  permanent representatives from 1974, Bonn's line) · *Relations* (German policy, recognition and its milestones, tension,
  Western debt, the German-German timeline) · *Voices* (the latest mood report). Sport, doping and the chip programme are
  set on Foreign & Defence → *Sport & science*.
- Balance: on the historical path the mood is 1–2 points higher 1972–85 (the triumphs), the TV pull adds pressure once the
  gap widens, and the late-1980s slump ends somewhat deeper (1989 satisfaction ≈ 23 instead of ≈ 28).

## Arms works and arms exports
- **Arms & ammunition combine** (good `ARMS`): Ernst Thälmann arms works Suhl (Bezirk Suhl) and the explosives &
  ammunition works Schönebeck (Bezirk Magdeburg). Upgradable like every work; needs copper (critical).
- Each year part of their output goes into the **arms export stock** – the rest equips the NVA. The share depends on
  the defence level: reduced 55 %, pact minimum 45 %, standard 30 %, build-up 15 % (`coldwar.json`, `arms_export_share`).
- **Non-aligned & Third World market** (third trade tab, VM, only buys from us): arms, machines, consumer goods.
  Selling arms earns hard currency but costs negotiating power (−6 per bn M, fades 30 %/yr), raises Cold War tension
  (+1.5 per bn M) and pleases Moscow (+1 per bn M).
