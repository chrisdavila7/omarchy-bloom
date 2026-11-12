import QtQuick
import QtQuick.Shapes
import "Geometry.js" as G

Item {
    required property var svc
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
        Behavior on a0 { enabled: ra.live && rs.armed; NumberAnimation { duration: svc.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
        Behavior on a1 { enabled: ra.live && rs.armed; NumberAnimation { duration: svc.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
        Behavior on rr { enabled: ra.live && rs.armed; NumberAnimation { duration: svc.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
        property real rowK: row ? 1 : 0           // a row the petal no longer needs fades on its own
        Behavior on rowK { NumberAnimation { duration: svc.fdur(ra.th ? ra.th.chipFallMs : 120); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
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
            strokeWidth: ra.th ? (ra.th.railWidth + 2) * rs.sc : 0; strokeColor: svc.th.line(0.20)
            fillColor: "transparent"; capStyle: ShapePath.RoundCap
            PathSvg { path: rs.last ? G.arcPath(rs.b, rs.b, rs.cr, rs.c0 - 0.02, rs.c1 + 0.02) : "" }
        }
        ShapePath {
            strokeWidth: ra.th ? ra.th.railWidth * rs.sc : 0
            strokeColor: ra.th ? Qt.rgba(ra.th.glass.r, ra.th.glass.g, ra.th.glass.b, svc.ga(0.66)) : "transparent"
            fillColor: "transparent"; capStyle: ShapePath.RoundCap
            PathSvg { path: rs.last ? G.arcPath(rs.b, rs.b, rs.cr, rs.c0 - 0.02, rs.c1 + 0.02) : "" }
        }
    }
}
}
