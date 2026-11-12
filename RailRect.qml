// Vertical layout's chip band: one rounded glass bar per chip row, growing out of the slot's spawn point
// with progress p (same rise mapping as the chips: positions interpolate from the spawn point, scale and fade).
import QtQuick

Item {
    required property var svc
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
        Behavior on yy { enabled: rr.live && rb.armed; NumberAnimation { duration: svc.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
        Behavior on xa { enabled: rr.live && rb.armed; NumberAnimation { duration: svc.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
        Behavior on xb { enabled: rr.live && rb.armed; NumberAnimation { duration: svc.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
        property real rowK: row ? 1 : 0
        Behavior on rowK { NumberAnimation { duration: svc.fdur(rr.th ? rr.th.chipFallMs : 120); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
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
        color: rr.th ? Qt.rgba(rr.th.glass.r, rr.th.glass.g, rr.th.glass.b, svc.ga(0.66)) : "transparent"
        border.width: 1; border.color: svc.th.line(0.20)
    }
}
}
