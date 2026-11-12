import QtQuick
import "."

Item {
    required property var svc
id: cl
property string primary: ""
property string secondary: ""
property bool strong: false
property bool hint: false
property real maxW: 64
readonly property string key: primary + "\n" + secondary + "\n" + strong + "\n" + hint
property string pA: ""
property string sA: ""
property bool tA: false
property bool hA: false
property string pB: ""
property string sB: ""
property bool tB: false
property bool hB: false
property bool useA: true
Component.onCompleted: { pA = primary; sA = secondary; tA = strong; hA = hint }
onKeyChanged: {
    if (useA) { pB = primary; sB = secondary; tB = strong; hB = hint; useA = false } else { pA = primary; sA = secondary; tA = strong; hA = hint; useA = true }
}
CtxSlot { svc: cl.svc; p: cl.pA; s: cl.sA; strong: cl.tA; hint: cl.hA; on: cl.useA; maxW: cl.maxW }
CtxSlot { svc: cl.svc; p: cl.pB; s: cl.sB; strong: cl.tB; hint: cl.hB; on: !cl.useA; maxW: cl.maxW }
}
