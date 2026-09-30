# GDR Strategy – Core (Godot 4.3, GDScript)

Strategy game about running the GDR from 1971. Backend in `core/`, player UI in `ui/game/`, all tunable
numbers in `data/*.json`. Read the relevant doc before changing a domain:
`docs/ARCHITECTURE.md` (tick order, commands, "Adding things"), `docs/ECONOMY.md`, `docs/FEATURES.md`,
`docs/MAP_INTERFACE.md`, `docs/UI.md`.

## Rules that must not break
- The UI talks only to `core/game.gd`. State changes go through `game.execute({"type": ...})`; never write `game.state` from outside.
- `game.state` is a plain JSON-serialisable Dictionary (string keys, no objects/nodes) so save/load stays trivial.
- Deterministic: no `randf()`/`randi()`. Randomness only via a seeded RNG stored in the state.
- Data over code: new policies, factories, markets, map modes → JSON. New *kinds* of mechanics → new system in `core/systems/` or module in `core/modules/`.
- Structural modules are neutral at level 0.
- `regions.json`, `factories.json`, `resources.json` are generated: edit `tools/generate_industry_data.py` and run it, don't hand-edit.
- New yearly step → call it at the right place in `Game.advance_year` and add it to the tick table in `docs/ARCHITECTURE.md`.

## Style
- Match surrounding code: typed GDScript, `##` doc comments on files and non-obvious functions, compact one-line `if`s are fine.
- Short economic symbols (`NI`, `GO`, `KU`, `Rev`, …) are intentional and match `docs/ECONOMY.md`.
- UI positions follow the 1920×1080 paper prototype (see `docs/UI.md`).
- Keep docs in sync: a changed mechanic updates its doc and the test table in `README.md`.

## Commands
```sh
./run_tests.sh                                              # all headless tests (prints RESULT per file)
./run_tests.sh --ui                                         # UI-only changes: just test_ui + test_hud (+ screenshots)
godot --headless --path . -s tests/test_economy.gd          # one test
gdlint core ui tests tools                                  # lint (config: gdlintrc)
xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --resolution 1920x1080 \
  --rendering-driver opengl3 -s tools/screenshot.gd -- out.png [screen] [arg] [days]   # screenshot
```
- In cloud sessions `.claude/hooks/session-start.sh` installs Godot 4.3 and gdtoolkit.
- Tests extend `SceneTree`, use a `check(cond, msg)` helper and print `RESULT: PASS` / `RESULT: FAIL (n)`. New test files must be added to the list in `run_tests.sh`.
- After UI changes, take a screenshot of the affected screen and look at it before committing. Put screenshots in the scratchpad, not the repo, unless updating `docs/screenshots`.
- Known lint-parser limitation: gdtoolkit can't parse some one-line lambdas (`game_main.gd`, `hud.gd`); ignore those two parse errors.
