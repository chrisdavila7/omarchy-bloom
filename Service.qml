import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons as Host
import "Geometry.js" as G
import "ColumnGeometry.js" as CG
import "Onboarding.js" as OB
import "Triggers.js" as TR
import "Pinned.js" as PN
import "Support.js" as SP
import "HyprLook.js" as HL
import "Light.js" as LT

// Bloom: a mouse-first workspace switcher grown from the cursor as one smoked-glass object.
// A hub, a continuous ring of wedge petals (workspaces) and, on hover, window chips on the petal's outer edge.
// A vertical layout (an Omarchy-style workspace column) is available as a global setting.
Item {
    id: root
    property var shell: null
    property var manifest: null

    // Soft outer shadow after Hyprland's decoration:shadow (range, render_power, colour, offset); nothing when it is disabled. Fill the
    // parent's rounded silhouette (`radius`) as the parent: n nested outline rings beyond its edge with the falloff alpha, drawn once
    // into one cached layer (no per-frame work), behind the parent's glass and nothing under it. Densest alpha < the blur ignore_alpha.
    component SoftShadow: Item {
        id: sh
        property real radius: 12
        readonly property var sd: root.look.shadow
        readonly property int n: HL.shadowCount(sd.range)
        readonly property real m: Math.ceil(sd.range + Math.max(Math.abs(sd.ox), Math.abs(sd.oy))) + 2
        readonly property var alphas: HL.shadowAlphas(sd.alpha, sd.power, n)
        visible: sd.enabled
        z: -1
        x: -m; y: -m; width: parent.width + 2 * m; height: parent.height + 2 * m
        layer.enabled: visible
        Repeater {
            model: sh.visible ? sh.n : 0
            delegate: Rectangle {
                required property int index
                readonly property real g: sh.sd.range * (index + 1) / sh.n      // outer edge, px beyond the silhouette
                readonly property real g0: index === 0 ? -1 : sh.sd.range * index / sh.n   // inner edge (ring 1 starts 1 px under the glass edge)
                x: sh.m - g + sh.sd.ox; y: sh.m - g + sh.sd.oy
                width: sh.width - 2 * sh.m + 2 * g; height: sh.height - 2 * sh.m + 2 * g
                radius: Math.min(sh.radius + g, Math.min(width, height) / 2)
                color: "transparent"
                border.width: g - g0
                border.color: Qt.rgba(sh.sd.color.r, sh.sd.color.g, sh.sd.color.b, sh.alphas[index])
            }
        }
    }

    // Context text (the living well / the vertical caption pill): up to two lines, crossfaded when it changes.
    // Two slots alternate: the incoming text is written to the hidden slot and the slots swap opacity.
    component CtxSlot: Column {
        id: sl
        property string p: ""
        property string s: ""
        property bool strong: false                // the second line is the key value (e.g. the destination number): bigger, full strength
        property bool hint: false                  // first-run hint: brighter text (it sits on the plain well, often over a light wallpaper)
        property bool on: false
        property real maxW: 64
        anchors.centerIn: parent
        spacing: 1
        width: maxW
        opacity: on && (p !== "" || s !== "") ? 1 : 0
        visible: opacity > 0.005
        Behavior on opacity { NumberAnimation { duration: root.fdur(root.th.wellTextMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
        Text {
            visible: sl.p !== ""
            width: parent.width; horizontalAlignment: Text.AlignHCenter
            text: sl.p; fontSizeMode: Text.HorizontalFit; minimumPixelSize: root.th.wellMinPx; elide: Text.ElideRight; textFormat: Text.PlainText
            color: root.th.text; opacity: sl.hint ? root.th.hintPrimaryAlpha : 1
            font.family: root.th.font; font.pixelSize: root.th.wellPrimaryPx; font.weight: Font.Medium
            style: Text.Raised; styleColor: root.th.shadeT(sl.hint ? root.th.hintShadowText : root.th.wellShadowText)
        }
        Text {
            visible: sl.s !== ""
            width: parent.width; horizontalAlignment: Text.AlignHCenter
            text: sl.s; fontSizeMode: Text.HorizontalFit; minimumPixelSize: root.th.wellMinPx; elide: Text.ElideRight; textFormat: Text.PlainText
            color: root.th.text; opacity: sl.strong ? 1 : sl.hint ? root.th.hintSecondaryAlpha : root.th.wellSecondaryAlpha
            font.family: root.th.font; font.pixelSize: sl.strong ? root.th.wellStrongPx : sl.hint ? root.th.hintSecondaryPx : root.th.wellSecondaryPx; font.weight: sl.strong ? Font.Medium : Font.Normal
            style: Text.Raised; styleColor: root.th.shadeT(sl.hint ? root.th.hintShadowText : root.th.wellShadowText)
        }
    }
    component CtxLabel: Item {
        id: cl
        property string primary: ""
        property string secondary: ""
        property bool strong: false
        property bool hint: false
        property real maxW: 64
        readonly property string key: primary + "\n" + secondary + "\n" + strong + "\n" + hint
        property string pA: ""
        property string sA: ""
        property bool tA: false
        property bool hA: false
        property string pB: ""
        property string sB: ""
        property bool tB: false
        property bool hB: false
        property bool useA: true
        Component.onCompleted: { pA = primary; sA = secondary; tA = strong; hA = hint }
        onKeyChanged: {
            if (useA) { pB = primary; sB = secondary; tB = strong; hB = hint; useA = false } else { pA = primary; sA = secondary; tA = strong; hA = hint; useA = true }
        }
        CtxSlot { p: cl.pA; s: cl.sA; strong: cl.tA; hint: cl.hA; on: cl.useA; maxW: cl.maxW }
        CtxSlot { p: cl.pB; s: cl.sB; strong: cl.tB; hint: cl.hB; on: !cl.useA; maxW: cl.maxW }
    }

    component RailArc: Item {
        id: ra
        property var th: null
        property var rows: []            // [{r, a0, a1}] in bloom-local polar coords
        property real spawnA: 0
        property real spawnR: 0
        property real p: 1
        property bool live: false        // current-petal rail: rows follow window changes (smoothly)
        anchors.fill: parent
        Repeater {
            model: ra.th ? ra.th.railMaxRows : 0
            delegate: Shape {
                id: rs
                required property int index
                readonly property var row: ra.rows[index]
                property var last: null
                onRowChanged: if (row) last = row
                property bool armed: false
                onLastChanged: if (last) Qt.callLater(() => { rs.armed = true })
                property real ta0: last ? last.a0 : 0
                property real ta1: last ? last.a1 : 0
                property real tr: last ? last.r : 0
                property real a0: ta0
                property real a1: ta1
                property real rr: tr
                Behavior on a0 { enabled: ra.live && rs.armed; NumberAnimation { duration: root.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                Behavior on a1 { enabled: ra.live && rs.armed; NumberAnimation { duration: root.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                Behavior on rr { enabled: ra.live && rs.armed; NumberAnimation { duration: root.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                property real rowK: row ? 1 : 0           // a row the petal no longer needs fades on its own
                Behavior on rowK { NumberAnimation { duration: root.fdur(ra.th ? ra.th.chipFallMs : 120); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                readonly property real pp: Math.max(0, Math.min(1, ra.p))
                readonly property real sc: ra.th ? ra.th.chipSpawnScale + (1 - ra.th.chipSpawnScale) * pp : 1
                readonly property real b: ra.th ? ra.th.boundary : 0
                readonly property real cr: ra.spawnR + (rr - ra.spawnR) * pp
                readonly property real c0: ra.spawnA + G.wrap(a0 - ra.spawnA) * pp
                readonly property real c1: ra.spawnA + G.wrap(a1 - ra.spawnA) * pp
                visible: !!last && pp > 0.004
                x: -b; y: -b; width: b * 2; height: b * 2
                preferredRendererType: Shape.CurveRenderer
                opacity: pp * rowK
                ShapePath {
                    strokeWidth: ra.th ? (ra.th.railWidth + 2) * rs.sc : 0; strokeColor: root.th.line(0.20)
                    fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathSvg { path: rs.last ? G.arcPath(rs.b, rs.b, rs.cr, rs.c0 - 0.02, rs.c1 + 0.02) : "" }
                }
                ShapePath {
                    strokeWidth: ra.th ? ra.th.railWidth * rs.sc : 0
                    strokeColor: ra.th ? Qt.rgba(ra.th.glass.r, ra.th.glass.g, ra.th.glass.b, root.ga(0.66)) : "transparent"
                    fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathSvg { path: rs.last ? G.arcPath(rs.b, rs.b, rs.cr, rs.c0 - 0.02, rs.c1 + 0.02) : "" }
                }
            }
        }
    }

    // Vertical layout's chip band: one rounded glass bar per chip row, growing out of the slot's spawn point
    // with progress p (same rise mapping as the chips: positions interpolate from the spawn point, scale and fade).
    component RailRect: Item {
        id: rr
        property var th: null
        property var rows: []            // [{y, x0, x1}] in column-local coords
        property real spawnX: 0
        property real spawnY: 0
        property real p: 1
        property bool live: false
        anchors.fill: parent
        Repeater {
            model: rr.th ? rr.th.railMaxRows : 0
            delegate: Rectangle {
                id: rb
                required property int index
                readonly property var row: rr.rows[index]
                property var last: null
                onRowChanged: if (row) last = row
                property bool armed: false
                onLastChanged: if (last) Qt.callLater(() => { rb.armed = true })
                property real ty: last ? last.y : 0
                property real tx0: last ? last.x0 : 0
                property real tx1: last ? last.x1 : 0
                property real yy: ty
                property real xa: tx0
                property real xb: tx1
                Behavior on yy { enabled: rr.live && rb.armed; NumberAnimation { duration: root.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                Behavior on xa { enabled: rr.live && rb.armed; NumberAnimation { duration: root.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                Behavior on xb { enabled: rr.live && rb.armed; NumberAnimation { duration: root.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                property real rowK: row ? 1 : 0
                Behavior on rowK { NumberAnimation { duration: root.fdur(rr.th ? rr.th.chipFallMs : 120); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                readonly property real pp: Math.max(0, Math.min(1, rr.p))
                readonly property real sc: rr.th ? rr.th.chipSpawnScale + (1 - rr.th.chipSpawnScale) * pp : 1
                readonly property real cy: rr.spawnY + (yy - rr.spawnY) * pp
                readonly property real cxa: rr.spawnX + (xa - rr.spawnX) * pp
                readonly property real cxb: rr.spawnX + (xb - rr.spawnX) * pp
                readonly property real hh: rr.th ? rr.th.railWidth * sc : 0
                visible: !!last && pp > 0.004
                x: Math.min(cxa, cxb); width: Math.abs(cxb - cxa)
                y: cy - hh / 2; height: hh
                radius: hh / 2
                opacity: pp * rowK
                color: rr.th ? Qt.rgba(rr.th.glass.r, rr.th.glass.g, rr.th.glass.b, root.ga(0.66)) : "transparent"
                border.width: 1; border.color: root.th.line(0.20)
            }
        }
    }

    // ------------------------------------------------------------------ theme
    // Every size, colour and duration lives here.
    readonly property QtObject theme: QtObject {
        // geometry (logical px)
        // Reduced motion: Omarchy's own switch (Host.Style.reduceMotion = Hyprland animations off). Every animation
        // duration goes through root.dur() (0 when reduced); open/close become one short fade, with no unfold stagger,
        // overshoot or pointer drift.
        readonly property bool reduced: Host.Style.reduceMotion === true || !root.look.animated   // Hyprland's `layers` animation (or all animations) off = reduced motion too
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
        // Driven by the Theme setting (root.themeMode); this is the default used before settings load.
        readonly property bool matchTheme: root.themeMode === "omarchy"
        readonly property color themeAccent: Host.Color.accent || "#7daea3"
        readonly property color themeAccentLegible: Qt.hsla(Math.max(0, themeAccent.hslHue), Math.min(themeAccent.hslSaturation, 0.65), Math.max(themeAccent.hslLightness, 0.62), 1)
        readonly property color neutralAccent: "#e4e8ed"
        // accent + glass crossfade when the Theme setting flips
        property color accent: matchTheme ? themeAccentShown : neutralAccent
        Behavior on accent { ColorAnimation { duration: root.dur(root.theme.themeMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
        // ---- light Omarchy themes (Light.js): lk 0 = dark (every colour exactly as before), 1 = light frosted glass with dark
        // ink; eased like the accent so a theme switch crossfades. Only the Omarchy theme setting follows the host; Neutral stays smoked glass.
        readonly property color hostBg: Host.Color.background || "#101315"
        readonly property bool hostLight: LT.isLight(root.hostMode, hostBg.r, hostBg.g, hostBg.b)
        readonly property bool lightOn: matchTheme && hostLight
        property real lk: lightOn ? 1 : 0
        Behavior on lk { NumberAnimation { duration: root.dur(root.theme.themeMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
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
        Behavior on glass { ColorAnimation { duration: root.dur(root.theme.themeMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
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
        // Hyprland look (root.look): every duration below is scaled by Hyprland's `layers` animation speed / 3.81 (its default),
        // and every ease-out / ease-in uses that leaf's bezier (th.curve). Hover-type response times use hoverScale (clamped 0.5x-2x).
        // Open / close follow Hyprland's own in / out leaves, like it animates layers: the unfold uses layersIn (speed, bezier, enabled), the
        // fold layersOut, each inherited through layers -> global. root.phaseReduced / phaseScale are latched when a phase starts (open or close).
        readonly property real animScale: root.look.scale
        readonly property var curve: root.look.curve
        readonly property real scaleIn: root.look.inn.scale
        readonly property real scaleOut: root.look.out.scale
        readonly property var curveIn: root.look.inn.curve
        readonly property var curveOut: root.look.out.curve
        readonly property bool reducedIn: Host.Style.reduceMotion === true || !root.look.animatedIn      // layersIn (or all animations) off: faded open
        readonly property bool reducedOut: Host.Style.reduceMotion === true || !root.look.animatedOut    // layersOut off: faded close
        readonly property real petalMs: root.phaseReduced ? reducedFadeMs : 120 * scaleIn
        readonly property real stagger: root.phaseReduced ? 0 : 12 * scaleIn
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
        // ---- vertical layout (workspace column, after Omarchy's native Workspaces widget)
        readonly property real slotSize: 40        // slot is a square this big
        readonly property real slotGap: 3          // spacing between slot cells (pitch = slotSize + slotGap)
        readonly property real slotHair: 2         // drawn hairline between neighbouring slots (<= slotGap)
        readonly property real separator: 8        // gap before the guest group and before Settings
        readonly property real colRadius: 12       // outer corners of each group
        readonly property real colInnerRadius: 3   // corners between neighbouring slots
        readonly property real colStagger: root.phaseReduced ? 0 : 14 * scaleIn       // ms per slot away from the current one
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
        readonly property real chipRowPitch: 42    // vertical step of wrapped chip rows
        readonly property int chipMaxCols: 8       // widest chip row
        readonly property real bandPad: 3          // glass band overhang beyond the outer chips
        // icon font + layout glyphs (Nerd Font code points); family = the shell's Style.fontFamily (fontconfig "monospace")
        readonly property string iconFont: root.glyphFamily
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
    readonly property QtObject th: theme

    // ---------------------------------------------------------------- Hyprland look
    // One batched read (`backend.py hypr` = a single hyprctl --batch: animation leaves + beziers, active_opacity, shadow, blur) at
    // startup, after every Hyprland config reload (rawEvent `configreloaded`) and in the background after each open (refreshLook: `hyprctl eval`,
    // which HyprMod uses for live edits, fires no event at all). An open always draws from the cached look first, never waiting for the read. HyprLook.js resolves it into
    // root.look: animation scale + curve, glass opacity / blur density (root.ga) and the shadow. Until the first answer (or if
    // hyprctl fails) the look is Bloom's own: scale 1, easeOutQuint, no opacity change, no shadow, strong blur.
    // Omarchy's theme mode (`mode = "light"|"dark"` in the current theme's colors.toml); empty = decide from the background colour
    property string hostMode: ""
    FileView {
        id: modeFile
        path: Host.Color.currentThemePath ? Host.Color.currentThemePath + "/colors.toml" : ""
        watchChanges: true; printErrors: false
        onLoaded: root.hostMode = LT.parseMode(text())
        onLoadFailed: root.hostMode = ""
        onFileChanged: reload()
    }
    Connections { target: Host.Color; function onBackgroundChanged() { modeFile.reload() } }
    property var hyprRaw: null
    property string hyprSig: ""
    readonly property var look: HL.resolve(hyprRaw)
    function reloadLook() { if (!hyprProc.running) hyprProc.running = true; else hyprAgain = true }
    property bool hyprAgain: false
    property real lastLookRead: 0
    // Background re-read at each open: never overlaps a running read and is rate-limited, so rapid toggles spawn at most one process per 500 ms.
    // A changed answer replaces hyprRaw: durations and curves apply from the next animation, fill alpha / blur density crossfade (fillOpacity, fillBlur).
    function refreshLook() { if (hyprProc.running || Date.now() - lastLookRead < 500) return; reloadLook() }
    // glass fill inputs, eased so a live change (HyprMod) crossfades the open Bloom instead of jumping
    property real fillOpacity: look.opacity
    property real fillBlur: look.blurStrength
    Behavior on fillOpacity { NumberAnimation { duration: root.dur(200); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
    Behavior on fillBlur { NumberAnimation { duration: root.dur(200); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
    // glass fill alpha for a Bloom base alpha: blur density, then active_opacity, never under the blur threshold (HyprLook.fill)
    function ga(base) { return HL.fill({ opacity: fillOpacity, blurStrength: fillBlur }, base + (1 - base) * 0.3 * th.lk) }   // light glass is denser: it has no darkness to hide the wallpaper
    // same without the blur-density boost (the seams: near-black hairlines that must stay hairlines)
    function gs(base) { return HL.fill({ opacity: fillOpacity, blurStrength: fillBlur }, base, true) }
    Process {
        id: hyprProc
        command: ["python3", "-B", root.backend, "hypr"]
        stdout: StdioCollector { id: hyprOut }
        stderr: StdioCollector { id: hyprErr }
        onExited: function (code) {
            root.lastLookRead = Date.now()
            if (code === 0 && hyprOut.text !== root.hyprSig) try { const v = JSON.parse(hyprOut.text); root.hyprSig = hyprOut.text; root.hyprRaw = v } catch (e) { console.warn("Bloom look: " + e) }
            else if (code !== 0) console.warn("Bloom look: " + hyprErr.text)
            if (root.hyprAgain) { root.hyprAgain = false; root.reloadLook() }
        }
    }
    Timer { id: lookTimer; interval: 150; onTriggered: root.reloadLook() }   // a reload fires several events: read once
    FontLoader { id: interFont; source: Qt.resolvedUrl("assets/fonts/Inter-Variable.ttf") }

    // ---- glyph font. Omarchy's bar draws the layout glyphs (U+F14FB / U+F0765 / U+F0536) and Bloom the gear (U+F0493) in
    // Style.fontFamily, the fontconfig "monospace" alias, which only reaches a Nerd Font through fallback. Bloom asks
    // fontconfig once which installed families really contain all four code points and draws them in that family
    // (the shell's own family first when it qualifies). If none qualifies (no Nerd Font installed) the current slot
    // shows its number plus the accent tick, and the gear a plain symbol, instead of a missing-glyph box.
    property string glyphFamily: Host.Style.fontFamily || "monospace"
    property bool glyphOk: true            // stays true until fontconfig answered with an empty list
    function pickGlyphFont(text) {
        const fams = String(text || "").split("\n").map(x => x.trim()).filter(x => x.length > 0)
        if (fams.length === 0) { glyphOk = false; return }
        const own = [Host.Style.fontFamily, Host.Style.resolvedFontFamily]
        let pick = fams.find(f => own.includes(f)) || fams.find(f => /nerd/i.test(f)) || fams[0]
        glyphFamily = pick; glyphOk = true
    }
    Connections { target: Host.Style; function onResolvedFontFamilyChanged() { glyphProc.running = true } }
    Process {
        id: glyphProc
        command: ["fc-list", "-f", "%{family[0]}\\n", ":charset=f14fb f0765 f0536 f0493"]
        stdout: StdioCollector { id: glyphOut }
        onExited: function (code) { if (code === 0) root.pickGlyphFont(glyphOut.text) }
    }

    // ------------------------------------------------------------ layout setting
    // Settings, persisted in ~/.local/state/bloom/settings.json as {"layout": "bloom"|"vertical", "theme": "neutral"|"omarchy"}.
    // layoutMode = the setting; lm = the layout the open switcher is showing (follows layoutMode when the
    // switcher is closed, or through the morph while it is open).
    readonly property string settingsDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/bloom"
    readonly property string settingsPath: settingsDir + "/settings.json"
    property string layoutMode: "bloom"
    // Theme setting: "omarchy" (default, matchTheme on) | "neutral"; settings.json key "theme"
    property string themeMode: "omarchy"
    function validTheme(n) { return n === "neutral" || n === "omarchy" }
    function setTheme(name) {
        if (!validTheme(name)) return false
        if (name !== themeMode) { themeMode = name; persistSettings() }
        return true
    }
    property string lm: "bloom"
    readonly property bool vert: lm === "vertical"
    function validLayout(n) { return n === "bloom" || n === "vertical" }
    function setLayout(name) {
        if (!validLayout(name)) return false
        const changed = name !== layoutMode
        layoutMode = name
        if (changed) persistSettings()
        if (shown && active) requestMorph(); else applyLayout()
        return true
    }
    function applyLayout() { if (!shown) { lm = layoutMode; vK = vert ? 1 : 0 } }
    // ---- morph: vK = how vertical the drawn switcher is (0 bloom .. 1 vertical), animated; lm flips at the start
    property real vK: 0
    property bool morphing: false
    NumberAnimation { id: morphAnim; target: root; property: "vK"; duration: root.dur(root.th.morphMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve
        onFinished: { root.morphing = false; if (root.shown && root.active && root.lm !== root.layoutMode) root.requestMorph() } }
    Timer { id: morphTimer; interval: th.morphWaitMs; onTriggered: root.startMorph() }
    function requestMorph() {
        if (!shown || !active || lm === layoutMode || morphing || morphTimer.running) return
        // chips and bands retract into their slot / petal first, then everything moves
        hovered = -1; pressedIdx = -1
        revealTimer.stop(); hideTimer.stop()
        const wait = chipList.count > 0 || leaveList.count > 0
        if (revealed >= 0) { if (chipList.count > 0) setReveal(-1); else applyReveal(-1) }
        morphing = true
        if (wait) morphTimer.restart(); else startMorph()
    }
    function startMorph() {
        if (!shown || !active) { morphing = false; return }
        if (revealed >= 0 || chipList.count > 0) { swapTimer.stop(); applyReveal(-1) }
        lm = layoutMode
        clockAnim.stop(); clock = clockTotal
        rimY = py
        morphAnim.stop(); morphAnim.from = vK; morphAnim.to = vert ? 1 : 0; morphAnim.start()
    }
    property bool hintsOn: true
    property int hintOpens: 0 // retained for compatibility
    property var learned: OB.progress(null, false, false)
    property var hintShows: OB.progress(null, false, true)
    property bool hintReady: false
    property var hintSeen: ({})
    property bool ipcTriggerSeen: false
    // Pinned workspaces: 'auto' (follows the Omarchy bar, see Pinned.js) | 3 | 5 | 10; settings.json key "pinned"
    property var pinnedSetting: "auto"
    property var barWsCount: null
    readonly property int pinnedCount: PN.resolve(pinnedSetting, barWsCount)
    readonly property string pinnedSource: pinnedSetting !== "auto" ? "setting" : barWsCount ? "bar" : "default"
    function setPinned(v) {
        const n = PN.valid(v)
        if (n === null) return false
        if (n !== pinnedSetting) { pinnedSetting = n; persistSettings(); reflowWorkspaces() }
        return true
    }
    // the open ring follows a changed count at once (ids are rebuilt from windows + the new pinned range)
    function reflowWorkspaces() {
        if (!shown || !active) return
        hovered = -1; pressedIdx = -1; revealTimer.stop(); hideTimer.stop()
        if (revealed >= 0) applyReveal(-1)
        frozen = []; extendWorkspaces()
        const ci = frozen.indexOf(currentWs)
        anchorIdx = ci >= 0 ? ci : 0
        const mid = ci >= 0 ? baseMid(ci) : -Math.PI / 2
        aimRaw = mid; aimAngle = mid
    }
    FileView {
        id: shellFile
        path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/shell.json"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: root.barWsCount = PN.barCount(text())
        onLoadFailed: root.barWsCount = null
    }
    // Unsupported setup (Bloom needs Hyprland >= 0.55 with a Lua config): probed once at start (Support.js)
    property string supportState: "pending"      // pending | ok | unsupported | unknown
    property string supportReason: ""
    property string unsupportedNoticeFor: ""     // Bloom version the notification was shown for (settings.json)
    property bool settingsReady: false
    property bool welcomePending: false
    property int supportTries: 0
    readonly property bool unsupported: supportState === "unsupported"
    readonly property string bloomVersion: manifest && manifest.version ? String(manifest.version) : "unknown"
    function guardUnsupported() { if (!unsupported) return false; toast(SP.TITLE); return true }
    function afterProbe() {
        if (supportState === "pending" || !settingsReady) return
        if (welcomePending) { welcomePending = false; if (!unsupported) welcome() }
        if (unsupported && SP.shouldNotify(unsupportedNoticeFor, bloomVersion)) {
            unsupportedNoticeFor = bloomVersion
            Quickshell.execDetached(["notify-send", "-a", "Bloom", SP.TITLE, SP.message(supportReason)])
            writeSettings()
        }
    }
    Process {
        id: supportProc
        command: ["sh", "-c", 'command -v hyprctl >/dev/null 2>&1 || { echo nohyprctl; exit 0; }; timeout 3s hyprctl -j version 2>/dev/null; printf "\\n---\\n"; timeout 3s hyprctl eval "return 1" 2>&1']
        stdout: StdioCollector { id: supportOut }
        onExited: function () {
            const r = SP.check(supportOut.text)
            root.supportTries += 1
            if (r.state === "unsupported" && r.reason !== "nohyprctl" && root.supportTries < 2) { supportRetry.restart(); return }   // a busy compositor can miss one probe
            root.supportState = r.state; root.supportReason = r.reason
            root.afterProbe()
        }
    }
    Timer { id: supportRetry; interval: 3000; onTriggered: supportProc.running = true }
    function learn(action) {
        if (learned[action]) return
        const next = Object.assign({}, learned); next[action] = true; learned = next; persistSettings()
    }
    function setHints(on) {
        if (on !== true && on !== false) return false
        hintReady = false
        hintsOn = on
        if (on) { learned = OB.progress(null, false, false); hintShows = OB.progress(null, false, true); hintSeen = ({}); hintOpens = 0 }
        Qt.callLater(() => { hintReady = true })
        persistSettings(); return true
    }
    function beginHints() { hintSeen = ({}); hintOpens += 1; persistSettings() }
    readonly property string contextualHint: OB.hint(hintsOn, learned, hintShows, hintSeen,
        hovered >= 0, hovered >= 0 && hovered !== settingsIndex && winCount(wsAt(hovered)) > 0,
        hoverWell, settingsOpen || flying || !shown || !active || !hintReady, vert, dragging, placeEligible)
    onContextualHintChanged: {
        const key = contextualHint
        if (!key || hintSeen[key]) return
        Qt.callLater(() => {      // deferred: hintShows/hintSeen feed contextualHint itself (binding loop otherwise)
            if (hintSeen[key]) return
            const seen = Object.assign({}, hintSeen); seen[key] = true; hintSeen = seen
            const counts = Object.assign({}, hintShows); counts[key] += 1; hintShows = counts
            persistSettings()
        })
    }
    // A drag is in progress, the pointer is on the revealed petal (or its chip corridor) but not over a chip yet, and
    // some chip there accepts side-by-side placement (same rule as insertionAt).
    readonly property bool placeEligible: {
        if (!dragging || !chipsOpen || revealed < 0 || revealed === settingsIndex || insIdx >= 0) return false
        if (!(hovered === revealed || inRevealRegion(px, py))) return false
        const n = chipList.count; modes
        for (let j = 0; j < n; j++) {
            const w = chipList.get(j)
            if (w.address !== dragAddr && !w.floating && !w.fullscreen && !w.grouped && modes[String(w.ws)] === "dwindle") return true
        }
        return false
    }
    function persistSettings() { settingsTimer.restart() }
    Timer { id: settingsTimer; interval: th.settingsDebounceMs; onTriggered: root.writeSettings() }
    function writeSettings() {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && printf "%s\\n" "$2" > "$3.tmp" && mv "$3.tmp" "$3"', "sh", settingsDir, JSON.stringify({ layout: layoutMode, theme: themeMode, hints: hintsOn, hintOpens: hintOpens, learned: learned, hintShows: hintShows, ipcTriggerSeen: ipcTriggerSeen, pinned: pinnedSetting, gesture: gestureSetting || null, mouse: mouseSetting || null, unsupportedNoticeFor: unsupportedNoticeFor }), settingsPath])
    }
    FileView {
        id: settingsFile
        path: root.settingsPath
        printErrors: false
        onLoaded: {
            root.learned = OB.progress(null, true, false)
            root.hintShows = OB.progress(null, true, true)
            try {
                const o = JSON.parse(text())
                if (root.validTheme(o.theme)) root.themeMode = o.theme
                if (root.validLayout(o.layout)) { root.layoutMode = o.layout; root.applyLayout() }
                root.learned = OB.progress(o.learned, true, false)
                root.hintShows = OB.progress(o.hintShows, true, true)
                root.ipcTriggerSeen = o.ipcTriggerSeen === true
                const pv = PN.valid(o.pinned); root.pinnedSetting = pv === null ? "auto" : pv
                const gv = TR.validGesture(o.gesture); root.gestureSetting = gv === null ? "" : gv
                const mv = TR.validMouse(o.mouse); root.mouseSetting = mv === null ? "" : mv
                root.unsupportedNoticeFor = typeof o.unsupportedNoticeFor === "string" ? o.unsupportedNoticeFor : ""
                if (typeof o.hints === "boolean") root.hintsOn = o.hints
                if (Number.isInteger(o.hintOpens) && o.hintOpens >= 0) root.hintOpens = o.hintOpens
            } catch (e) { console.warn("Bloom: settings.json: " + e) }
            root.settingsReady = true; root.afterProbe()
        }
        // No settings file at all = a fresh install: say hello once (the file written below makes it never repeat)
        onLoadFailed: function (error) { if (error === FileViewError.FileNotFound) root.welcomePending = true; root.settingsReady = true; root.afterProbe() }
    }
    // ---- triggers: Bloom writes ONLY its own bloom-triggers.lua (Triggers.js), after the user picked something; the user
    // includes it once from bindings.lua. Bloom never edits the user's own Hyprland files (it only reads them to detect state).
    // Saved choice (settings.json "gesture": off | 3up | 4up, "mouse": off | super-middle | super-alt-middle); "" = never chosen,
    // then Settings shows what the user's own lines already provide (manualGesture / manualMouse), else off.
    property string gestureSetting: ""
    property string mouseSetting: ""
    readonly property string hyprDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/hypr"
    readonly property string triggersPath: hyprDir + "/" + TR.FILE
    property var triggerScan: null            // {include, manual, file, fingers} from the read-only scan of hypr/*.lua
    property var rawBinds: []
    property var detectedBinds: null
    property var detectedTouchpad: null
    property bool applying: false
    property var pendingPick: null
    readonly property string triggerState: TR.state(triggerScan)       // unknown | fresh (not included yet) | included
    readonly property bool triggerIncluded: triggerState === "included"
    readonly property bool triggerManual: TR.manual(triggerScan, rawBinds)     // the user's own Bloom lines are in their config
    readonly property bool triggerFile: triggerScan ? triggerScan.file : false
    readonly property string triggersFile: !triggerFile ? "missing" : triggerIncluded ? "included" : "managed"
    readonly property string manualGesture: TR.manualGesture(triggerScan)
    readonly property string manualMouse: TR.manualMouse(rawBinds)
    readonly property string gestureShown: gestureSetting || manualGesture || "off"
    readonly property string mouseShown: mouseSetting || manualMouse || "off"
    // Lua binds are opaque to hyprctl (dispatcher "__lua"); a bind counts as Bloom's only by its description (see Onboarding.js).
    readonly property string triggerStatus: detectedBinds && detectedBinds.confirmed ? detectedBinds.confirmed + " ✓"
        : detectedBinds && detectedBinds.labeled ? detectedBinds.labeled + " ✓"
        : ipcTriggerSeen ? "Gesture or script" : "Not set"
    function detectTriggers() {
        if (!devicesProc.running) devicesProc.running = true
        if (!bindsProc.running) bindsProc.running = true
        if (!scanProc.running) { scanProc.command = ["sh", "-c", TR.SCAN, "sh", hyprDir]; scanProc.running = true }
    }
    function mouseInUse(name) { return name !== mouseShown && TR.inUse(rawBinds, name) }
    function setGesture(name) { return TR.validGesture(name) === null ? "gesture must be off, 3up or 4up" : pickTrigger("gesture", name) }
    function setMouse(name) { return TR.validMouse(name) === null ? "mouse must be off, super-middle or super-alt-middle" : pickTrigger("mouse", name) }
    // A trigger the user's own lines provide is not Bloom's to add or remove: it maps to "off" in the managed set.
    function managedG(v) { return v === manualGesture ? "off" : (v || "off") }
    function managedM(v) { return v === manualMouse ? "off" : (v || "off") }
    // Returns "" when accepted (applied asynchronously; the choice is saved once Hyprland accepted it), else the reason.
    function pickTrigger(kind, name) {
        const gest = kind === "gesture"
        if (triggerState === "unknown") return "can't read your Hyprland config yet"
        if (!triggerIncluded) return "add the line to bindings.lua first"       // before it is included the only action is copying the line
        if (applying) return "busy"
        if (name === (gest ? gestureShown : mouseShown)) return ""
        if (name === "off" && (gest ? manualGesture : manualMouse)) return "defined in bindings.lua, remove it there to turn it off"
        if (!gest && name !== "off" && mouseInUse(name)) return "that mouse combo is in use"
        if (gest && name !== "off" && detectedTouchpad !== true) return "no touchpad found"
        const newG = gest ? name : gestureSetting, newM = gest ? mouseSetting : name
        const pl = TR.plan({ oldG: managedG(gestureSetting), oldM: managedM(mouseSetting), newG: managedG(newG), newM: managedM(newM), first: !triggerFile })
        pendingPick = { g: newG, m: newM }
        applying = true
        // Gesture first (the only step Hyprland can refuse: a gesture shadowed by another is not saved), then the bind (removed live only when a fresh binds read shows
        // exactly one bind on the combo, Bloom's managed one; see Triggers.js), then the file.
        applyProc.command = ["sh", "-c", TR.APPLY, "sh"].concat(TR.applyArgs(pl, hyprDir, TR.fileText(managedG(newG), managedM(newM)), triggersPath))
        applyProc.running = true
        return ""
    }
    function afterApply(code, out) {
        const p = pendingPick; pendingPick = null
        if (!p) return
        if (code === 0) {
            gestureSetting = p.g; mouseSetting = p.m; persistSettings()
            // an old trigger Bloom cannot prove it registered (lost in a reload) is left alone until the next reload
            toast(TR.parseApply(out).deferred ? "Saved. The old shortcut stays until the next hyprctl reload" : "Trigger updated")
        } else toast(code === 3 ? "Couldn't apply: " + TR.errorLine(out) : "Couldn't write " + TR.FILE)
        detectTriggers()
    }
    // The only setup action: copy the one include line (Bloom never edits bindings.lua).
    function copyInclude() {
        Quickshell.execDetached(["wl-copy", "--", TR.INCLUDE_TEXT])
        toast("Copied. Add it to ~/.config/hypr/bindings.lua once")
    }
    Process {
        id: devicesProc
        command: ["timeout", "3s", "hyprctl", "-j", "devices"]
        stdout: StdioCollector { id: devicesOut }
        onExited: function(code) {
            root.detectedTouchpad = null
            if (code === 0) try { root.detectedTouchpad = OB.touchpad(JSON.parse(devicesOut.text)) } catch(e) {}
        }
    }
    Process {
        id: bindsProc
        command: ["timeout", "3s", "hyprctl", "-j", "binds"]
        stdout: StdioCollector { id: bindsOut }
        onExited: function(code) {
            root.detectedBinds = null
            if (code === 0) try { const b = JSON.parse(bindsOut.text); root.rawBinds = b; root.detectedBinds = OB.inspect(b) } catch(e) {}
        }
    }
    Process {
        id: scanProc
        stdout: StdioCollector { id: scanOut }
        onExited: function(code) {
            root.triggerScan = code === 0 ? TR.parseScan(scanOut.text) : null
        }
    }
    Process {
        id: applyProc
        stdout: StdioCollector { id: applyOut }
        onExited: function(code) { root.applying = false; root.afterApply(code, applyOut.text) }
    }
    readonly property color widgetAccent: th.hostLight ? th.themeAccentLight : th.accent   // the bar icon sits on the host's bar: a light bar needs the dark accent whatever Bloom's own theme setting is
    function welcome() {
        writeSettings()
        welcomeProc.running = true
    }
    // notify-send with an action blocks (--wait) and prints the chosen action's name; the daemon advertises 'actions'
    Process {
        id: welcomeProc
        command: ["notify-send", "-a", "Bloom", "--action=try=Try it now", "--action=copy=Copy setup", "--wait", "Bloom is installed",
                  "Open it from the bar icon, or try it now. Copy setup copies the one line that lets you pick a gesture or mouse button in Settings."]
        stdout: StdioCollector { id: welcomeOut }
        onExited: function () {
            if (welcomeOut.text.trim() === "copy") root.copyInclude()
            else if (welcomeOut.text.trim() === "try") root.openFocusedCenter()
        }
    }
    Component.onCompleted: { Quickshell.execDetached(["mkdir", "-p", root.settingsDir]); glyphProc.running = true; detectTriggers(); supportProc.running = true; reloadLook() }
    Component.onDestruction: if (settingsTimer.running) { settingsTimer.stop(); writeSettings() }

    // ------------------------------------------------------------------ state
    readonly property int persistentWorkspaces: pinnedCount
    readonly property string backend: decodeURIComponent(String(Qt.resolvedUrl("backend.py")).replace(/^file:\/\//, ""))
    property bool shown: false           // panels mapped
    property bool active: false          // open target (false while folding)
    property bool pending: false
    property real clock: 0               // animation clock in ms; drives every unfold
    property bool phaseReduced: false    // the running open / close is the short fade (latched at open and at close; see closeBloom)
    readonly property real clockTotal: phaseReduced ? th.reducedFadeMs : vert ? Math.max(colDistance(0), colDistance(itemCount - 1)) * th.colStagger + th.petalMs : (count - 1) * th.stagger + th.petalMs
    property var targetScreen: null
    property string monitorName: ""
    // curX/curY = the pointer at open (kept 28 px from the edge). The vertical layout is centred on it; the bloom's hub (bhx/bhy)
    // is that point clamped inward so the whole ring incl. hover growth stays on screen. hx/hy = the hub of what is drawn now
    // (they glide between the two during a layout morph).
    property real curX: 0
    property real curY: 0
    readonly property var bloomHub: G.hubClamp(curX, curY, G.ringExtent(count, th), usable, th.edgeMargin)
    readonly property real bhx: bloomHub.x
    readonly property real bhy: bloomHub.y
    readonly property real hx: curX + (bhx - curX) * (1 - vK)
    readonly property real hy: curY + (bhy - curY) * (1 - vK)
    property real sw: 1280
    property real sh: 800
    // Zones reserved on this monitor by layer-shell bars (Omarchy's bar): Hyprland monitor `reserved` = [left, top, right, bottom].
    // Read natively from the already-synced monitor object (no extra process, no latency on open; it follows monitor events
    // through Hyprland.refreshMonitors()). All clamping (hub, column, chips, card, toast) uses `usable`, the screen minus these.
    readonly property var reserved: {
        const m = Hyprland.monitors.values.find(x => x.name === monitorName)
        const r = m && m.lastIpcObject ? m.lastIpcObject.reserved : null
        return r && r.length >= 4 ? [r[0], r[1], r[2], r[3]] : [0, 0, 0, 0]
    }
    readonly property var usable: G.area(sw, sh, reserved)
    property real driftX: 0
    property real driftY: 0
    property real px: 0
    property real py: 0
    property bool inputReady: false

    property var frozen: []
    property int currentWs: 1
    property var windows: []             // [{address,ws,title,cls,floating,fullscreen,grouped}]
    property var modes: ({})
    property var usedIds: []
    property var busyIds: []             // workspaces Hyprland reports with windows (any monitor)
    property var overrides: ({})         // optimistic moves: address -> {ws, until}
    readonly property int count: frozen.length + 1

    property int hovered: -1
    property int revealed: -1
    property int pressedIdx: -1
    property bool hoverWell: false          // pointer over the centre well (bloom): click = new workspace, drop = move there
    property bool pressedWell: false
    property int pulse: -1
    property bool chipsOpen: false
    property int hoverChip: -1
    property real aimRaw: -Math.PI / 2
    property real aimAngle: -Math.PI / 2
    property bool aimHold: false
    // frame-driven: shortest-path approach to aimRaw, speed-capped, no overshoot; runs only while open and off-target
    FrameAnimation {
        running: root.shown && Math.abs(G.wrap(root.aimRaw - root.aimAngle)) > 0.0005
        onTriggered: {
            if (root.th.reduced) { root.aimAngle = root.aimRaw; return }
            const d = G.wrap(root.aimRaw - root.aimAngle)
            const dt = Math.min(frameTime, 0.05)
            const maxStep = root.th.aimMaxDegPerSec * Math.PI / 180 * dt
            const step = Math.min(Math.abs(d), maxStep, Math.abs(d) * (1 - Math.exp(-root.th.aimEaseRate * dt)) + 0.0005)
            root.aimAngle += (d < 0 ? -step : step)
        }
    }
    Behavior on driftX { SpringAnimation { spring: th.driftSpring; damping: th.driftDamping; epsilon: 0.05 } }
    Behavior on driftY { SpringAnimation { spring: th.driftSpring; damping: th.driftDamping; epsilon: 0.05 } }

    // drag
    property string dragAddr: ""
    property var dragWin: null
    property int dragSrcWs: -1
    property int dragSrcSlot: -1
    property int dragSrcPetal: -1
    property real downX: 0
    property real downY: 0
    property bool dragging: false
    property bool flying: false
    property real gx: 0
    property real gy: 0
    property int insIdx: -1
    property string insSide: ""
    property real fadeGhost: 1

    // toast
    property string toastText: ""
    property bool toastShown: false

    // ------------------------------------------------------------- geometry
    // always a complete ring at a fixed orientation (workspace 1 at 12 o'clock, Settings last): it never rotates
    readonly property var arc: G.fullArc()
    readonly property real ringK: G.ringScale(count, th)
    readonly property var lay: G.layout(count, arc, th, ringK)
    // vertical layout: items = workspaces, then Settings. The full rail is centered at open.
    property int anchorIdx: 0
    readonly property int itemCount: frozen.length + 1
    readonly property int settingsIndex: frozen.length
    function blockOf(id) { return Math.floor((id - 1) / 10) }
    function wsLabel(id) { const s = (id - 1) % 10 + 1; return s === 10 ? "0" : String(s) }
    readonly property var colBreaks: {
        const b = []
        for (let i = 1; i < frozen.length; i++) if (blockOf(frozen[i]) !== blockOf(frozen[0]) && blockOf(frozen[i - 1]) === blockOf(frozen[0])) { b.push(i); break }
        b.push(frozen.length)       // separator before Settings
        return b
    }
    readonly property var colLay: CG.column(hx, hy, itemCount, anchorIdx, usable, th, colBreaks)
    property real rimY: 0               // smoothed pointer y driving the vertical rim catch
    Behavior on rimY { NumberAnimation { duration: root.hdur(th.aimMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
    readonly property real vigX: hx + (colLay.x + colLay.width / 2 - hx) * vK
    readonly property real vigY: hy + (colLay.y + colLay.height / 2 - hy) * vK
    // layout glyph of the current workspace, read natively (files under ~/.local/state/omarchy/workspace-layouts)
    readonly property string omarchyState: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/omarchy/workspace-layouts"
    property string wsFileMode: ""
    property string defFileMode: ""
    property bool defFileExists: false
    readonly property string activeMode: wsFileMode || (defFileExists ? defFileMode : "") || modes[String(currentWs)] || "dwindle"
    function modeGlyph(m) { return m === "scrolling" ? th.glyphScrolling : (m === "floating" ? th.glyphFloating : th.glyphDwindle) }
    FileView {
        id: wsModeFile
        path: root.omarchyState + "/" + root.currentWs + ".lua"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { const m = /mode = "([a-z]*)"/.exec(text()); root.wsFileMode = m ? m[1] : "" }
        onLoadFailed: root.wsFileMode = ""
    }
    FileView {
        id: defModeFile
        path: root.omarchyState + "/default.lua"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { const m = /default = "([a-z]*)"/.exec(text()); root.defFileMode = m ? m[1] : ""; root.defFileExists = true }
        onLoadFailed: { root.defFileMode = ""; root.defFileExists = false }
    }
    function reloadModes() { wsModeFile.reload(); defModeFile.reload() }
    // reduced motion: the unfold collapses to one short fade (prog stays 1, opacity follows the clock)
    // the plain-symbol fallback gear (no Nerd Font installed) is a small glyph in text fonts: draw it larger so it matches the cog's visual size
    function gearPx(px) { return glyphOk ? px : Math.round(px * th.gearFallbackScale) }
    // durations: dur() follows the full Hyprland animation scale, hdur() (hover / press / rim catch / aim) the clamped one
    function dur(ms) { return th.reduced ? 0 : ms * th.animScale }
    function hdur(ms) { return th.reduced ? 0 : ms * look.hoverScale }
    // reduced motion keeps a short fade (th.reducedChipMs) for things that appear / disappear (chips, bands, settings card) instead of popping
    function fdur(ms) { return th.reduced ? th.reducedChipMs : ms * th.animScale }
    function openFade(prog, k) { return phaseReduced ? Math.max(0, Math.min(1, clock / Math.max(1, clockTotal))) : Math.max(0, Math.min(1, prog * k)) }
    // the column's groups (slots joined by hairlines; separators between groups): each is one glass silhouette
    readonly property var colGroups: {
        const L = colLay, out = []
        let st = 0
        for (let i = 1; i <= L.count; i++) if (i === L.count || L.isBreak[i]) { out.push({ y: L.y + L.offsets[st], h: L.offsets[i - 1] + L.size - L.offsets[st] }); st = i }
        return out
    }
    // Unfold easing: Hyprland's layersIn bezier (th.curveIn) forward when opening; closing mirrors layersOut's (1 - ease(1 - t)) so the
    // petals leave fast and settle softly into the hub, like Hyprland's own layer close. If the bezier itself overshoots (y > 1) so does the unfold.
    function unfoldEase(t) { return active ? HL.ease(th.curveIn, t) : 1 - HL.ease(th.curveOut, 1 - t) }
    function colDistance(i) {
        const c = CG.itemCenter(colLay, i)
        return c ? Math.abs(c.y - (colLay.y + colLay.height / 2)) / (th.slotSize + th.slotGap) : 0
    }
    function petalProg(i, clk) {
        if (phaseReduced) return 1
        if (vert) {   // column: slots unfold outward from the rail center
            const tv = Math.max(0, Math.min(1, (clk - colDistance(i) * th.colStagger) / th.petalMs))
            return unfoldEase(tv)
        }
        const t = Math.max(0, Math.min(1, (clk - i * th.stagger) / th.petalMs))
        return unfoldEase(t)
    }
    function baseMid(i) { const b = arc.span / count; return arc.start + arc.dir * (i + 0.5) * b }
    function wsAt(i) { return i === frozen.length ? -1 : frozen[i] }   // the last item is Settings (no workspace)
    function winCount(id) { let n = 0; for (const w of windows) if (w.ws === id) n++; return n }
    function winsOf(id) { return windows.filter(w => w.ws === id) }

    // Slots of the revealed petal's chips: stable (fully grown radius, base mid angle)
    // Chip arc: concentric with the dial, chipEdgeGap beyond the hovered petal's grown edge to the chip's inner edge
    readonly property real chipR0: th.outerR * ringK + th.hoverGrow + th.chipEdgeGap + th.chipSize / 2
    readonly property var slots: revealed < 0 ? [] : (vert ? CG.chipSlots(colLay, revealed, chipList.count, usable, th) : G.chipSlots(chipList.count, baseMid(revealed), chipR0, hx, hy, usable, th))
    readonly property var vRows: vert && slots.rows ? slots.rows : []
    readonly property var vSpawn: vert && revealed >= 0 && revealed < itemCount ? CG.spawnPoint(colLay, revealed, th) : null
    readonly property var railRows: {
        const out = []
        for (const s of slots) {
            let r = out[s.row]
            if (!r) { r = { r: s.r, a0: s.ang, a1: s.ang }; out[s.row] = r }
            r.a0 = Math.min(r.a0, s.ang); r.a1 = Math.max(r.a1, s.ang)
        }
        return out
    }

    function chipPanel(j) {
        const s = slots[j]
        if (!s) return Qt.point(-999, -999)
        const bx = vert ? driftX : hx + driftX, by = vert ? driftY : hy + driftY
        return Qt.point(Math.max(usable.x0 + 8 + th.chipSize / 2, Math.min(usable.x1 - 8 - th.chipSize / 2, bx + s.x)),
                        Math.max(usable.y0 + 8 + th.chipSize / 2, Math.min(usable.y1 - 8 - th.chipSize / 2, by + s.y)))
    }
    function chipAt(x, y) {
        if (!chipsOpen || revealed < 0) return -1
        const cx = hx + driftX, cy = hy + driftY
        const ok = []
        for (let j = 0; j < slots.length; j++) {
            const it = chipRepeater.itemAt(j)
            ok.push(!!it && it.rise >= th.chipHitRise)
        }
        if (vert) return CG.chipHit(x - driftX, y - driftY, slots, th.chipSize / 2 + 2, ok)
        return G.chipHit(Math.hypot(x - cx, y - cy), Math.atan2(y - cy, x - cx), slots, th.chipSize / 2 + 2, ok)
    }
    function hitPetal(r, ang) {
        if (r < th.innerR * ringK - th.hitSlop) return -1
        const i = G.petalAt(r, ang, count, arc, th, ringK)
        if (i >= 0 && lay[i] && r > lay[i].ro + (i === hovered ? th.hoverGrow : 0)) return -1
        return i
    }
    // ---- layout interface (per layout: Geometry.js = bloom, ColumnGeometry.js = vertical) ----
    // itemHit(x, y)        item under the pointer or -1
    // landingPoint(i)      where a window dropped on item i vanishes into
    // inRevealRegion(x, y) pointer is on the open chip band / the corridor to it
    // slots / chipPanel(j) / chipAt(x, y)  chip slots of the revealed item and their hit test
    function itemHit(x, y) {
        if (vert) return CG.hitTest(colLay, x - driftX, y - driftY, hovered, th)
        const cx = hx + driftX, cy = hy + driftY
        return hitPetal(Math.hypot(x - cx, y - cy), Math.atan2(y - cy, x - cx))
    }
    function landingPoint(i) {
        if (vert) { const c = CG.itemCenter(colLay, i); return c ? Qt.point(c.x + driftX, c.y + driftY) : Qt.point(hx, hy) }
        const p = G.landingPoint(hx + driftX, hy + driftY, lay, i)
        return p ? Qt.point(p[0], p[1]) : Qt.point(hx + driftX, hy + driftY)
    }
    function inRevealRegion(x, y) {
        if (vert) return revealed >= 0 && chipsOpen && vRows.length > 0 && CG.inReveal(colLay, revealed, slots, x - driftX, y - driftY, 10, th)
        const cx = hx + driftX, cy = hy + driftY
        const r = Math.hypot(x - cx, y - cy), ang = Math.atan2(y - cy, x - cx)
        if (revealed < 0 || !chipsOpen || railRows.length === 0) return false
        const mid = baseMid(revealed)
        const half = lay[revealed] ? (lay[revealed].a1 - lay[revealed].a0) / 2 : 0.3
        if (r >= th.innerR * ringK && r <= chipR0 - th.chipSize && Math.abs(G.wrap(ang - mid)) <= half + 0.12) return true
        for (const row of railRows) {
            if (!row) continue
            const c = (row.a0 + row.a1) / 2, ext = (row.a1 - row.a0) / 2 + 26 / row.r
            if (Math.abs(r - row.r) <= th.railWidth / 2 + 10 && Math.abs(G.wrap(ang - c)) <= ext) return true
        }
        return false
    }

    // ---- context text: what the living well (bloom) / caption pill (vertical) says right now.
    // Priority: dragging (the verb the release will perform, from dropPlan) > hovered item > first-run hint > nothing (plain glass).
    function wsName(id) { return vert ? wsLabel(id) : String(id) }
    function appName(cls) {
        const e = cls ? DesktopEntries.heuristicLookup(cls) : null
        if (e && e.name) return e.name
        const c = String(cls || "").split(".").pop()
        return c.charAt(0).toUpperCase() + c.slice(1)
    }
    readonly property var ctx: {
        if (flying && dropSuccess) return { p: "Moving\u2026", s: "", kind: "drag" }
        if (dragging && dropInfo) {
            const d = dropInfo
            if (d.success && d.placing) return { p: d.side === "l" ? "Place left" : "Place right", s: appName(chipList.get(d.idx).cls), kind: "drag" }
            if (d.well) return { p: "New workspace", s: "\u2192 " + d.dest, strong: true, kind: "drag" }
            // The primary line is always what release does right now (dropPlan); the placement hint is only ever the second line.
            const tip = contextualHint === "place" ? "or on a window" : ""
            if (d.success) return tip ? { p: "Move to " + wsName(d.dest), s: tip, kind: "hint" } : { p: "Move to", s: wsName(d.dest), strong: true, kind: "drag" }
            return { p: "Cancel", s: tip, kind: tip ? "hint" : "drag" }
        }
        if (contextualHint === "switch") return { p: "Hover to peek", s: "Click to switch", kind: "hint" }
        if (contextualHint === "move") return { p: "Drag a window", s: "to move it", kind: "hint" }
        if (contextualHint === "well") return { p: "Centre", s: "new workspace", kind: "hint" }
        return { p: "", s: "", kind: "rest" }
    }
    // New workspace id: the lowest number above the persistent ones that is not shown in the ring and has no windows
    // (the original Bloom '+' rule). Never a special workspace (ids are > 0 and only plain numbers are considered).
    function newWsId() {
        const busy = {}
        for (const id of frozen) busy[id] = true
        for (const w of windows) busy[w.ws] = true
        for (const id of busyIds) busy[id] = true
        for (let i = persistentWorkspaces + 1; i < 1000; i++) if (!busy[i]) return i
        return -1
    }
    function joinWs(id) {
        if (frozen.includes(id)) return
        const ids = frozen.slice(); ids.push(id); ids.sort((a, b) => a - b); frozen = ids
    }

    // ---------------------------------------------------------- Hyprland data
    function currentOf(mon) {
        return mon && mon.activeWorkspace ? mon.activeWorkspace.id : currentWs
    }
    property string windowSig: ""
    function rebuild() {
        const mon = Hyprland.monitors.values.find(m => m.name === monitorName)
        if (!mon) return
        const monId = mon.id
        currentWs = currentOf(mon)
        const list = []
        for (const t of Hyprland.toplevels.values) {
            const o = t.lastIpcObject
            if (!o || !o.address || o.monitor !== monId || !o.mapped) continue
            const ws = o.workspace
            if (!ws || ws.id <= 0 || String(ws.name).startsWith("special:")) continue
            list.push({ address: o.address, ws: ws.id, title: o.title || "", cls: o.class || "",
                        floating: !!o.floating, fullscreen: !!o.fullscreen,
                        grouped: !!(o.grouped && o.grouped.length), x: o.at ? o.at[0] : 0, y: o.at ? o.at[1] : 0, w: o.size ? o.size[0] : 0, h: o.size ? o.size[1] : 0 })
        }
        list.sort((a, b) => a.ws - b.ws || a.x - b.x || a.y - b.y || (a.address < b.address ? -1 : 1))
        // optimistic moves stay applied until Hyprland confirms or they expire
        const now = Date.now(), ov = Object.assign({}, overrides)
        for (const w of list) {
            const o = ov[w.address]
            if (!o) continue
            if (w.ws === o.ws) { if (o.action) learn(o.action); delete ov[w.address] }
            else if (now < o.until) w.ws = o.ws
            else { delete ov[w.address]; toast("Move didn't apply") }
        }
        overrides = ov
        const nm = {}, used = [], busy = []
        for (const w of Hyprland.workspaces.values) {
            nm[String(w.id)] = (w.lastIpcObject && w.lastIpcObject.tiledLayout) || "dwindle"
            if (w.id > 0) { used.push(w.id); if (w.lastIpcObject && w.lastIpcObject.windows > 0) busy.push(w.id) }
        }
        modes = nm; usedIds = used; busyIds = busy
        const sig = list.map(w => w.address + ":" + w.ws + ":" + w.title + ":" + w.floating + w.fullscreen + w.grouped).join("|")
        if (sig !== windowSig) { windowSig = sig; windows = list }
        extendWorkspaces()
        if (!dragging && !flying) syncChips()
    }
    function extendWorkspaces() {
        const ids = frozen.slice()
        let changed = false
        if (ids.length === 0) {
            const wl = []
            for (const w of Hyprland.workspaces.values) wl.push({ id: w.id, monitor: w.monitor ? w.monitor.name : "" })
            for (const i of PN.ringIds(persistentWorkspaces, wl, monitorName)) ids.push(i)
            changed = true
        }
        for (const w of windows) if (w.ws > persistentWorkspaces && !ids.includes(w.ws)) { ids.push(w.ws); changed = true }
        if (currentWs > 0 && !ids.includes(currentWs)) { ids.push(currentWs); changed = true }
        if (changed) { ids.sort((a, b) => a - b); frozen = ids }
    }

    // Stable chip model: diff against the target instead of rebuilding delegates.
    ListModel { id: chipList }
    function syncChips() {
        const target = revealed >= 0 && revealed < frozen.length ? winsOf(wsAt(revealed)) : []
        for (let i = chipList.count - 1; i >= 0; i--)
            if (!target.some(w => w.address === chipList.get(i).address)) chipList.remove(i)
        for (let i = 0; i < target.length; i++) {
            const w = target[i]
            if (i < chipList.count && chipList.get(i).address === w.address) {
                const c = chipList.get(i)
                if (c.title !== w.title) chipList.setProperty(i, "title", w.title)
                if (c.ws !== w.ws) chipList.setProperty(i, "ws", w.ws)
                if (c.floating !== w.floating) chipList.setProperty(i, "floating", w.floating)
                if (c.fullscreen !== w.fullscreen) chipList.setProperty(i, "fullscreen", w.fullscreen)
                if (c.grouped !== w.grouped) chipList.setProperty(i, "grouped", w.grouped)
                continue
            }
            let j = -1
            for (let k = i + 1; k < chipList.count; k++) if (chipList.get(k).address === w.address) { j = k; break }
            if (j >= 0) chipList.move(j, i, 1)
            else chipList.insert(i, { address: w.address, title: w.title, cls: w.cls, ws: w.ws,
                                      floating: w.floating, fullscreen: w.fullscreen, grouped: w.grouped })
        }
    }
    property int pendingReveal: -1
    property int leaveSeq: 0
    // Keep-alive: chips of the petal being left retract on their own into it.
    ListModel { id: leaveList }
    function snapshotLeaving() {
        if (revealed < 0) return
        for (let i = 0; i < chipList.count; i++) {
            const it = chipRepeater.itemAt(i)
            if (!it || it.ghosted || it.rise < 0.02) continue
            const c = chipList.get(i)
            leaveList.append({ uid: ++leaveSeq, address: c.address, cls: c.cls, petal: revealed,
                               sa: it.sa, sr: it.sr, sx: it.sx, sy: it.sy, spx: it.spx, spy: it.spy, vert: vert, startP: Math.min(1, it.rise) })
        }
    }
    function dropLeaving(uid) {
        for (let k = 0; k < leaveList.count; k++) if (leaveList.get(k).uid === uid) { leaveList.remove(k); return }
    }
    // The rail (glass track behind the chips) belongs to its petal: it rides the same rise progress as the
    // chips (rail instance below) and, on a petal switch, a keep-alive copy retracts into the old petal.
    ListModel { id: railLeaveList }
    function dropRailLeaving(uid) {
        for (let k = 0; k < railLeaveList.count; k++) if (railLeaveList.get(k).uid === uid) { railLeaveList.remove(k); return }
    }
    ListModel { id: vRailLeaveList }
    function dropVRailLeaving(uid) {
        for (let k = 0; k < vRailLeaveList.count; k++) if (vRailLeaveList.get(k).uid === uid) { vRailLeaveList.remove(k); return }
    }
    function snapshotRail() {
        if (vert) {
            const vit = vRailOwner.itemAt(0)
            if (!vit || vit.p < 0.02 || vRows.length === 0 || !vSpawn) return
            vRailLeaveList.append({ uid: ++leaveSeq, rows_json: JSON.stringify(vRows), spx: vSpawn.x, spy: vSpawn.y, startP: Math.min(1, vit.p) })
            return
        }
        const it = railOwner.itemAt(0)
        if (!it || it.p < 0.02 || railRows.length === 0) return
        const rows = []
        for (const r of railRows) if (r) rows.push({ r: r.r, a0: r.a0, a1: r.a1 })
        railLeaveList.append({ uid: ++leaveSeq, petal: revealed, rows_json: JSON.stringify(rows), startP: Math.min(1, it.p) })
    }
    function setReveal(i) {
        if (i < 0 && (dragging || flying)) return      // a dragged chip's petal stays open
        if (i === revealed) { swapTimer.stop(); if (i >= 0 && !chipsOpen) chipsOpen = true; return }
        if (i < 0 && revealed >= 0 && chipList.count > 0) {
            chipsOpen = false                          // retract in place, then clear
            pendingReveal = -1
            swapTimer.restart()
        } else applyReveal(i)
    }
    function applyReveal(i) {
        swapTimer.stop()
        insIdx = -1; insSide = ""; hoverChip = -1
        if (i !== revealed) { snapshotLeaving(); snapshotRail() }
        // Destroy the old owner before changing petals: its cached row geometry
        // must never be retargeted to the next petal, even briefly.
        chipList.clear()
        revealed = i
        if (i >= 0) { syncChips(); chipsOpen = true } else chipsOpen = false
        if (dragging) updateInsertion()
    }

    // ------------------------------------------------------------ open / close
    property real barAnchorX: -10000
    property real barAnchorY: -10000
    property real barAnchorSize: 0
    function onBarAnchor(x, y) {
        return Math.abs(x - barAnchorX) <= barAnchorSize / 2 && Math.abs(y - barAnchorY) <= barAnchorSize / 2
    }
    function toggle() {
        barAnchorSize = 0
        if (pending) return
        if (shown && active) { closeBloom(); return }
        if (guardUnsupported()) return
        if (shown) { shown = false; clockAnim.stop() }
        beginOpen()
    }
    function beginOpen() {
        pending = true
        Hyprland.refreshToplevels(); Hyprland.refreshWorkspaces(); Hyprland.refreshMonitors()
        cursorProc.running = true
    }
    function openFocusedCenter() {
        barAnchorSize = 0
        if (guardUnsupported()) return
        const m = Hyprland.focusedMonitor
        const s = m ? Quickshell.screens.find(x => x.name === m.name) : null
        if (!s) return
        if (shown && active) closeBloom()
        if (shown) { shown = false; clockAnim.stop() }
        Hyprland.refreshToplevels(); Hyprland.refreshWorkspaces(); Hyprland.refreshMonitors()
        openAt(s.x + s.width / 2, s.y + s.height / 2, s.name, false)
    }
    function toggleAt(cx, cy, screenName, withSettings, edge, barSize) {
        if (pending) return
        if (shown && active) { closeBloom(); return }
        if (guardUnsupported()) return
        if (shown) { shown = false; clockAnim.stop() }
        Hyprland.refreshToplevels(); Hyprland.refreshWorkspaces(); Hyprland.refreshMonitors()
        const screen = Quickshell.screens.find(x => x.name === screenName)
        barAnchorX = screen ? cx - screen.x : -10000
        barAnchorY = screen ? cy - screen.y : -10000
        barAnchorSize = Math.max(0, Number(barSize) || 0)
        openAt(cx, cy, screenName, withSettings, edge, barSize)
    }
    function openAt(cx, cy, screenName, withSettings, edge, barSize) {
        hintReady = false
        const s = screenName ? Quickshell.screens.find(x => x.name === screenName) : Quickshell.screens.find(x => cx >= x.x && cx < x.x + x.width && cy >= x.y && cy < x.y + x.height)
        if (!s) { console.warn("Bloom: cursor is not on a known screen"); pending = false; return }
        lm = layoutMode
        morphTimer.stop(); morphAnim.stop(); morphing = false; vK = vert ? 1 : 0
        targetScreen = s; monitorName = s.name; sw = s.width; sh = s.height
        const pl = G.pointerLocal(cx, cy, s, usable, th.hubR + 6)
        curX = pl.x; curY = pl.y
        px = curX; py = curY; driftX = 0; driftY = 0
        hovered = -1; hoverWell = false; pressedWell = false; pressedIdx = -1; pulse = -1; dragAddr = ""; dragging = false; flying = false; settingsOpen = false; dropInfo = null; dropSuccess = false
        beginHints()
        insIdx = -1; hoverChip = -1; toastShown = false; overrides = ({}); windowSig = ""
        frozen = []; windows = []
        aimRaw = -Math.PI / 2; aimAngle = aimRaw; aimHold = false
        revealed = -1; chipsOpen = false; chipList.clear(); leaveList.clear(); railLeaveList.clear(); vRailLeaveList.clear()
        rebuild(); reloadModes()
        // An auto-hidden bar may reserve no space. Move the anchor inward by
        // the full ring extent, so the switcher still clears the icon/bar.
        if (edge) {
            const distance = G.ringExtent(count, th) + th.edgeMargin + Math.max(0, Number(barSize) || 0) / 2
            if (edge === "top") curY += distance
            else if (edge === "bottom") curY -= distance
            else if (edge === "left") curX += distance
            else if (edge === "right") curX -= distance
            px = curX; py = curY
        }
        // start the aim ring on the current workspace's petal
        const ci = frozen.indexOf(currentWs)
        if (ci >= 0) { aimRaw = baseMid(ci); aimAngle = aimRaw }
        anchorIdx = ci >= 0 ? ci : 0
        rimY = curY
        pending = false; active = true; shown = true; inputReady = true; everOpened = true
        phaseReduced = th.reducedIn
        clockAnim.stop(); clockAnim.from = 0; clockAnim.to = clockTotal; clockAnim.duration = clockTotal; clockAnim.start()
        settleTimer.restart()
        if (withSettings) openSettings()
        Qt.callLater(() => { hintReady = true; root.refreshLook() })
    }
    function closeBloom() {
        if (!shown || !active) return
        active = false; inputReady = false; settingsOpen = false
        if (morphing || morphTimer.running) { morphTimer.stop(); morphAnim.stop(); morphing = false; lm = layoutMode; clock = clockTotal; vK = vert ? 1 : 0 }
        dragging = false; dragAddr = ""; flying = false; pressedIdx = -1; hoverWell = false; pressedWell = false; dropInfo = null
        revealTimer.stop(); hideTimer.stop(); swapTimer.stop()
        chipsOpen = false
        // the fold is a layersOut animation: if it differs in kind from the open (fade vs unfold) keep the same fraction of the other clock
        const frac = Math.max(0, Math.min(1, clock / Math.max(1, clockTotal)))
        if (phaseReduced !== th.reducedOut) { phaseReduced = th.reducedOut; clock = frac * clockTotal }
        clockAnim.stop(); clockAnim.from = clock; clockAnim.to = 0; clockAnim.duration = HL.foldDuration(th.scaleOut, th.reducedOut, clock / clockTotal); clockAnim.start()
    }
    NumberAnimation { id: clockAnim; target: root; property: "clock"; easing.type: Easing.Linear
        onFinished: { if (!root.active) { root.shown = false; chipList.clear(); leaveList.clear(); railLeaveList.clear(); vRailLeaveList.clear(); root.revealed = -1; root.applyLayout() } } }

    // ---------------------------------------------------------------- actions
    function hypr(code) { Hyprland.dispatch(code) }
    // Toasts (errors, fallbacks, unsupported setup, Copy setup) live in their own small overlay window (toastWin), so they
    // survive Bloom closing; it takes no input (click-through).
    function toast(msg) {
        const fm = Hyprland.focusedMonitor
        const s = everOpened && targetScreen ? targetScreen : (fm ? Quickshell.screens.find(x => x.name === fm.name) : null) || Quickshell.screens[0]
        if (!s) { Quickshell.execDetached(["notify-send", "-a", "Bloom", msg]); return }
        if (!everOpened || s !== targetScreen) { monitorName = s.name; sw = s.width; sh = s.height }
        toastScreen = s; toastText = msg
        toastShown = true
        toastTimer.interval = th.toastMs
        toastTimer.restart()
    }
    property var toastScreen: null
    property bool everOpened: false
    property int verifyWs: -1
    property string verifyAction: "switch"
    function doSwitch(ws, action) {
        verifyAction = action || "switch"
        currentWs = ws
        hypr('hl.dsp.focus({ workspace = "' + ws + '" })')
        verifyWs = ws; verifyTimer.restart()
    }
    function applyMove(addr, ws, beforeAddr, side) {
        const ov = Object.assign({}, overrides); ov[addr] = { ws: ws, action: beforeAddr ? "" : "move", until: Date.now() + th.reconcileMs }; overrides = ov
        const list = windows.slice()
        const at = list.findIndex(w => w.address === addr)
        if (at < 0) return
        const moving = Object.assign({}, list[at], { ws: ws })
        list.splice(at, 1)
        if (beforeAddr) { const t = list.findIndex(w => w.address === beforeAddr); list.splice(t + (side === "r" ? 1 : 0), 0, moving) }
        else list.push(moving)
        windows = list
    }
    function doMove(addr, ws, follow) {
        hypr('hl.dsp.window.move({ workspace = "' + ws + '", window = "address:' + addr + '", follow = ' + (follow ? "true" : "false") + ' })')
        if (follow) currentWs = ws
        refreshTimer.restart()
    }
    function doPlace(a, b, side) {
        if (placeProc.running) { placeQueue.push([a, b, side]); return }   // one placement at a time; run the next on exit
        runPlace(a, b, side)
    }
    property var placeQueue: []
    function runPlace(a, b, side) {
        placeProc.command = ["python3", "-B", backend, "place", a, b, side]
        placeProc.running = true
    }
    function nextPlace() {
        const n = placeQueue.shift()
        if (n) runPlace(n[0], n[1], n[2])
    }

    // ---------------------------------------------------------------- pointer
    // ---- settings card
    property bool settingsOpen: false
    property real settingsK: settingsOpen ? 1 : 0
    Behavior on settingsK { NumberAnimation { duration: root.fdur(root.settingsOpen ? root.th.cardInMs : root.th.cardOutMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
    function openSettings() {
        if (!shown || !active || settingsOpen) return
        hovered = -1; pressedIdx = -1; dragAddr = ""; dragWin = null
        revealTimer.stop(); hideTimer.stop()
        if (revealed >= 0) setReveal(-1)
        detectTriggers()
        settingsOpen = true
    }
    function closeSettings() { settingsOpen = false }
    function wellHitAt(x, y) { return !vert && !morphing && G.wellAt(Math.hypot(x - (hx + driftX), y - (hy + driftY)), th, ringK) }
    function aimTo(angle) { if (!aimHold) aimRaw += G.wrap(angle - aimRaw) }
    function pointerMoved(x, y, pressed) {
        if (!inputReady || settingsOpen || morphing) return
        px = x; py = y
        const cx = hx + driftX, cy = hy + driftY
        const dx = x - cx, dy = y - cy, r = Math.hypot(dx, dy), ang = Math.atan2(dy, dx)
        let ox = (x - hx) * th.driftGain, oy = (y - hy) * th.driftGain
        const m = Math.hypot(ox, oy)
        if (m > th.driftMax) { ox *= th.driftMax / m; oy *= th.driftMax / m }
        driftX = ox; driftY = oy
        if (pressed && dragAddr !== "" && !dragging && Math.hypot(x - downX, y - downY) > th.dragThreshold) beginDrag()
        if (dragging) { gx = x; gy = y - th.ghostLift }
        if (pressed && !dragging) return
        const idx = itemHit(x, y)
        hoverWell = idx < 0 && wellHitAt(x, y)
        const region = idx < 0 && inRevealRegion(x, y)
        if (vert) rimY = y
        else {
            aimHold = aimHold ? r < th.aimDeadZone + th.aimDeadHyst : r < th.aimDeadZone
            if (idx >= 0) aimTo(ang)
            else if (region) { aimTo(baseMid(revealed)) }
            else aimTo(ang)
        }
        if (idx >= 0) {
            hideTimer.stop()
            if (idx !== hovered) { hovered = idx; revealTimer.stop(); if (idx !== revealed) revealTimer.restart() }
            // leaving the revealed petal for another one: its chips start retracting at once;
            // coming back reverses them from wherever they are
            if (!dragging && revealed >= 0) {
                if (idx !== revealed && chipsOpen) chipsOpen = false
                else if (idx === revealed && !chipsOpen) setReveal(idx)
            }
        } else {
            hovered = -1; revealTimer.stop()
            if (region) hideTimer.stop()
            else if (revealed >= 0 && !hideTimer.running) hideTimer.start()
        }
        hoverChip = dragging ? -1 : chipAt(x, y)
        if (dragging) updateInsertion()
    }
    // side-by-side target under (x, y): the chip index and the side of it, or idx -1
    function insertionAt(x, y) {
        const j = chipAt(x, y)
        if (j >= 0) {
            const w = chipList.get(j)
            if (w.address !== dragAddr && !w.floating && !w.fullscreen && !w.grouped && modes[String(w.ws)] === "dwindle")
                return { idx: j, side: x < chipPanel(j).x ? "l" : "r" }
        }
        return { idx: -1, side: "" }
    }
    // What releasing the dragged chip at (x, y) does. The release handler AND the well text both read this, so
    // the verb shown is always the action taken: { t: target item, placing, idx/side (chip), dest, success }.
    function dropPlan(x, y) {
        let t = itemHit(x, y)
        if (t === settingsIndex) t = -1         // Settings is not a drop target: a drop there cancels
        const ins = insertionAt(x, y)
        const placing = ins.idx >= 0
        if (placing) t = revealed
        else if (t < 0 && chipAt(x, y) >= 0) t = revealed
        // the centre well (bloom): a drop there moves the window to the new workspace
        if (!placing && t < 0 && chipAt(x, y) < 0 && wellHitAt(x, y)) {
            const id = newWsId()
            return { t: -1, well: id > 0, placing: false, idx: -1, side: "", dest: id, success: id > 0 }
        }
        const dest = t >= 0 ? wsAt(t) : dragSrcWs
        return { t: t, well: false, placing: placing, idx: ins.idx, side: ins.side, dest: dest, success: placing || (t >= 0 && dest !== dragSrcWs) }
    }
    property var dropInfo: null                 // dropPlan() under the pointer while dragging (drives the well text)
    property bool dropSuccess: false            // the last release moved / placed a window
    function updateInsertion() {
        const r = insertionAt(px, py)
        insIdx = r.idx; insSide = r.side
        dropInfo = dragging ? dropPlan(px, py) : null
    }
    function pointerPressed(x, y) {
        if (settingsOpen || morphing) return
        downX = x; downY = y; px = x; py = y
        const j = chipAt(x, y)
        if (j >= 0) {
            const w = chipList.get(j)
            dragWin = { address: w.address, cls: w.cls, title: w.title, ws: w.ws }
            dragAddr = w.address; dragSrcWs = w.ws; dragSrcSlot = j
            dragSrcPetal = revealed
        } else { dragWin = null; dragAddr = ""; dragSrcSlot = -1; dragSrcWs = -1 }
        dragging = false
        pressedIdx = dragAddr === "" ? itemHit(x, y) : -1
        pressedWell = dragAddr === "" && pressedIdx < 0 && wellHitAt(x, y)
    }
    function beginDrag() {
        dragging = true; hoverChip = -1
        gx = px; gy = py - th.ghostLift
        fadeGhost = 1
    }
    function chipIndexOf(addr) {
        for (let k = 0; k < chipList.count; k++) if (chipList.get(k).address === addr) return k
        return -1
    }
    function pointerReleased(x, y, shift) {
        if (settingsOpen || morphing) return
        let t = itemHit(x, y)
        const onSettings = t === settingsIndex     // Settings is not a drop target: a drop there cancels
        if (onSettings) t = -1
        pressedIdx = -1
        const wasWell = pressedWell; pressedWell = false
        if (dragging && dragWin) {
            px = x; py = y
            const plan = dropPlan(x, y)
            const placing = plan.placing, side = plan.side
            const targetAddr = placing ? chipList.get(plan.idx).address : ""
            t = plan.t
            const dest = plan.dest, success = plan.success
            dropSuccess = success; dropInfo = null
            const addr = dragAddr
            let landX = x, landY = y, vanish = false
            if (success) {
                applyMove(addr, dest, placing ? targetAddr : "", side)
                if (plan.well) {
                    const ov = Object.assign({}, overrides); ov[addr].action = "well"; overrides = ov
                    // the new workspace joins the ring (stable-layout rule); the ring re-spaces, the new petal opens on the moved window
                    snapshotLeaving(); snapshotRail(); chipList.clear()
                    joinWs(dest); t = frozen.indexOf(dest)
                    hovered = -1; revealed = t; chipsOpen = true
                } else if (t !== revealed) { hovered = t; snapshotLeaving(); snapshotRail(); chipList.clear(); revealed = t; chipsOpen = true }
                syncChips()
                if (placing) doPlace(addr, targetAddr, side); else doMove(addr, dest, shift)
                pulse = t; pulseTimer.restart()
                const j = chipIndexOf(addr)
                if (j >= 0) { const c = chipPanel(j); landX = c.x; landY = c.y }
                else if (t >= 0) { const p = landingPoint(t); landX = p.x; landY = p.y; vanish = true }
                if (placing || shift) closeTimer.restart()
            } else {
                // cancel: fly straight back into the source slot
                if (revealed !== dragSrcPetal) { swapTimer.stop(); applyReveal(dragSrcPetal) }
                const j = chipIndexOf(addr)
                const c = chipPanel(j >= 0 ? j : dragSrcSlot)
                landX = c.x; landY = c.y
            }
            insIdx = -1; insSide = ""
            flying = true; dragging = false
            flyX.to = landX; flyY.to = landY; flyFade.to = vanish ? 0 : 1
            flyAnim.stop(); flyAnim.start()
        } else if (dragAddr === "") {
            if (onSettings) openSettings()
            else if (t >= 0) { doSwitch(wsAt(t)); closeBloom() }
            else if (wellHitAt(x, y)) {
                // centre well = new workspace (only if the press began there too, so a drag-out-and-release doesn't switch)
                const id = newWsId()
                if (wasWell && id > 0) { doSwitch(id, "well"); closeBloom() }
            }
            else closeBloom()
        } else { dragAddr = ""; dragWin = null }
    }

    // ---------------------------------------------------------------- plumbing
    IpcHandler {
        target: "io.github.chrisdavila7.bloom"
        function toggle(): void { root.ipcTriggerSeen = true; root.persistSettings(); root.toggle() }
        function toggleAt(x: string, y: string, screen: string, settings: string, edge: string, barSize: string): void {
            const cx = Number(x), cy = Number(y)
            if (isFinite(cx) && isFinite(cy)) root.toggleAt(cx, cy, screen, settings === "true", edge, Number(barSize))
        }
        function layout(name: string): string { return root.setLayout(name) ? root.layoutMode : "error: layout must be bloom or vertical" }
        function theme(name: string): string { return root.setTheme(name) ? root.themeMode : "error: theme must be neutral or omarchy" }
        function hints(state: string): string { return root.setHints(state === "on" ? true : state === "off" ? false : null) ? (root.hintsOn ? "on" : "off") : "error: hints must be on or off" }
        function pinned(value: string): string { return root.setPinned(value) ? String(root.pinnedSetting) : "error: pinned must be auto, 3, 5 or 10" }
        function gesture(name: string): string { const e = root.setGesture(name); return e ? "error: " + e : name }
        function mouse(name: string): string { const e = root.setMouse(name); return e ? "error: " + e : name }
        function reloadLook(): string { root.reloadLook(); return "ok" }
        function status(): string { return JSON.stringify({pinned: root.pinnedSetting, pinnedCount: root.pinnedCount, pinnedSource: root.pinnedSource, barWorkspaces: root.barWsCount, support: root.supportState, supportReason: root.supportReason, unsupportedNoticeFor: root.unsupportedNoticeFor, version: root.bloomVersion, open: root.shown && root.active, shown: root.shown, pending: root.pending, layout: root.layoutMode, theme: root.themeMode, hints: root.hintsOn, hintOpens: root.hintOpens, learned: root.learned, hintShows: root.hintShows, gesture: root.gestureShown, mouse: root.mouseShown, gestureSaved: root.gestureSetting || null, mouseSaved: root.mouseSetting || null, triggersFile: root.triggersFile, triggerState: root.triggerState, triggerManual: root.triggerManual, triggerApplying: root.applying, ipcTriggerSeen: root.ipcTriggerSeen, triggerStatus: root.triggerStatus, touchpad: root.detectedTouchpad, triggerDetection: root.detectedBinds, reducedMotion: root.th.reduced, hypr: Object.assign({loaded: root.hyprRaw !== null}, HL.summary(root.look))}) }
    }
    Process {
        id: cursorProc
        command: ["hyprctl", "-j", "cursorpos"]
        stdout: StdioCollector { id: cursorOut }
        onExited: function (code) {
            if (code !== 0) { console.warn("Bloom: cursorpos failed"); root.pending = false; return }
            try { const c = JSON.parse(cursorOut.text); root.openAt(c.x, c.y) } catch (e) { console.warn("Bloom: " + e); root.pending = false }
        }
    }
    Process {
        id: placeProc
        stdout: StdioCollector { id: placeOut }
        stderr: StdioCollector { id: placeErr }
        onExited: function (code) {
            if (code !== 0) { root.toast("Couldn't place window"); console.warn("Bloom place: " + placeErr.text) }
            else try {
                const r = JSON.parse(placeOut.text)
                if (r.result === "fallback") root.learn("move"); else if (r.result === "placed") root.learn("place")
                if (r.result === "fallback") root.toast("Moved here (" + r.reason + ")")
            } catch (e) {}
            Qt.callLater(root.nextPlace)
        }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) { if (root.shown) eventTimer.restart(); if (event && event.name === "configreloaded") { root.detectTriggers(); lookTimer.restart() } }
    }
    Timer { id: eventTimer; interval: th.eventDebounceMs; onTriggered: { Hyprland.refreshToplevels(); Hyprland.refreshWorkspaces(); Hyprland.refreshMonitors(); settleTimer.restart() } }
    Timer { id: settleTimer; interval: th.settleMs; onTriggered: if (root.shown) root.rebuild() }
    Timer { id: refreshTimer; interval: th.refreshMs; onTriggered: { Hyprland.refreshToplevels(); settleTimer.restart() } }
    Timer { id: revealTimer; interval: th.revealMs; onTriggered: if (root.hovered >= 0) root.setReveal(root.hovered === root.settingsIndex ? -1 : root.hovered) }
    Timer { id: hideTimer; interval: th.hideMs; onTriggered: root.setReveal(-1) }
    Timer { id: swapTimer; interval: th.chipFallMs + 15; onTriggered: root.applyReveal(root.pendingReveal) }
    Timer { id: pulseTimer; interval: th.pulseHoldMs; onTriggered: root.pulse = -1 }
    Timer { id: closeTimer; interval: th.doneCloseMs; onTriggered: root.closeBloom() }
    Timer { id: toastTimer; interval: th.toastMs; onTriggered: root.toastShown = false }
    Timer { id: verifyTimer; interval: th.reconcileMs
        onTriggered: { const m = Hyprland.monitors.values.find(x => x.name === root.monitorName); if (m && root.currentOf(m) === root.verifyWs) root.learn(root.verifyAction); else if (m) root.toast("Couldn't switch to workspace " + root.verifyWs) } }
    ParallelAnimation {
        id: flyAnim
        NumberAnimation { id: flyX; target: root; property: "gx"; duration: root.dur(th.flyMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve }
        NumberAnimation { id: flyY; target: root; property: "gy"; duration: root.dur(th.flyMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve }
        NumberAnimation { id: flyFade; target: root; property: "fadeGhost"; duration: root.dur(th.flyMs); easing.type: Easing.InQuad }
        onFinished: { root.flying = false; root.dragAddr = ""; root.dragWin = null; root.fadeGhost = 1; root.syncChips() }
    }

    // ------------------------------------------------------------------ veil
    // Input-transparent vignette on the Top layer; not blurred.
    PanelWindow {
        id: veil
        visible: root.shown
        screen: root.targetScreen
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "bloom-veil"
        Shape {
            anchors.fill: parent
            opacity: Math.max(0, Math.min(1, root.clock / (root.clockTotal * 0.85)))
            ShapePath {
                strokeWidth: -1
                fillGradient: RadialGradient {
                    centerX: root.vigX; centerY: root.vigY; focalX: root.vigX; focalY: root.vigY
                    centerRadius: Math.hypot(root.sw, root.sh) * 0.82
                    GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0) }
                    GradientStop { position: root.th.vignetteClear; color: Qt.rgba(0, 0, 0, 0) }
                    GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, root.th.vignetteMax) }
                }
                PathSvg { path: "M0 0 H" + root.sw + " V" + root.sh + " H0 Z" }
            }
        }
    }

    // ----------------------------------------------------------------- bloom
    PanelWindow {
        id: panel
        visible: root.shown
        screen: root.targetScreen
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "bloom"

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onPositionChanged: function (m) { root.pointerMoved(m.x, m.y, pressed) }
            onPressed: function (m) { if (root.onBarAnchor(m.x, m.y)) root.closeBloom(); else if (m.button === Qt.LeftButton) root.pointerPressed(m.x, m.y) }
            onReleased: function (m) { root.pointerReleased(m.x, m.y, (m.modifiers & Qt.ShiftModifier) !== 0) }
        }

        // bloom layout: petals + recessed well
        Item {
            id: bloom
            x: root.hx + root.driftX
            y: root.hy + root.driftY
            visible: root.vK < 0.999
            readonly property real hubProg: root.phaseReduced ? 1 : root.unfoldEase(Math.min(1, root.clock / root.th.petalMs))

            // soft shadow of the ring's outer silhouette: one cached disc at the settled outer radius, scaled and faded with the unfold
            // (the same eased progress as the petals' outer edge, hub radius -> settled radius), so it grows with the ring instead of popping in
            Item {
                readonly property real rr: root.lay.length > 0 ? root.lay[0].ro : root.th.outerR
                readonly property real k: root.phaseReduced ? 1 : Math.min(1.1, root.unfoldEase(Math.min(1, root.clock / Math.max(1, root.clockTotal))))
                x: -rr; y: -rr; width: rr * 2; height: rr * 2
                scale: (root.th.hubR + (rr - root.th.hubR) * k) / rr
                opacity: (root.phaseReduced ? Math.max(0, Math.min(1, root.clock / Math.max(1, root.clockTotal))) : Math.max(0, Math.min(1, k))) * (1 - root.vK)
                visible: root.look.shadow.enabled && opacity > 0.01
                SoftShadow { radius: parent.rr }
            }

            // petals
            Repeater {
                model: root.count
                delegate: Item {
                    id: pet
                    required property int index
                    readonly property var g: root.lay[index] || ({ a0: 0, a1: 0.1, mid: 0, ri: 40, ro: 92, roH: 98 })
                    readonly property bool settings: index === root.frozen.length   // the last petal opens the settings card
                    readonly property int wid: settings ? -1 : root.frozen[index]
                    readonly property int nwin: settings ? 0 : root.winCount(wid)
                    readonly property bool isCurrent: !settings && wid === root.currentWs
                    readonly property real prog: root.petalProg(index, root.clock)
                    // the Settings petal stays in its hovered state (grown, rim catch) while its card is open
                    readonly property bool isHover: root.hovered === index || (settings && root.settingsOpen)
                    property real hov: isHover ? 1 : 0
                    property real cur: isCurrent ? 1 : 0
                    property real occ: (settings || nwin > 0) ? 1 : 0
                    property real emp: (!settings && !isCurrent && nwin === 0) ? 1 : 0
                    property real press: root.pressedIdx === index ? 1 : 0
                    property real drop: (!settings && root.dragging && isHover && wid !== root.dragSrcWs) ? 1 : 0
                    property real pul: root.pulse === index ? 1 : 0
                    property real rim: isHover ? 1 : 0
                    Behavior on hov { NumberAnimation { duration: root.hdur(root.th.hoverMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    Behavior on rim { NumberAnimation { duration: root.hdur(pet.isHover ? root.th.rimCatchInMs : root.th.rimCatchOutMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    Behavior on cur { NumberAnimation { duration: root.dur(root.th.hoverMs * 2); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    Behavior on occ { NumberAnimation { duration: root.dur(root.th.hoverMs * 2) } }
                    Behavior on emp { NumberAnimation { duration: root.dur(root.th.colEmptyMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    Behavior on press { NumberAnimation { duration: root.hdur(root.th.pressMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    Behavior on drop { NumberAnimation { duration: root.hdur(root.th.hoverMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    Behavior on pul { NumberAnimation { duration: root.dur(root.th.pulseMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    readonly property real p: Math.min(prog, 1.1)
                    readonly property real rIn: root.th.hubR * 0.9 + (g.ri + press * 1.5 - root.th.hubR * 0.9) * p
                    readonly property real rOut: root.th.hubR + (g.ro + root.th.hoverGrow * hov + pul * 4 - press * 3 - root.th.hubR) * p
                    readonly property real half: root.th.gap / 2
                    readonly property real s0: rIn / Math.max(rOut, 1)   // inner radius as a fraction of the outer (depth-light gradient)
                    readonly property string d: G.petalPath(root.th.boundary, root.th.boundary, rIn, rOut, g.a0, g.a1, root.th.gap, root.th.corner)
                    // the full wedge (no gap) minus the petal = the petal's half of the seam on each side
                    // the seam stops at the neighbours' resting outer edge (rSeam), so a hovered / pulsing petal grows past it without a dark stub
                    readonly property real rSeam: Math.min(rOut, root.th.hubR + (g.ro - root.th.hubR) * p)
                    readonly property string dSeam: G.petalPath(root.th.boundary, root.th.boundary, rIn, rSeam, g.a0, g.a1, root.th.gap, root.th.corner)
                    readonly property string seam: dSeam === "" ? "" : G.seamPath(root.th.boundary, root.th.boundary, rIn - root.th.seamBleed, rSeam + root.th.seamBleed, g.a0, g.a1, root.th.corner + half) + " " + dSeam
                    readonly property string edge: G.arcPath(root.th.boundary, root.th.boundary, rOut - 0.6, g.a0 + (half + root.th.corner + 1) / rOut, g.a1 - (half + root.th.corner + 1) / rOut)
                    // rim catch: lit band just inside the outer edge, clamped to the petal's straight span
                    readonly property real rimMargin: (half + root.th.corner + 1) / Math.max(rOut, 1)
                    readonly property real rimLo: g.a0 + rimMargin
                    readonly property real rimHi: Math.max(rimLo + 0.002, g.a1 - rimMargin)
                    readonly property real rimC: G.clamp(root.aimAngle, rimLo, rimHi)
                    readonly property real rimSpan: Math.max(0.002, rimHi - rimLo)
                    readonly property real rimS: Math.max(0.002, root.th.rimCatchSpread * (g.a1 - g.a0))
                    readonly property real rimStart: -rimHi * 180 / Math.PI   // Qt conical angle runs counter-clockwise on screen; position 0 sits at the petal's end angle and grows as the angle decreases
                    readonly property real rimP: (rimHi - rimC) / (2 * Math.PI)
                    readonly property real rimR: rimS / (2 * Math.PI)
                    readonly property string rimBand: G.bandPath(root.th.boundary, root.th.boundary, rOut - root.th.rimCatchInset - root.th.rimCatchWidth, rOut - root.th.rimCatchInset, rimLo, rimHi)
                    readonly property string tickPath: G.arcPath(root.th.boundary, root.th.boundary, rOut - root.th.tickInset, g.mid - root.th.tickLen / 2 / Math.max(rOut - root.th.tickInset, 1), g.mid + root.th.tickLen / 2 / Math.max(rOut - root.th.tickInset, 1))
                    readonly property real fillA: root.th.glassEmpty + (root.th.glassOccupied - root.th.glassEmpty) * occ + (root.th.glassHover - root.th.glassOccupied) * hov
                    // morph: the petal travels to / from its column slot while shrinking / growing and fading
                    readonly property real rmid: (rIn + rOut) / 2
                    readonly property real cpx: rmid * Math.cos(g.mid)
                    readonly property real cpy: rmid * Math.sin(g.mid)
                    readonly property var csl: CG.itemCenter(root.colLay, index) || ({ x: root.hx, y: root.hy })
                    x: (csl.x - root.hx - cpx) * root.vK
                    y: (csl.y - root.hy - cpy) * root.vK
                    transform: Scale { origin.x: pet.cpx; origin.y: pet.cpy; xScale: root.th.morphScale + (1 - root.th.morphScale) * (1 - root.vK); yScale: xScale }
                    opacity: root.openFade(prog, 1.5) * (1 - root.vK)

                    Shape {
                        x: -root.th.boundary; y: -root.th.boundary
                        width: root.th.boundary * 2; height: root.th.boundary * 2
                        preferredRendererType: Shape.CurveRenderer
                        // glass seam (the hairline gaps between petals), blurred like the glass
                        ShapePath {
                            strokeWidth: -1; fillRule: ShapePath.OddEvenFill
                            fillColor: Qt.rgba(0, 0, 0, root.gs(root.th.seamAlpha))
                            PathSvg { path: pet.seam }
                        }
                        // smoked glass body
                        ShapePath {
                            strokeWidth: -1
                            fillColor: Qt.rgba(root.th.glass.r + root.th.hoverLift * pet.hov - root.th.emptyShade * pet.emp, root.th.glass.g + root.th.hoverLift * 1.1 * pet.hov - root.th.emptyShade * pet.emp, root.th.glass.b + root.th.hoverLift * 1.3 * pet.hov - root.th.emptyShade * pet.emp, root.ga(pet.fillA))
                            PathSvg { path: pet.d }
                        }
                        // accent wash while a window is dragged over this petal
                        ShapePath {
                            strokeWidth: -1
                            fillColor: Qt.rgba(root.th.accent.r, root.th.accent.g, root.th.accent.b, (0.34 * pet.drop + 0.20 * pet.pul) * (1 - 0.35 * root.th.lk))
                            PathSvg { path: pet.d }
                        }
                        // depth light: shade toward the well (inner edge), light toward the outer edge; smooth quadratic ramps
                        ShapePath {
                            strokeWidth: -1
                            fillGradient: RadialGradient {
                                centerX: root.th.boundary; centerY: root.th.boundary; focalX: centerX; focalY: centerY
                                centerRadius: Math.max(1, pet.rOut)
                                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, root.th.depthShadeInner) }
                                GradientStop { position: pet.s0; color: Qt.rgba(0, 0, 0, root.th.depthShadeInner) }
                                GradientStop { position: pet.s0 + (1 - pet.s0) * 0.125; color: Qt.rgba(0, 0, 0, root.th.depthShadeInner * 0.5625) }
                                GradientStop { position: pet.s0 + (1 - pet.s0) * 0.25; color: Qt.rgba(0, 0, 0, root.th.depthShadeInner * 0.25) }
                                GradientStop { position: pet.s0 + (1 - pet.s0) * 0.375; color: Qt.rgba(0, 0, 0, root.th.depthShadeInner * 0.0625) }
                                GradientStop { position: pet.s0 + (1 - pet.s0) * 0.5; color: Qt.rgba(0, 0, 0, 0) }
                                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0) }
                            }
                            PathSvg { path: pet.d }
                        }
                        ShapePath {
                            strokeWidth: -1
                            fillGradient: RadialGradient {
                                centerX: root.th.boundary; centerY: root.th.boundary; focalX: centerX; focalY: centerY
                                centerRadius: Math.max(1, pet.rOut)
                                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0) }
                                GradientStop { position: pet.s0 + (1 - pet.s0) * 0.5; color: Qt.rgba(1, 1, 1, 0) }
                                GradientStop { position: pet.s0 + (1 - pet.s0) * 0.625; color: Qt.rgba(1, 1, 1, root.th.depthLightTop * (1 - pet.emp) * 0.0625) }
                                GradientStop { position: pet.s0 + (1 - pet.s0) * 0.75; color: Qt.rgba(1, 1, 1, root.th.depthLightTop * (1 - pet.emp) * 0.25) }
                                GradientStop { position: pet.s0 + (1 - pet.s0) * 0.875; color: Qt.rgba(1, 1, 1, root.th.depthLightTop * (1 - pet.emp) * 0.5625) }
                                GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, root.th.depthLightTop * (1 - pet.emp)) }
                            }
                            PathSvg { path: pet.d }
                        }
                        // accent signature: the current workspace's glass carries a faint accent wash, stronger at the outer edge
                        ShapePath {
                            strokeWidth: -1
                            fillGradient: RadialGradient {
                                centerX: root.th.boundary; centerY: root.th.boundary; focalX: centerX; focalY: centerY
                                centerRadius: Math.max(1, pet.rOut)
                                GradientStop { position: 0.0; color: Qt.rgba(root.th.accent.r, root.th.accent.g, root.th.accent.b, root.th.curWashInner * pet.cur) }
                                GradientStop { position: pet.s0; color: Qt.rgba(root.th.accent.r, root.th.accent.g, root.th.accent.b, root.th.curWashInner * pet.cur) }
                                GradientStop { position: 1.0; color: Qt.rgba(root.th.accent.r, root.th.accent.g, root.th.accent.b, root.th.curWashOuter * pet.cur) }
                            }
                            PathSvg { path: pet.d }
                        }
                        // top light
                        ShapePath {
                            strokeWidth: -1
                            fillGradient: LinearGradient {
                                x1: 0; y1: root.th.boundary - 130; x2: 0; y2: root.th.boundary + 130
                                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, root.th.topLight.a * (1 - pet.emp)) }
                                GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, 0) }
                            }
                            PathSvg { path: pet.d }
                        }
                        // light inner highlight on the outer edge
                        ShapePath {
                            strokeWidth: 1; strokeColor: root.th.line(root.th.edgeLight.a * (1 - 0.5 * pet.emp)); fillColor: "transparent"; capStyle: ShapePath.RoundCap
                            PathSvg { path: pet.edge }
                        }
                        // drag target: accent outline
                        ShapePath {
                            strokeWidth: 1.6; strokeColor: Qt.rgba(root.th.accent.r, root.th.accent.g, root.th.accent.b, 0.95 * pet.drop); fillColor: "transparent"
                            PathSvg { path: pet.d }
                        }
                    }

                    // hover rim catch (own Shape: conical gradients need the generic renderer)
                    Shape {
                        x: -root.th.boundary; y: -root.th.boundary
                        width: root.th.boundary * 2; height: root.th.boundary * 2
                        preferredRendererType: Shape.GeometryRenderer
                        antialiasing: true
                        layer.enabled: true; layer.samples: 4; layer.smooth: true
                        // hover rim catch: white light on the outer edge, brightest at the pointer angle
                        ShapePath {
                            strokeWidth: -1
                            fillGradient: ConicalGradient {
                                centerX: root.th.boundary; centerY: root.th.boundary
                                angle: pet.rimStart
                                GradientStop { position: Math.max(0, pet.rimP - pet.rimR);        color: root.th.rim(0) }
                                GradientStop { position: Math.max(0, pet.rimP - pet.rimR * 0.75); color: root.th.rim(root.th.rimCatchAlpha * pet.rim * 0.04) }
                                GradientStop { position: Math.max(0, pet.rimP - pet.rimR * 0.5);  color: root.th.rim(root.th.rimCatchAlpha * pet.rim * 0.25) }
                                GradientStop { position: Math.max(0, pet.rimP - pet.rimR * 0.25); color: root.th.rim(root.th.rimCatchAlpha * pet.rim * 0.65) }
                                GradientStop { position: pet.rimP;                                color: root.th.rim(root.th.rimCatchAlpha * pet.rim) }
                                GradientStop { position: Math.min(1, pet.rimP + pet.rimR * 0.25); color: root.th.rim(root.th.rimCatchAlpha * pet.rim * 0.65) }
                                GradientStop { position: Math.min(1, pet.rimP + pet.rimR * 0.5);  color: root.th.rim(root.th.rimCatchAlpha * pet.rim * 0.25) }
                                GradientStop { position: Math.min(1, pet.rimP + pet.rimR * 0.75); color: root.th.rim(root.th.rimCatchAlpha * pet.rim * 0.04) }
                                GradientStop { position: Math.min(1, pet.rimP + pet.rimR);        color: root.th.rim(0) }
                            }
                            PathSvg { path: pet.rimBand }
                        }
                    }

                    // current workspace tick, above the rim catch
                    Shape {
                        x: -root.th.boundary; y: -root.th.boundary
                        width: root.th.boundary * 2; height: root.th.boundary * 2
                        preferredRendererType: Shape.CurveRenderer
                        // current workspace: accent tick, drawn above the rim catch
                        ShapePath {
                            strokeWidth: root.th.tickWidth; strokeColor: Qt.rgba(root.th.accent.r, root.th.accent.g, root.th.accent.b, root.th.tickAlpha * pet.cur)
                            fillColor: "transparent"; capStyle: ShapePath.RoundCap
                            PathSvg { path: pet.tickPath }
                        }
                    }

                    // engraved number
                    Item {
                        readonly property real rm: (pet.rIn + pet.rOut) / 2
                        x: rm * Math.cos(pet.g.mid); y: rm * Math.sin(pet.g.mid)
                        scale: (1 + 0.28 * pet.hov) * (1 - 0.06 * pet.press)
                        Text {
                            anchors.centerIn: parent; anchors.verticalCenterOffset: 1
                            text: pet.settings ? (root.glyphOk ? root.th.glyphGear : "\u2699\ufe0e") : String(pet.wid)
                            color: root.th.shadeT(0.5); font.family: pet.settings ? root.th.iconFont : root.th.font; font.pixelSize: pet.settings ? root.gearPx(root.th.settingsGlyphPx) : root.th.numberPx; font.weight: Font.Medium
                            font.features: ({ "tnum": 1 }); textFormat: Text.PlainText
                        }
                        Text {
                            anchors.centerIn: parent
                            text: pet.settings ? (root.glyphOk ? root.th.glyphGear : "\u2699\ufe0e") : String(pet.wid)
                            color: root.th.text; opacity: pet.settings ? 0.85 + 0.15 * pet.hov : 1 - (1 - root.th.colEmptyAlpha) * pet.emp * (1 - pet.hov)
                            font.family: pet.settings ? root.th.iconFont : root.th.font; font.pixelSize: pet.settings ? root.gearPx(root.th.settingsGlyphPx) : root.th.numberPx; font.weight: Font.Medium
                            font.features: ({ "tnum": 1 }); textFormat: Text.PlainText
                        }
                        // occupancy pips
                        Row {
                            visible: !pet.settings && pet.nwin > 0
                            x: -width / 2
                            y: root.th.numberPx / 2 + 3
                            spacing: root.th.pipGap
                            Repeater {
                                model: Math.min(pet.nwin, root.th.pipMax)
                                delegate: Rectangle { width: root.th.pipSize; height: root.th.pipSize; radius: root.th.pipSize / 2; color: root.th.text; opacity: root.th.pipAlpha }
                            }
                        }
                    }
                }
            }

            // recessed well: near-transparent, defined by an inner shadow (light from above).
            // Radius = petals' inner radius (scaled with the ring) - wellGap, so well + petals read as one piece.
            Item {
                id: well
                readonly property real r: Math.max(0.01, (root.th.innerR * root.ringK - root.th.wellGap) * bloom.hubProg)
                readonly property real d: r * 2
                readonly property real off: r * root.th.wellShadowOffsetK
                readonly property real s0: root.th.wellShadowStart
                readonly property real lipA: root.th.wellLipAlpha
                readonly property real sa: root.th.wellShadowAlpha
                readonly property string circ: "M0 " + r + " A" + r + " " + r + " 0 1 1 " + d + " " + r + " A" + r + " " + r + " 0 1 1 0 " + r
                // the fill runs out to the petals' inner edge (r + wellGap): no dark ring, no unblurred crack between well and petals
                readonly property real rf: r + root.th.wellGap + 0.5   // 0.5 px under the petals' inner edge: no antialias crack
                readonly property string circFill: "M" + (r - rf) + " " + r + " A" + rf + " " + rf + " 0 1 1 " + (r + rf) + " " + r + " A" + rf + " " + rf + " 0 1 1 " + (r - rf) + " " + r   // centred on the well (r, r)
                x: -r; y: -r; width: d; height: d
                opacity: root.openFade(bloom.hubProg, 1) * (1 - root.vK)
                // hover (not dragging): faint glass lift + '+'; dragging a window over it: accent wash (the verb is in the text)
                property real hk: root.hoverWell && !root.dragging && !root.flying && !root.settingsOpen ? 1 : 0
                property real dk: root.dragging && root.dropInfo && root.dropInfo.well ? 1 : 0
                property real pk: root.pressedWell && root.hoverWell ? 1 : 0
                Behavior on hk { NumberAnimation { duration: root.hdur(root.th.hoverMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                Behavior on dk { NumberAnimation { duration: root.hdur(root.th.hoverMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                Behavior on pk { NumberAnimation { duration: root.hdur(root.th.pressMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                scale: 1 - (1 - root.th.wellPress) * pk
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: -1
                        fillGradient: RadialGradient {
                            centerX: well.r; centerY: well.r; focalX: centerX; focalY: centerY
                            centerRadius: well.rf
                            // quadratic ramp toward the rim: smooth, no visible ring where the density starts
                            GradientStop { position: 0.0; color: Qt.rgba(root.th.wellFillColor.r, root.th.wellFillColor.g, root.th.wellFillColor.b, root.ga(root.th.wellFillAlpha)) }
                            GradientStop { position: 0.5; color: Qt.rgba(root.th.wellFillColor.r, root.th.wellFillColor.g, root.th.wellFillColor.b, root.ga(root.th.wellFillAlpha + (root.th.wellFillRimAlpha - root.th.wellFillAlpha) * 0.0625)) }
                            GradientStop { position: 0.75; color: Qt.rgba(root.th.wellFillColor.r, root.th.wellFillColor.g, root.th.wellFillColor.b, root.ga(root.th.wellFillAlpha + (root.th.wellFillRimAlpha - root.th.wellFillAlpha) * 0.25)) }
                            GradientStop { position: 0.9; color: Qt.rgba(root.th.wellFillColor.r, root.th.wellFillColor.g, root.th.wellFillColor.b, root.ga(root.th.wellFillAlpha + (root.th.wellFillRimAlpha - root.th.wellFillAlpha) * 0.64)) }
                            GradientStop { position: 1.0; color: Qt.rgba(root.th.wellFillColor.r, root.th.wellFillColor.g, root.th.wellFillColor.b, root.ga(root.th.wellFillRimAlpha)) }
                        }
                        PathSvg { path: well.circFill }
                    }
                    // inner shadow: gradient centre pushed down, so the upper rim is darkest; quadratic
                    // ramp (several stops) so there is no visible band where it starts
                    ShapePath {
                        strokeWidth: -1
                        fillGradient: RadialGradient {
                            centerX: well.r; centerY: well.r + well.off
                            focalX: centerX; focalY: centerY
                            centerRadius: well.r
                            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0) }
                            GradientStop { position: well.s0; color: Qt.rgba(0, 0, 0, 0) }
                            GradientStop { position: well.s0 + (1 - well.s0) * 0.25; color: Qt.rgba(0, 0, 0, well.sa * 0.0625) }
                            GradientStop { position: well.s0 + (1 - well.s0) * 0.5; color: Qt.rgba(0, 0, 0, well.sa * 0.25) }
                            GradientStop { position: well.s0 + (1 - well.s0) * 0.75; color: Qt.rgba(0, 0, 0, well.sa * 0.5625) }
                            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, well.sa) }
                        }
                        PathSvg { path: well.circ }
                    }
                    // faint lip on the lower inner rim
                    ShapePath {
                        strokeWidth: -1
                        fillGradient: RadialGradient {
                            centerX: well.r; centerY: well.r - well.off
                            focalX: centerX; focalY: centerY
                            centerRadius: well.r
                            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0) }
                            GradientStop { position: 0.84; color: Qt.rgba(1, 1, 1, 0) }
                            GradientStop { position: 0.92; color: Qt.rgba(1, 1, 1, well.lipA * 0.3) }
                            GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, well.lipA) }
                        }
                        PathSvg { path: well.circ }
                    }
                    // hover lift: light on the glass (soft white, strongest in the middle), no outline
                    ShapePath {
                        strokeWidth: -1
                        fillGradient: RadialGradient {
                            centerX: well.r; centerY: well.r; focalX: centerX; focalY: centerY
                            centerRadius: well.r
                            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, root.th.wellLiftAlpha * well.hk) }
                            GradientStop { position: 0.6; color: Qt.rgba(1, 1, 1, root.th.wellLiftAlpha * 0.55 * well.hk) }
                            GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, root.th.wellLiftAlpha * 0.2 * well.hk) }
                        }
                        PathSvg { path: well.circ }
                    }
                    // drop target: accent wash
                    ShapePath {
                        strokeWidth: -1
                        fillGradient: RadialGradient {
                            centerX: well.r; centerY: well.r; focalX: centerX; focalY: centerY
                            centerRadius: well.r
                            GradientStop { position: 0.0; color: Qt.rgba(root.th.accent.r, root.th.accent.g, root.th.accent.b, root.th.wellDropAlpha * 0.6 * well.dk) }
                            GradientStop { position: 1.0; color: Qt.rgba(root.th.accent.r, root.th.accent.g, root.th.accent.b, root.th.wellDropAlpha * well.dk) }
                        }
                        PathSvg { path: well.circ }
                    }
                }
                // '+' affordance: two short rounded strokes, a small caption below
                Item {
                    x: well.r; y: well.r; opacity: well.hk
                    visible: opacity > 0.004
                    Rectangle { x: -root.th.plusLen / 2; y: -root.th.plusThick / 2 - 6; width: root.th.plusLen; height: root.th.plusThick; radius: height / 2; color: root.th.text; opacity: root.th.plusAlpha }
                    Rectangle { x: -root.th.plusThick / 2; y: -root.th.plusLen / 2 - 6; width: root.th.plusThick; height: root.th.plusLen; radius: width / 2; color: root.th.text; opacity: root.th.plusAlpha }
                    Text {
                        x: -width / 2; y: 6
                        text: "New workspace"; textFormat: Text.PlainText
                        color: root.th.text; opacity: root.th.plusCapAlpha
                        font.family: root.th.font; font.pixelSize: root.th.plusCapPx; font.weight: Font.Medium
                        style: Text.Raised; styleColor: root.th.shadeT(root.th.wellShadowText)
                    }
                }
            }

            // living well text: drag verbs + first-run hints (see root.ctx); centred, crossfaded
            CtxLabel {
                x: 0; y: 0
                maxW: root.th.wellTextMaxW
                primary: root.vert ? "" : root.ctx.p
                secondary: root.vert ? "" : root.ctx.s
                strong: !root.vert && !!root.ctx.strong
                hint: !root.vert && root.ctx.kind === "hint"
                opacity: root.openFade(bloom.hubProg, 1) * (1 - root.vK)
            }

        }

        // vertical layout: the workspace column (slot cells with hairline gaps; slots unfold from the current one)
        Item {
            id: column
            visible: root.vK > 0.001
            x: root.driftX; y: root.driftY
            Repeater {
                model: root.look.shadow.enabled && (root.vK > 0.001 || root.vert) ? root.colGroups : []
                // Each group's shadow is one cached layer (SoftShadow) at its settled silhouette, scaled vertically about the column's
                // centre and faded with the same eased unfold progress as the ring's shadow, so it grows and fades with the column
                // instead of popping in at the end (transform + opacity only, nothing re-rendered per frame).
                delegate: Item {
                    id: gsh
                    required property var modelData
                    readonly property real k: root.phaseReduced ? 1 : Math.min(1.1, root.unfoldEase(Math.min(1, root.clock / Math.max(1, root.clockTotal))))
                    x: root.colLay.x; y: modelData.y; width: root.colLay.size; height: modelData.h
                    opacity: (root.phaseReduced ? Math.max(0, Math.min(1, root.clock / Math.max(1, root.clockTotal))) : Math.max(0, Math.min(1, k))) * root.vK
                    transform: Scale { origin.x: gsh.width / 2; origin.y: root.colLay.y + root.colLay.height / 2 - gsh.modelData.y; xScale: 1; yScale: Math.max(0.001, Math.min(1, gsh.k)) }
                    SoftShadow { radius: root.th.colRadius }
                }
            }
            Repeater {
                model: root.vK > 0.001 || root.vert ? root.itemCount : 0
                delegate: Item {
                    id: sl
                    required property int index
                    readonly property bool special: index === root.frozen.length   // the last slot opens the settings card
                    readonly property int wid: special ? -1 : root.frozen[index]
                    readonly property int nwin: special ? 0 : root.winCount(wid)
                    readonly property bool isCurrent: !special && wid === root.currentWs
                    readonly property real prog: root.petalProg(index, root.clock)
                    readonly property bool isHover: root.hovered === index || (special && root.settingsOpen)
                    property real hov: isHover ? 1 : 0
                    property real cur: isCurrent ? 1 : 0
                    property real occ: (special || nwin > 0) ? 1 : 0
                    property real emp: (!special && !isCurrent && nwin === 0) ? 1 : 0
                    property real press: root.pressedIdx === index ? 1 : 0
                    property real drop: (!special && root.dragging && isHover && wid !== root.dragSrcWs) ? 1 : 0
                    property real pul: root.pulse === index ? 1 : 0
                    property real rim: isHover ? 1 : 0
                    Behavior on hov { NumberAnimation { duration: root.hdur(root.th.hoverMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    Behavior on rim { NumberAnimation { duration: root.hdur(sl.isHover ? root.th.rimCatchInMs : root.th.rimCatchOutMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    Behavior on cur { NumberAnimation { duration: root.dur(root.th.hoverMs * 2); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    Behavior on occ { NumberAnimation { duration: root.dur(root.th.hoverMs * 2) } }
                    Behavior on emp { NumberAnimation { duration: root.dur(root.th.colEmptyMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    Behavior on press { NumberAnimation { duration: root.hdur(root.th.colPressMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    Behavior on drop { NumberAnimation { duration: root.hdur(root.th.hoverMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    Behavior on pul { NumberAnimation { duration: root.dur(root.th.pulseMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    readonly property var rc: CG.slotRect(root.colLay, index, root.th)
                    readonly property real centerY: root.colLay.y + root.colLay.height / 2
                    readonly property real p: Math.min(prog, 1.1)
                    readonly property bool lw: root.colLay.direction < 0
                    readonly property real widen: root.th.hoverGrow * hov
                    readonly property real rTop: rc.topInner ? root.th.colInnerRadius : root.th.colRadius
                    readonly property real rBot: rc.botInner ? root.th.colInnerRadius : root.th.colRadius
                    readonly property real fillA: root.th.glassEmpty + (root.th.glassOccupied - root.th.glassEmpty) * occ + (root.th.glassHover - root.th.glassOccupied) * hov
                    // morph: the slot travels to / from the bloom petal that holds the same workspace (Settings: the Settings petal)
                    readonly property var pl: root.lay[index]
                    readonly property real pmid: pl ? (pl.ri + pl.ro) / 2 : 0
                    readonly property real mpx: pl ? root.hx + pmid * Math.cos(pl.mid) : root.hx
                    readonly property real mpy: pl ? root.hy + pmid * Math.sin(pl.mid) : root.hy
                    readonly property real mdx: (mpx - (rc.x + rc.w / 2)) * (1 - root.vK)
                    readonly property real mdy: (mpy - (rc.y + rc.h / 2)) * (1 - root.vK)
                    x: rc.x - (lw ? widen : 0) + mdx; width: rc.w + widen
                    y: centerY - rc.h / 2 + (rc.y + rc.h / 2 - centerY) * p + mdy; height: rc.h
                    transform: Scale { origin.x: sl.width / 2; origin.y: sl.height / 2; xScale: root.th.morphScale + (1 - root.th.morphScale) * root.vK; yScale: xScale }
                    opacity: root.openFade(prog, 1.5) * root.vK
                    z: hov > 0.01 ? 2 : 0

                    // glass seam in the hairline gap above this slot (same near-black as the bloom's seams)
                    Rectangle {
                        visible: sl.rc.topInner
                        x: 0; width: sl.width; y: -root.th.slotHair; height: root.th.slotHair
                        color: Qt.rgba(0, 0, 0, root.gs(root.th.seamAlpha))
                    }
                    // a hovered slot is wider than its lower neighbour: seam under its widened strip as well
                    Rectangle {
                        visible: sl.rc.botInner && sl.hov > 0.01
                        x: sl.lw ? 0 : sl.rc.w; width: sl.widen; y: sl.height; height: root.th.slotHair
                        color: Qt.rgba(0, 0, 0, root.gs(root.th.seamAlpha))
                    }
                    // smoked glass body
                    Rectangle {
                        anchors.fill: parent
                        topLeftRadius: sl.rTop; topRightRadius: sl.rTop; bottomLeftRadius: sl.rBot; bottomRightRadius: sl.rBot
                        color: Qt.rgba(root.th.glass.r + root.th.hoverLift * sl.hov - root.th.emptyShade * sl.emp, root.th.glass.g + root.th.hoverLift * 1.1 * sl.hov - root.th.emptyShade * sl.emp, root.th.glass.b + root.th.hoverLift * 1.3 * sl.hov - root.th.emptyShade * sl.emp, root.ga(sl.fillA))
                    }
                    // accent wash while a window is dragged over this slot
                    Rectangle {
                        anchors.fill: parent
                        topLeftRadius: sl.rTop; topRightRadius: sl.rTop; bottomLeftRadius: sl.rBot; bottomRightRadius: sl.rBot
                        color: Qt.rgba(root.th.accent.r, root.th.accent.g, root.th.accent.b, (0.34 * sl.drop + 0.20 * sl.pul) * (1 - 0.35 * root.th.lk))
                    }
                    // depth light: horizontal ramps across the slot; dark on the screen side, light on the centre-facing side
                    Rectangle {
                        anchors.fill: parent
                        topLeftRadius: sl.rTop; topRightRadius: sl.rTop; bottomLeftRadius: sl.rBot; bottomRightRadius: sl.rBot
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, root.th.depthShadeInner * (sl.lw ? 0 : 1)) }
                            GradientStop { position: 0.125; color: Qt.rgba(0, 0, 0, root.th.depthShadeInner * (sl.lw ? 0 : 0.5625)) }
                            GradientStop { position: 0.25; color: Qt.rgba(0, 0, 0, root.th.depthShadeInner * (sl.lw ? 0 : 0.25)) }
                            GradientStop { position: 0.375; color: Qt.rgba(0, 0, 0, root.th.depthShadeInner * (sl.lw ? 0 : 0.0625)) }
                            GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, 0) }
                            GradientStop { position: 0.625; color: Qt.rgba(0, 0, 0, root.th.depthShadeInner * (sl.lw ? 0.0625 : 0)) }
                            GradientStop { position: 0.75; color: Qt.rgba(0, 0, 0, root.th.depthShadeInner * (sl.lw ? 0.25 : 0)) }
                            GradientStop { position: 0.875; color: Qt.rgba(0, 0, 0, root.th.depthShadeInner * (sl.lw ? 0.5625 : 0)) }
                            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, root.th.depthShadeInner * (sl.lw ? 1 : 0)) }
                        }
                    }
                    Rectangle {
                        anchors.fill: parent
                        topLeftRadius: sl.rTop; topRightRadius: sl.rTop; bottomLeftRadius: sl.rBot; bottomRightRadius: sl.rBot
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, root.th.depthLightTop * (1 - sl.emp) * (sl.lw ? 1 : 0)) }
                            GradientStop { position: 0.125; color: Qt.rgba(1, 1, 1, root.th.depthLightTop * (1 - sl.emp) * (sl.lw ? 0.5625 : 0)) }
                            GradientStop { position: 0.25; color: Qt.rgba(1, 1, 1, root.th.depthLightTop * (1 - sl.emp) * (sl.lw ? 0.25 : 0)) }
                            GradientStop { position: 0.375; color: Qt.rgba(1, 1, 1, root.th.depthLightTop * (1 - sl.emp) * (sl.lw ? 0.0625 : 0)) }
                            GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0) }
                            GradientStop { position: 0.625; color: Qt.rgba(1, 1, 1, root.th.depthLightTop * (1 - sl.emp) * (sl.lw ? 0 : 0.0625)) }
                            GradientStop { position: 0.75; color: Qt.rgba(1, 1, 1, root.th.depthLightTop * (1 - sl.emp) * (sl.lw ? 0 : 0.25)) }
                            GradientStop { position: 0.875; color: Qt.rgba(1, 1, 1, root.th.depthLightTop * (1 - sl.emp) * (sl.lw ? 0 : 0.5625)) }
                            GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, root.th.depthLightTop * (1 - sl.emp) * (sl.lw ? 0 : 1)) }
                        }
                    }
                    // accent signature: the current slot's glass carries a faint accent wash, stronger on the centre-facing side
                    Rectangle {
                        anchors.fill: parent
                        topLeftRadius: sl.rTop; topRightRadius: sl.rTop; bottomLeftRadius: sl.rBot; bottomRightRadius: sl.rBot
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: Qt.rgba(root.th.accent.r, root.th.accent.g, root.th.accent.b, (sl.lw ? root.th.curWashOuter : root.th.curWashInner) * sl.cur) }
                            GradientStop { position: 1.0; color: Qt.rgba(root.th.accent.r, root.th.accent.g, root.th.accent.b, (sl.lw ? root.th.curWashInner : root.th.curWashOuter) * sl.cur) }
                        }
                    }
                    // top light, continuous down the column (same 0.13 -> 0 over ~143 px as the bloom's petals)
                    Rectangle {
                        id: topLight
                        anchors.fill: parent
                        topLeftRadius: sl.rTop; topRightRadius: sl.rTop; bottomLeftRadius: sl.rBot; bottomRightRadius: sl.rBot
                        readonly property real y0: sl.rc.y - root.colLay.y
                        readonly property real a0: root.th.topLight.a * (1 - sl.emp) * Math.max(0, 1 - y0 / 143)
                        readonly property real a1: root.th.topLight.a * (1 - sl.emp) * Math.max(0, 1 - (y0 + sl.rc.h) / 143)
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, topLight.a0) }
                            GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, topLight.a1) }
                        }
                    }
                    // drag target: accent outline
                    Rectangle {
                        anchors.fill: parent; color: "transparent"
                        topLeftRadius: sl.rTop; topRightRadius: sl.rTop; bottomLeftRadius: sl.rBot; bottomRightRadius: sl.rBot
                        border.width: 1.6; border.color: Qt.rgba(root.th.accent.r, root.th.accent.g, root.th.accent.b, 0.95 * sl.drop)
                    }
                    // hover rim catch: white light on the centre-facing edge, brightest at the pointer
                    Rectangle {
                        id: rimBar
                        // stays on the slot's straight edge: clear of the rounded corners
                        readonly property real lo: Math.max(6, sl.rTop)
                        readonly property real hi: Math.max(lo + 0.002, sl.height - Math.max(6, sl.rBot))
                        readonly property real c: Math.max(lo, Math.min(hi, root.rimY - root.driftY - sl.y))
                        readonly property real span: Math.max(0.002, hi - lo)
                        readonly property real pp: (c - lo) / span
                        readonly property real rr: Math.max(0.002, root.th.rimCatchSpread * sl.height) / span
                        readonly property real a: root.th.rimCatchAlpha * sl.rim
                        width: root.th.rimCatchWidth; radius: width / 2
                        x: sl.lw ? root.th.rimCatchInset : parent.width - root.th.rimCatchInset - width
                        y: lo; height: span
                        gradient: Gradient {
                            GradientStop { position: Math.max(0, rimBar.pp - rimBar.rr);        color: root.th.rim(0) }
                            GradientStop { position: Math.max(0, rimBar.pp - rimBar.rr * 0.75); color: root.th.rim(rimBar.a * 0.04) }
                            GradientStop { position: Math.max(0, rimBar.pp - rimBar.rr * 0.5);  color: root.th.rim(rimBar.a * 0.25) }
                            GradientStop { position: Math.max(0, rimBar.pp - rimBar.rr * 0.25); color: root.th.rim(rimBar.a * 0.65) }
                            GradientStop { position: rimBar.pp;                                 color: root.th.rim(rimBar.a) }
                            GradientStop { position: Math.min(1, rimBar.pp + rimBar.rr * 0.25); color: root.th.rim(rimBar.a * 0.65) }
                            GradientStop { position: Math.min(1, rimBar.pp + rimBar.rr * 0.5);  color: root.th.rim(rimBar.a * 0.25) }
                            GradientStop { position: Math.min(1, rimBar.pp + rimBar.rr * 0.75); color: root.th.rim(rimBar.a * 0.04) }
                            GradientStop { position: Math.min(1, rimBar.pp + rimBar.rr);        color: root.th.rim(0) }
                        }
                    }
                    // current workspace: accent tick on the centre-facing edge (bloom's tick constants, vertical)
                    Rectangle {
                        width: root.th.tickWidth; height: root.th.tickLen; radius: width / 2
                        x: (sl.lw ? root.th.colTickInset : parent.width - root.th.colTickInset) - width / 2
                        y: (parent.height - height) / 2
                        color: Qt.rgba(root.th.accent.r, root.th.accent.g, root.th.accent.b, root.th.tickAlpha * sl.cur)
                    }
                    // label: digit / gear (Settings). The current workspace marks its layout with Omarchy's glyph: small, in the
                    // text colour at colGlyphAlpha, above a slightly smaller number (see colGlyphPx / colPair*), so it reads as a quiet
                    // layout badge instead of a solid white block. Without a font that has the glyph: plain number (+ the accent tick).
                    Item {
                        id: colLabel
                        x: sl.lw ? sl.widen : 0; width: sl.rc.w; height: parent.height
                        scale: 1 - (1 - root.th.colPress) * sl.press
                        opacity: sl.special ? 0.85 + 0.15 * sl.hov : 1 - (1 - root.th.colEmptyAlpha) * sl.emp * (1 - sl.hov)
                        readonly property bool badge: root.glyphOk && sl.isCurrent && !sl.special
                        readonly property bool gear: sl.special
                        // number (hidden for the gear slot)
                        Text {
                            visible: !colLabel.gear
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: (parent.height - height) / 2 + 1 + (colLabel.badge ? root.th.colPairNumberDy : 0)
                            text: root.wsLabel(sl.wid); textFormat: Text.PlainText; color: root.th.shadeT(0.5)
                            font.family: root.th.font; font.pixelSize: colLabel.badge ? root.th.colPairNumberPx : root.th.colNumberPx; font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                        }
                        Text {
                            visible: !colLabel.gear
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: (parent.height - height) / 2 + (colLabel.badge ? root.th.colPairNumberDy : 0)
                            text: root.wsLabel(sl.wid); textFormat: Text.PlainText; color: root.th.text
                            font.family: root.th.font; font.pixelSize: colLabel.badge ? root.th.colPairNumberPx : root.th.colNumberPx; font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                        }
                        // layout glyph badge above the number (current workspace)
                        Text {
                            visible: colLabel.badge
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: (parent.height - height) / 2 + root.th.colBadgeDy
                            text: root.modeGlyph(root.activeMode); textFormat: Text.PlainText; color: root.th.text; opacity: root.th.colGlyphAlpha
                            font.family: root.th.iconFont; font.pixelSize: root.th.colGlyphPx
                        }
                        // Settings gear
                        Text {
                            visible: colLabel.gear
                            anchors.centerIn: parent; anchors.verticalCenterOffset: 1
                            text: root.glyphOk ? root.th.glyphGear : "\u2699\ufe0e"; textFormat: Text.PlainText; color: root.th.shadeT(0.5)
                            font.family: root.th.iconFont; font.pixelSize: root.gearPx(root.th.colGearPx); font.weight: Font.Medium
                        }
                        Text {
                            visible: colLabel.gear
                            anchors.centerIn: parent
                            text: root.glyphOk ? root.th.glyphGear : "\u2699\ufe0e"; textFormat: Text.PlainText; color: root.th.text
                            font.family: root.th.iconFont; font.pixelSize: root.gearPx(root.th.colGearPx); font.weight: Font.Medium
                        }
                    }
                }
            }

            // caption pill: the same context text as the bloom's well, in one small glass pill just below the Settings
            // slot (above slot 1 when there is no room). Owned by the column: it follows it, fades in only with text.
            Rectangle {
                id: caption
                readonly property bool has: root.vert && root.ctx.kind !== "rest" && (root.ctx.p !== "" || root.ctx.s !== "")
                property real capK: has ? 1 : 0
                Behavior on capK { NumberAnimation { duration: root.fdur(root.th.wellTextMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                readonly property real below: root.colLay.y + root.colLay.height + root.th.captionGap
                readonly property real wantY: below + height <= root.usable.y1 - root.th.edgeMargin ? below : root.colLay.y - root.th.captionGap - height
                width: root.th.captionW; height: root.th.captionH; radius: root.th.captionRadius
                x: Math.max(root.usable.x0 + root.th.edgeMargin, Math.min(root.usable.x1 - root.th.edgeMargin - width, root.colLay.x + root.colLay.width / 2 - width / 2))
                y: Math.max(root.usable.y0 + root.th.edgeMargin, Math.min(root.usable.y1 - root.th.edgeMargin - height, wantY))
                color: Qt.rgba(root.th.glass.r, root.th.glass.g, root.th.glass.b, root.ga(root.th.glassOccupied))
                opacity: capK * root.vK * Math.max(0, Math.min(1, root.clock / Math.max(1, root.clockTotal)))
                visible: opacity > 0.004
                SoftShadow { radius: root.th.captionRadius }
                CtxLabel {
                    x: caption.width / 2; y: caption.height / 2
                    maxW: caption.width - 14
                    primary: caption.has ? root.ctx.p : ""
                    secondary: caption.has ? root.ctx.s : ""
                    strong: caption.has && !!root.ctx.strong
                    hint: caption.has && root.ctx.kind === "hint"
                }
            }
        }

        // chips + rails of the revealed item (both layouts); origin = layout origin (+ drift)
        Item {
            id: chipLayer
            x: root.vert ? root.driftX : root.hx + root.driftX
            y: root.vert ? root.driftY : root.hy + root.driftY

            // chip rail of the revealed petal: one instance per petal, rising/retracting with its chips
            Repeater {
                id: railOwner
                // No current rail exists for an empty petal. The model is keyed
                // by petal so cached rows cannot survive a change of owner.
                model: !root.vert && root.revealed >= 0 && chipList.count > 0 ? [root.revealed] : []
                delegate: RailArc {
                    id: ownRail
                    th: root.th; live: true
                    rows: root.railRows
                    readonly property var pl: root.lay[root.revealed]
                    spawnA: pl ? pl.mid : (root.revealed >= 0 ? root.baseMid(root.revealed) : 0)
                    spawnR: pl ? pl.roH - root.th.chipSpawnInset : root.chipR0
                    property real riseTarget: 0
                    p: riseTarget
                    Behavior on p {
                        NumberAnimation { duration: root.fdur(root.chipsOpen ? root.th.chipRiseMs : root.th.chipFallMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve }
                    }
                    Component.onCompleted: riseTarget = Qt.binding(() => root.chipsOpen ? 1 : 0)
                }
            }
            // retiring rails: keep-alive copies that retract into their petal with the retiring chips
            Repeater {
                model: railLeaveList
                delegate: RailArc {
                    id: lr
                    required property int uid
                    required property int petal
                    required property string rows_json
                    required property real startP
                    th: root.th
                    rows: JSON.parse(rows_json)
                    readonly property var pl: root.lay[petal]
                    spawnA: pl ? pl.mid : root.baseMid(petal)
                    spawnR: pl ? pl.roH - root.th.chipSpawnInset : root.chipR0
                    p: startP
                    NumberAnimation on p { from: lr.startP; to: 0; duration: root.fdur(Math.max(30, root.th.chipFallMs * lr.startP)); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve
                        onFinished: Qt.callLater(() => root.dropRailLeaving(lr.uid)) }
                }
            }

            // vertical layout: chip band of the revealed slot, rising/retracting with its chips (one per slot)
            Repeater {
                id: vRailOwner
                model: root.vert && root.revealed >= 0 && chipList.count > 0 ? [root.revealed] : []
                delegate: RailRect {
                    th: root.th; live: true
                    rows: root.vRows
                    spawnX: root.vSpawn ? root.vSpawn.x : 0
                    spawnY: root.vSpawn ? root.vSpawn.y : 0
                    property real riseTarget: 0
                    p: riseTarget
                    Behavior on p {
                        NumberAnimation { duration: root.fdur(root.chipsOpen ? root.th.chipRiseMs : root.th.chipFallMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve }
                    }
                    Component.onCompleted: riseTarget = Qt.binding(() => root.chipsOpen ? 1 : 0)
                }
            }
            Repeater {
                model: vRailLeaveList
                delegate: RailRect {
                    id: vlr
                    required property int uid
                    required property string rows_json
                    required property real spx
                    required property real spy
                    required property real startP
                    th: root.th
                    rows: JSON.parse(rows_json)
                    spawnX: vlr.spx; spawnY: vlr.spy
                    p: startP
                    NumberAnimation on p { from: vlr.startP; to: 0; duration: root.fdur(Math.max(30, root.th.chipFallMs * vlr.startP)); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve
                        onFinished: Qt.callLater(() => root.dropVRailLeaving(vlr.uid)) }
                }
            }

            // window chips: each emerges from its own petal's outer edge and retracts back into it
            Repeater {
                id: chipRepeater
                model: chipList
                delegate: Item {
                    id: chip
                    required property int index
                    required property string address
                    required property string title
                    required property string cls
                    required property int ws
                    required property bool floating
                    required property bool fullscreen
                    required property bool grouped
                    readonly property bool hasSlot: !!root.slots[index]
                    readonly property var slot: root.slots[index] || ({ x: 0, y: 0, ang: 0, r: 0 })
                    // petal spawn point (polar, bloom-local): just inside the grown petal's outer edge
                    readonly property var pl: root.lay[root.revealed]
                    readonly property real spawnA: pl ? pl.mid : (root.revealed >= 0 ? root.baseMid(root.revealed) : 0)
                    readonly property real spawnR: pl ? pl.roH - root.th.chipSpawnInset : root.chipR0
                    // slot (polar); no position animation until the first real placement is done
                    property bool armed: false
                    onHasSlotChanged: Qt.callLater(() => { if (chip.hasSlot) chip.armed = true })
                    Component.onCompleted: {
                        riseTarget = Qt.binding(() => root.chipsOpen ? 1 : 0)
                        Qt.callLater(() => { if (chip.hasSlot) chip.armed = true })
                    }
                    property real sr: hasSlot ? slot.r : spawnR
                    property real sa: hasSlot ? slot.ang : spawnA
                    // vertical layout: slot + spawn point in column-local px
                    readonly property real spx: root.vSpawn ? root.vSpawn.x : 0
                    readonly property real spy: root.vSpawn ? root.vSpawn.y : 0
                    property real sx: hasSlot ? slot.x : spx
                    property real sy: hasSlot ? slot.y : spy
                    Behavior on sx { enabled: chip.armed && root.vert; NumberAnimation { duration: root.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    Behavior on sy { enabled: chip.armed && root.vert; NumberAnimation { duration: root.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    Behavior on sr { enabled: chip.armed; NumberAnimation { duration: root.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    Behavior on sa { enabled: chip.armed; NumberAnimation { duration: root.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    property real riseTarget: 0
                    property real rise: riseTarget
                    Behavior on rise {
                        NumberAnimation { duration: root.fdur(root.chipsOpen ? root.th.chipRiseMs : root.th.chipFallMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve }
                    }
                    readonly property real pr: Math.max(0, Math.min(1, rise))
                    readonly property real curA: spawnA + G.wrap(sa - spawnA) * pr
                    readonly property real curR: spawnR + (sr - spawnR) * pr
                    readonly property real wantX: root.vert ? spx + (sx - spx) * pr : curR * Math.cos(curA)
                    readonly property real wantY: root.vert ? spy + (sy - spy) * pr : curR * Math.sin(curA)
                    // screen clamp (chips never leave the display)
                    x: Math.max(root.usable.x0 + 8 + width / 2 - chipLayer.x, Math.min(root.usable.x1 - 8 - width / 2 - chipLayer.x, wantX)) - width / 2
                    y: Math.max(root.usable.y0 + 8 + height / 2 - chipLayer.y, Math.min(root.usable.y1 - 8 - height / 2 - chipLayer.y, wantY)) - height / 2
                    width: root.th.chipSize; height: root.th.chipSize
                    readonly property bool isHover: root.hoverChip === index
                    readonly property bool ghosted: address === root.dragAddr && (root.dragging || root.flying)
                    opacity: ghosted ? (root.flying ? 0 : 0.25) : pr
                    Behavior on opacity { enabled: chip.ghosted || root.dragging || root.flying; NumberAnimation { duration: root.dur(100) } }
                    property real hoverK: (isHover || (root.dragging && root.insIdx === index)) ? 1.14 : 1
                    Behavior on hoverK { NumberAnimation { duration: root.hdur(root.th.hoverMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                    scale: (root.th.chipSpawnScale + (1 - root.th.chipSpawnScale) * pr) * hoverK
                    z: isHover ? 3 : 1

                    Rectangle {
                        anchors.fill: parent; radius: width / 2
                        color: Qt.rgba(root.th.glass.r + 0.02, root.th.glass.g + 0.02, root.th.glass.b + 0.03, root.ga(root.th.chipAlpha))
                        border.width: 1; border.color: chip.isHover ? root.th.accent : root.th.line(0.22)
                        Behavior on border.color { ColorAnimation { duration: root.hdur(root.th.hoverMs) } }
                    }
                    // side-by-side insertion: the target half glows
                    Item {
                        anchors.fill: parent
                        opacity: root.dragging && root.insIdx === chip.index ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: root.dur(90) } }
                        Rectangle {
                            width: parent.width / 2; height: parent.height
                            x: root.insSide === "l" ? 0 : width
                            radius: 6
                            color: Qt.rgba(root.th.accent.r, root.th.accent.g, root.th.accent.b, 0.8)
                            Behavior on x { NumberAnimation { duration: root.dur(90); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                        }
                        Rectangle {
                            width: 4; height: parent.height + 14; radius: 2; y: -7
                            x: root.insSide === "l" ? -7 : parent.width + 3
                            color: root.th.accent
                            Behavior on x { NumberAnimation { duration: root.dur(90); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                        }
                    }
                    property var entry: { DesktopEntries.applications.values; return DesktopEntries.heuristicLookup(chip.cls) }
                    Image {
                        anchors.centerIn: parent; width: 22; height: 22; sourceSize: Qt.size(44, 44)
                        source: chip.entry && chip.entry.icon ? Quickshell.iconPath(chip.entry.icon, true) : ""
                        visible: source !== ""
                    }
                    Text {
                        anchors.centerIn: parent; visible: !chip.entry || !chip.entry.icon
                        text: String(chip.cls || "?").slice(0, 1).toUpperCase()
                        color: root.th.text; font.family: root.th.font; font.pixelSize: 15; font.weight: Font.DemiBold; textFormat: Text.PlainText
                    }
                    // title label
                    Rectangle {
                        id: lbl
                        readonly property real wantX: (chip.width - width) / 2
                        x: Math.max(root.usable.x0 + 8 - chipLayer.x - chip.x, Math.min(root.usable.x1 - 8 - chipLayer.x - chip.x - width, wantX))
                        y: -height - 8
                        width: Math.min(labelText.implicitWidth + 18, 300); height: 24; radius: 12
                        color: Qt.rgba(root.th.glass.r, root.th.glass.g, root.th.glass.b, root.ga(0.82))
                        border.width: 1; border.color: root.th.line(0.18)
                        opacity: chip.isHover ? 1 : 0
                        visible: opacity > 0.01
                        Behavior on opacity { NumberAnimation { duration: root.hdur(root.th.hoverMs) } }
                        Text {
                            id: labelText
                            anchors.fill: parent; anchors.leftMargin: 9; anchors.rightMargin: 9
                            verticalAlignment: Text.AlignVCenter
                            text: chip.title; elide: Text.ElideRight; textFormat: Text.PlainText
                            color: root.th.text; font.family: root.th.font; font.pixelSize: root.th.labelPx
                        }
                    }
                }
            }

            // retiring chips: keep-alive copies that play the spawn in reverse into their petal, then vanish
            Repeater {
                model: leaveList
                delegate: Item {
                    id: lc
                    required property int uid
                    required property string cls
                    required property int petal
                    required property real sa
                    required property real sr
                    required property real sx
                    required property real sy
                    required property real spx
                    required property real spy
                    required property bool vert
                    required property real startP
                    property real p: startP
                    NumberAnimation on p { from: lc.startP; to: 0; duration: root.fdur(Math.max(30, root.th.chipFallMs * lc.startP)); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve
                        onFinished: Qt.callLater(() => root.dropLeaving(lc.uid)) }
                    readonly property var pl: root.lay[petal]
                    readonly property real spawnA: pl ? pl.mid : root.baseMid(petal)
                    readonly property real spawnR: pl ? pl.roH - root.th.chipSpawnInset : root.chipR0
                    readonly property real curA: spawnA + G.wrap(sa - spawnA) * p
                    readonly property real curR: spawnR + (sr - spawnR) * p
                    width: root.th.chipSize; height: root.th.chipSize
                    x: Math.max(root.usable.x0 + 8 + width / 2 - chipLayer.x, Math.min(root.usable.x1 - 8 - width / 2 - chipLayer.x, vert ? spx + (sx - spx) * p : curR * Math.cos(curA))) - width / 2
                    y: Math.max(root.usable.y0 + 8 + height / 2 - chipLayer.y, Math.min(root.usable.y1 - 8 - height / 2 - chipLayer.y, vert ? spy + (sy - spy) * p : curR * Math.sin(curA))) - height / 2
                    opacity: p
                    scale: root.th.chipSpawnScale + (1 - root.th.chipSpawnScale) * p
                    Rectangle {
                        anchors.fill: parent; radius: width / 2
                        color: Qt.rgba(root.th.glass.r + 0.02, root.th.glass.g + 0.02, root.th.glass.b + 0.03, root.ga(root.th.chipAlpha))
                        border.width: 1; border.color: root.th.line(0.22)
                    }
                    property var entry: { DesktopEntries.applications.values; return DesktopEntries.heuristicLookup(lc.cls) }
                    Image {
                        anchors.centerIn: parent; width: 22; height: 22; sourceSize: Qt.size(44, 44)
                        source: lc.entry && lc.entry.icon ? Quickshell.iconPath(lc.entry.icon, true) : ""
                        visible: source !== ""
                    }
                    Text {
                        anchors.centerIn: parent; visible: !lc.entry || !lc.entry.icon
                        text: String(lc.cls || "?").slice(0, 1).toUpperCase()
                        color: root.th.text; font.family: root.th.font; font.pixelSize: 15; font.weight: Font.DemiBold; textFormat: Text.PlainText
                    }
                }
            }
        }

        // dragged chip
        Rectangle {
            id: ghost
            visible: root.dragging || root.flying
            width: root.th.chipSize + 4; height: width; radius: width / 2
            x: root.gx - width / 2; y: root.gy - height / 2
            scale: root.dragging ? 1.12 : (0.7 + 0.3 * root.fadeGhost)
            opacity: root.fadeGhost
            color: Qt.rgba(root.th.glass.r + 0.03, root.th.glass.g + 0.03, root.th.glass.b + 0.04, root.ga(0.9))
            border.width: 1.5; border.color: root.th.accent
            Behavior on scale { NumberAnimation { duration: root.dur(120); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
            property var entry: { DesktopEntries.applications.values; return root.dragWin ? DesktopEntries.heuristicLookup(root.dragWin.cls) : null }
            Image {
                anchors.centerIn: parent; width: 24; height: 24; sourceSize: Qt.size(48, 48)
                source: ghost.entry && ghost.entry.icon ? Quickshell.iconPath(ghost.entry.icon, true) : ""
                visible: source !== ""
            }
            Text {
                anchors.centerIn: parent; visible: !ghost.entry || !ghost.entry.icon
                text: root.dragWin ? String(root.dragWin.cls || "?").slice(0, 1).toUpperCase() : ""
                color: root.th.text; font.family: root.th.font; font.pixelSize: 16; textFormat: Text.PlainText
            }
        }


        // ------------------------------------------------------------ settings card
        // Click outside the card closes only the card; while it is open the switcher underneath ignores input.
        MouseArea {
            anchors.fill: parent
            enabled: root.settingsOpen
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onPressed: function(m) { if (root.onBarAnchor(m.x, m.y)) root.closeBloom(); else root.closeSettings() }
        }
        Rectangle {
            id: card
            readonly property real w: cardRows.width + root.th.cardPad * 2
            readonly property real h: cardRows.height + root.th.cardPad * 2
            // origin: the Settings item. bloom = the petal's outer edge midpoint, card sits just beyond it along the
            // petal's axis; vertical = the slot's centre-facing side, card beside the column.
            readonly property point org: {
                const g = root.landingPoint(root.settingsIndex)
                return Qt.point(g.x, g.y)
            }
            readonly property var sp: root.lay[root.settingsIndex]
            // placement (Geometry.js cardPlace / ColumnGeometry.js cardPlace): bloom = adjacent to the ring (cardGap beyond
            // its outer edge incl. hover growth) at the on-screen angle nearest the gear petal; vertical = beside the column
            readonly property var place: root.vert
                ? CG.cardPlace(root.colLay, root.settingsIndex, w, h, root.th.cardGap, root.usable, root.th.cardMargin)
                : G.cardPlace(root.hx + root.driftX, root.hy + root.driftY, (sp ? sp.roH : root.th.outerR * root.ringK + root.th.hoverGrow), sp ? sp.mid : -Math.PI / 2,
                              w, h, root.th.cardGap, root.usable, root.th.cardMargin)
            x: place.x
            y: place.y
            Behavior on x { enabled: root.settingsK > 0.02; NumberAnimation { duration: root.dur(220); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
            Behavior on y { enabled: root.settingsK > 0.02; NumberAnimation { duration: root.dur(220); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
            width: w; height: h; radius: root.th.cardRadius
            visible: root.settingsK > 0.004
            opacity: root.settingsK
            color: Qt.rgba(root.th.glass.r + 0.02, root.th.glass.g + 0.02, root.th.glass.b + 0.03, root.ga(root.th.cardAlpha))
            border.width: 1; border.color: root.th.line(0.20)
            transform: Scale {
                origin.x: card.org.x - card.x; origin.y: card.org.y - card.y
                xScale: root.th.cardScale0 + (1 - root.th.cardScale0) * root.settingsK
                yScale: xScale
            }
            SoftShadow { radius: root.th.cardRadius }
            // swallow clicks on the card background
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton }
            TextMetrics { id: labelMetrics; text: "Gesture"; font.family: root.th.font; font.pixelSize: root.th.cardLabelPx; font.weight: Font.Medium }
            Column {
                id: cardRows
                x: root.th.cardPad; y: root.th.cardPad
                spacing: root.th.cardRowGap
                // One card, two captioned sections: Look (Layout, Theme, Pinned) and Trigger (Gesture, Mouse, setup / duplicate warning).
                // The Hints option is IPC only (`hints on|off`). One row per setting. kind: head = section caption, seg = segmented control (same delegate for all), setup = full-width "add the include line"
                // text + Copy button (shown until bloom-triggers.lua is included), caption = one full-width hint line.
                // Gesture needs a touchpad. Gesture/Mouse rows show the current state even before the include (dimmed, locked).
                Repeater {
                    model: {
                        const rows = [
                            { key: "layout", kind: "seg", label: "Layout", opts: [{ name: "bloom", label: "Bloom" }, { name: "vertical", label: "Vertical" }] },
                            { key: "theme", kind: "seg", label: "Theme", opts: [{ name: "neutral", label: "Neutral" }, { name: "omarchy", label: "Omarchy" }] },
                            { key: "pinned", kind: "seg", label: "Pinned", opts: [{ name: "auto", label: "Auto" }, { name: "3", label: "3" }, { name: "5", label: "5" }, { name: "10", label: "10" }] },
                            { key: "trigger", kind: "head", label: "Trigger" }
                        ]
                        rows.unshift({ key: "look", kind: "head", label: "Look" })
                        if (root.detectedTouchpad === true) rows.push({ key: "gesture", kind: "seg", label: "Gesture", opts: TR.gestures })
                        rows.push({ key: "mouse", kind: "seg", label: "Mouse", opts: TR.mice })
                        if (root.triggerState === "fresh") rows.push({ key: "setup", kind: "setup", label: "", text: "Add one line to bindings.lua" })
                        else if (root.triggerIncluded && root.triggerManual) rows.push({ key: "caption", kind: "caption", label: "", text: "Bloom trigger also defined in bindings.lua" })
                        return rows
                    }
                    delegate: Row {
                        id: setRow
                        required property var modelData
                        readonly property string cur: modelData.key === "layout" ? root.layoutMode : modelData.key === "theme" ? root.themeMode : modelData.key === "pinned" ? String(root.pinnedSetting)
                            : modelData.key === "gesture" ? root.gestureShown : modelData.key === "mouse" ? root.mouseShown : ""
                        readonly property bool seg: modelData.kind === "seg"
                        readonly property real totalW: root.th.segW * 2    // segments share 148 px inside the 152 px control (2 px inset each side)
                        readonly property real weightSum: seg ? modelData.opts.reduce((a, o) => a + (o.w || 1), 0) : 1
                        function segX(i) { let a = 0; for (let k = 0; k < i; k++) a += (modelData.opts[k].w || 1); return a / weightSum * totalW }
                        function segWd(i) { return (modelData.opts[i].w || 1) / weightSum * totalW }
                        readonly property int curIdx: seg ? Math.max(0, modelData.opts.findIndex(o => o.name === cur)) : 0
                        readonly property bool full: modelData.kind === "caption" || modelData.kind === "setup"
                        readonly property bool head: modelData.kind === "head"
                        height: head ? root.th.cardHeadH + (modelData.key === "trigger" ? root.th.cardSectionGap : 0) : root.th.cardRow
                        spacing: 14
                        Text {
                            visible: setRow.head
                            x: 2; y: setRow.height - height
                            text: setRow.modelData.label; textFormat: Text.PlainText
                            color: root.th.text; opacity: 0.5 + 0.14 * root.th.lk
                            font.family: root.th.font; font.pixelSize: root.th.cardHeadPx; font.weight: Font.DemiBold
                            font.capitalization: Font.AllUppercase; font.letterSpacing: 0.9
                        }
                        Text {
                            visible: !setRow.full && !setRow.head
                            anchors.verticalCenter: parent.verticalCenter
                            width: labelMetrics.width
                            text: setRow.modelData.label; textFormat: Text.PlainText
                            color: root.th.text; opacity: 0.85
                            font.family: root.th.font; font.pixelSize: root.th.cardLabelPx; font.weight: Font.Medium
                        }
                        Item {
                            visible: !setRow.head
                            anchors.verticalCenter: parent.verticalCenter
                            width: setRow.full ? root.th.segW * 2 + 4 + labelMetrics.width + 14 : root.th.segW * 2 + 4; height: setRow.full ? root.th.cardRow : 24
                            Rectangle { visible: setRow.seg; anchors.fill: parent; radius: 8; color: Qt.rgba(0, 0, 0, root.th.troughAlpha) }
                            Rectangle {
                                visible: setRow.seg
                                y: 2; height: parent.height - 4; width: setRow.seg ? setRow.segWd(setRow.curIdx) : 0; radius: 6
                                x: 2 + (setRow.seg ? setRow.segX(setRow.curIdx) : 0)
                                color: Qt.rgba(1, 1, 1, root.th.pillAlpha)
                                Behavior on x { NumberAnimation { duration: root.dur(root.th.segMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                                Behavior on width { NumberAnimation { duration: root.dur(root.th.segMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
                            }
                            Repeater {
                                model: setRow.seg ? setRow.modelData.opts : []
                                delegate: Item {
                                    id: segItem
                                    required property int index
                                    required property var modelData
                                    // a mouse combo bound to something that is not Bloom: dimmed, unclickable, reads "In use" on hover.
                                    // locked: the include line is not installed yet, so the rows only show the current state.
                                    readonly property bool taken: setRow.modelData.key === "mouse" && root.mouseInUse(modelData.name)
                                    readonly property bool locked: (setRow.modelData.key === "mouse" || setRow.modelData.key === "gesture") && !root.triggerIncluded
                                    x: 2 + setRow.segX(index); width: setRow.segWd(index); height: parent.height
                                    readonly property bool on: setRow.cur === modelData.name
                                    Text {
                                        anchors.centerIn: parent
                                        width: parent.width - 2; horizontalAlignment: Text.AlignHCenter
                                        text: segItem.taken && segMouse.containsMouse ? "In use" : segItem.modelData.label; textFormat: Text.PlainText
                                        color: root.th.text; opacity: (segItem.taken ? 0.28 : parent.on ? 1 : (segMouse.containsMouse ? 0.85 + 0.1 * root.th.lk : 0.6 + 0.16 * root.th.lk)) * (segItem.locked ? 0.55 : 1)
                                        font.family: root.th.font; font.pixelSize: root.th.segPx; font.weight: Font.Medium
                                        Behavior on opacity { NumberAnimation { duration: root.dur(120) } }
                                    }
                                    MouseArea {
                                        id: segMouse
                                        anchors.fill: parent; hoverEnabled: true
                                        enabled: !segItem.taken
                                        onClicked: {
                                            const k = setRow.modelData.key, n = segItem.modelData.name
                                            if (segItem.locked) { root.toast("Add the line to bindings.lua first"); return }
                                            if (k === "layout") root.setLayout(n); else if (k === "theme") root.setTheme(n); else if (k === "pinned") root.setPinned(n)
                                            else if (k === "gesture") { const e = root.setGesture(n); if (e) root.toast(e.charAt(0).toUpperCase() + e.slice(1)) }
                                            else if (k === "mouse") { const e = root.setMouse(n); if (e) root.toast(e.charAt(0).toUpperCase() + e.slice(1)) }
                                        }
                                    }
                                }
                            }
                            // setup status / caption: plain text across the row
                            Text {
                                visible: !setRow.seg
                                x: 6
                                width: parent.width - (setRow.modelData.kind === "setup" ? setBtn.width + 14 : 10); height: parent.height
                                verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight
                                wrapMode: Text.NoWrap
                                fontSizeMode: Text.HorizontalFit; minimumPixelSize: 9
                                text: setRow.modelData.text || ""; textFormat: Text.PlainText
                                color: setRow.modelData.kind === "setup" ? root.th.accent : root.th.text
                                opacity: setRow.modelData.kind === "setup" ? 1 : 0.65
                                font.family: root.th.font; font.pixelSize: root.th.segPx; font.weight: Font.Medium
                            }
                            Item {
                                id: setBtn
                                visible: setRow.modelData.kind === "setup"
                                anchors.right: parent.right; width: 48; height: 24; y: 2
                                Rectangle { anchors.fill: parent; radius: 8; color: Qt.rgba(0, 0, 0, root.th.troughAlpha) }
                                Rectangle {
                                    x: 2; y: 2; width: parent.width - 4; height: parent.height - 4; radius: 6
                                    color: Qt.rgba(1, 1, 1, setMouse.pressed ? root.th.pillAlpha * 1.6 : setMouse.containsMouse ? root.th.pillAlpha * 1.25 : root.th.pillAlpha)
                                    Behavior on color { ColorAnimation { duration: root.dur(120) } }
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: "Copy"; textFormat: Text.PlainText
                                    color: root.th.text; opacity: setMouse.containsMouse ? 1 : 0.85
                                    font.family: root.th.font; font.pixelSize: root.th.segPx; font.weight: Font.Medium
                                }
                                MouseArea { id: setMouse; anchors.fill: parent; hoverEnabled: true; enabled: setBtn.visible; onClicked: root.copyInclude() }
                            }
                        }
                    }
                }
            }
            Behavior on height { NumberAnimation { duration: root.dur(160); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
        }
    }
    // ------------------------------------------------------------------ toast
    // Its own layer window (not Bloom's panel): it outlives Bloom closing, and it takes no input at all (empty mask), so clicks
    // anywhere go to the desktop.
    PanelWindow {
        id: toastWin
        visible: root.toastShown || toastPill.opacity > 0.01
        screen: root.toastScreen
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "bloom"

        Rectangle {
            id: toastPill
            readonly property bool anchored: root.everOpened && root.toastScreen === root.targetScreen
            readonly property real wantY: !anchored ? root.usable.y1 - 90 - height
                : root.vert ? (root.colLay.y + root.colLay.height + 14 + height <= root.usable.y1 - 12 ? root.colLay.y + root.colLay.height + 14 : root.colLay.y - 14 - height)
                : (root.hy < root.usable.y1 - 260 ? root.hy + 230 : root.hy - 230 - height)
            x: Math.max(root.usable.x0 + 12, Math.min(root.usable.x1 - width - 12, (anchored ? root.vigX : (root.usable.x0 + root.usable.x1) / 2) - width / 2))
            y: Math.max(root.usable.y0 + 12, Math.min(root.usable.y1 - height - 12, wantY)) + (root.toastShown ? 0 : 8)
            width: toastLabel.implicitWidth + 28; height: 30; radius: 15
            color: Qt.rgba(root.th.glass.r, root.th.glass.g, root.th.glass.b, root.ga(0.82))
            border.width: 1; border.color: Qt.rgba(root.th.accent.r, root.th.accent.g, root.th.accent.b, 0.8)
            opacity: root.toastShown ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: root.dur(140) } }
            Behavior on y { NumberAnimation { duration: root.dur(160); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
            SoftShadow { radius: toastPill.radius }
            Text {
                id: toastLabel
                anchors.centerIn: parent
                text: root.toastText; textFormat: Text.PlainText
                color: root.th.text; font.family: root.th.font; font.pixelSize: root.th.labelPx + 1
            }
        }
    }
}
