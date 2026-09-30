---
name: add-content
description: Add or change game content in the GDR strategy game (Godot), such as events, Politbüro members, personality traits, Kombinate, works, deposits, resources, goods, markets, Bezirk building projects, Western machinery packages, map modes and budget settings, in the right data/*.json shape with validation, tests and docs. Use this whenever the user wants to add, extend, rename or retune content ("add an event about the 1978 World Cup", "a new Kombinat for microelectronics in Erfurt", "another Politbüro member", "a new map mode"), even if they don't say "content". For new laws/reforms use the add-law skill instead.
---

# Add game content

Rule: **data over code**. New instances of existing kinds of things are JSON only; the engine picks them up.
Only a new *kind* of mechanic needs code (a system in `core/systems/` or a module). If the request needs a new
mechanic, say so and agree the scope with the user before writing code.

Laws and reforms (policies, structural modules) have their own skill: **add-law**.

## Where each kind of content lives

| Content | File → key | Notes |
|---|---|---|
| Event | `data/events.json` → `events` | format in the file's `_note` (below) |
| Politbüro member | `data/politburo_members.json` → `members` | faction, traits, loyalty 0–100, discipline 0–1 |
| Personality trait | `data/personality_traits.json` → `traits` | modifiers: persuade, patronage, stance_shift, … |
| Faction agenda / condition | `data/politburo_members.json` → `factions.<F>` | agenda items reference policy/module keys |
| Kombinat, works, Bezirk, deposit, resource | `tools/generate_industry_data.py` | **generated**: edit the script, run `python3 tools/generate_industry_data.py`; never hand-edit `regions.json`, `factories.json`, `resources.json` |
| Good | `data/goods.json` | |
| Market | `data/markets.json` | a new currency also needs an account in `state.accounts` and a branch in `TradeSystem.buy/sell` (code) |
| Bezirk project / works action | `data/construction.json` → `bezirk_projects` / `works_actions` | a new *effect* key needs handling in `ConstructionSystem._complete` (code) |
| Western machinery package | `data/machinery.json` → `packages` | `kombinate` must exist |
| Map mode | `data/map_modes.json` → `modes` | `metric` must be a key of the region/Bezirk metrics in `industry_system.gd` |
| Budget setting / budget line | `data/economy.json` → `settings`, `*_lines` | amounts computed in `EconomySystem.allocation` (code) |
| Cold War, bloc countries, arms | `data/coldwar.json` | |

Before adding, open the file and read 2–3 existing entries of the same kind plus the `_note`. Copy their shape
exactly. The notes are the spec.

## Events (the most common request)

```json
{"id": "worldcup_1974", "title": "Sparwasser scores", "trigger": {"year": 1974, "month": 6, "day": 22}, "once": true,
 "text": "Two or three sentences, present tense, concrete: who, what, what the Bezirk secretaries ask of you.",
 "options": [
   {"text": "Short imperative choice", "effects": {"macro": {"Z": 2.0}}},
   {"text": "The other choice, with a real trade-off", "effects": {"macro": {"Loy": 1.0, "MB": -2.0}}}]}
```
- Trigger by date (`year`, `month`, `day`) and/or by `condition: {stat, op, value}` with `min_year`, checked
  weekly. Repeatable events need `"once": false` and `cooldown_years`.
- Effect keys (from the `_note`): `macro` (added to current values: Z, Loy, PB, MB, VK, D, KU, …), `budget`,
  `stock`, `accounts`, `module`/`policy` (set a level), `growth` (0.01 = 1 pp this year), `faction_discontent`,
  `coldwar {tension, pressure}`, `border`, `defence`, `bloc {COUNTRY: {relation, influence}}`.
- Give **every option a cost or a risk**. An event with one obviously right answer isn't a decision. Keep
  magnitudes in line with existing events (Z ±2–3, D +0.4, …).
- Historical events: get the date and facts right; alternatives are fine if framed as choices.
- Events fire from the in-game clock, not from `advance_year()`. Check yours by grepping `state["events"]` after
  running days (as tests do), or take a screenshot of the popup with the `ui-screenshot` skill (`event <id>`) to check the text and
  options fit.

## Politbüro members

Only faction leaders are real people. Everyone else is a `[Placeholder] …` with `"real": false`. **Never give a real
person invented compromising traits** (`corruptible`, `has_secrets`, …), per the `_note` in the file. When adding
a member, keep 21 members in total (`tests/test_politburo.gd` checks this) or update the test and the hemicycle
UI deliberately, and check that faction seat counts in `data/politburo.json` still match.

## Industry (generator)

Edit the lists at the top of `tools/generate_industry_data.py` (REGIONS, BEZIRKE, RESOURCES, DEPOSITS, KOMBINATE,
works), run it, and commit both the script and the three regenerated JSON files. Constraints enforced by
`Registry.validate()` and the tests:
- works `share_1970` values sum to 1, so taking share for a new works means reducing others
- every reference (region, Bezirk in that region, Kombinat, good, deposit, resource) exists
- deposit capacity doesn't bind on the default path (`tests/test_resources.gd`: no shortages without player action)

## After every change

1. `./run_tests.sh`. Data is validated on load, so a broken reference fails everything with "Data errors: …".
2. If the content shows in the UI (new Kombinat, map mode, project, member), take a screenshot with the
   **ui-screenshot** skill and look at it. Long names are the usual breakage.
3. If it has economic weight (new works, package, budget line, strong event), run a quick **balance-check**
   baseline and compare with the version before your change.
4. Add a test line when the content has rules (a project's effect, a package's COCOM flag). Pure flavour (an
   event's text) needs none.
5. Docs: update the matching doc (`docs/FEATURES.md`, `docs/ECONOMY.md`, `docs/MAP_INTERFACE.md`) when you add a
   new *type* of entry or change counts the docs mention (e.g. "18 Kombinate", "21 members").

## Writing style for player-facing text

English, short, concrete, a little dry. Match the tone of the existing entries ("Frost grips the Republic. Lignite
freezes in the wagons…"). German terms that the game already uses stay German (Kombinat, Bezirk, Volkskammer,
Politbüro, Valuta). Numbers belong in effects, not in the text.
