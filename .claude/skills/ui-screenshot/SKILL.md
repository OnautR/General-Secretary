---
name: ui-screenshot
description: Render screenshots of the GDR strategy game (Godot) headless and look at them, to check UI work visually or compare against docs/screenshots. Use this whenever you change anything under ui/, game_theme.gd, fonts, icons or art, when the user asks to "show", "screenshot", "see" or "check how X looks", when a UI bug is reported, or before committing UI changes, even if the user doesn't say "screenshot".
---

# UI screenshot check

In a cloud session you can't see the running game, so a screenshot is the only way to catch UI problems:
overlapping text, clipped labels, wrong colours, empty panels. Tests don't catch those. This skill renders
the real scene under a virtual display (Xvfb + OpenGL) and you look at the PNG with the Read tool.

## Take a screenshot

```sh
S=<your scratchpad dir>
.claude/skills/ui-screenshot/scripts/shot.sh $S/economy.png economy budget
```

Arguments after the output file are passed to `tools/screenshot.gd`: `[what] [arg] [days] [tab]`.

| what | arg | shows |
|---|---|---|
| *(none)* | | main map, 1 January 1971 |
| `economy` · `foreign` · `politburo` · `settings` | page id | a modal screen on that page |
| `industry` · `resources` · `trade` | | side screen |
| `menu` | | settings menu |
| `pbdemo` | member id (default `ECON_3`) | Politbüro chamber with a bill, deal and lobbying already done |
| `pbpage` | page | Politbüro page |
| `pbpassing` | law key, `days`, stage (`consultation`/`zk`/`volkskammer`), target level | Laws page with that law being passed (outline, stage track, momentum) |
| `lawevent` | law key, `days`, event id from `data/bill_events.json` | a law event popup |
| `proclaim` | law key, `days`, `-`, target level | the *Law proclaimed* popup |
| `pbyears` | years to simulate first, `days`, law key, level | Laws page later in the game (public opinion with real grievances) |
| `pbdraft` | law key (`C_ECO`, `AUT`, …), then `days`, then target level/option index | Draft-a-bill page with that law selected |
| `kombinat` | Kombinat id, e.g. `ELECTRONICS` | Kombinat window |
| `demo` | Kombinat id | Kombinat window with projects and a Western order under way |
| `region` | region id: `BER KUE BRB LAU CHE SAX THU` | region panel |
| `bezirk` | Bezirk id, e.g. `DRE`, then `days`, then tab 0–1 | Bezirk window (Overview, Projects) |
| `build` | building key (`housing`, `new_works:ELECTRONICS`, `modernise` = renew machines) or `underway`; then `days`; then a Bezirk or works id to point at | build panel, placing that building on the map, with the banner for the place pointed at |
| `western` | | Economy → Western machinery |
| `machines` | Kombinat id (optional), e.g. `CARS` | Update machines menu (production methods) for that Kombinat |
| `mode` | map mode id, e.g. `industry`, `pollution`, `construction` | map in that mode |
| `bubble` | | hover bubble on a left-bar button |
| `event` | event id from `data/events.json` (default: the first event) | event popup |
| `hover` | top-bar key `Bal D date Z NI PE MB PB`, or `x,y`; then `days`, optional screen and page | tooltip / hover card after the tooltip delay, e.g. `hover NI 400` or `hover 1215,310 400 economy budget` |

Page ids: economy `overview budget valuta machinery construction income living` · foreign
`overview military moscow bloc` · politburo `chamber new cadres demands laws` · settings
`game saves interface display audio gameplay`. Bezirk ids: `BER ROS SCH NBG POT FFO COT MAG HAL LEI DRE KMS ERF GER SUH`.
Other ids live in `data/*.json`. If a screen you need is missing, add a `match` branch to `tools/screenshot.gd`.
It's a dev tool, so extending it is fine.

`days` (the 3rd argument) runs the clock first so charts, notifications and history have data.
For a mid-game look use e.g. `economy overview 400`.

## The standard set

```sh
.claude/skills/ui-screenshot/scripts/shot.sh --set $S/shots
```

This renders 12 screens in about 50 seconds, named like the references in `docs/screenshots/game_*.png`. Use it
after changes that can affect many screens: the theme, fonts, the HUD, `screen_base.gd` or `proto/` widgets.

## Look at it

Open the PNG with the Read tool and actually inspect it:
- the thing you changed is visible and looks as intended
- no overlapping or clipped text; numbers are formatted (no `nan`, no 12-digit floats)
- nothing broke next to it: the top bar, left bar, clock and map-mode panel are still in place
- layout matches the 1920×1080 paper prototype conventions in `docs/UI.md`

To compare with a reference, Read both images (`docs/screenshots/game_<name>.png` and yours) and compare them.
Game state differs between shots (dates, numbers), so compare layout and style, not values. Describe what
you see honestly. If something looks off, say so and fix it rather than calling it fine.

## Where files go

Screenshots are scratch files, so keep them in the scratchpad, not the repo. Only overwrite
`docs/screenshots/*.png` when the user wants the docs updated or a UI change makes the old reference wrong;
then mention it in the commit. To show the user a screenshot, send it with SendUserFile.

## Troubleshooting

- `godot: not found`: the SessionStart hook installs it; run `.claude/hooks/session-start.sh` with
  `CLAUDE_CODE_REMOTE=true`, or set `GODOT=/path/to/godot`.
- `SCRIPT ERROR` in the output: a real error in the UI code. The screenshot may still be written, so fix the error
  anyway.
- Black image: the renderer didn't draw. Keep `--rendering-driver opengl3`; Vulkan doesn't work under Xvfb.
