// The bloom (radial) layout: the drop shadow of the ring, the petals (wedge glass, rim catch, tick, numbers and pips),
// the recessed well (Well.qml) and the context text. Hit-testing and geometry live in Geometry.js; state in Service.qml.
import QtQuick
import "."
import QtQuick.Shapes
import "Geometry.js" as G
import "ColumnGeometry.js" as CG

Item {
    required property var svc
    id: bloom
    x: svc.hx + svc.driftX
    y: svc.hy + svc.driftY
    visible: svc.vK < 0.999
    readonly property real hubProg: svc.phaseReduced ? 1 : svc.unfoldEase(Math.min(1, svc.clock / svc.th.petalMs))

    // soft shadow of the ring's outer silhouette: one cached disc at the settled outer radius, scaled and faded with the unfold
    // (the same eased progress as the petals' outer edge, hub radius -> settled radius), so it grows with the ring instead of popping in
    Item {
        readonly property real rr: svc.lay.length > 0 ? svc.lay[0].ro : svc.th.outerR
        readonly property real k: svc.phaseReduced ? 1 : Math.min(1.1, svc.unfoldEase(Math.min(1, svc.clock / Math.max(1, svc.clockTotal))))
        x: -rr; y: -rr; width: rr * 2; height: rr * 2
        scale: (svc.th.hubR + (rr - svc.th.hubR) * k) / rr
        opacity: (svc.phaseReduced ? Math.max(0, Math.min(1, svc.clock / Math.max(1, svc.clockTotal))) : Math.max(0, Math.min(1, k))) * (1 - svc.vK)
        visible: svc.look.shadow.enabled && opacity > 0.01
        SoftShadow { svc: bloom.svc; radius: parent.rr }
    }

    // petals
    Repeater {
        model: svc.count
        delegate: Item {
            id: pet
            required property int index
            readonly property var g: svc.lay[index] || ({ a0: 0, a1: 0.1, mid: 0, ri: 40, ro: 92, roH: 98 })
            readonly property bool settings: index === svc.frozen.length   // the last petal opens the settings card
            readonly property int wid: settings ? -1 : svc.frozen[index]
            readonly property int nwin: settings ? 0 : svc.winCount(wid)
            readonly property bool isCurrent: !settings && wid === svc.currentWs
            readonly property real prog: svc.petalProg(index, svc.clock)
            // the Settings petal stays in its hovered state (grown, rim catch) while its card is open
            readonly property bool isHover: svc.hovered === index || (settings && svc.settingsOpen)
            property real hov: isHover ? 1 : 0
            property real cur: isCurrent ? 1 : 0
            property real occ: (settings || nwin > 0) ? 1 : 0
            property real emp: (!settings && !isCurrent && nwin === 0) ? 1 : 0
            property real press: svc.pressedIdx === index ? 1 : 0
            property real drop: (!settings && svc.dragging && isHover && wid !== svc.dragSrcWs) ? 1 : 0
            property real pul: svc.pulse === index ? 1 : 0
            property real rim: isHover ? 1 : 0
            Behavior on hov { NumberAnimation { duration: svc.hdur(svc.th.hoverMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            Behavior on rim { NumberAnimation { duration: svc.hdur(pet.isHover ? svc.th.rimCatchInMs : svc.th.rimCatchOutMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            Behavior on cur { NumberAnimation { duration: svc.dur(svc.th.hoverMs * 2); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            Behavior on occ { NumberAnimation { duration: svc.dur(svc.th.hoverMs * 2) } }
            Behavior on emp { NumberAnimation { duration: svc.dur(svc.th.colEmptyMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            Behavior on press { NumberAnimation { duration: svc.hdur(svc.th.pressMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            Behavior on drop { NumberAnimation { duration: svc.hdur(svc.th.hoverMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            Behavior on pul { NumberAnimation { duration: svc.dur(svc.th.pulseMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            readonly property real p: Math.min(prog, 1.1)
            readonly property real rIn: svc.th.hubR * 0.9 + (g.ri + press * 1.5 - svc.th.hubR * 0.9) * p
            readonly property real rOut: svc.th.hubR + (g.ro + svc.th.hoverGrow * hov + pul * 4 - press * 3 - svc.th.hubR) * p
            readonly property real half: svc.th.gap / 2
            readonly property real s0: rIn / Math.max(rOut, 1)   // inner radius as a fraction of the outer (depth-light gradient)
            readonly property string d: G.petalPath(svc.th.boundary, svc.th.boundary, rIn, rOut, g.a0, g.a1, svc.th.gap, svc.th.corner)
            // the full wedge (no gap) minus the petal = the petal's half of the seam on each side
            // the seam stops at the neighbours' resting outer edge (rSeam), so a hovered / pulsing petal grows past it without a dark stub
            readonly property real rSeam: Math.min(rOut, svc.th.hubR + (g.ro - svc.th.hubR) * p)
            readonly property string dSeam: G.petalPath(svc.th.boundary, svc.th.boundary, rIn, rSeam, g.a0, g.a1, svc.th.gap, svc.th.corner)
            readonly property string seam: dSeam === "" ? "" : G.seamPath(svc.th.boundary, svc.th.boundary, rIn - svc.th.seamBleed, rSeam + svc.th.seamBleed, g.a0, g.a1, svc.th.corner + half) + " " + dSeam
            readonly property string edge: G.arcPath(svc.th.boundary, svc.th.boundary, rOut - 0.6, g.a0 + (half + svc.th.corner + 1) / rOut, g.a1 - (half + svc.th.corner + 1) / rOut)
            // rim catch: lit band just inside the outer edge, clamped to the petal's straight span
            readonly property real rimMargin: (half + svc.th.corner + 1) / Math.max(rOut, 1)
            readonly property real rimLo: g.a0 + rimMargin
            readonly property real rimHi: Math.max(rimLo + 0.002, g.a1 - rimMargin)
            readonly property real rimC: G.clamp(svc.aimAngle, rimLo, rimHi)
            readonly property real rimSpan: Math.max(0.002, rimHi - rimLo)
            readonly property real rimS: Math.max(0.002, svc.th.rimCatchSpread * (g.a1 - g.a0))
            readonly property real rimStart: -rimHi * 180 / Math.PI   // Qt conical angle runs counter-clockwise on screen; position 0 sits at the petal's end angle and grows as the angle decreases
            readonly property real rimP: (rimHi - rimC) / (2 * Math.PI)
            readonly property real rimR: rimS / (2 * Math.PI)
            readonly property string rimBand: G.bandPath(svc.th.boundary, svc.th.boundary, rOut - svc.th.rimCatchInset - svc.th.rimCatchWidth, rOut - svc.th.rimCatchInset, rimLo, rimHi)
            readonly property string tickPath: G.arcPath(svc.th.boundary, svc.th.boundary, rOut - svc.th.tickInset, g.mid - svc.th.tickLen / 2 / Math.max(rOut - svc.th.tickInset, 1), g.mid + svc.th.tickLen / 2 / Math.max(rOut - svc.th.tickInset, 1))
            readonly property real fillA: svc.th.glassEmpty + (svc.th.glassOccupied - svc.th.glassEmpty) * occ + (svc.th.glassHover - svc.th.glassOccupied) * hov
            // morph: the petal travels to / from its column slot while shrinking / growing and fading
            readonly property real rmid: (rIn + rOut) / 2
            readonly property real cpx: rmid * Math.cos(g.mid)
            readonly property real cpy: rmid * Math.sin(g.mid)
            readonly property var csl: CG.itemCenter(svc.colLay, index) || ({ x: svc.hx, y: svc.hy })
            x: (csl.x - svc.hx - cpx) * svc.vK
            y: (csl.y - svc.hy - cpy) * svc.vK
            transform: Scale { origin.x: pet.cpx; origin.y: pet.cpy; xScale: svc.th.morphScale + (1 - svc.th.morphScale) * (1 - svc.vK); yScale: xScale }
            opacity: svc.openFade(prog, 1.5) * (1 - svc.vK)

            Shape {
                x: -svc.th.boundary; y: -svc.th.boundary
                width: svc.th.boundary * 2; height: svc.th.boundary * 2
                preferredRendererType: Shape.CurveRenderer
                // glass seam (the hairline gaps between petals), blurred like the glass
                ShapePath {
                    strokeWidth: -1; fillRule: ShapePath.OddEvenFill
                    fillColor: Qt.rgba(0, 0, 0, svc.gs(svc.th.seamAlpha))
                    PathSvg { path: pet.seam }
                }
                // smoked glass body
                ShapePath {
                    strokeWidth: -1
                    fillColor: Qt.rgba(svc.th.glass.r + svc.th.hoverLift * pet.hov - svc.th.emptyShade * pet.emp, svc.th.glass.g + svc.th.hoverLift * 1.1 * pet.hov - svc.th.emptyShade * pet.emp, svc.th.glass.b + svc.th.hoverLift * 1.3 * pet.hov - svc.th.emptyShade * pet.emp, svc.ga(pet.fillA))
                    PathSvg { path: pet.d }
                }
                // accent wash while a window is dragged over this petal
                ShapePath {
                    strokeWidth: -1
                    fillColor: Qt.rgba(svc.th.accent.r, svc.th.accent.g, svc.th.accent.b, (0.34 * pet.drop + 0.20 * pet.pul) * (1 - 0.35 * svc.th.lk))
                    PathSvg { path: pet.d }
                }
                // depth light: shade toward the well (inner edge), light toward the outer edge; smooth quadratic ramps
                ShapePath {
                    strokeWidth: -1
                    fillGradient: RadialGradient {
                        centerX: svc.th.boundary; centerY: svc.th.boundary; focalX: centerX; focalY: centerY
                        centerRadius: Math.max(1, pet.rOut)
                        GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, svc.th.depthShadeInner) }
                        GradientStop { position: pet.s0; color: Qt.rgba(0, 0, 0, svc.th.depthShadeInner) }
                        GradientStop { position: pet.s0 + (1 - pet.s0) * 0.125; color: Qt.rgba(0, 0, 0, svc.th.depthShadeInner * 0.5625) }
                        GradientStop { position: pet.s0 + (1 - pet.s0) * 0.25; color: Qt.rgba(0, 0, 0, svc.th.depthShadeInner * 0.25) }
                        GradientStop { position: pet.s0 + (1 - pet.s0) * 0.375; color: Qt.rgba(0, 0, 0, svc.th.depthShadeInner * 0.0625) }
                        GradientStop { position: pet.s0 + (1 - pet.s0) * 0.5; color: Qt.rgba(0, 0, 0, 0) }
                        GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0) }
                    }
                    PathSvg { path: pet.d }
                }
                ShapePath {
                    strokeWidth: -1
                    fillGradient: RadialGradient {
                        centerX: svc.th.boundary; centerY: svc.th.boundary; focalX: centerX; focalY: centerY
                        centerRadius: Math.max(1, pet.rOut)
                        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0) }
                        GradientStop { position: pet.s0 + (1 - pet.s0) * 0.5; color: Qt.rgba(1, 1, 1, 0) }
                        GradientStop { position: pet.s0 + (1 - pet.s0) * 0.625; color: Qt.rgba(1, 1, 1, svc.th.depthLightTop * (1 - pet.emp) * 0.0625) }
                        GradientStop { position: pet.s0 + (1 - pet.s0) * 0.75; color: Qt.rgba(1, 1, 1, svc.th.depthLightTop * (1 - pet.emp) * 0.25) }
                        GradientStop { position: pet.s0 + (1 - pet.s0) * 0.875; color: Qt.rgba(1, 1, 1, svc.th.depthLightTop * (1 - pet.emp) * 0.5625) }
                        GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, svc.th.depthLightTop * (1 - pet.emp)) }
                    }
                    PathSvg { path: pet.d }
                }
                // accent signature: the current workspace's glass carries a faint accent wash, stronger at the outer edge
                ShapePath {
                    strokeWidth: -1
                    fillGradient: RadialGradient {
                        centerX: svc.th.boundary; centerY: svc.th.boundary; focalX: centerX; focalY: centerY
                        centerRadius: Math.max(1, pet.rOut)
                        GradientStop { position: 0.0; color: Qt.rgba(svc.th.accent.r, svc.th.accent.g, svc.th.accent.b, svc.th.curWashInner * pet.cur) }
                        GradientStop { position: pet.s0; color: Qt.rgba(svc.th.accent.r, svc.th.accent.g, svc.th.accent.b, svc.th.curWashInner * pet.cur) }
                        GradientStop { position: 1.0; color: Qt.rgba(svc.th.accent.r, svc.th.accent.g, svc.th.accent.b, svc.th.curWashOuter * pet.cur) }
                    }
                    PathSvg { path: pet.d }
                }
                // top light
                ShapePath {
                    strokeWidth: -1
                    fillGradient: LinearGradient {
                        x1: 0; y1: svc.th.boundary - 130; x2: 0; y2: svc.th.boundary + 130
                        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, svc.th.topLight.a * (1 - pet.emp)) }
                        GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, 0) }
                    }
                    PathSvg { path: pet.d }
                }
                // light inner highlight on the outer edge
                ShapePath {
                    strokeWidth: 1; strokeColor: svc.th.line(svc.th.edgeLight.a * (1 - 0.5 * pet.emp)); fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathSvg { path: pet.edge }
                }
                // drag target: accent outline
                ShapePath {
                    strokeWidth: 1.6; strokeColor: Qt.rgba(svc.th.accent.r, svc.th.accent.g, svc.th.accent.b, 0.95 * pet.drop); fillColor: "transparent"
                    PathSvg { path: pet.d }
                }
            }

            // hover rim catch (own Shape: conical gradients need the generic renderer)
            Shape {
                x: -svc.th.boundary; y: -svc.th.boundary
                width: svc.th.boundary * 2; height: svc.th.boundary * 2
                preferredRendererType: Shape.GeometryRenderer
                antialiasing: true
                layer.enabled: true; layer.samples: 4; layer.smooth: true
                // hover rim catch: white light on the outer edge, brightest at the pointer angle
                ShapePath {
                    strokeWidth: -1
                    fillGradient: ConicalGradient {
                        centerX: svc.th.boundary; centerY: svc.th.boundary
                        angle: pet.rimStart
                        GradientStop { position: Math.max(0, pet.rimP - pet.rimR);        color: svc.th.rim(0) }
                        GradientStop { position: Math.max(0, pet.rimP - pet.rimR * 0.75); color: svc.th.rim(svc.th.rimCatchAlpha * pet.rim * 0.04) }
                        GradientStop { position: Math.max(0, pet.rimP - pet.rimR * 0.5);  color: svc.th.rim(svc.th.rimCatchAlpha * pet.rim * 0.25) }
                        GradientStop { position: Math.max(0, pet.rimP - pet.rimR * 0.25); color: svc.th.rim(svc.th.rimCatchAlpha * pet.rim * 0.65) }
                        GradientStop { position: pet.rimP;                                color: svc.th.rim(svc.th.rimCatchAlpha * pet.rim) }
                        GradientStop { position: Math.min(1, pet.rimP + pet.rimR * 0.25); color: svc.th.rim(svc.th.rimCatchAlpha * pet.rim * 0.65) }
                        GradientStop { position: Math.min(1, pet.rimP + pet.rimR * 0.5);  color: svc.th.rim(svc.th.rimCatchAlpha * pet.rim * 0.25) }
                        GradientStop { position: Math.min(1, pet.rimP + pet.rimR * 0.75); color: svc.th.rim(svc.th.rimCatchAlpha * pet.rim * 0.04) }
                        GradientStop { position: Math.min(1, pet.rimP + pet.rimR);        color: svc.th.rim(0) }
                    }
                    PathSvg { path: pet.rimBand }
                }
            }

            // current workspace tick, above the rim catch
            Shape {
                x: -svc.th.boundary; y: -svc.th.boundary
                width: svc.th.boundary * 2; height: svc.th.boundary * 2
                preferredRendererType: Shape.CurveRenderer
                // current workspace: accent tick, drawn above the rim catch
                ShapePath {
                    strokeWidth: svc.th.tickWidth; strokeColor: Qt.rgba(svc.th.accent.r, svc.th.accent.g, svc.th.accent.b, svc.th.tickAlpha * pet.cur)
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
                    text: pet.settings ? (svc.glyphOk ? svc.th.glyphGear : "\u2699\ufe0e") : String(pet.wid)
                    color: svc.th.shadeT(0.5); font.family: pet.settings ? svc.th.iconFont : svc.th.font; font.pixelSize: pet.settings ? svc.gearPx(svc.th.settingsGlyphPx) : svc.th.numberPx; font.weight: Font.Medium
                    font.features: ({ "tnum": 1 }); textFormat: Text.PlainText
                }
                Text {
                    anchors.centerIn: parent
                    text: pet.settings ? (svc.glyphOk ? svc.th.glyphGear : "\u2699\ufe0e") : String(pet.wid)
                    color: svc.th.text; opacity: pet.settings ? 0.85 + 0.15 * pet.hov : 1 - (1 - svc.th.colEmptyAlpha) * pet.emp * (1 - pet.hov)
                    font.family: pet.settings ? svc.th.iconFont : svc.th.font; font.pixelSize: pet.settings ? svc.gearPx(svc.th.settingsGlyphPx) : svc.th.numberPx; font.weight: Font.Medium
                    font.features: ({ "tnum": 1 }); textFormat: Text.PlainText
                }
                // occupancy pips
                Row {
                    visible: !pet.settings && pet.nwin > 0
                    x: -width / 2
                    y: svc.th.numberPx / 2 + 3
                    spacing: svc.th.pipGap
                    Repeater {
                        model: Math.min(pet.nwin, svc.th.pipMax)
                        delegate: Rectangle { width: svc.th.pipSize; height: svc.th.pipSize; radius: svc.th.pipSize / 2; color: svc.th.text; opacity: svc.th.pipAlpha }
                    }
                }
            }
        }
    }

    Well { svc: bloom.svc; hubProg: bloom.hubProg }

    // living well text: drag verbs + first-run hints (see svc.ctx); centred, crossfaded
    CtxLabel { svc: bloom.svc;
        x: 0; y: 0
        maxW: svc.th.wellTextMaxW
        primary: svc.vert ? "" : svc.ctx.p
        secondary: svc.vert ? "" : svc.ctx.s
        strong: !svc.vert && !!svc.ctx.strong
        hint: !svc.vert && svc.ctx.kind === "hint"
        opacity: svc.openFade(bloom.hubProg, 1) * (1 - svc.vK)
    }
}
