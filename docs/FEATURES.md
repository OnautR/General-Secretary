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

## Five-year plans and congress promises (`core/systems/plan_system.gd`, `data/plans.json`)
At each party congress (IX 18 May 1976, X 11 April 1981, XI 17 April 1986) you proclaim the next five-year plan
(`proclaim_plan`; the Economy screen's *Five-Year Plan* page):
- **Growth** (required): modest 3.0 %, as planned 4.9 % (historical), bold 6.0 % a year. It sets the slope of the **plan path**
  for the plan years, continuing from where the path stands: plan fulfilment (PE, the top bar, Politbüro backing), the
  Kombinate's plans and the hover card all follow it. Before 1976 and without a proclamation the path grows 4.9 % a year.
- **Up to two promises**, each modest / as planned / bold, relative to the values when the plan begins: housing (flats over
  the five years: 1.1 / 1.25 / 1.45 × five times the starting rate), living standard (+8 / 13 / 18 %), technology of the works
  (+2 / 5 / 10 points), sound finances (debt ratio ≤ start + 0.3 / start / start − 0.15, at least 0.05), a contented people
  (satisfaction ≥ 45 / 50 / 55).
- **The congress reacts** to every target: backing −2 / 0 / +3; housing, living and mood promises raise expectations 0 / 1 / 3.
- **At the plan's end** (the last plan in 1989, pro-rated) each target is judged: kept +3 / +5 / +8 backing, broken −6 / −4 / −4.
  The faction that cares (growth and technology: economists, housing and living: ideologues, finances: Moscow loyalists,
  mood: security) gets discontent −6 when kept, +8 when broken; a broken promise is a grudge for the rival (+4), a kept one
  costs an active rival 3 power.
- No proclamation by the congress day: the Planning Commission's draft is adopted – historical growth, no promises. The default
  game is therefore unchanged.

## Race with the West (`core/systems/race_system.gd`, `data/race.json`)
Without a war, the Cold War is a race. The GDR competes with twelve countries – the Federal Republic, the USA, France, the UK,
Italy, Sweden, the Soviet Union, Poland, the ČSSR, Hungary, Romania, Bulgaria – in five categories:

| Category | Others (approximate history) | Ours (from the simulation) |
|---|---|---|
| Living standard | income per head in 1990 $ (after Maddison) | 6,600 $ in 1970 × national income per head |
| Cars per 1000 people | historical | 68 in 1970 × (consumption per head)^2.9 |
| Technology | estimated index, USA 1970 = 100 | 45 × (technology of the works)^3 × a slow trend |
| Growth | historical, with the West's recessions | our growth |
| Olympic medals | Summer Games medal tables 1968–1988 | historical × sport strength |

**Ranks** per category (1–13), an **overall table** (13 points for first … 1 for last) and the **duel** with the Federal Republic
(categories won). **Summer Games** (Munich 1972, Montreal 1976, Moscow 1980, Los Angeles 1984, Seoul 1988) are decided on their
day: our medals = historical × sport strength (golds × strength^1.3). Sport strength moves a third of the way each year towards
(sports funding ÷ 0.4 %)^0.35 × the sports medicine factor (none 0.85, State Plan 14.25 1.0, expanded 1.1 with a 15 % chance of
a scandal at each Games: prestige −12). The West boycotts Moscow; Moscow's boycott of Los Angeles is an event – go anyway
(Moscow −12, intervention pressure +15) and our team brings home ~42 golds.

**Prestige** = deviations from our own baseline game (`data/race_baseline.json`): living standard 0.25 per % (±12), cars 0.12 (±10),
technology 0.12 (±10), growth 0.8 per point (±10) + the last Games against our historical medals (points 3/2/1, 0.3 per %, ±15,
halves each year) + pulses from moments (Sparwasser +3/+6, Jähn +5/+8, the megabit chip +4; halve each year). Next year it gives
satisfaction 0.08, loyalty 0.06, negotiating power 0.4 and Moscow 0.05 per point. In the default game it is exactly zero.
**Trophies** (14, e.g. ahead of America, forty golds, top of the world, winning the duel, ahead of a NATO state, a car for every
family, against the boycott) are achievements only – no effect, so history's own successes do not shift the balance.

Simulated: in 1979 the default game ranks 7th of 13 (first in the East) and leads the duel only in medals; sport at 1.0 % of national income
brings 57 golds in Montreal and +11 prestige; sport at 0.2 % costs medals and prestige.

## The rival (`core/rival.gd`, `data/rival.json`)
There is no war and no opponent at the table – except the comrade who wants your chair. From 1973 (by 1975 at the
latest) a rival rises in the Politbüro. **Who** rises depends on what you did: four archetypes, each fed by different
failures and by the grudges of its factions.

| Archetype | Factions | Feeds on |
|---|---|---|
| The Guardian | Security, Ideologues | reforms in force, debts to the West, unrest, too little fear |
| The Modernizer | Economists | the plan falling behind, growth below 3 %, raw-material shortages |
| Moscow's Man | Moscow loyalists | Moscow relations below 60, Western credit, a reform course before 1985; Moscow protects him |
| The Tribune | Ideologues | grumbling in the queues, living standard below expectations, fading loyalty |

All archetypes also feed on weak backing (< 40) and a state in trouble. **Grudges** fill each faction's pool and, once
he is there, his power at once: defeated bills (+5, Central Committee +7), broken pledges (+8), ignored demands (+6),
laws against a faction's line (+3 per point), kompromat backfiring, retirements, cadre purges. Grudges of his own
factions count fully, others at 40 %. Pools decay 30 % a year. The archetype with the most pressure (half a year of
feeds + grudges) rises; the candidate is the most ambitious fitting member (low loyalty, enemy, matching traits) –
never a real person; he gets an invented name. After a rival falls the next needs at least 3 years.

**Monthly** his **power** (0–100) moves by ambition + feeds + conspirators (0.25 each) − your backing above 50
(× 0.08). He **recruits** members (chance 8 % + power × 0.3 % − climate of fear × 0.2 %): low loyalty, enemies, his
faction, followers of a conspiring faction leader, ambitious / vindictive / independent members; conspirators with
loyalty ≥ 65 leave him. **Conspirators vote against your bills** (−1.5, the rival −2.5) – unknown ones show in the
member card only as "Something has cooled him (?)". He makes **moves** (events, 40 % a month, each once): whispers,
a hunting party, sabotage of a bill under way, a letter to Moscow, the embassy reception, honest numbers, praise from
the class enemy, an FDJ rally, old files, health rumours, blaming you in a crisis; a wavering conspirator may come to
you. A power of 0 for a year: he gives up.

**What you see**: his power as a range (±10, ±5 with a loyal Mielke), his known conspirators. A **Stasi watch**
(1 capacity, a year) shows everything and may open a file (a Security rival may be warned by a disloyal Mielke).

**Counter-moves**: kompromat (file: power −40, conspirators scatter; may backfire +15) · win back a known conspirator
(3 backing, chance by loyalty and his power) · send him abroad (8 backing, only below power 50, not Moscow's Man while
Moscow relations < 60) · name him your heir (6 backing, power halved, no plotting, −2 backing a year; he turns if your
backing < 30 or his loyalty < 40) · strike first (5 backing, climate +15: members with loyalty ≥ 45 who are not his vote
to expel him; failure: power +25, backing −8) · rally your cadres (when he moves: wavering members +8 loyalty).

**The showdown**: at power 100 he moves for your "retirement for health reasons" at the next session (≥ 14 days, a
warning popup gives one move: appeal to Moscow once per rival, Mielke's arrests, rally, or face them). Against you: his
conspirators, your enemies, members with loyalty < 38 and the disciplined followers of a conspiring faction leader. A
majority → status **Ousted** for good. Otherwise he falls: a loyal successor takes his seat, the conspirators lose 10
loyalty, backing +10, climate +10.

Simulated (no player action, events unanswered): the Tribune rises in January 1973 and moves in autumn 1975 (11:10
for you); a Modernizer rises in 1978 and falls in 1980 (13:8), another in 1983–84 (12:9).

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


## Arms works and arms exports
- **Arms & ammunition combine** (good `ARMS`): Ernst Thälmann arms works Suhl (Bezirk Suhl) and the explosives &
  ammunition works Schönebeck (Bezirk Magdeburg). Upgradable like every work; needs copper (critical).
- Each year part of their output goes into the **arms export stock** – the rest equips the NVA. The share depends on
  the defence level: reduced 55 %, pact minimum 45 %, standard 30 %, build-up 15 % (`coldwar.json`, `arms_export_share`).
- **Non-aligned & Third World market** (third trade tab, VM, only buys from us): arms, machines, consumer goods.
  Selling arms earns hard currency but costs negotiating power (−6 per bn M, fades 30 %/yr), raises Cold War tension
  (+1.5 per bn M) and pleases Moscow (+1 per bn M).
