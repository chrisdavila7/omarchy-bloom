// Soft outer shadow after Hyprland's decoration:shadow (range, render_power, colour, offset); nothing when it is disabled. Fill the
// parent's rounded silhouette (`radius`) as the parent: n nested outline rings beyond its edge with the falloff alpha, drawn once
// into one cached layer (no per-frame work), behind the parent's glass and nothing under it. Densest alpha < the blur ignore_alpha.
import QtQuick
import "HyprLook.js" as HL

Item {
    required property var svc
id: sh
property real radius: 12
readonly property var sd: svc.look.shadow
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
