# Bloom

A mouse-first radial, vertical or horizontal workspace switcher for the Omarchy shell.

![Bloom preview](preview.png)

Demo: [`assets/demo.webp`](assets/demo.webp) (about 5 s loop: open, hover to peek, drag a window to another workspace, release).

## Install

```sh
omarchy plugin add https://github.com/chrisdavila7/omarchy-bloom --enable
```

The installer offers to place a Bloom icon on the bar. On a fresh install, the welcome notification offers **Try it now** to open Bloom.

## Open it

Left-click the bar icon to open or close Bloom; right-click it to open Settings. To use a gesture or mouse shortcut, add this line to `~/.config/hypr/bindings.lua`, reload Hyprland once, then choose **Gesture** and/or **Mouse** in Settings:

```lua
pcall(dofile, (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/hypr/bloom-triggers.lua")
```

You can instead write a [manual trigger](#triggers-in-detail). Bloom opens at the cursor; click outside it or toggle again to close it.

## Use it

- Hover a workspace to see its windows; click it to switch.
- Drag a window to another workspace to move it without changing focus.
- Drop a window on another window to place them side by side on a dwindle workspace; otherwise it moves normally.
- In the Bloom layout, click the centre well for a new workspace, or drop a window there to move it to one. The Vertical and Horizontal layouts have no new-workspace action.
- Drag towards an edge bordering another monitor to reveal its workspaces, then drop on a slot to move the window there.
- Open the Settings gear to change the layout, theme, pinned workspaces or triggers.

## Remove

```sh
omarchy plugin remove io.github.chrisdavila7.bloom
rm -f ~/.config/hypr/bloom-triggers.lua
rm -rf ~/.local/state/bloom
```

Delete the include line from `~/.config/hypr/bindings.lua`, along with any Bloom bindings, gestures or layer rules you added manually, then run `hyprctl reload`. If you use `$XDG_CONFIG_HOME`, delete its `hypr/bloom-triggers.lua` instead. Search for leftover lines with:

```sh
grep -n -i bloom ~/.config/hypr/*.lua
```

## Requirements

- Omarchy with its Quickshell shell and Hyprland 0.55+ using a Lua config; tested on 0.56.
- `python3` for side-by-side placement; `timeout`, `python3`, `wl-copy` and `notify-send` for trigger settings and the welcome notification. The notification daemon must support actions for Copy setup.
- A Nerd Font for layout glyphs and the gear; fallback symbols are used without one.

---

## Reference

### Settings

The card has **Look** rows for Layout (Bloom / Vertical / Horizontal), Theme (Neutral / Omarchy), and Pinned (Auto / 3 / 5 / 10). **Trigger** has Gesture (Off / 3↑ / 4↑, shown when a touchpad is detected) and Mouse (Off / Super+Mid / Super+Alt+Mid), plus setup or duplicate warnings where applicable. Hints are controlled through IPC, not a card row.

Vertical is a column of workspace slots and Horizontal a row, in the same order as the Omarchy bar. Both open centred on the cursor, with the window chips and the Settings card on the side facing the screen centre.

Pinned Auto follows the Omarchy bar's Workspaces widget, currently five; occupied or current workspaces beyond the pinned count are added. Workspaces assigned to other monitors are omitted.

Stored in `~/.local/state/bloom/settings.json`:

```json
{ "layout": "bloom", "theme": "omarchy", "hints": true, "hintOpens": 0,
  "learned": { "switch": false, "move": false, "place": false, "well": false },
  "hintShows": { "switch": 0, "move": 0, "place": 0, "well": 0 }, "ipcTriggerSeen": false,
  "pinned": "auto", "gesture": null, "mouse": null, "unsupportedNoticeFor": "" }
```

Each key and each action entry is validated independently. Layout defaults to `bloom`, theme to `omarchy`, hints to true. Only a missing settings file starts fresh onboarding. Existing files (including malformed JSON) default missing/invalid learned entries to true and counts to eight; explicit valid progress is preserved. Fresh installs start false/zero. `ipcTriggerSeen` defaults false and is set by `toggle` IPC. `gesture` (`off`, `3up`, `4up`) and `mouse` (`off`, `super-middle`, `super-alt-middle`) are `null` until you pick something; when unset, Settings shows what your own `bindings.lua` provides; `pinned` (`auto`, 3, 5 or 10; default `auto`) and `unsupportedNoticeFor` (the Bloom version the unsupported-setup notification was shown for; default empty) are validated independently.

Hints retire as you learn each action: at rest **Hover to peek / Click to switch** until you click-switch; over a workspace that has windows **Drag a window / to move it** until a completed drag-move; while you are dragging and the pointer is over a workspace whose windows accept side-by-side placement (not yet over a window) a secondary line **or on a window** under `Move to <n>` (or `Cancel`) until one placement succeeds (once over a window the well shows the real `Place left` / `Place right`); and, after switching is learned, at radial rest **Centre / new workspace** until the well was used. Each hint counts at most once per open and stops after eight such opens. An existing settings file without the new keys counts as everything learned; a missing file starts unlearned. `hints on` resets all progress; Off hides hints. `hintOpens` remains a compatibility counter.

### Triggers in detail

**Recommended: add one line, then pick in Settings.** Add this to `~/.config/hypr/bindings.lua` once (Settings shows it with a **Copy** button until Bloom sees it in your config; Copy setup in the welcome notification copies the same text):

```lua
pcall(dofile, (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/hypr/bloom-triggers.lua")
```

Run `hyprctl reload` (or log in again) once. From then on open Settings and pick a **Gesture** (Off, 3↑, 4↑: three or four fingers swiping up; only shown when Hyprland reports a touchpad) and/or a **Mouse** shortcut (Off, Super+Mid, Super+Alt+Mid). The line is a no-op while the file is missing, so it is safe to add before choosing anything.

- Bloom writes only `~/.config/hypr/bloom-triggers.lua` (or under `$XDG_CONFIG_HOME`), and only after you pick something. It never edits `bindings.lua` or any other file of yours; it only reads `~/.config/hypr/*.lua` to see whether the line is there and whether you already defined a Bloom trigger yourself.
- **Applies live:** adding a gesture or a mouse shortcut, and switching between gestures, work at once without a reload. The choice is saved only after Hyprland accepted it (for example a gesture that another gesture shadows is refused, and the previous one is put back). Every change is also written to `bloom-triggers.lua`, so it survives reloads and restarts.
- **Needs a reload:** removing or replacing the mouse shortcut live happens only when it is provably safe: a fresh `hyprctl -j binds` read must show exactly one bind on that combo and it must be Bloom's (description `Bloom (managed)`). Otherwise (a duplicate, your own bind on the same combo, an unreadable list) nothing is removed and Settings says `Saved. The old shortcut stays until the next hyprctl reload`. The same applies to an old gesture Bloom cannot prove it registered (for example after a reload). Bloom never runs `hyprctl reload` itself. A tiny race remains: Hyprland offers no atomic check-and-remove, so a bind you add in the few milliseconds between Bloom's check and its removal would be removed with it.
- A combo already bound to something else is dimmed and reads **In use**; a pick that would collide is refused with a toast.
- A trigger you already defined in `bindings.lua` (a Bloom `o.bind` line, or a `hl.gesture` on one line that runs the toggle) is shown as the current choice and is never touched; to turn it off, remove it there. The card then notes `Bloom trigger also defined in bindings.lua`.
- The same file also holds the two blur layer rules (see **Blur rules (optional)**), so they are installed on your first pick.

IPC: `gesture off|3up|4up` and `mouse off|super-middle|super-alt-middle` do the same as the Settings rows (an error string is returned when the line is missing, the combo is in use, there is no touchpad, or a previous change is still applying). `status` reports `gesture`, `mouse` (what Settings shows), `gestureSaved`, `mouseSaved`, `triggersFile` (`missing`, `managed` or `included`), `triggerState` (`unknown`, `fresh` or `included`) and `triggerManual`.

**Manual alternative.** If you prefer to write the lines yourself, put them in `bindings.lua` and run `hyprctl reload`. Use either this or the Settings rows for a given trigger, not both (a gesture defined twice is refused by Hyprland):

```lua
-- 3-finger swipe up (remove if that gesture is already used)
hl.gesture({ fingers = 3, direction = "up", action = function() hl.exec_cmd("omarchy-shell io.github.chrisdavila7.bloom toggle") end })
-- middle click with Super; the description must start with "Bloom" so Settings can recognise it
o.bind("SUPER + mouse:274", "Bloom", "omarchy-shell io.github.chrisdavila7.bloom toggle")
```

Hyprland reports Lua binds as dispatcher `__lua` with an opaque argument, so Bloom recognises a bind of yours only by a description starting with the case-sensitive word `Bloom` (its own managed bind is `Bloom (managed)`), or a plain `exec` bind of the toggle command. Gestures cannot be queried, so only a one-line `hl.gesture` that runs the toggle in `bindings.lua` is detected. Detection refreshes on startup, Settings open and after each pick.

`bin/bloom-toggle` runs the same command if you prefer a script path. If Bloom is not installed or enabled (the IPC target is missing) it prints a one-line explanation on stderr and exits 1; when run without a terminal (a key binding) it also sends one desktop notification per boot.

#### Blur rules (optional)

In `~/.config/hypr/looknfeel.lua`:

```lua
hl.layer_rule({ match = { namespace = "^bloom$" }, blur = true, ignore_alpha = 0.2, no_anim = true, animation = "none" })
hl.layer_rule({ match = { namespace = "^bloom-veil$" }, no_anim = true, animation = "none" })
```

Bloom works without these but looks flatter. With blur on, the 2 px seams between petals/slots and the center well are drawn at an alpha above `ignore_alpha`, so they frost like the glass instead of showing the sharp wallpaper. Bloom keeps clear of bars that reserve screen space (Omarchy's bar on any side). Apply changes with `hyprctl reload`.

### IPC

Run as `omarchy-shell io.github.chrisdavila7.bloom <function> [arg]`.

| Function | Argument | Result |
| --- | --- | --- |
| `toggle` | none | Open or close Bloom. |
| `toggleAt` | `x y screen settings edge barSize` | Toggle at global logical coordinates on the named screen; `settings` is `true` or `false`; `edge` and `barSize` ensure clearance (used by the bar widget). |
| `layout` | `bloom`, `vertical` or `horizontal` | Set the layout; returns the new value, or an error string. |
| `theme` | `neutral` or `omarchy` | Set the theme; returns the new value, or an error string. |
| `hints` | `on` or `off` | Turn the first-run hints on (resets all learned actions and hint counts) or off; returns the new value, or an error string. |
| `pinned` | `auto`, `3`, `5` or `10` | Set the pinned workspace count; returns the new value, or an error string. |
| `status` | none | JSON: `pinned`, `pinnedCount` (resolved), `pinnedSource` (`setting`, `bar` or `default`), `barWorkspaces` (count read from the bar entry, or null), `support` (`ok`, `unsupported`, `unknown`, `pending`), `supportReason`, `unsupportedNoticeFor`, `version`, `open`, `shown`, `pending`, `layout`, `theme`, `hints`, `hintOpens` (legacy open counter), `learned`, `hintShows`, `ipcTriggerSeen`, `gesture`, `mouse`, `gestureSaved`, `mouseSaved`, `triggersFile`, `triggerState`, `triggerManual`, `triggerApplying`, `triggerStatus`, `touchpad` (true/false/null), `triggerDetection` (last bind evidence or null), `reducedMotion`, `hypr` (the resolved Hyprland look, see **Follows your Hyprland look**). |
| `gesture` | `off`, `3up` or `4up` | Choose the touchpad gesture (needs the include line; applied live where safe). Returns the name, or `error: <reason>`. |
| `mouse` | `off`, `super-middle` or `super-alt-middle` | Choose the mouse shortcut. Same rules. |
| `reloadLook` | none | Re-read Hyprland's look now (it is read at start, after every config reload and in the background after each open; a live `hyprctl eval` sends no reload event). Returns `ok`. |

### Follows your Hyprland look

Bloom keeps its own shapes and unfold choreography but takes its feel from your Hyprland config. It reads these options in one `hyprctl --batch` call (`backend.py hypr`) at start, after every Hyprland config reload (the `configreloaded` event, debounced 150 ms) and in the background after every open. A live edit through `hyprctl eval` (what HyprMod uses) emits no Hyprland event at all (checked on the event socket), so the open itself is the trigger: it always draws from the values it already has and never waits for the read; if the read finds a change, fill opacity and blur density crossfade over 200 ms and durations, curves and the shadow apply from the next animation or frame. Reads never overlap and are limited to one per 500 ms, so rapid toggles cannot pile up processes. `status` reports the result under `hypr`; `reloadLook` forces a re-read.

| Followed | Read from | Effect |
| --- | --- | --- |
| Open and close | the `layersIn` leaf (opening) and the `layersOut` leaf (closing) of `hyprctl -j animations`: `speed`, `bezier`, `enabled`, each resolved like Hyprland does (`layersIn` or `layersOut` -> `layers` -> `global`: the first one you overrode wins, with all three of its values) | The unfold uses the `layersIn` bezier forward; the fold plays the `layersOut` bezier mirrored (`1 - ease(1 - t)`), so petals leave quickly and settle softly. Durations are multiplied by `speed / 3.81` of their own leaf (3.81 = Hyprland's default `layers` speed; 7.62 is twice as slow; limited to 0.1x - 10x): the open by `layersIn`, the 120 ms close by `layersOut`, with a 100 ms minimum for an animated close. On this machine (Omarchy: `layersIn` 4.0 `easeOutQuint`, `layersOut` 1.5 `linear`) the ring opens in about 190 ms and closes in 100 ms. A disabled `layersIn` gives the 80 ms fade open (reduced motion, below) and a disabled `layersOut` the 80 ms fade close, independently. Bloom's own overshoot is gone: a curve with y above 1 carries its own. |
| Animation speed and curve of everything else | the `layers` leaf (`global` when not overridden) | Hover grow, press, rim catch, aim, chips, bands, settings card, toast and selection pill use this leaf's speed and bezier. Hover-type response times (hover grow, press, rim catch, aim) follow the speed only inside a **0.5x - 2x clamp**, so a very slow config does not make the pointer feedback laggy. The pointer-drift spring, the linear unfold clock and the drag-ghost fade are not Hyprland curves. |
| Animations off | `animations:enabled` (everything), the `layers` leaf `enabled` (everything but the unfold / fold), `layersIn` / `layersOut` `enabled` (open / close) | Reduced motion (below). |
| Window opacity | `decoration:active_opacity` | Multiplies every glass fill: petals, slots, centre well, window chips and their band, hover label, caption pill, settings card, toast, drag ghost. Text, icons, the accent tick and the count pips keep full opacity. A fill never drops under alpha 0.22, so it always stays above the layer rule's `ignore_alpha` (0.2) and keeps being blurred. |
| Blur | `decoration:blur:enabled`, `size`, `passes` | Blur strength is `size * passes / 16`, capped at 1 (0 when blur is disabled); 16 and above counts as strong and keeps Bloom's own fill alphas. Weaker blur raises every fill alpha towards 0.85 in proportion (before the opacity multiplier), so a busy wallpaper stays quiet behind the glass; with blur off the fills are at 0.85. The 2 px seams only follow the opacity. |
| Shadow | `decoration:shadow:enabled`, `range`, `render_power`, `color`, `offset` | When enabled, a soft shadow with Hyprland's range, power falloff, colour and offset surrounds the ring's outer silhouette, the vertical column's groups, the caption pill, the settings card and the toast. It is one cached layer per surface, nothing is drawn under the glass, and the ring's shadow grows and fades in with the unfold (the same eased progress as the petals' outer edge, scaling the one cached layer; the vertical column's group shadows do the same, scaled about the column's centre; the fold mirrors it) instead of popping in. Its densest alpha is capped at 0.19 (below `ignore_alpha`) so it is never blurred into a halo; an opaque shadow colour is therefore drawn at 0.19. When disabled there is none. |

### Light Omarchy themes

With the **Omarchy** theme setting, a light Omarchy theme switches Bloom to light frosted glass: the glass base is a light neutral tinted 10% with the accent (and a little denser, `+30%` of the missing alpha, because a light fill has no darkness to hide the wallpaper), text, icons, count pips and seams are dark, hover darkens the glass instead of lightening it, the rim catch and borders are dark hairlines, and the accent is darkened (same hue, saturation capped at 0.65, lightness lowered until it reaches 4.5:1 against the reference light glass, floor 0.18). The same dark accent drives the bar icon's current-workspace dot and the toast. It crossfades like a theme switch.

Light or dark comes from the `mode = "light"|"dark"` line of the current theme's `colors.toml` (`Host.Color.currentThemePath`); without it, from the luminance of the host background (> 0.4 is light). **Neutral** is always the smoked dark glass; dark Omarchy themes look exactly as before (every light mix is a no-op at 0). Measured with the five light themes shipped in `/usr/share/omarchy/themes` (catppuccin-latte, flexoki-light, lupine, rose-pine, white): ink on the light glass 6.9:1 over a black backdrop, 9.7:1 over mid-grey, 13.1:1 over white; the darkened accent 3.1-3.2:1 (black backdrop), 4.3-4.5:1 (mid-grey), 5.8-6.0:1 (white). Bloom does not switch your theme or read other plugins' files.

Not followed, on purpose: rounding, gaps and borders (Bloom's own geometry stays), `inactive_opacity`, and the other blur and shadow options. If `hyprctl` fails, Bloom uses its own look (scale 1, `easeOutQuint`, no opacity change, strong blur, no shadow). The blur layer rule for `^bloom$` cannot be queried; Bloom assumes the one in **Blur rules (optional)**.

### Reduced motion

Bloom follows Omarchy's own switch (`omarchy toggle animations off`, i.e. Hyprland animations disabled; the shell exposes it as `Style.reduceMotion`) and Hyprland's own animation settings (`animations:enabled`, the `layers` leaf for chips and the card, `layersIn` for the open, `layersOut` for the close). When one is on, every animation duration is 0, there is no unfold stagger, overshoot, or pointer drift, and opening or closing is a single 80 ms fade (the open and the close are decided separately: only a disabled `layersIn` fades the open, only a disabled `layersOut` the close). Chips, bands and the settings card fade for 90 ms instead of popping. `status` reports it as `reducedMotion`. There is no Bloom-specific setting.

### Multi-monitor

Bloom shows workspaces on the monitor under the pointer. During a drag near an edge bordering another monitor, a strip shows that neighbour's existing workspaces. Drop on a slot to move the window without changing focus; the strip retracts after a drop or when the pointer moves more than 80 px from the edge. A release on the neighbour's own area cancels the drag.

Omarchy workspace layout files (`~/.local/state/omarchy/workspace-layouts/<n>.lua` and `default.lua`) provide layout glyphs and side-by-side placement information. If absent, Bloom falls back to Hyprland's reported layout, then `dwindle`. Side-by-side placement uses `o.workspace_mode` to set a scratch workspace to dwindle; if that fails, Bloom falls back to a plain move.

### Known limitations

- No keyboard navigation.
- Workspaces 1–N (see **Pinned**) are always shown, except slots Hyprland has already put on another monitor: with several monitors the ring/column lists only the monitor under the pointer (its own workspaces, their windows and drop targets).
- Cross-monitor drag: the strip lists only the neighbour's existing workspaces (it never creates one), only the edges of the monitor Bloom is open on, and a release beyond the edge (on the neighbour's own area) cancels. Live-tested with temporary headless outputs and a virtual pointer on the right and bottom edges, in both layouts, with a dark and a light theme and with reduced motion (no errors; the fade is not judged by eye). The left and top edges are covered by the geometry tests only. The feel of the slide on real hardware is unverified.
- Multi-monitor and display scales were tested on a temporary headless Hyprland 0.56.2 output (`hyprctl output create headless`) next to the laptop panel (eDP-1 at 1.5), not on real external hardware: second monitor right of, left of and above eDP-1 (positive, negative and offset layout origins), scales 1.0, 1.25, 1.6 and 2.0, an odd 1707x1067 mode, both layouts, the Settings card, window chips, drag and the bar icon on both monitors. Rotated/transformed monitors, mixed-DPI drags across monitors, fractional scales other than the ones listed and bars that reserve space on one monitor only were not exercised live (the geometry is unit-tested for those sizes and insets).

### Dependencies and licenses

- Bloom's code: MIT (see [LICENSE](LICENSE)).
- Bundles the Inter font under the SIL Open Font License 1.1 ([assets/fonts/INTER-OFL.txt](assets/fonts/INTER-OFL.txt)).
- Runtime: Quickshell (via Omarchy), Hyprland, `hyprctl`, `python3`.

### Development

See [CHANGELOG.md](CHANGELOG.md) for release history.

```sh
node tests/test_geometry.js
node tests/test_column_geometry.js
node tests/test_onboarding.js
node tests/test_pinned.js
node tests/test_hyprlook.js
python3 -m unittest discover tests
/usr/share/omarchy/bin/omarchy-plugin-validate .
```
