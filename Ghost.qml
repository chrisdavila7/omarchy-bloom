// The chip that follows the pointer while it is dragged (and flies back / into its target on release).
import QtQuick
import Quickshell

Rectangle {
    required property var svc
    id: ghost
    visible: svc.dragging || svc.flying
    width: svc.th.chipSize + 4; height: width; radius: width / 2
    x: svc.gx - width / 2; y: svc.gy - height / 2
    scale: svc.dragging ? 1.12 : (0.7 + 0.3 * svc.fadeGhost)
    opacity: svc.fadeGhost
    color: Qt.rgba(svc.th.glass.r + 0.03, svc.th.glass.g + 0.03, svc.th.glass.b + 0.04, svc.ga(0.9))
    border.width: 1.5; border.color: svc.th.accent
    Behavior on scale { NumberAnimation { duration: svc.dur(120); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
    property var entry: { DesktopEntries.applications.values; return svc.dragWin ? DesktopEntries.heuristicLookup(svc.dragWin.cls) : null }
    Image {
        anchors.centerIn: parent; width: 24; height: 24; sourceSize: Qt.size(48, 48)
        source: ghost.entry && ghost.entry.icon ? Quickshell.iconPath(ghost.entry.icon, true) : ""
        visible: source !== ""
    }
    Text {
        anchors.centerIn: parent; visible: !ghost.entry || !ghost.entry.icon
        text: svc.dragWin ? String(svc.dragWin.cls || "?").slice(0, 1).toUpperCase() : ""
        color: svc.th.text; font.family: svc.th.font; font.pixelSize: 16; textFormat: Text.PlainText
    }
}
