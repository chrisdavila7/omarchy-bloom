# Changelog

## 1.3.0 - Onboarding

Summary:

- Bar icon: a five-dot Bloom widget (left-click opens, right-click opens Settings), sized to match first-party icons.
- First run: Try it now / Copy setup notification, device-aware Copy setup block, Trigger status row, contextual hints that retire as you learn each action.
- Safer moves: honest `Move to <n>` drag verb, pinned workspace count (`auto` | 3 | 5 | 10), unsupported-setup notice.
- Multi-monitor: the ring lists only the workspaces of the monitor under the pointer; verified on a second output at several scales.
- Follows your Hyprland look: open / close follow `layersIn` / `layersOut` (speed, bezier, enabled, with Hyprland's inheritance), the rest of the motion the `layers` leaf, plus `active_opacity`, shadow and blur; updated on config reload and picked up in the background at each open, so live `hyprctl eval` / HyprMod edits apply without a reload. Rounding, gaps and borders are not followed.
- New marketplace preview with a trigger caption and a short demo loop (`assets/demo.webp`).

Details:

- Hyprland look: one batched read (`backend.py hypr`, a single `hyprctl --batch`) at start and on every `configreloaded`, new tested module `HyprLook.js`, `status.hypr`, IPC `reloadLook`. Durations scale by the `layers` speed over 3.81 (hover-type times clamped 0.5x-2x), eases use the leaf's bezier (Bloom's own overshoot is replaced by it), disabled animations behave as reduced motion; glass fills are multiplied by `active_opacity` (never under alpha 0.22) and densified when blur is weak or off (towards 0.85); a soft shadow follows `decoration:shadow` (alpha capped at 0.19, below the blur `ignore_alpha`). The ring's shadow scales and fades with the unfold. `hyprctl eval` fires no event, so each open re-reads in the background (cached values draw the first frame; changes crossfade, rate-limited to one read per 500 ms). See README, **Follows your Hyprland look**.
- A successful move shows nothing extra beyond the petal pulse; only failures and fallbacks toast (`Couldn't place window`, `Moved here (<reason>)`, `Move didn't apply`, unsupported setup, Copy setup). The toast window is click-through.
- Device-aware **Copy setup** (welcome notification and Settings Trigger button, one generator): one commented Lua block with an active 3-finger swipe-up gesture on touchpad machines, a `SUPER + mouse:274` bind (or the first free `SUPER + ALT` / `SUPER + CTRL` variant when it is bound to something that is not Bloom) and both blur rules. Never edits config.
- Trigger row shows the detected binding (`Super + Middle ✓`, by the `Bloom` bind description since Lua binds are opaque), else `Gesture or script` once the toggle IPC was seen, else `Not set`.
- Contextual switch/move/place/well hints learn independently, capped at eight shown opens each; the placement hint shows only during an eligible drag; Hints On resets progress. Existing settings migrate missing progress to learned; fresh installs start unlearned. Report progress and trigger evidence in IPC status.
- Add pure onboarding tests for migration, conflicts, opaque Lua evidence, generated setup and hint eligibility.

- Drag verb honesty: over an eligible petal the well's primary line is always `Move to <n>`; the placement hint (`or on a window`) is only the secondary line.
- Settings Trigger row: label, status value and a compact single-line **Copy** button that fit the card.
- Unsupported-setup detection (Hyprland < 0.55 or no Lua config): one notification per Bloom version (`unsupportedNoticeFor` in settings) and a toast on toggle or bar click.
- Pinned workspaces: new key `pinned` (`auto` | 3 | 5 | 10, default `auto` = follows the Omarchy bar Workspaces count, 5 today), Settings row, IPC `pinned`, reported in `status` (`pinnedCount`, `pinnedSource`, `barWorkspaces`, `support`).
- `bin/bloom-toggle` explains a missing/disabled Bloom (stderr line, one notification per boot without a terminal). README documents removal, including that the bar icon is dropped with the plugin.

- Multi-monitor: the ring/column now lists only the workspaces of the monitor under the pointer. Pinned slots that Hyprland placed on another monitor are no longer shown (they used to appear empty because their windows are on the other monitor, and a click pulled focus across); that monitor's own workspaces beyond the pinned range are added (`Pinned.ringIds`, tested). A single monitor is unchanged.
- Pointer-to-screen conversion moved into `Geometry.pointerLocal` (global layout coords minus the screen origin, clamped to the usable area) and is tested with negative and non-zero origins, scales 1.0/1.25/1.5/2.0, odd logical sizes and per-monitor reserved insets (`tests/test_geometry.js`, `tests/test_column_geometry.js`).
- Verified live on a temporary headless second output (right of, left of and above eDP-1; scales 1.0, 1.25, 1.6, 2.0; a 1707x1067 mode): both layouts, corners, Settings card, chips, drag and the bar icon (left/right click) all land on the clicked monitor. See README Known limitations for what is not covered.
- Add an optional five-dot Bloom bar widget: left-click to toggle, right-click for Settings. Final size polish: dots 3.6 px (current 4.4 px), empty dots at 0.55 opacity, ring about 14 px across so it reads like the neighbouring glyphs.
- New marketplace preview (1120x540) with a caption strip (open, hover, drag) and a bar-icon inset; add `assets/demo.webp`.
- Add a Try it now action to the first-run welcome notification.

## 1.2.0 - Living well, accent signature, first run

- Centre well = **New workspace** (Bloom layout): hovering it shows a light `+` (two 14 x 1.7 px rounded strokes at 0.8 opacity) and a small `New workspace` caption on a faint glass lift (white 0.13, no outline). A click switches to the new workspace and closes Bloom (clicking outside the petals, or toggling, still closes). Dropping a dragged window on the well moves it there silently (focus stays), through the same move / pending / confirmation / pulse / toast path as a petal drop, and the well reads `New workspace` / `-> <id>` while you hold it (an accent wash on the well). The id is the lowest number above 5 with no windows that the ring does not show (computed from the same data as the ring, never a special workspace); the new petal joins the ring and opens on the moved window. The well hit radius is the drawn well radius (`Geometry.wellAt`, tested against the petal inner edge: petals win the 2 px where their hit slop overlaps, nothing is both). The vertical layout has no new-workspace action (no slot, no extra target); its behaviour is unchanged.
- Living well: the centre shows what a drag will do, in Inter, at most two lines (12 px Medium over 10 px at 0.6 opacity, shrunk to fit and elided inside the well; the text area is 72 px wide, minimum 8 px), crossfaded over 120 ms: `Move to <n>`, `New workspace` / `-> <id>`, `Place left` / `Place right` with the target app, `Cancel` over the own petal, empty space or the gear, then `Moving...`. It is plain at rest. The hover summary (`Workspace n` / window count) and `Settings` were removed: the number, pips and gear already say it.
- Vertical: drag verbs and hints in a small glass caption pill centred under the gear slot, or above slot 1 when there is no room. It belongs to the column and fades in only when it has text.
- First-run hints: during the first five opens the well (or the caption pill) rotates `Hover to peek` / `Click to switch`, `Drag a window` / `to move it` and (Bloom) `Centre` / `new workspace` while nothing is hovered. Hint text is brighter than hover text: primary 0.95, secondary 0.8 at 11 px, 1 px shadow at 0.5, so it reads over light wallpaper. New settings keys `hints` (bool, default true) and `hintOpens` (int), validated independently. New Settings row **Hints** (On | Off; On restarts the count), IPC `hints on|off`, and `status` reports `hints` and `hintOpens`.
- Accent signature: the current workspace's glass takes a wash of the theme accent (32 % at the outer edge, 12 % at the inner edge), crossfading with the Theme setting. The accent tick stays. Empty workspaces are quieter independent of the wallpaper: the same glass alpha as occupied (0.66, a lower alpha reads lighter over a light wallpaper) with a base about 13/255 darker, no depth light or top light, the number at 0.45 opacity and no pips, in both layouts. Window-count pips are 4 px (was 3) at 0.75 alpha (was 0.55).
- Removed the grayscale app watermark from both layouts (drawing, the main-app tracking, the `watermark*` theme constants and the Effects import).
- First run: if `~/.local/state/bloom/settings.json` does not exist when Bloom starts, it sends one notification ("Bloom is installed") with a **Copy keybinding** action (`notify-send --action`, a copy of the README's keybinding snippet via `wl-copy`) and writes the settings file, so it never repeats. Bloom never edits your config.
- Settings card: new **Trigger** row with a single **Copy snippet** button that copies the keybinding snippet (toast: "Copied. Paste into ~/.config/hypr/bindings.lua"). The card is now four rows (140 px tall); card placement tests updated.
- New marketplace preview: rest, hover with chips of different apps, and a drag in progress with the well reading `Move to 8`.

## 1.1.0 - Polish

- Bloom is never clipped: the ring is always a complete circle. The hub slides inward from the pointer just far enough that the whole bloom (well, every petal, hover growth, dial drift) stays inside the 8 px screen margin. The old edge fan / flip / 1.7x scale-up that produced partial rings is gone (the ring still scales for more than 14 workspaces). Hit-testing follows the hub.
- The ring never rotates: workspace 1 is always at 12 o'clock and the Settings gear is always the last slot, in every corner, edge and the centre (fixed positions for muscle memory).
- Settings card (bloom): placed adjacent to the ring, `cardGap` (10 px) beyond its outer edge including hover growth, at the fully on-screen angle closest to the gear petal (equal angles: the side nearer the screen centre). It never overlaps the ring. While the card is open the gear stays in its hovered state (grown, rim catch lit) in both layouts, so the card reads as belonging to it. Vertical: beside the gear slot on the centre side (other side if it cannot fit).
- Vertical: the current workspace shows Omarchy's layout glyph as a small badge (10 px, text colour at 0.85) above a 14 px number, instead of a big white glyph.
- Well: quiet frosted glass. With a weak compositor blur the old 0.22 fill let the wallpaper show sharply inside the rim (a lens/marble). The fill is now a mid-gray (#484848, a touch lighter than the petal glass) at 0.54 alpha in the centre rising to 0.64 at the rim (always above the blur `ignore_alpha`), which mutes the backdrop (measured: luminance spread inside the well down ~35-40 % over busy waves) while staying lighter and emptier than the petals. The thin upper-rim shadow stays at 0.20; the fill circle is now exactly centred on the well.
- Respects reserved areas: the hub, the vertical column, chip arcs/rows, chip labels, the settings card (both layouts) and the toast clamp to the monitor's usable area (screen minus the zones reserved by layer-shell bars such as Omarchy's, read from Hyprland's monitor `reserved` [left, top, right, bottom], no extra process or latency on open), keeping the 8 px margin inside it. Nothing covers the bar, on any side.
- Seams: 0.32 alpha (was 0.38). A hovered or pulsing petal's seam stops at its neighbours' resting outer edge, so it no longer leaves a dark stub.
- Fallback gear (no Nerd Font) is drawn 1.7x larger in both layouts, so it matches the cog.
- Reduced motion: chips, bands and the settings card use a 90 ms fade instead of appearing instantly.
- Glyphs: the layout glyphs and the gear are drawn in a font that fontconfig confirms has them (the shell's own family first, else an installed Nerd Font). With no such font, the current vertical slot shows its number and accent tick, and the gear a plain symbol, instead of a missing-glyph box.
- Current-workspace accent tick moved 1.5 px further in (6 px) in both layouts, so the hover rim catch no longer touches it; the vertical tick stays vertically centred on the slot, clear of the layout badge.
- Vertical: removed the 1 px light line on the centre-facing edge of every slot; the rim catch stays on the slot's straight edge, clear of the rounded corners.
- App watermark: masked with a soft radial feather, so the app icon's own tile no longer shows as a gray square (still grayscale, same alpha).
- Reduced motion follows Omarchy's `Style.reduceMotion`; all durations go through one function. `status` reports `reducedMotion`.
- Tests: reserved insets (left bar 48/36, top bar 30, combined, all four) keep the bloom, every petal, chips, vertical column, widened slot and both card layouts inside the usable area; bloom stays on screen for every pointer position (dense sweep and all corners/edges), fixed ring orientation and the card placement (on screen, clear of the ring incl. hover growth, nearest the gear), seam paths, vertical card (including the mirrored side).

## 1.0.0

- First public release.
- Bloom (radial) and Vertical layouts, one global setting.
- Settings petal/slot with Layout (Bloom | Vertical) and Theme (Neutral | Omarchy).
- Drag a window chip to another workspace; drop on another chip to place side by side.
- IPC: `toggle`, `status`, `layout`, `theme`.
