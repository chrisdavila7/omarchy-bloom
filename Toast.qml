// The toast pill (errors, fallbacks, unsupported setup, Copy setup). It lives in its own layer window (Service.qml toastWin).
import QtQuick
import "."

Rectangle {
    required property var svc
    id: toastPill
    readonly property bool anchored: svc.everOpened && svc.toastScreen === svc.targetScreen
    // beside a column or row: below it, or above when that does not fit or a row's chips hang there
    readonly property real railBelow: svc.colLay.y + svc.colLay.height + 14
    readonly property real railAbove: svc.colLay.y - 14 - height
    readonly property bool above: railBelow + height > svc.usable.y1 - 12 || (svc.horiz && svc.colLay.direction > 0 && railAbove >= svc.usable.y0 + 12)
    readonly property real wantY: !anchored ? svc.usable.y1 - 90 - height
        : svc.vert ? (above ? railAbove : railBelow)
        : (svc.hy < svc.usable.y1 - 260 ? svc.hy + 230 : svc.hy - 230 - height)
    x: Math.max(svc.usable.x0 + 12, Math.min(svc.usable.x1 - width - 12, (anchored ? svc.vigX : (svc.usable.x0 + svc.usable.x1) / 2) - width / 2))
    y: Math.max(svc.usable.y0 + 12, Math.min(svc.usable.y1 - height - 12, wantY)) + (svc.toastShown ? 0 : 8)
    width: toastLabel.implicitWidth + 28; height: 30; radius: 15
    color: Qt.rgba(svc.th.glass.r, svc.th.glass.g, svc.th.glass.b, svc.ga(0.82))
    border.width: 1; border.color: Qt.rgba(svc.th.accent.r, svc.th.accent.g, svc.th.accent.b, 0.8)
    opacity: svc.toastShown ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: svc.dur(140) } }
    Behavior on y { NumberAnimation { duration: svc.dur(160); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
    SoftShadow { svc: toastPill.svc; radius: toastPill.radius }
    Text {
        id: toastLabel
        anchors.centerIn: parent
        text: svc.toastText; textFormat: Text.PlainText
        color: svc.th.text; font.family: svc.th.font; font.pixelSize: svc.th.labelPx + 1
    }
}
