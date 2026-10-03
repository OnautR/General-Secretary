---
name: add-law
description: Add a new law (a reform the player can put before the Politbüro) to the GDR strategy game, either a simple policy in data/policies.json or a structural module in data/modules.json + core/modules/. Covers effects, policy kind and faction stances, framings, agendas, the vote, balance and tests. Use this whenever the user wants a new law, reform, decree, policy, bill, Beschluss or structural decision, or wants to change which faction supports a law, even if they only describe the idea ("let players introduce Intershops", "a law for more private craftsmen").
---

# Add a law

A "law" is anything the player can draft as a bill in the Politbüro (Draft a bill page). Bills pass through
draft, consultation, Politbüro vote, Central Committee and Volkskammer, and the enacted level takes effect on
1 January. Read "Politbüro & law-making" in `docs/FEATURES.md` if you haven't yet. A law has two sides, and both
need care:
- **What it does** to the economy and society (the effects)
- **Who supports it**: the faction stances for its *kind* decide the vote

## 0. Core law, reform or amendment?

Laws come in two layers (see "Core laws" in `docs/FEATURES.md`):
- **Core laws** (`data/principles.json`): 7 areas, exactly one option in force each, e.g. Economic order
  = Central planning / Stalinist line / NÖS / Socialist market / Social market. They define the regime. A new
  *option* goes into a category's `options` with `pos` (hardline − / liberal + axis), `years`, `kind`, `support`
  per faction, channel `effects`, and optionally `unif` (German unification pressure per year), `reform` (Moscow
  sees a reform course), `caps`, `defence_mult`, `tension`. The first option of each category is historical and
  must stay without effects.
- **Reforms and amendments** (policies and modules, levels 0–3): instruments inside a core law. Everything below
  is about them.

Liberal options should carry real `unif` and `reform` so that the democratic path collapses (unification after
1985, Soviet intervention before). Hardline options pay in satisfaction, growth and negotiating power.

## 1. Policy or module?

| | Simple policy (`data/policies.json`) | Structural module (`data/modules.json` + `core/modules/<script>.gd`) |
|---|---|---|
| Effect | fixed numbers added to buff channels, scaled by level (0, ⅓, ⅔, 1) | real mechanics: own state, money/goods flows, per-level parameters, depends on the economy |
| Code | none, JSON only | a GDScript class extending `module_base.gd` |
| Examples | AUT, PRI, SOZ, TRAV, REP | SELF (self-financing), MIT (private firms), EXQ (premium shops) |

Prefer a policy when the idea can be expressed as "pushes channels X and Y". Data over code is a core rule of
this project. Use a module only when the effect has to depend on state (e.g. a share that grows, money that flows
to the budget). If unsure, ask the user with a one-line explanation of the difference.

## 2. Write the entry

### Policy
```json
{"key": "KEY", "name": "Short name", "kind": "Economic reform",
 "description": "One sentence the player sees: what the law does in the world",
 "effects": {"TFP": 0.004, "SAT": -2, "PB": -3}, "lag": 1, "speed": 0.6}
```
- `key`: short uppercase, unique across policies **and** modules.
- `effects` are the values at level 3 (Full). `lag` = years before it starts working, `speed` = share of
  the gap closed per year (1.0 = instant).
- Channels (the only allowed keys; `Registry.validate` rejects others):

| channel | meaning | typical scale |
|---|---|---|
| `TFP` | growth of all works | 0.002–0.01 |
| `MI` | material intensity (lower = more national income per gross output) | −0.015–0.005 |
| `UTIL` | capacity utilisation, multiplies NI | small |
| `MODEFF` | modernisation effect | 0.1–0.3 |
| `RENT` | export profitability | 0.01 |
| `REV` | extra state revenue, share of NI | 0.01–0.015 |
| `SUBCUT` | subsidy cut share | 0.1–0.3 |
| `SUPPLY` | consumer goods supply | 0.05 |
| `LOG` | logistics points | 1–3 |
| `SAT` | satisfaction points per year | −20…+5 |
| `EXP` | expectations (bad if up) | 1–4 |
| `LOY` | loyalty points | ±1–3 |
| `PB` | Politbüro backing points | ±3–8 |
| `MB` | Moscow relations points | ±2–6 |
| `VK` | negotiating power with the West | ±2–4 |
| `EMIG` | emigration multiplier | ±0.1–0.3 |
| `THR` | unrest threshold shift | ±2–5 |
| `COST` | administration cost, share of NI | 0.003 |

  Look at existing policies of the same kind to calibrate before inventing numbers. Every good law should
  also cost something (satisfaction, backing, Moscow, money). Laws with only upsides make the game trivial.

### Module
- Entry in `data/modules.json`: `key`, `name`, `kind`, `description`, `levels` (4 strings: Off + 3 levels, each
  saying concretely what happens; keep level 0 short, e.g. "Off", because long labels get cut off on the
  topic button), `params` (per-level arrays like `[0, 0.04, 0.08, 0.14]` and scalars),
  `summary` (rows `[text, "up"|"down", good_for_player]` for the UI), `script`.
- `core/modules/<script>.gd`: copy the pattern of `premium_shops.gd`. `extends "res://core/modules/module_base.gd"`,
  set `key` in `_init`, implement `apply_buffs` and/or `flows`, read numbers only via `reg.mp()` / `reg.mpl()`.
- **Level 0 must have no effect** (it keeps the 1971 calibration). Make every per-level array start with 0.
- Own state goes in `st["modules"]` (plain JSON values). Initialise it in `core/state.gd` and restore ints in
  `State.from_json` if needed.

## 3. Politics: kind, stances, framings, agendas

- `kind` must be one of the stance keys in `data/politburo.json`: Economic reform, Structural reform,
  Ownership, Hard currency, Purchasing power, Programme, Social policy, Hardline. Pick the one whose faction
  reactions fit the law. That choice *is* the political design.
- Prefer an existing kind. A **new kind** needs two things:
  - a stance (−2…+2) for every faction in `data/politburo.json`
  - an entry in the `fits` list of the fitting framings in `data/politburo_members.json`, otherwise every framing
    gets the misfit penalty
- Every reform needs a `core` field naming its core law (`C_ECO`, `C_SOC`, `C_PARTY`, `C_SEC`, `C_MEDIA`,
  `C_GER`, `C_DEF`); without it the law can't be drafted. Add `requires` (option ids of that core law) when the
  reform only makes sense under some options, e.g. a market reform only under NÖS / socialist market. The Laws page
  lists only the reforms that exist under the option in force, and switching options abolishes the others. To
  limit a reform from *another* core law, use that option's `caps`.

  Also check `personality_traits.json` `stance_shift` entries.
- Optional: make a faction *demand* the law by adding it to that faction's `agenda` in
  `politburo_members.json` (`{"text", "key", "module": bool, "op": ">=", "level": 1}`). This gives it a life in
  the demands/pledges system.

## 4. Check the vote and the balance

```sh
godot --headless --path . -s .claude/skills/add-law/scripts/law_probe.gd -- KEY [--module] [--year 1976]
```
`KEY` may also be a core law (`C_ECO`, …): then one row per option. This prints yes-votes per level × framing, whether a split vote survives the Central Committee, and each faction
leader's reasons. Aim for a law that is **passable with effort**: it fails plainly but passes with the right
framing, a deal or lobbying. Not unanimous from day one, not hopeless forever, unless the user wants that
(e.g. a taboo law). Use `--year` to see whether it gets easier as moods change.

Then run the `balance-check` skill: baseline vs. `set_policy_level`/`set_module_level` at 1 and 3. Look at
whether the upside is worth the cost and whether it breaks the game (early loss, NaN, runaway growth).
First guesses are often too strong. Retune and rerun, and report the before/after in your summary.

## 4a. Public opinion

Add the new law to `answers` in `data/public_opinion.json` for every grievance it addresses (positive) or worsens
(negative): living, supply, housing, freedom. The probe prints the grievances and each option's public reception.

## 4b. Law events

Bills draw events while under way (`data/bill_events.json`, see "Law events" in `docs/FEATURES.md`). A new kind of
law may deserve its own event: give it `for` (liberal / hardline / any), optional `kinds`, and two options with real
costs; use `bill` (momentum) and `chance` {p, success, failure} with two `outcomes` texts.

## 5. Tests, saves, docs

- `./run_tests.sh` must stay green. Registry validation runs on load, so a typo in a channel fails every test.
- Modules are covered automatically by `tests/test_modules.gd` (all levels vs. default). For a policy, or for
  specific module behaviour, add a few `check(...)` lines in the closest test, e.g. direction of the main effect
  after 5 years at level 3 in `test_economy.gd`, or the vote in `test_politburo.gd`.
- **Old saves:** `State.new_game` creates a state entry per policy/module, but `State.from_json` doesn't add
  missing ones, so a save from before the change crashes on load (`PolicySystem.update` reads `log[key]`).
  Add a small fill-in in `State.from_json` for missing policy/module keys (intensity 0, effective 0, log
  `{"1970": 0.0}` / level 0). Mention it to the user.
- UI: policies and modules appear automatically (Politbüro "Draft a bill", policies panel, laws panel). Take a
  screenshot of the Draft-a-bill page with the `ui-screenshot` skill (`politburo new`) to check the name and level
  texts fit.
- Docs: if the law adds a mechanic (module) or a new kind, update `docs/FEATURES.md` / `docs/ECONOMY.md`.

## Historical content

The game is set in the real GDR. Laws may be historical (NÖS, Intershop, travel easing) or plausible
alternatives. Keep descriptions factual and neutral in tone. Don't invent compromising facts about real people
(the same rule as `politburo_members.json`). Placeholders exist for that reason.
