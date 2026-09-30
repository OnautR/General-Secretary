---
name: balance-check
description: Simulate the GDR strategy game headless from 1971 to 1989 and report how the economy, mood, debt and politics develop, as a baseline or compared with a change (policy, module, budget setting, JSON tuning, code change). Use this whenever the user asks about game balance, difficulty, "is X too strong/weak", "what happens if", tuning numbers in data/*.json, or after changing economic, political or Cold War mechanics, even if they don't say "balance check".
---

# Balance check

Tests in this project check mechanics (direction, limits, determinism), not balance (see "Balance status" in
`docs/FEATURES.md`). This skill answers the balance question with numbers: run the game year by year with no
player action (the baseline), run it again with the change, and compare the two.

## 1. Run the simulation

```sh
S=<your scratchpad dir>
SIM=.claude/skills/balance-check/scripts/simulate.gd
godot --headless --path . -s $SIM -- --out $S/base.json --label baseline
godot --headless --path . -s $SIM -- --out $S/aut3.json --label "AUT level 3" \
  --cmd '{"type": "set_policy_level", "key": "AUT", "level": 3}'
```

Each run takes a few seconds. Options:
- `--cmd JSON` (repeatable): any `game.execute` command (see "Commands" in `docs/ARCHITECTURE.md`), e.g.
  `{"type": "set_budget", "key": "science", "value": 0.04}`, `{"type": "build", "project": "housing", "bezirk": "DRE"}`,
  `{"type": "order_machinery", "package": "micro", "factory": "ROBOTRON", "financing": "credit"}`.
  Add `"year": 1976` to run it just before that year (default: before 1971).
- `set_policy_level` / `set_module_level` are applied **directly, bypassing the Politbüro**, so the run shows the
  economic effect of a law, not whether it would pass. Use the `add-law` skill's `law_probe.gd` for the vote.
- `--until YEAR` (default 1989, the game's last year).
- `--data DIR`: load the JSON from a copy of `data/` instead of the repo. Use it to **try a tuning idea without
  touching the repo**: `cp -r data $S/tune`, edit the copy, run with `--data $S/tune`, and compare with the
  baseline.

To check a **data or code change**, run the baseline once on the old version and once on the new one. Use
`git stash`, or a worktree of `main`, to get the "before" run. Label both clearly.

Limits of the headless run, worth telling the user: it calls `advance_year()` only. Weekly **events** and
**Politbüro sessions** (from the in-game clock) don't happen, and the player never reacts. So the baseline is
"a General Secretary who does nothing". That's a useful yardstick, not a real playthrough.

## 2. Compare and flag

```sh
python3 .claude/skills/balance-check/scripts/report.py $S/base.json $S/aut3.json [--years 1971,1975,1980,1985,1989] [--csv $S/runs.csv]
```

The first file is the baseline. The report prints key numbers per run, a difference table (✓ better / ✗ worse
for the state), and **flags**: game lost (Credit freeze, Unrest, Ousted, Soviet intervention) and the year,
NaN values, failed commands, debt ratio ≥ 1, satisfaction near the unrest threshold, negative growth, big
deficits, Politbüro or Moscow backing below 30, and resource shortages.

For values the table doesn't show (budget lines, shortages per year), read the JSON: `years[i]` has every key
listed in `KEYS` at the top of `simulate.gd`. Add keys there if you need more.

## 3. Report to the user

Lead with the answer to their question, in plain language, then the evidence. For example: "Level 3 of *Fewer plan
targets* is strong economically (+48 bn M national income by 1989, debt ratio 0.56 instead of 1.67), but it costs
so much Politbüro backing that you're ousted in 1977 instead of 1983. It's too cheap economically and too deadly
politically." Then:
- the few numbers that matter for the question (not the whole table, unless asked)
- the flags that are new or worse compared with the baseline
- a concrete tuning suggestion with the JSON path, e.g. `data/policies.json → AUT.effects.PB: -8 → -5`,
  when something looks off. Test the suggestion with `--data` on a copy before recommending it, and show its
  numbers too.

Game-design judgement belongs to the user. Present trade-offs and suggestions; change numbers in `data/` only
when asked. If you do change data, run `./run_tests.sh` afterwards, because some tests check default-path properties
(e.g. no resource shortages without player action).

If the user wants charts, use the `--csv` output with the `dataviz` skill (e.g. an HTML artifact with national
income, debt ratio and satisfaction over time, one line per run).
