// Cross-monitor drag: a slim glass strip of a neighbouring monitor's workspaces, flush with the edge of this monitor that
// borders it. It is drawn on this monitor's overlay (the drag stays on this surface), slides in from that edge while the
// pointer is near it (Service.qml updateStrip, geometry in XMon.js) and shows its verb in the well / caption as usual.
// Slot look = the column's slots (glass, depth light, accent tick, dimmed empty); the hovered slot grows toward the centre.
import QtQuick
import "."

Item {
    required property var svc
    id: strip
    anchors.fill: parent
    // svc.xLayout = { x, y, w, h, slots: [{x, y, w, h}], side } in global px; side = where the neighbour is
    readonly property var lay: svc.xLayout
    readonly property bool vert: !lay || lay.side === "left" || lay.side === "right"
    // the side of the strip that faces the screen centre (the opposite of the neighbour's side)
    readonly property string cen: !lay ? "left" : lay.side === "left" ? "right" : lay.side === "right" ? "left" : lay.side === "top" ? "bottom" : "top"
    // open progress: 0 retracted .. 1 open; the strip slides out of its edge (reduced motion: fade only)
    property real k: svc.xIdx >= 0 && lay ? 1 : 0
    Behavior on k { NumberAnimation { duration: svc.fdur(svc.xIdx >= 0 ? svc.th.xInMs : svc.th.xOutMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
    readonly property real thick: lay ? (vert ? lay.w : lay.h) : 0
    readonly property real slide: svc.th.reduced ? 0 : (1 - k) * (thick + 6)
    readonly property real dx: !lay ? 0 : lay.side === "right" ? slide : lay.side === "left" ? -slide : 0
    readonly property real dy: !lay ? 0 : lay.side === "bottom" ? slide : lay.side === "top" ? -slide : 0
    visible: lay !== null && k > 0.004

    Item {
        id: body
        width: strip.width; height: strip.height
        x: strip.dx; y: strip.dy
        opacity: strip.k

        // one soft shadow for the whole strip silhouette (Hyprland's decoration:shadow), like the column's groups
        Item {
            x: strip.lay ? strip.lay.x - strip.svc.originX : 0
            y: strip.lay ? strip.lay.y - strip.svc.originY : 0
            width: strip.lay ? strip.lay.w : 0; height: strip.lay ? strip.lay.h : 0
            SoftShadow { svc: strip.svc; radius: strip.svc.th.colRadius }
        }

        Repeater {
            model: strip.lay ? strip.lay.slots.length : 0
            delegate: Item {
                id: sl
                required property int index
                readonly property var s: strip.lay && strip.lay.slots[index] ? strip.lay.slots[index] : { x: 0, y: 0, w: 0, h: 0 }
                readonly property var info: strip.svc.xInfo[index] || { id: 0, n: 0, cur: false }
                readonly property bool first: index === 0
                readonly property bool last: index === (strip.lay ? strip.lay.slots.length : 1) - 1
                readonly property real rOuter: strip.svc.th.colRadius
                readonly property real rInner: strip.svc.th.colInnerRadius
                property real hov: strip.svc.xHover === index ? 1 : 0
                property real drop: strip.svc.dragging && strip.svc.xHover === index ? 1 : 0
                property real pul: strip.svc.xPulse === index ? 1 : 0
                property real emp: info.n === 0 && !info.cur ? 1 : 0
                Behavior on hov { NumberAnimation { duration: strip.svc.hdur(strip.svc.th.hoverMs); easing.type: Easing.BezierSpline; easing.bezierCurve: strip.svc.th.curve } }
                Behavior on drop { NumberAnimation { duration: strip.svc.hdur(strip.svc.th.hoverMs); easing.type: Easing.BezierSpline; easing.bezierCurve: strip.svc.th.curve } }
                Behavior on pul { NumberAnimation { duration: strip.svc.dur(strip.svc.th.pulseMs); easing.type: Easing.BezierSpline; easing.bezierCurve: strip.svc.th.curve } }
                Behavior on emp { NumberAnimation { duration: strip.svc.dur(strip.svc.th.colEmptyMs); easing.type: Easing.BezierSpline; easing.bezierCurve: strip.svc.th.curve } }
                // the hovered slot grows hoverGrow px toward the screen centre (XMon.hit uses the same growth)
                readonly property real grow: strip.svc.th.hoverGrow * hov
                x: s.x - strip.svc.originX - (strip.lay && strip.lay.side === "right" ? grow : 0)
                y: s.y - strip.svc.originY - (strip.lay && strip.lay.side === "bottom" ? grow : 0)
                width: strip.vert ? s.w + grow : s.w
                height: strip.vert ? s.h : s.h + grow
                // corner radii: the screen-centre side is rounded (outer ends R, seams r), the edge side is square
                readonly property real tl: (strip.cen === "left" || strip.cen === "top") ? (first ? rOuter : rInner) : 0
                readonly property real tr: strip.cen === "right" ? (first ? rOuter : rInner) : strip.cen === "top" ? (last ? rOuter : rInner) : 0
                readonly property real bl: strip.cen === "left" ? (last ? rOuter : rInner) : strip.cen === "bottom" ? (first ? rOuter : rInner) : 0
                readonly property real br: (strip.cen === "right" || strip.cen === "bottom") ? (last ? rOuter : rInner) : 0

                // seam: the hairline between neighbouring slots (same near-black as the column's seams)
                Rectangle {
                    visible: !sl.first && !strip.vert
                    x: 0; y: 0; width: strip.svc.th.slotHair; height: sl.height
                    color: Qt.rgba(0, 0, 0, strip.svc.gs(strip.svc.th.seamAlpha))
                }
                Rectangle {
                    visible: !sl.first && strip.vert
                    x: 0; y: 0; width: sl.width; height: strip.svc.th.slotHair
                    color: Qt.rgba(0, 0, 0, strip.svc.gs(strip.svc.th.seamAlpha))
                }
                // smoked glass body
                Rectangle {
                    anchors.fill: parent
                    topLeftRadius: sl.tl; topRightRadius: sl.tr; bottomLeftRadius: sl.bl; bottomRightRadius: sl.br
                    color: Qt.rgba(strip.svc.th.glass.r + strip.svc.th.hoverLift * sl.hov - strip.svc.th.emptyShade * sl.emp,
                                   strip.svc.th.glass.g + strip.svc.th.hoverLift * 1.1 * sl.hov - strip.svc.th.emptyShade * sl.emp,
                                   strip.svc.th.glass.b + strip.svc.th.hoverLift * 1.3 * sl.hov - strip.svc.th.emptyShade * sl.emp,
                                   strip.svc.ga(strip.svc.th.glassOccupied + (strip.svc.th.glassHover - strip.svc.th.glassOccupied) * sl.hov))
                }
                // depth light: lighter on the screen-centre side, darker on the edge side (the column's rule)
                Rectangle {
                    anchors.fill: parent
                    topLeftRadius: sl.tl; topRightRadius: sl.tr; bottomLeftRadius: sl.bl; bottomRightRadius: sl.br
                    gradient: Gradient {
                        orientation: strip.vert ? Gradient.Horizontal : Gradient.Vertical
                        GradientStop { position: 0.0; color: (strip.cen === "left" || strip.cen === "top") ? Qt.rgba(1, 1, 1, strip.svc.th.depthLightTop * (1 - sl.emp)) : Qt.rgba(0, 0, 0, strip.svc.th.depthShadeInner) }
                        GradientStop { position: 1.0; color: (strip.cen === "left" || strip.cen === "top") ? Qt.rgba(0, 0, 0, strip.svc.th.depthShadeInner) : Qt.rgba(1, 1, 1, strip.svc.th.depthLightTop * (1 - sl.emp)) }
                    }
                }
                // accent wash: the slot a dragged window is over, and the slot that just received it (pulse)
                Rectangle {
                    anchors.fill: parent
                    topLeftRadius: sl.tl; topRightRadius: sl.tr; bottomLeftRadius: sl.bl; bottomRightRadius: sl.br
                    color: Qt.rgba(strip.svc.th.accent.r, strip.svc.th.accent.g, strip.svc.th.accent.b, (0.34 * sl.drop + 0.20 * sl.pul) * (1 - 0.35 * strip.svc.th.lk))
                }
                // the neighbour's current workspace: accent tick on the screen-centre side
                Rectangle {
                    visible: sl.info.cur
                    width: strip.vert ? strip.svc.th.tickWidth : strip.svc.th.tickLen
                    height: strip.vert ? strip.svc.th.tickLen : strip.svc.th.tickWidth
                    radius: Math.min(width, height) / 2
                    x: strip.vert ? (strip.cen === "left" ? strip.svc.th.xTickInset : sl.width - strip.svc.th.xTickInset - width) : (sl.width - width) / 2
                    y: strip.vert ? (sl.height - height) / 2 : (strip.cen === "top" ? strip.svc.th.xTickInset : sl.height - strip.svc.th.xTickInset - height)
                    color: Qt.rgba(strip.svc.th.accent.r, strip.svc.th.accent.g, strip.svc.th.accent.b, strip.svc.th.tickAlpha)
                }
                // label: the real workspace id (not Omarchy column digits: 11 must not read as "1"); empty workspaces dimmed
                Text {
                    anchors.centerIn: parent
                    text: String(sl.info.id); textFormat: Text.PlainText
                    color: strip.svc.th.text
                    opacity: 1 - (1 - strip.svc.th.colEmptyAlpha) * sl.emp * (1 - sl.hov)
                    font.family: strip.svc.th.font; font.pixelSize: strip.svc.th.xNumberPx; font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    style: Text.Raised; styleColor: strip.svc.th.shadeT(strip.svc.th.wellShadowText)
                }
            }
        }
    }
}
