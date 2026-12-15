// Every size, colour, duration and glass / light colour rule for Bloom (the `th` object of Service.qml).
// Driven by the service root (`svc`): Theme setting, Hyprland look, light / dark host mode, reduced motion.
import QtQuick
import qs.Commons as Host
import "Light.js" as LT
import "HyprLook.js" as HL

QtObject {
    id: theme
    required property var svc
    // Inter (assets/fonts/Inter-Variable.ttf, SIL OFL 1.1; see assets/fonts/INTER-OFL.txt)
    property FontLoader interFont: FontLoader { source: Qt.resolvedUrl("assets/fonts/Inter-Variable.ttf") }
    // geometry (logical px)
    // Reduced motion: Omarchy's own switch (Host.Style.reduceMotion = Hyprland animations off). Every animation
    // duration goes through svc.dur() (0 when reduced); open/close become one short fade, with no unfold stagger,
    // overshoot or pointer drift.
    readonly property bool reduced: Host.Style.reduceMotion === true || !svc.look.animated   // Hyprland's `layers` animation (or all animations) off = reduced motion too
    readonly property int reducedFadeMs: 80
    readonly property int reducedChipMs: 90   // chips / bands / settings card fade in reduced motion
    readonly property real hubR: 22
    readonly property real innerR: 40
    readonly property real outerR: 92
    readonly property real hoverGrow: 6        // hovered petal grows this far outward (bloom) / hovered slot widens this much toward the screen centre (vertical)
    readonly property real hitSlop: 4
    readonly property real gap: 2              // hairline between petals
    readonly property real corner: 7
    readonly property real minPetalAngle: 0.42
    readonly property real maxScale: 1.7       // ring grows only when very many workspaces would make the petals too narrow
    readonly property real edgeMargin: 8
    // recessed well (visual only; hit-testing uses hubR / aimDeadZone). Its radius is the petals' inner
    // radius (innerR * ring scale) minus wellGap, so it keeps the same hairline from the petals at any scale.
    readonly property real wellGap: 2          // px between the well rim and the petals' inner edge (= gap)
    // Quiet frosted glass: the user's compositor blur is weak, so the fill itself must mute the backdrop. A mid-gray a touch
    // lighter than the petal glass (#343434 @ 0.50-0.66), alpha 0.54 at the centre rising to 0.64 at the rim (denser toward
    // the rim, so the middle stays airy and the edge reads as glass, not a hole). Always above the blur ignore_alpha (0.2).
    readonly property color wellFillDark: "#484848"
    readonly property color wellFillLight: "#c6cad0"
    readonly property color wellFillColor: mixc(wellFillDark, wellFillLight, lk)
    readonly property real wellFillAlpha: 0.54     // alpha at the centre
    readonly property real wellFillRimAlpha: 0.64  // alpha at the rim
    // glass seams: the hairline gaps (2 px) are filled with this near-black so they are blurred (alpha > ignore_alpha) and
    // read as deliberate glass seams over any wallpaper, instead of bright unblurred cracks
    readonly property real seamAlpha: 0.32 - 0.10 * lk   // light glass: a lighter near-black seam (still above the blur threshold)
    readonly property real seamBleed: 0.4      // px the seam wedge overlaps the petal's arcs, so even-odd edges never coincide (no dotted fringe)
    readonly property real wellShadowAlpha: 0.20 // inner shadow darkness at the very upper rim
    readonly property real wellShadowStart: 0.74 // radial position where the shadow begins (0..1): a thin crescent at the upper rim, fading quickly
    readonly property real wellShadowOffsetK: 0.16 // shadow gradient centre sits this fraction of the well radius below the centre (light from above)
    readonly property real wellLipAlpha: 0.07  // faint light lip on the lower inner rim
    readonly property real chipSize: 34
    readonly property real chipEdgeGap: 7      // px from the grown petal's outer edge to the chips' inner edge
    readonly property real chipGap: 6          // px between neighbouring chips on the arc (pitch = chipSize + chipGap)
    readonly property real chipMaxSpanDeg: 150 // widest fan of one arc; more chips overflow onto the next arc outward
    readonly property real chipRowStep: 44     // radial step of overflow arcs
    readonly property real railWidth: chipSize + 6 // curved glass band thickness
    readonly property real driftMax: reduced ? 0 : 3
    readonly property real driftGain: 0.04
    readonly property real driftSpring: 0.4    // heavy, slow follow
    readonly property real driftDamping: 0.4
    readonly property real boundary: 300       // half-size of per-petal shape canvas
    readonly property int dragThreshold: 6
    readonly property real ghostLift: 46
    // Colours. matchTheme: true = accent is the live Omarchy accent (Host.Color.accent) lifted to
    // HSL lightness >= 0.62, saturation <= 0.65 for legibility, and the glass base blends 10% of it;
    // false = neutral accent #e4e8ed and plain #343434 glass.
    // Driven by the Theme setting (svc.themeMode); this is the default used before settings load.
    readonly property bool matchTheme: svc.themeMode === "omarchy"
    readonly property color themeAccent: Host.Color.accent || "#7daea3"
    readonly property color themeAccentLegible: Qt.hsla(Math.max(0, themeAccent.hslHue), Math.min(themeAccent.hslSaturation, 0.65), Math.max(themeAccent.hslLightness, 0.62), 1)
    readonly property color neutralAccent: "#e4e8ed"
    // accent + glass crossfade when the Theme setting flips
    property color accent: matchTheme ? themeAccentShown : neutralAccent
    Behavior on accent { ColorAnimation { duration: svc.dur(theme.themeMs); easing.type: Easing.BezierSpline; easing.bezierCurve: theme.curve } }
    // ---- light Omarchy themes (Light.js): lk 0 = dark (every colour exactly as before), 1 = light frosted glass with dark
    // ink; eased like the accent so a theme switch crossfades. Only the Omarchy theme setting follows the host; Neutral stays smoked glass.
    readonly property color hostBg: Host.Color.background || "#101315"
    readonly property bool hostLight: LT.isLight(svc.hostMode, hostBg.r, hostBg.g, hostBg.b)
    readonly property bool lightOn: matchTheme && hostLight
    property real lk: lightOn ? 1 : 0
    Behavior on lk { NumberAnimation { duration: svc.dur(theme.themeMs); easing.type: Easing.BezierSpline; easing.bezierCurve: theme.curve } }
    function mixc(a, b, k) { if (!(k > 0)) return a; const m = LT.mix([a.r, a.g, a.b], [b.r, b.g, b.b], k); return Qt.rgba(m[0], m[1], m[2], 1) }
    // lines / highlights that must read on the glass: white on dark glass, ink on light glass (fainter)
    function line(a) { return Qt.rgba(1 - lk, 1 - lk, 1 - lk, a * (1 - 0.45 * lk)) }
    function rim(a) { return Qt.rgba(1 - 0.9 * lk, 1 - 0.9 * lk, 1 - 0.9 * lk, a * (1 - 0.35 * lk)) }
    function shadeT(a) { return Qt.rgba(lk, lk, lk, a * (1 - 0.4 * lk)) }   // text drop shadow: black on dark glass, white halo on light glass
    readonly property real troughAlpha: 0.22 - 0.14 * lk
    readonly property color textDark: "#e4e8ed"
    readonly property color textLight: "#1c2026"
    readonly property color text: mixc(textDark, textLight, lk)
    // accent for light glass: same hue, darkened until it reaches 4.5:1 against the lightest-case glass (Light.js accentOnLight)
    readonly property color themeAccentLight: { const m = LT.accentOnLight(themeAccent.hslHue, themeAccent.hslSaturation, themeAccent.hslLightness, 0.60, 4.5); return Qt.rgba(m[0], m[1], m[2], 1) }
    readonly property color themeAccentShown: mixc(themeAccentLegible, themeAccentLight, lk)
    // smoked-glass base: dark enough to read as glass, light enough to stay legible in both themes
    readonly property color glassDark: "#343434"
    readonly property color glassLight: "#eceef1"
    readonly property color glassBase: mixc(glassDark, glassLight, lk)
    readonly property real glassTintMix: 0.10
    property color glass: matchTheme
        ? Qt.rgba(glassBase.r + (themeAccentShown.r - glassBase.r) * glassTintMix, glassBase.g + (themeAccentShown.g - glassBase.g) * glassTintMix, glassBase.b + (themeAccentShown.b - glassBase.b) * glassTintMix, 1)
        : glassBase
    Behavior on glass { ColorAnimation { duration: svc.dur(theme.themeMs); easing.type: Easing.BezierSpline; easing.bezierCurve: theme.curve } }
    readonly property int themeMs: 180         // Theme setting colour crossfade, OutCubic
    readonly property color errorText: "#e08a84"   // error red (reserved; no error toast yet)
    readonly property real glassOccupied: 0.66
    readonly property real glassEmpty: 0.66       // = glassOccupied: backdrop-independent (a lower alpha reads lighter over a light wallpaper)
    readonly property real emptyShade: 0.05       // empty petals / slots: glass base darker by ~13/255 per channel, flat (no depth light)
    readonly property real glassHover: 0.74
    // depth light: smooth overlay on each petal/slot glass; lighter toward the outer edge, darker toward the well
    // (vertical: lighter on the centre-facing side, where the rim catch and chips live; darker on the screen side)
    readonly property real depthLightTop: 0.05    // white alpha at the outer edge
    readonly property real depthShadeInner: 0.07  // black alpha at the inner edge
    // accent signature: the current workspace's glass takes a low-strength wash of the theme accent, heavier toward the
    // outer edge (same ramp as the depth light); crossfades with the Theme setting because accent is a colour property
    readonly property real curWashOuter: 0.32     // accent alpha at the outer edge of the current petal / slot
    readonly property real curWashInner: 0.12     // ... at the inner edge (toward the well / the screen side)
    // living well: context text in the bloom's centre (and the vertical layout's caption pill)
    readonly property int wellPrimaryPx: 12
    readonly property int wellSecondaryPx: 10
    readonly property int wellStrongPx: 15         // a second line that is the key value (the destination number)
    readonly property real wellSecondaryAlpha: 0.6
    readonly property real wellShadowText: 0.40    // 1 px dark drop under the context text (legibility over bright wallpaper)
    readonly property real hintPrimaryAlpha: 0.95  // first-run hint text: brighter than the hover text, it has no extra fill behind it
    readonly property real hintSecondaryAlpha: 0.8
    readonly property int hintSecondaryPx: 11
    readonly property real hintShadowText: 0.5
    readonly property real wellTextMaxW: 72        // px: text shrinks (down to wellMinPx), then elides, to fit inside the well
    readonly property int wellMinPx: 8
    readonly property int wellTextMs: 120          // crossfade between texts
    // centre well = New workspace: hover shows a light '+' (two rounded strokes) and a small caption on a faint glass lift
    readonly property real plusLen: 14
    readonly property real plusThick: 1.7
    readonly property real plusAlpha: 0.8
    readonly property real plusCapPx: 9
    readonly property real plusCapAlpha: 0.7
    readonly property real wellLiftAlpha: 0.13     // white lift on the well glass while hovered (light, not an outline)
    readonly property real wellDropAlpha: 0.30     // accent wash on the well while a dragged window is over it
    readonly property real wellPress: 0.96         // well scale while pressed
    readonly property real captionW: 92            // vertical caption pill
    readonly property real captionH: 38
    readonly property real captionGap: 6           // pill to the column
    readonly property real captionRadius: 12
    readonly property real pipSize: 4              // window-count pips under the number (bloom)
    readonly property real pipGap: 3
    readonly property real pipAlpha: 0.75
    readonly property int pipMax: 4                // more windows than this still show this many
    readonly property int settingsGlyphPx: 17     // bloom Settings petal glyph
    readonly property real gearFallbackScale: 1.7 // the plain U+2699 gear is ~60% of the cog's visual size
    readonly property real hoverLift: 0.11 * (1 - 2.2 * lk)  // lightening of the glass tint on hover (a darkening on light glass)
    // hover = rim catch: white light on the outer edge, centred on the pointer angle
    readonly property real rimCatchWidth: 2.4   // px, thickness of the lit arc
    readonly property real rimCatchInset: 0.6   // px, gap between the lit arc and the outer edge
    readonly property real rimCatchAlpha: 0.70  // peak white alpha
    readonly property real rimCatchSpread: 0.40 // falloff reach each side, fraction of the petal angular width
    readonly property int rimCatchInMs: 120     // OutCubic
    readonly property int rimCatchOutMs: 120    // InCubic
    // current workspace = accent tick at the middle of the outer edge
    readonly property real tickLen: 11          // px along the arc
    readonly property real tickWidth: 2.5
    readonly property real tickInset: 6.0       // px inside the outer edge (to the tick's centre line); clear of the rim catch (0.6 + 2.4 px)
    readonly property real tickAlpha: 0.95
    readonly property real membraneAlpha: 0.34
    readonly property real chipAlpha: 0.84
    readonly property color edgeLight: Qt.rgba(1, 1, 1, 0.26)
    readonly property color topLight: Qt.rgba(1, 1, 1, 0.13)
    readonly property real vignetteMax: 0.175
    readonly property real vignetteClear: 0.45 // clear fraction of the radial falloff around the bloom
    readonly property real chipSpawnInset: 10  // chips spawn this far inside the petal's outer edge
    readonly property real chipSpawnScale: 0.85 // chip scale at the spawn point
    readonly property real chipHitRise: 0.7    // chip is hittable once this far out (0..1)
    // type
    // Inter (assets/fonts/Inter-Variable.ttf, SIL OFL 1.1; see assets/fonts/INTER-OFL.txt)
    readonly property string font: interFont.status === FontLoader.Ready ? interFont.name : "Inter"
    readonly property int numberPx: 15
    readonly property int labelPx: 11
    // motion (ms)
    // Hyprland look (svc.look): every duration below is scaled by Hyprland's `layers` animation speed / 3.81 (its default),
    // and every ease-out / ease-in uses that leaf's bezier (th.curve). Hover-type response times use hoverScale (clamped 0.5x-2x).
    // Open / close follow Hyprland's own in / out leaves, like it animates layers: the unfold uses layersIn (speed, bezier, enabled), the
    // fold layersOut, each inherited through layers -> global. svc.phaseReduced / phaseScale are latched when a phase starts (open or close).
    readonly property real animScale: svc.look.scale
    readonly property var curve: svc.look.curve
    readonly property real scaleIn: svc.look.inn.scale
    readonly property real scaleOut: svc.look.out.scale
    readonly property var curveIn: svc.look.inn.curve
    readonly property var curveOut: svc.look.out.curve
    readonly property bool reducedIn: Host.Style.reduceMotion === true || !svc.look.animatedIn      // layersIn (or all animations) off: faded open
    readonly property bool reducedOut: Host.Style.reduceMotion === true || !svc.look.animatedOut    // layersOut off: faded close
    readonly property real petalMs: svc.phaseReduced ? reducedFadeMs : 120 * scaleIn
    readonly property real stagger: svc.phaseReduced ? 0 : 12 * scaleIn
    readonly property real closeMs: HL.closeDuration(scaleOut, reducedOut)
    readonly property int hoverMs: 100
    readonly property int pressMs: 70
    readonly property int aimMs: 160
    readonly property real aimDeadZone: 22     // px: aim angle holds inside this radius (= hubR)
    readonly property real aimDeadHyst: 4      // px: leave the dead zone beyond aimDeadZone + this
    readonly property real aimMaxDegPerSec: 540 // ring angular speed cap
    readonly property real aimEaseRate: 12     // 1/s: gentle exponential ease for small deltas
    readonly property int driftMs: 150
    readonly property int revealMs: 150
    readonly property int hideMs: 250
    readonly property int chipRiseMs: 140        // spawn out of the petal (OutCubic)
    readonly property int chipFallMs: 120        // retract into the petal (InCubic = mirrored curve)
    readonly property int railMaxRows: 6   // overflow arcs that get a glass band
    readonly property int pulseMs: 220
    readonly property int pulseHoldMs: 450
    readonly property int flyMs: 260
    readonly property int toastMs: 2400
    readonly property int doneCloseMs: 310
    readonly property int reconcileMs: 700
    // ---- cross-monitor drag (XMon.js, XMonStrip.qml): a strip of a neighbouring monitor's workspaces at a shared edge
    readonly property real xEnterPx: 24        // pointer this close to a shared edge opens that edge's strip
    readonly property real xExitPx: 80         // an open strip stays until the pointer is this far from the edge
    readonly property real xSlotPx: 30         // a slot's length along the edge
    readonly property real xWidthPx: 30        // strip thickness, flush with this monitor's edge
    readonly property int xInMs: 160           // slide in + fade (BezierSpline curve)
    readonly property int xOutMs: 120          // retract
    readonly property real xNumberPx: 13
    readonly property real xTickInset: 5       // accent tick: this far in from the strip's centre-facing side
    // ---- vertical and horizontal layouts (workspace column / row, after Omarchy's native Workspaces widget)
    readonly property real slotSize: 40        // slot is a square this big
    readonly property real slotGap: 3          // spacing between slot cells (pitch = slotSize + slotGap)
    readonly property real slotHair: 2         // drawn hairline between neighbouring slots (<= slotGap)
    readonly property real separator: 8        // gap before the guest group and before Settings
    readonly property real colRadius: 12       // outer corners of each group
    readonly property real colInnerRadius: 3   // corners between neighbouring slots
    readonly property real colStagger: svc.phaseReduced ? 0 : 14 * scaleIn       // ms per slot away from the current one
    readonly property int colNumberPx: 17
    readonly property int colGearPx: 18           // vertical Settings gear
    readonly property int colGlyphPx: 10          // current slot's layout glyph (badge): ~60% of the numeral cap height once drawn
    readonly property real colGlyphAlpha: 0.85
    readonly property int colPairNumberPx: 14     // number under the badge
    readonly property real colPairNumberDy: 6     // px the number moves down / the badge moves up (40 px slot)
    readonly property real colBadgeDy: -9
    readonly property real colPress: 0.97      // label scale while pressed
    readonly property int colPressMs: 160
    readonly property int colEmptyMs: 140      // empty slots (opacity 0.5) fade over this
    readonly property real colEmptyAlpha: 0.45
    readonly property real colTickInset: 6.0
    readonly property real rowTickInset: 4.5   // horizontal layout: the tick is above or below the label, so it sits closer to the edge
    readonly property real chipRowPitch: 42    // vertical step of wrapped chip rows
    readonly property int chipMaxCols: 8       // widest chip row
    readonly property real bandPad: 3          // glass band overhang beyond the outer chips
    // icon font + layout glyphs (Nerd Font code points); family = the shell's Style.fontFamily (fontconfig "monospace")
    readonly property string iconFont: svc.glyphFamily
    readonly property string glyphDwindle: "\u{f14fb}"
    readonly property string glyphScrolling: "\u{f0765}"
    readonly property string glyphFloating: "\u{f0536}"
    readonly property string glyphGear: "\u{f0493}"   // nf-md-cog
    // ---- settings card
    readonly property real cardRow: 28
    readonly property real cardPad: 8
    readonly property real cardRowGap: 4       // between settings rows
    readonly property real cardRadius: 12
    readonly property real cardGap: 10         // gap between the Settings item (petal outer edge / slot edge) and the card
    readonly property real cardMargin: 12      // card stays this far inside the screen
    readonly property real cardAlpha: 0.86
    readonly property real cardScale0: 0.96    // scale it grows from
    readonly property int cardInMs: 160        // OutCubic
    readonly property int cardOutMs: 120       // InCubic
    readonly property int cardLabelPx: 13
    readonly property int segPx: 12
    readonly property real segW: 102           // half of a segmented control (every row is segW * 2 + 4 = 208 px wide; the Mouse row's longest label, Super+Alt+Mid, needs ~95 px at segPx, so nothing shrinks to fit)
    readonly property real cardHeadH: 16       // section caption row (Look / Trigger)
    readonly property real cardSectionGap: 8   // extra space above the second section caption
    readonly property int cardHeadPx: 10
    readonly property int segMs: 180           // selection pill slide, OutCubic
    readonly property real pillAlpha: 0.14 + 0.46 * lk   // white selection pill (brighter on light glass)
    // ---- layout morph (no overshoot)
    readonly property int morphMs: 240         // OutCubic
    readonly property real morphScale: 0.85    // shapes shrink to / grow from this scale while crossfading
    readonly property int eventDebounceMs: 40  // coalesce Hyprland events before refreshing
    readonly property int settleMs: 90         // wait after a refresh before rebuilding the model
    readonly property int refreshMs: 260       // re-read toplevels after a move
    readonly property int settingsDebounceMs: 150 // coalesce rapid settings changes into one write
    readonly property int morphWaitMs: 170     // chips + bands retract first (chipFallMs + margin)
}
