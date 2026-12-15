// The vertical and horizontal layouts: a workspace column or row (slot cells with hairline gaps, Omarchy-style layout badge, Settings gear)
// and its caption pill. Named WorkspaceColumn, not Column: a Column.qml here would shadow QtQuick.Column in the Settings card.
// Comments describe the column. A row (svc.horiz) is the same with the axes swapped: slots run left to right, the centre-facing side is
// the bottom or the top. `lw` = that side is the left (column) / the top (row).
import QtQuick
import "."
import "ColumnGeometry.js" as CG

Item {
    required property var svc
    id: column
    visible: svc.vK > 0.001
    x: svc.driftX; y: svc.driftY
    Repeater {
        model: svc.look.shadow.enabled && (svc.vK > 0.001 || svc.vert) ? svc.colGroups : []
        // Each group's shadow is one cached layer (SoftShadow) at its settled silhouette, scaled along the column about its
        // centre and faded with the same eased unfold progress as the ring's shadow, so it grows and fades with the column
        // instead of popping in at the end (transform + opacity only, nothing re-rendered per frame).
        delegate: Item {
            id: gsh
            required property var modelData
            readonly property real k: svc.phaseReduced ? 1 : Math.min(1.1, svc.unfoldEase(Math.min(1, svc.clock / Math.max(1, svc.clockTotal))))
            x: modelData.x; y: modelData.y; width: modelData.w; height: modelData.h
            readonly property real grow: Math.max(0.001, Math.min(1, k))
            opacity: (svc.phaseReduced ? Math.max(0, Math.min(1, svc.clock / Math.max(1, svc.clockTotal))) : Math.max(0, Math.min(1, k))) * svc.vK
            transform: Scale { origin.x: svc.colLay.x + svc.colLay.width / 2 - gsh.x; origin.y: svc.colLay.y + svc.colLay.height / 2 - gsh.y; xScale: svc.horiz ? gsh.grow : 1; yScale: svc.horiz ? 1 : gsh.grow }
            SoftShadow { svc: column.svc; radius: svc.th.colRadius }
        }
    }
    Repeater {
        model: svc.vK > 0.001 || svc.vert ? svc.itemCount : 0
        delegate: Item {
            id: sl
            required property int index
            readonly property bool special: index === svc.frozen.length   // the last slot opens the settings card
            readonly property int wid: special ? -1 : svc.frozen[index]
            readonly property int nwin: special ? 0 : svc.winCount(wid)
            readonly property bool isCurrent: !special && wid === svc.currentWs
            readonly property real prog: svc.petalProg(index, svc.clock)
            readonly property bool isHover: svc.hovered === index || (special && svc.settingsOpen)
            property real hov: isHover ? 1 : 0
            property real cur: isCurrent ? 1 : 0
            property real occ: (special || nwin > 0) ? 1 : 0
            property real emp: (!special && !isCurrent && nwin === 0) ? 1 : 0
            property real press: svc.pressedIdx === index ? 1 : 0
            property real drop: (!special && svc.dragging && isHover && wid !== svc.dragSrcWs) ? 1 : 0
            property real pul: svc.pulse === index ? 1 : 0
            property real rim: isHover ? 1 : 0
            Behavior on hov { NumberAnimation { duration: svc.hdur(svc.th.hoverMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            Behavior on rim { NumberAnimation { duration: svc.hdur(sl.isHover ? svc.th.rimCatchInMs : svc.th.rimCatchOutMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            Behavior on cur { NumberAnimation { duration: svc.dur(svc.th.hoverMs * 2); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            Behavior on occ { NumberAnimation { duration: svc.dur(svc.th.hoverMs * 2) } }
            Behavior on emp { NumberAnimation { duration: svc.dur(svc.th.colEmptyMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            Behavior on press { NumberAnimation { duration: svc.hdur(svc.th.colPressMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            Behavior on drop { NumberAnimation { duration: svc.hdur(svc.th.hoverMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            Behavior on pul { NumberAnimation { duration: svc.dur(svc.th.pulseMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            readonly property var rc: CG.slotRect(svc.colLay, index, svc.th)
            readonly property bool hz: svc.horiz
            readonly property real centerX: svc.colLay.x + svc.colLay.width / 2
            readonly property real centerY: svc.colLay.y + svc.colLay.height / 2
            readonly property real p: Math.min(prog, 1.1)
            readonly property bool lw: svc.colLay.direction < 0
            readonly property real widen: svc.th.hoverGrow * hov
            readonly property real rTop: rc.topInner ? svc.th.colInnerRadius : svc.th.colRadius
            readonly property real rBot: rc.botInner ? svc.th.colInnerRadius : svc.th.colRadius
            readonly property real rTR: hz ? rBot : rTop
            readonly property real rBL: hz ? rTop : rBot
            readonly property real fillA: svc.th.glassEmpty + (svc.th.glassOccupied - svc.th.glassEmpty) * occ + (svc.th.glassHover - svc.th.glassOccupied) * hov
            // morph: the slot travels to / from the bloom petal that holds the same workspace (Settings: the Settings petal)
            readonly property var pl: svc.lay[index]
            readonly property real pmid: pl ? (pl.ri + pl.ro) / 2 : 0
            readonly property real mpx: pl ? svc.hx + pmid * Math.cos(pl.mid) : svc.hx
            readonly property real mpy: pl ? svc.hy + pmid * Math.sin(pl.mid) : svc.hy
            readonly property real mdx: (mpx - (rc.x + rc.w / 2)) * (1 - svc.vK)
            readonly property real mdy: (mpy - (rc.y + rc.h / 2)) * (1 - svc.vK)
            x: (hz ? centerX - rc.w / 2 + (rc.x + rc.w / 2 - centerX) * p : rc.x - (lw ? widen : 0)) + mdx; width: rc.w + (hz ? 0 : widen)
            y: (hz ? rc.y - (lw ? widen : 0) : centerY - rc.h / 2 + (rc.y + rc.h / 2 - centerY) * p) + mdy; height: rc.h + (hz ? widen : 0)
            Behavior on x { enabled: svc.turning; NumberAnimation { duration: svc.dur(svc.th.morphMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            Behavior on y { enabled: svc.turning; NumberAnimation { duration: svc.dur(svc.th.morphMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            transform: Scale { origin.x: sl.width / 2; origin.y: sl.height / 2; xScale: svc.th.morphScale + (1 - svc.th.morphScale) * svc.vK; yScale: xScale }
            opacity: svc.openFade(prog, 1.5) * svc.vK
            z: hov > 0.01 ? 2 : 0

            // glass seam in the hairline gap above this slot (same near-black as the bloom's seams)
            Rectangle {
                visible: sl.rc.topInner
                x: sl.hz ? -svc.th.slotHair : 0; width: sl.hz ? svc.th.slotHair : sl.width
                y: sl.hz ? 0 : -svc.th.slotHair; height: sl.hz ? sl.height : svc.th.slotHair
                color: Qt.rgba(0, 0, 0, svc.gs(svc.th.seamAlpha))
            }
            // a hovered slot is wider than its lower neighbour: seam under its widened strip as well
            Rectangle {
                visible: sl.rc.botInner && sl.hov > 0.01
                x: sl.hz ? sl.width : sl.lw ? 0 : sl.rc.w; width: sl.hz ? svc.th.slotHair : sl.widen
                y: !sl.hz ? sl.height : sl.lw ? 0 : sl.rc.h; height: sl.hz ? sl.widen : svc.th.slotHair
                color: Qt.rgba(0, 0, 0, svc.gs(svc.th.seamAlpha))
            }
            // smoked glass body
            Rectangle {
                anchors.fill: parent
                topLeftRadius: sl.rTop; topRightRadius: sl.rTR; bottomLeftRadius: sl.rBL; bottomRightRadius: sl.rBot
                color: Qt.rgba(svc.th.glass.r + svc.th.hoverLift * sl.hov - svc.th.emptyShade * sl.emp, svc.th.glass.g + svc.th.hoverLift * 1.1 * sl.hov - svc.th.emptyShade * sl.emp, svc.th.glass.b + svc.th.hoverLift * 1.3 * sl.hov - svc.th.emptyShade * sl.emp, svc.ga(sl.fillA))
            }
            // accent wash while a window is dragged over this slot
            Rectangle {
                anchors.fill: parent
                topLeftRadius: sl.rTop; topRightRadius: sl.rTR; bottomLeftRadius: sl.rBL; bottomRightRadius: sl.rBot
                color: Qt.rgba(svc.th.accent.r, svc.th.accent.g, svc.th.accent.b, (0.34 * sl.drop + 0.20 * sl.pul) * (1 - 0.35 * svc.th.lk))
            }
            // depth light: horizontal ramps across the slot; dark on the screen side, light on the centre-facing side
            Rectangle {
                anchors.fill: parent
                topLeftRadius: sl.rTop; topRightRadius: sl.rTR; bottomLeftRadius: sl.rBL; bottomRightRadius: sl.rBot
                gradient: Gradient {
                    orientation: sl.hz ? Gradient.Vertical : Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, svc.th.depthShadeInner * (sl.lw ? 0 : 1)) }
                    GradientStop { position: 0.125; color: Qt.rgba(0, 0, 0, svc.th.depthShadeInner * (sl.lw ? 0 : 0.5625)) }
                    GradientStop { position: 0.25; color: Qt.rgba(0, 0, 0, svc.th.depthShadeInner * (sl.lw ? 0 : 0.25)) }
                    GradientStop { position: 0.375; color: Qt.rgba(0, 0, 0, svc.th.depthShadeInner * (sl.lw ? 0 : 0.0625)) }
                    GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, 0) }
                    GradientStop { position: 0.625; color: Qt.rgba(0, 0, 0, svc.th.depthShadeInner * (sl.lw ? 0.0625 : 0)) }
                    GradientStop { position: 0.75; color: Qt.rgba(0, 0, 0, svc.th.depthShadeInner * (sl.lw ? 0.25 : 0)) }
                    GradientStop { position: 0.875; color: Qt.rgba(0, 0, 0, svc.th.depthShadeInner * (sl.lw ? 0.5625 : 0)) }
                    GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, svc.th.depthShadeInner * (sl.lw ? 1 : 0)) }
                }
            }
            Rectangle {
                anchors.fill: parent
                topLeftRadius: sl.rTop; topRightRadius: sl.rTR; bottomLeftRadius: sl.rBL; bottomRightRadius: sl.rBot
                gradient: Gradient {
                    orientation: sl.hz ? Gradient.Vertical : Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, svc.th.depthLightTop * (1 - sl.emp) * (sl.lw ? 1 : 0)) }
                    GradientStop { position: 0.125; color: Qt.rgba(1, 1, 1, svc.th.depthLightTop * (1 - sl.emp) * (sl.lw ? 0.5625 : 0)) }
                    GradientStop { position: 0.25; color: Qt.rgba(1, 1, 1, svc.th.depthLightTop * (1 - sl.emp) * (sl.lw ? 0.25 : 0)) }
                    GradientStop { position: 0.375; color: Qt.rgba(1, 1, 1, svc.th.depthLightTop * (1 - sl.emp) * (sl.lw ? 0.0625 : 0)) }
                    GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0) }
                    GradientStop { position: 0.625; color: Qt.rgba(1, 1, 1, svc.th.depthLightTop * (1 - sl.emp) * (sl.lw ? 0 : 0.0625)) }
                    GradientStop { position: 0.75; color: Qt.rgba(1, 1, 1, svc.th.depthLightTop * (1 - sl.emp) * (sl.lw ? 0 : 0.25)) }
                    GradientStop { position: 0.875; color: Qt.rgba(1, 1, 1, svc.th.depthLightTop * (1 - sl.emp) * (sl.lw ? 0 : 0.5625)) }
                    GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, svc.th.depthLightTop * (1 - sl.emp) * (sl.lw ? 0 : 1)) }
                }
            }
            // accent signature: the current slot's glass carries a faint accent wash, stronger on the centre-facing side
            Rectangle {
                anchors.fill: parent
                topLeftRadius: sl.rTop; topRightRadius: sl.rTR; bottomLeftRadius: sl.rBL; bottomRightRadius: sl.rBot
                gradient: Gradient {
                    orientation: sl.hz ? Gradient.Vertical : Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(svc.th.accent.r, svc.th.accent.g, svc.th.accent.b, (sl.lw ? svc.th.curWashOuter : svc.th.curWashInner) * sl.cur) }
                    GradientStop { position: 1.0; color: Qt.rgba(svc.th.accent.r, svc.th.accent.g, svc.th.accent.b, (sl.lw ? svc.th.curWashInner : svc.th.curWashOuter) * sl.cur) }
                }
            }
            // top light, continuous down the column (same 0.13 -> 0 over ~143 px as the bloom's petals)
            Rectangle {
                id: topLight
                anchors.fill: parent
                topLeftRadius: sl.rTop; topRightRadius: sl.rTR; bottomLeftRadius: sl.rBL; bottomRightRadius: sl.rBot
                readonly property real y0: sl.rc.y - svc.colLay.y
                readonly property real a0: svc.th.topLight.a * (1 - sl.emp) * Math.max(0, 1 - y0 / 143)
                readonly property real a1: svc.th.topLight.a * (1 - sl.emp) * Math.max(0, 1 - (y0 + sl.rc.h) / 143)
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, topLight.a0) }
                    GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, topLight.a1) }
                }
            }
            // drag target: accent outline
            Rectangle {
                anchors.fill: parent; color: "transparent"
                topLeftRadius: sl.rTop; topRightRadius: sl.rTR; bottomLeftRadius: sl.rBL; bottomRightRadius: sl.rBot
                border.width: 1.6; border.color: Qt.rgba(svc.th.accent.r, svc.th.accent.g, svc.th.accent.b, 0.95 * sl.drop)
            }
            // hover rim catch: white light on the centre-facing edge, brightest at the pointer
            Rectangle {
                id: rimBar
                // stays on the slot's straight edge: clear of the rounded corners
                readonly property real lo: Math.max(6, sl.rTop)
                readonly property real hi: Math.max(lo + 0.002, (sl.hz ? sl.width : sl.height) - Math.max(6, sl.rBot))
                readonly property real c: Math.max(lo, Math.min(hi, svc.rimPos - (sl.hz ? svc.driftX + sl.x : svc.driftY + sl.y)))
                readonly property real span: Math.max(0.002, hi - lo)
                readonly property real pp: (c - lo) / span
                readonly property real rr: Math.max(0.002, svc.th.rimCatchSpread * (sl.hz ? sl.width : sl.height)) / span
                readonly property real a: svc.th.rimCatchAlpha * sl.rim
                readonly property real thick: svc.th.rimCatchWidth
                readonly property real edge: sl.lw ? svc.th.rimCatchInset : (sl.hz ? parent.height : parent.width) - svc.th.rimCatchInset - thick
                width: sl.hz ? span : thick; height: sl.hz ? thick : span; radius: thick / 2
                x: sl.hz ? lo : edge; y: sl.hz ? edge : lo
                gradient: Gradient {
                    orientation: sl.hz ? Gradient.Horizontal : Gradient.Vertical
                    GradientStop { position: Math.max(0, rimBar.pp - rimBar.rr);        color: svc.th.rim(0) }
                    GradientStop { position: Math.max(0, rimBar.pp - rimBar.rr * 0.75); color: svc.th.rim(rimBar.a * 0.04) }
                    GradientStop { position: Math.max(0, rimBar.pp - rimBar.rr * 0.5);  color: svc.th.rim(rimBar.a * 0.25) }
                    GradientStop { position: Math.max(0, rimBar.pp - rimBar.rr * 0.25); color: svc.th.rim(rimBar.a * 0.65) }
                    GradientStop { position: rimBar.pp;                                 color: svc.th.rim(rimBar.a) }
                    GradientStop { position: Math.min(1, rimBar.pp + rimBar.rr * 0.25); color: svc.th.rim(rimBar.a * 0.65) }
                    GradientStop { position: Math.min(1, rimBar.pp + rimBar.rr * 0.5);  color: svc.th.rim(rimBar.a * 0.25) }
                    GradientStop { position: Math.min(1, rimBar.pp + rimBar.rr * 0.75); color: svc.th.rim(rimBar.a * 0.04) }
                    GradientStop { position: Math.min(1, rimBar.pp + rimBar.rr);        color: svc.th.rim(0) }
                }
            }
            // current workspace: accent tick on the centre-facing edge (bloom's tick constants, vertical)
            Rectangle {
                readonly property real inset: sl.hz ? svc.th.rowTickInset : svc.th.colTickInset
                readonly property real across: (sl.lw ? inset : (sl.hz ? parent.height : parent.width) - inset) - svc.th.tickWidth / 2
                width: sl.hz ? svc.th.tickLen : svc.th.tickWidth; height: sl.hz ? svc.th.tickWidth : svc.th.tickLen; radius: svc.th.tickWidth / 2
                x: sl.hz ? (parent.width - width) / 2 : across
                y: sl.hz ? across : (parent.height - height) / 2
                color: Qt.rgba(svc.th.accent.r, svc.th.accent.g, svc.th.accent.b, svc.th.tickAlpha * sl.cur)
            }
            // label: digit / gear (Settings). The current workspace marks its layout with Omarchy's glyph: small, in the
            // text colour at colGlyphAlpha, above a slightly smaller number (see colGlyphPx / colPair*), so it reads as a quiet
            // layout badge instead of a solid white block. Without a font that has the glyph: plain number (+ the accent tick).
            Item {
                id: colLabel
                x: !sl.hz && sl.lw ? sl.widen : 0; width: sl.rc.w
                y: sl.hz && sl.lw ? sl.widen : 0; height: sl.rc.h
                scale: 1 - (1 - svc.th.colPress) * sl.press
                opacity: sl.special ? 0.85 + 0.15 * sl.hov : 1 - (1 - svc.th.colEmptyAlpha) * sl.emp * (1 - sl.hov)
                readonly property bool badge: svc.glyphOk && sl.isCurrent && !sl.special
                readonly property bool gear: sl.special
                // number (hidden for the gear slot)
                Text {
                    visible: !colLabel.gear
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: (parent.height - height) / 2 + 1 + (colLabel.badge ? svc.th.colPairNumberDy : 0)
                    text: svc.wsLabel(sl.wid); textFormat: Text.PlainText; color: svc.th.shadeT(0.5)
                    font.family: svc.th.font; font.pixelSize: colLabel.badge ? svc.th.colPairNumberPx : svc.th.colNumberPx; font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                }
                Text {
                    visible: !colLabel.gear
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: (parent.height - height) / 2 + (colLabel.badge ? svc.th.colPairNumberDy : 0)
                    text: svc.wsLabel(sl.wid); textFormat: Text.PlainText; color: svc.th.text
                    font.family: svc.th.font; font.pixelSize: colLabel.badge ? svc.th.colPairNumberPx : svc.th.colNumberPx; font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                }
                // layout glyph badge above the number (current workspace)
                Text {
                    visible: colLabel.badge
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: (parent.height - height) / 2 + svc.th.colBadgeDy
                    text: svc.modeGlyph(svc.activeMode); textFormat: Text.PlainText; color: svc.th.text; opacity: svc.th.colGlyphAlpha
                    font.family: svc.th.iconFont; font.pixelSize: svc.th.colGlyphPx
                }
                // Settings gear
                Text {
                    visible: colLabel.gear
                    anchors.centerIn: parent; anchors.verticalCenterOffset: 1
                    text: svc.glyphOk ? svc.th.glyphGear : "\u2699\ufe0e"; textFormat: Text.PlainText; color: svc.th.shadeT(0.5)
                    font.family: svc.th.iconFont; font.pixelSize: svc.gearPx(svc.th.colGearPx); font.weight: Font.Medium
                }
                Text {
                    visible: colLabel.gear
                    anchors.centerIn: parent
                    text: svc.glyphOk ? svc.th.glyphGear : "\u2699\ufe0e"; textFormat: Text.PlainText; color: svc.th.text
                    font.family: svc.th.iconFont; font.pixelSize: svc.gearPx(svc.th.colGearPx); font.weight: Font.Medium
                }
            }
        }
    }

    // caption pill: the same context text as the bloom's well, in one small glass pill just below the Settings
    // slot (above slot 1 when there is no room); in a row right of it (left of slot 1 when there is no room), clear of the chips.
    // Owned by the column: it follows it, fades in only with text.
    Rectangle {
        id: caption
        readonly property bool has: svc.vert && svc.ctx.kind !== "rest" && (svc.ctx.p !== "" || svc.ctx.s !== "")
        property real capK: has ? 1 : 0
        Behavior on capK { NumberAnimation { duration: svc.fdur(svc.th.wellTextMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
        readonly property real below: svc.colLay.y + svc.colLay.height + svc.th.captionGap
        readonly property real wantY: below + height <= svc.usable.y1 - svc.th.edgeMargin ? below : svc.colLay.y - svc.th.captionGap - height
        width: svc.th.captionW; height: svc.th.captionH; radius: svc.th.captionRadius
        readonly property real after: svc.colLay.x + svc.colLay.width + svc.th.captionGap
        readonly property real wantX: after + width <= svc.usable.x1 - svc.th.edgeMargin ? after : svc.colLay.x - svc.th.captionGap - width
        x: Math.max(svc.usable.x0 + svc.th.edgeMargin, Math.min(svc.usable.x1 - svc.th.edgeMargin - width, svc.horiz ? wantX : svc.colLay.x + svc.colLay.width / 2 - width / 2))
        y: Math.max(svc.usable.y0 + svc.th.edgeMargin, Math.min(svc.usable.y1 - svc.th.edgeMargin - height, svc.horiz ? svc.colLay.y + svc.colLay.height / 2 - height / 2 : wantY))
        color: Qt.rgba(svc.th.glass.r, svc.th.glass.g, svc.th.glass.b, svc.ga(svc.th.glassOccupied))
        opacity: capK * svc.vK * Math.max(0, Math.min(1, svc.clock / Math.max(1, svc.clockTotal)))
        visible: opacity > 0.004
        SoftShadow { svc: column.svc; radius: svc.th.captionRadius }
        CtxLabel { svc: column.svc;
            x: caption.width / 2; y: caption.height / 2
            maxW: caption.width - 14
            primary: caption.has ? svc.ctx.p : ""
            secondary: caption.has ? svc.ctx.s : ""
            strong: caption.has && !!svc.ctx.strong
            hint: caption.has && svc.ctx.kind === "hint"
        }
    }
}
