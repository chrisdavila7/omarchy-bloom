// Context text (the living well / the vertical caption pill): up to two lines, crossfaded when it changes.
// Two slots alternate: the incoming text is written to the hidden slot and the slots swap opacity.
import QtQuick

Column {
    required property var svc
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
Behavior on opacity { NumberAnimation { duration: svc.fdur(svc.th.wellTextMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
Text {
    visible: sl.p !== ""
    width: parent.width; horizontalAlignment: Text.AlignHCenter
    text: sl.p; fontSizeMode: Text.HorizontalFit; minimumPixelSize: svc.th.wellMinPx; elide: Text.ElideRight; textFormat: Text.PlainText
    color: svc.th.text; opacity: sl.hint ? svc.th.hintPrimaryAlpha : 1
    font.family: svc.th.font; font.pixelSize: svc.th.wellPrimaryPx; font.weight: Font.Medium
    style: Text.Raised; styleColor: svc.th.shadeT(sl.hint ? svc.th.hintShadowText : svc.th.wellShadowText)
}
Text {
    visible: sl.s !== ""
    width: parent.width; horizontalAlignment: Text.AlignHCenter
    text: sl.s; fontSizeMode: Text.HorizontalFit; minimumPixelSize: svc.th.wellMinPx; elide: Text.ElideRight; textFormat: Text.PlainText
    color: svc.th.text; opacity: sl.strong ? 1 : sl.hint ? svc.th.hintSecondaryAlpha : svc.th.wellSecondaryAlpha
    font.family: svc.th.font; font.pixelSize: sl.strong ? svc.th.wellStrongPx : sl.hint ? svc.th.hintSecondaryPx : svc.th.wellSecondaryPx; font.weight: sl.strong ? Font.Medium : Font.Normal
    style: Text.Raised; styleColor: svc.th.shadeT(sl.hint ? svc.th.hintShadowText : svc.th.wellShadowText)
}
}
