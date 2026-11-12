// recessed well: near-transparent, defined by an inner shadow (light from above).
// Radius = petals' inner radius (scaled with the ring) - wellGap, so well + petals read as one piece.
import QtQuick
import QtQuick.Shapes

Item {
    required property var svc
    property real hubProg: 1
    id: well
    readonly property real r: Math.max(0.01, (svc.th.innerR * svc.ringK - svc.th.wellGap) * hubProg)
    readonly property real d: r * 2
    readonly property real off: r * svc.th.wellShadowOffsetK
    readonly property real s0: svc.th.wellShadowStart
    readonly property real lipA: svc.th.wellLipAlpha
    readonly property real sa: svc.th.wellShadowAlpha
    readonly property string circ: "M0 " + r + " A" + r + " " + r + " 0 1 1 " + d + " " + r + " A" + r + " " + r + " 0 1 1 0 " + r
    // the fill runs out to the petals' inner edge (r + wellGap): no dark ring, no unblurred crack between well and petals
    readonly property real rf: r + svc.th.wellGap + 0.5   // 0.5 px under the petals' inner edge: no antialias crack
    readonly property string circFill: "M" + (r - rf) + " " + r + " A" + rf + " " + rf + " 0 1 1 " + (r + rf) + " " + r + " A" + rf + " " + rf + " 0 1 1 " + (r - rf) + " " + r   // centred on the well (r, r)
    x: -r; y: -r; width: d; height: d
    opacity: svc.openFade(hubProg, 1) * (1 - svc.vK)
    // hover (not dragging): faint glass lift + '+'; dragging a window over it: accent wash (the verb is in the text)
    property real hk: svc.hoverWell && !svc.dragging && !svc.flying && !svc.settingsOpen ? 1 : 0
    property real dk: svc.dragging && svc.dropInfo && svc.dropInfo.well ? 1 : 0
    property real pk: svc.pressedWell && svc.hoverWell ? 1 : 0
    Behavior on hk { NumberAnimation { duration: svc.hdur(svc.th.hoverMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
    Behavior on dk { NumberAnimation { duration: svc.hdur(svc.th.hoverMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
    Behavior on pk { NumberAnimation { duration: svc.hdur(svc.th.pressMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
    scale: 1 - (1 - svc.th.wellPress) * pk
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: well.r; centerY: well.r; focalX: centerX; focalY: centerY
                centerRadius: well.rf
                // quadratic ramp toward the rim: smooth, no visible ring where the density starts
                GradientStop { position: 0.0; color: Qt.rgba(svc.th.wellFillColor.r, svc.th.wellFillColor.g, svc.th.wellFillColor.b, svc.ga(svc.th.wellFillAlpha)) }
                GradientStop { position: 0.5; color: Qt.rgba(svc.th.wellFillColor.r, svc.th.wellFillColor.g, svc.th.wellFillColor.b, svc.ga(svc.th.wellFillAlpha + (svc.th.wellFillRimAlpha - svc.th.wellFillAlpha) * 0.0625)) }
                GradientStop { position: 0.75; color: Qt.rgba(svc.th.wellFillColor.r, svc.th.wellFillColor.g, svc.th.wellFillColor.b, svc.ga(svc.th.wellFillAlpha + (svc.th.wellFillRimAlpha - svc.th.wellFillAlpha) * 0.25)) }
                GradientStop { position: 0.9; color: Qt.rgba(svc.th.wellFillColor.r, svc.th.wellFillColor.g, svc.th.wellFillColor.b, svc.ga(svc.th.wellFillAlpha + (svc.th.wellFillRimAlpha - svc.th.wellFillAlpha) * 0.64)) }
                GradientStop { position: 1.0; color: Qt.rgba(svc.th.wellFillColor.r, svc.th.wellFillColor.g, svc.th.wellFillColor.b, svc.ga(svc.th.wellFillRimAlpha)) }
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
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, svc.th.wellLiftAlpha * well.hk) }
                GradientStop { position: 0.6; color: Qt.rgba(1, 1, 1, svc.th.wellLiftAlpha * 0.55 * well.hk) }
                GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, svc.th.wellLiftAlpha * 0.2 * well.hk) }
            }
            PathSvg { path: well.circ }
        }
        // drop target: accent wash
        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: well.r; centerY: well.r; focalX: centerX; focalY: centerY
                centerRadius: well.r
                GradientStop { position: 0.0; color: Qt.rgba(svc.th.accent.r, svc.th.accent.g, svc.th.accent.b, svc.th.wellDropAlpha * 0.6 * well.dk) }
                GradientStop { position: 1.0; color: Qt.rgba(svc.th.accent.r, svc.th.accent.g, svc.th.accent.b, svc.th.wellDropAlpha * well.dk) }
            }
            PathSvg { path: well.circ }
        }
    }
    // '+' affordance: two short rounded strokes, a small caption below
    Item {
        x: well.r; y: well.r; opacity: well.hk
        visible: opacity > 0.004
        Rectangle { x: -svc.th.plusLen / 2; y: -svc.th.plusThick / 2 - 6; width: svc.th.plusLen; height: svc.th.plusThick; radius: height / 2; color: svc.th.text; opacity: svc.th.plusAlpha }
        Rectangle { x: -svc.th.plusThick / 2; y: -svc.th.plusLen / 2 - 6; width: svc.th.plusThick; height: svc.th.plusLen; radius: width / 2; color: svc.th.text; opacity: svc.th.plusAlpha }
        Text {
            x: -width / 2; y: 6
            text: "New workspace"; textFormat: Text.PlainText
            color: svc.th.text; opacity: svc.th.plusCapAlpha
            font.family: svc.th.font; font.pixelSize: svc.th.plusCapPx; font.weight: Font.Medium
            style: Text.Raised; styleColor: svc.th.shadeT(svc.th.wellShadowText)
        }
    }
}
