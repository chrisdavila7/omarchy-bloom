# Bloom

A mouse-first workspace switcher for the Omarchy shell. Open it at the cursor, hover a workspace to see its windows, click to switch, or drag a window onto another workspace to move it.

![Bloom preview](preview.png)

Demo: [`assets/demo.webp`](assets/demo.webp) (about 5 s loop: open, hover to peek, drag a window to another workspace, release).

![Bloom demo](assets/demo.webp)

Version 1.3.0 (see `CHANGELOG.md`).

## Features

- A bar icon opens Bloom at the icon; right-click opens its Settings card.
- Two layouts: **Bloom** (radial) and **Vertical** (column).
- Hover a workspace to reveal its windows.
- Click a workspace to switch to it.
- Drag a window icon onto another workspace to move it silently (focus stays where it is).
- Drop a window icon onto another window to place it side by side (dwindle workspaces; otherwise it is simply moved there).
- The centre well is **New workspace** (Bloom layout): hover it for a `+`, click it to switch to a new empty workspace, or drop a dragged window on it to move that window there silently. The new workspace is the lowest number above 5 that is not shown and has no windows; it joins the ring once it has a window. The Vertical layout has no new-workspace action.
- A living well: while you drag a window the centre reads the verb the release will perform (`Move to 3`, `New workspace` / `→ 9`, `Place left` / `Place right` with the target app, or `Cancel`); it is plain at rest. The vertical layout shows the drag verbs and hints in a small caption pill under the gear.
- The current workspace carries a faint accent wash; empty workspaces are dimmer, occupied ones show window-count pips.
- Contextual hints in the well retire as you learn each action, with an eight-open cap per hint.
- **Pinned** workspaces: the ring/column always shows workspaces 1..N (occupied or current ones beyond N are added; with several monitors, slots that live on another monitor are left out and this monitor's own workspaces beyond N are added). `auto` (default) follows the Omarchy bar's Workspaces widget, which today always shows five, so auto resolves to 5; override with 3, 5 or 10.
- A Settings petal/slot (gear) with **Layout** (Bloom / Vertical), **Theme** (Neutral / Omarchy), **Hints** (On / Off), **Pinned** (Auto / 3 / 5 / 10) and a **Trigger** row (status text plus a compact **Copy** button for the setup block).
- Unsupported setups are detected once at start (Hyprland older than 0.55, or not running a Lua config): Bloom sends one notification per Bloom version, and a toggle or bar click then shows a `Bloom needs Hyprland 0.55+ with a Lua config` toast instead of silently doing nothing.
- Follows your Hyprland look: animation speed and curve, `active_opacity`, shadow and blur (see below). Rounding, gaps and borders are not followed.
- Never takes keyboard focus.

## Requirements

- Omarchy with its Quickshell shell.
- Hyprland 0.55 or newer with a **Lua** config (0.55 introduced the Lua config and every Lua dispatcher Bloom uses). Tested on 0.56. Bloom dispatches through Hyprland's Lua API, so it does not work with hyprlang configs.
- `python3`, only for side-by-side placement.
- `timeout` (coreutils), `wl-copy` (wl-clipboard) and `notify-send`, only for the Trigger button and the first-run welcome notification (the notification daemon must support actions for the Copy setup button).
- A Nerd Font for the layout glyphs and the gear. Bloom asks fontconfig which installed family has them (Omarchy's own `monospace` family first, normally JetBrainsMono Nerd Font). Without one, the current vertical slot shows its number plus the accent tick and the gear a plain symbol.
- Omarchy's workspace layout files (`~/.local/state/omarchy/workspace-layouts/<n>.lua` and `default.lua`) are read for the layout glyphs and side-by-side placement. If they are missing, Bloom falls back to Hyprland's reported layout, then `dwindle`.
- Omarchy's `o.workspace_mode` Lua helper is called only during side-by-side placement (to briefly set a scratch workspace to dwindle). If that step fails, Bloom falls back to a plain move.

## Install

```sh
omarchy plugin add https://github.com/chrisdavila7/omarchy-bloom --enable
```

The interactive installer offers a bar section for the Bloom icon (the default is left, where Omarchy normally puts workspaces). Bloom never edits your Hyprland config. On a fresh install (no `~/.local/state/bloom/settings.json` yet), the welcome notification offers **Try it now** and **Copy setup**; the Settings card's **Trigger** row generates the same setup block at any time. The optional steps below are yours to add.

### Trigger (keybinding and/or gesture)

Copy setup asynchronously checks `hyprctl -j devices` and `binds` (three-second timeouts) and builds one commented Lua block. On a device named touchpad/trackpad it includes an **active** 3-finger swipe-up gesture (with a `remove if 3-finger swipe up is already used` comment; gesture conflicts cannot be queried). It binds `SUPER + mouse:274` (middle click), unless that is bound to something other than Bloom: then the first free of `SUPER + ALT + mouse:274` and `SUPER + CTRL + mouse:274`. If none is free, or the bindings cannot be read, it leaves a comment asking you to choose. The two blur layer rules are included. Bloom never edits your config: paste the block into `~/.config/hypr/bindings.lua` and run `hyprctl reload`.

Example generated block with a touchpad and `SUPER + mouse:274` free (without a touchpad the gesture lines are omitted):

```lua
-- Bloom setup: paste into ~/.config/hypr/bindings.lua, then run hyprctl reload.
-- remove if 3-finger swipe up is already used
hl.gesture({ fingers = 3, direction = "up", action = function()
  hl.exec_cmd("omarchy-shell io.github.chrisdavila7.bloom toggle")
end })
o.bind("SUPER + mouse:274", "Bloom", "omarchy-shell io.github.chrisdavila7.bloom toggle")
hl.layer_rule({ match = { namespace = "^bloom$" }, blur = true, ignore_alpha = 0.2, no_anim = true, animation = "none" })
hl.layer_rule({ match = { namespace = "^bloom-veil$" }, no_anim = true, animation = "none" })
```

The welcome action and Settings Trigger button call the same generator. The Trigger row shows the detected binding, for example **Super + Middle ✓**. Hyprland reports Lua binds as dispatcher `__lua` with an opaque numeric argument, so Bloom recognises its bind only by its description starting with the exact, case-sensitive word `Bloom` (as in the block above); a plain `exec` bind of the toggle command is recognised directly. Otherwise the row shows **Gesture or script** once the `toggle` IPC has been called (persisted), or **Not set**. Gestures cannot be queried. Detection refreshes on startup, Settings open, Copy setup and compositor config reload.

`bin/bloom-toggle` runs the same command if you prefer a script path. If Bloom is not installed or enabled (the IPC target is missing) it prints a one-line explanation on stderr and exits 1; when run without a terminal (a key binding) it also sends one desktop notification per boot.

### Blur (optional)

In `~/.config/hypr/looknfeel.lua`:

```lua
hl.layer_rule({ match = { namespace = "^bloom$" }, blur = true, ignore_alpha = 0.2, no_anim = true, animation = "none" })
hl.layer_rule({ match = { namespace = "^bloom-veil$" }, no_anim = true, animation = "none" })
```

Bloom works without these but looks flatter. With blur on, the 2 px seams between petals/slots and the center well are drawn at an alpha above `ignore_alpha`, so they frost like the glass instead of showing the sharp wallpaper. Bloom keeps clear of bars that reserve screen space (Omarchy's bar on any side). Apply changes with `hyprctl reload`.

## Usage

Left-click the Bloom bar icon to open or close it; right-click it to open directly to Settings. Alternatively, trigger Bloom with your binding or gesture (or `omarchy-shell io.github.chrisdavila7.bloom toggle`). It opens at the cursor. Hover, click, or drag as described above. To close, click outside the petals, or toggle again (the centre well now starts a new workspace instead).

### IPC

Run as `omarchy-shell io.github.chrisdavila7.bloom <function> [arg]`.

| Function | Argument | Result |
| --- | --- | --- |
| `toggle` | none | Open or close Bloom. |
| `toggleAt` | `x y screen settings edge barSize` | Toggle at global logical coordinates on the named screen; `settings` is `true` or `false`; `edge` and `barSize` ensure clearance (used by the bar widget). |
| `layout` | `bloom` or `vertical` | Set the layout; returns the new value, or an error string. |
| `theme` | `neutral` or `omarchy` | Set the theme; returns the new value, or an error string. |
| `hints` | `on` or `off` | Turn the first-run hints on (resets all learned actions and hint counts) or off; returns the new value, or an error string. |
| `pinned` | `auto`, `3`, `5` or `10` | Set the pinned workspace count; returns the new value, or an error string. |
| `status` | none | JSON: `pinned`, `pinnedCount` (resolved), `pinnedSource` (`setting`, `bar` or `default`), `barWorkspaces` (count read from the bar entry, or null), `support` (`ok`, `unsupported`, `unknown`, `pending`), `supportReason`, `unsupportedNoticeFor`, `version`, `open`, `shown`, `pending`, `layout`, `theme`, `hints`, `hintOpens` (legacy open counter), `learned`, `hintShows`, `ipcTriggerSeen`, `triggerStatus`, `touchpad` (true/false/null), `triggerDetection` (last bind evidence or null), `reducedMotion`, `hypr` (the resolved Hyprland look, see **Follows your Hyprland look**). |
| `reloadLook` | none | Re-read Hyprland's look now (it is read at start, after every config reload and in the background after each open; a live `hyprctl eval` sends no reload event). Returns `ok`. |

## Settings

Stored in `~/.local/state/bloom/settings.json`:

```json
{ "layout": "bloom", "theme": "omarchy", "hints": true, "hintOpens": 0,
  "learned": { "switch": false, "move": false, "place": false, "well": false },
  "hintShows": { "switch": 0, "move": 0, "place": 0, "well": 0 }, "ipcTriggerSeen": false,
  "pinned": "auto", "unsupportedNoticeFor": "" }
```

Each key and each action entry is validated independently. Layout defaults to `bloom`, theme to `omarchy`, hints to true. Only a missing settings file starts fresh onboarding. Existing files (including malformed JSON) default missing/invalid learned entries to true and counts to eight; explicit valid progress is preserved. Fresh installs start false/zero. `ipcTriggerSeen` defaults false and is set by `toggle` IPC. `pinned` (`auto`, 3, 5 or 10; default `auto`) and `unsupportedNoticeFor` (the Bloom version the unsupported-setup notification was shown for; default empty) are validated independently.

Hints retire as you learn each action: at rest **Hover to peek / Click to switch** until you click-switch; over a workspace that has windows **Drag a window / to move it** until a completed drag-move; while you are dragging and the pointer is over a workspace whose windows accept side-by-side placement (not yet over a window) a secondary line **or on a window** under `Move to <n>` (or `Cancel`) until one placement succeeds (once over a window the well shows the real `Place left` / `Place right`); and, after switching is learned, at radial rest **Centre / new workspace** until the well was used. Each hint counts at most once per open and stops after eight such opens. An existing settings file without the new keys counts as everything learned; a missing file starts unlearned. Hints On (Settings, or `hints on`) resets all progress; Off hides hints. `hintOpens` remains a compatibility counter.

## Follows your Hyprland look

Bloom keeps its own shapes and unfold choreography but takes its feel from your Hyprland config. It reads these options in one `hyprctl --batch` call (`backend.py hypr`) at start, after every Hyprland config reload (the `configreloaded` event, debounced 150 ms) and in the background after every open. A live edit through `hyprctl eval` (what HyprMod uses) emits no Hyprland event at all (checked on the event socket), so the open itself is the trigger: it always draws from the values it already has and never waits for the read; if the read finds a change, fill opacity and blur density crossfade over 200 ms and durations, curves and the shadow apply from the next animation or frame. Reads never overlap and are limited to one per 500 ms, so rapid toggles cannot pile up processes. `status` reports the result under `hypr`; `reloadLook` forces a re-read.

| Followed | Read from | Effect |
| --- | --- | --- |
| Open and close | the `layersIn` leaf (opening) and the `layersOut` leaf (closing) of `hyprctl -j animations`: `speed`, `bezier`, `enabled`, each resolved like Hyprland does (`layersIn` or `layersOut` -> `layers` -> `global`: the first one you overrode wins, with all three of its values) | The unfold uses the `layersIn` bezier forward; the fold plays the `layersOut` bezier mirrored (`1 - ease(1 - t)`), so petals leave quickly and settle softly. Durations are multiplied by `speed / 3.81` of their own leaf (3.81 = Hyprland's default `layers` speed; 7.62 is twice as slow; limited to 0.1x - 10x): the open by `layersIn`, the 120 ms close by `layersOut`. On this machine (Omarchy: `layersIn` 4.0 `easeOutQuint`, `layersOut` 1.5 `linear`) the ring opens in about 190 ms and closes in about 47 ms. A disabled `layersIn` gives the 80 ms fade open (reduced motion, below) and a disabled `layersOut` the 80 ms fade close, independently. Bloom's own overshoot is gone: a curve with y above 1 carries its own. |
| Animation speed and curve of everything else | the `layers` leaf (`global` when not overridden) | Hover grow, press, rim catch, aim, chips, bands, settings card, toast and selection pill use this leaf's speed and bezier. Hover-type response times (hover grow, press, rim catch, aim) follow the speed only inside a **0.5x - 2x clamp**, so a very slow config does not make the pointer feedback laggy. The pointer-drift spring, the linear unfold clock and the drag-ghost fade are not Hyprland curves. |
| Animations off | `animations:enabled` (everything), the `layers` leaf `enabled` (everything but the unfold / fold), `layersIn` / `layersOut` `enabled` (open / close) | Reduced motion (below). |
| Window opacity | `decoration:active_opacity` | Multiplies every glass fill: petals, slots, centre well, window chips and their band, hover label, caption pill, settings card, toast, drag ghost. Text, icons, the accent tick and the count pips keep full opacity. A fill never drops under alpha 0.22, so it always stays above the layer rule's `ignore_alpha` (0.2) and keeps being blurred. |
| Blur | `decoration:blur:enabled`, `size`, `passes` | Blur strength is `size * passes / 16`, capped at 1 (0 when blur is disabled); 16 and above counts as strong and keeps Bloom's own fill alphas. Weaker blur raises every fill alpha towards 0.85 in proportion (before the opacity multiplier), so a busy wallpaper stays quiet behind the glass; with blur off the fills are at 0.85. The 2 px seams only follow the opacity. |
| Shadow | `decoration:shadow:enabled`, `range`, `render_power`, `color`, `offset` | When enabled, a soft shadow with Hyprland's range, power falloff, colour and offset surrounds the ring's outer silhouette, the vertical column's groups, the caption pill, the settings card and the toast. It is one cached layer per surface, nothing is drawn under the glass, and the ring's shadow grows and fades in with the unfold (the same eased progress as the petals' outer edge, scaling the one cached layer; the fold mirrors it) instead of popping in. Its densest alpha is capped at 0.19 (below `ignore_alpha`) so it is never blurred into a halo; an opaque shadow colour is therefore drawn at 0.19. When disabled there is none. |

Not followed, on purpose: rounding, gaps and borders (Bloom's own geometry stays), `inactive_opacity`, and the other blur and shadow options. If `hyprctl` fails, Bloom uses its own look (scale 1, `easeOutQuint`, no opacity change, strong blur, no shadow). The blur layer rule for `^bloom$` cannot be queried; Bloom assumes the one in **Blur (optional)**.

## Reduced motion

Bloom follows Omarchy's own switch (`omarchy toggle animations off`, i.e. Hyprland animations disabled; the shell exposes it as `Style.reduceMotion`) and Hyprland's own animation settings (`animations:enabled`, the `layers` leaf for chips and the card, `layersIn` for the open, `layersOut` for the close). When one is on, every animation duration is 0, there is no unfold stagger, overshoot, or pointer drift, and opening or closing is a single 80 ms fade (the open and the close are decided separately: only a disabled `layersIn` fades the open, only a disabled `layersOut` the close). Chips, bands and the settings card fade for 90 ms instead of popping. `status` reports it as `reducedMotion`. There is no Bloom-specific setting.

## Removal

```sh
omarchy plugin remove io.github.chrisdavila7.bloom
```

Removing or disabling the plugin (`omarchy plugin remove` / `disable`) also drops its bar icon entry from the bar layout. Then delete the bind, gesture and layer rules you added (a leftover binding that runs `bin/bloom-toggle` now explains itself instead of failing silently), run `hyprctl reload`, and remove saved settings:

```sh
rm -rf ~/.local/state/bloom
```

## Dependencies and licenses

- Bloom's code: MIT (see `LICENSE`).
- Bundles the Inter font under the SIL Open Font License 1.1 (`assets/fonts/INTER-OFL.txt`).
- Runtime: Quickshell (via Omarchy), Hyprland, `hyprctl`, `python3`.

## Known limitations

- No keyboard navigation.
- Workspaces 1–N (see **Pinned**) are always shown, except slots Hyprland has already put on another monitor: with several monitors the ring/column lists only the monitor under the pointer (its own workspaces, their windows and drop targets).
- Multi-monitor and display scales were tested on a temporary headless Hyprland 0.56.2 output (`hyprctl output create headless`) next to the laptop panel (eDP-1 at 1.5), not on real external hardware: second monitor right of, left of and above eDP-1 (positive, negative and offset layout origins), scales 1.0, 1.25, 1.6 and 2.0, an odd 1707x1067 mode, both layouts, the Settings card, window chips, drag and the bar icon on both monitors. Rotated/transformed monitors, mixed-DPI drags across monitors, fractional scales other than the ones listed and bars that reserve space on one monitor only were not exercised live (the geometry is unit-tested for those sizes and insets).

## Development

```sh
node tests/test_geometry.js
node tests/test_column_geometry.js
node tests/test_onboarding.js
node tests/test_pinned.js
node tests/test_hyprlook.js
python3 -m unittest discover tests
/usr/share/omarchy/bin/omarchy-plugin-validate .
```
