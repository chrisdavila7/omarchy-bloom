// Window chips and their rails (glass bands) of the revealed item, both layouts. Chips spawn out of their own petal
// or slot and retract into it; keep-alive copies (leaveModel etc.) finish the retraction after a petal switch.
import QtQuick
import "."
import Quickshell
import "Geometry.js" as G

Item {
    id: chipLayer
    required property var svc
    required property var chipModel
    required property var leaveModel
    required property var railLeaveModel
    required property var vRailLeaveModel
    property alias chipRepeater: chipRep
    property alias railOwner: railRep
    property alias vRailOwner: vRailRep
    x: svc.vert ? svc.driftX : svc.hx + svc.driftX
    y: svc.vert ? svc.driftY : svc.hy + svc.driftY

    // chip rail of the revealed petal: one instance per petal, rising/retracting with its chips
    Repeater {
        id: railRep
        // No current rail exists for an empty petal. The model is keyed
        // by petal so cached rows cannot survive a change of owner.
        model: !svc.vert && svc.revealed >= 0 && chipModel.count > 0 ? [svc.revealed] : []
        delegate: RailArc { svc: chipLayer.svc;
            id: ownRail
            th: svc.th; live: true
            rows: svc.railRows
            readonly property var pl: svc.lay[svc.revealed]
            spawnA: pl ? pl.mid : (svc.revealed >= 0 ? svc.baseMid(svc.revealed) : 0)
            spawnR: pl ? pl.roH - svc.th.chipSpawnInset : svc.chipR0
            property real riseTarget: 0
            p: riseTarget
            Behavior on p {
                NumberAnimation { duration: svc.fdur(svc.chipsOpen ? svc.th.chipRiseMs : svc.th.chipFallMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve }
            }
            Component.onCompleted: riseTarget = Qt.binding(() => svc.chipsOpen ? 1 : 0)
        }
    }
    // retiring rails: keep-alive copies that retract into their petal with the retiring chips
    Repeater {
        model: railLeaveModel
        delegate: RailArc { svc: chipLayer.svc;
            id: lr
            required property int uid
            required property int petal
            required property string rows_json
            required property real startP
            th: svc.th
            rows: JSON.parse(rows_json)
            readonly property var pl: svc.lay[petal]
            spawnA: pl ? pl.mid : svc.baseMid(petal)
            spawnR: pl ? pl.roH - svc.th.chipSpawnInset : svc.chipR0
            p: startP
            NumberAnimation on p { from: lr.startP; to: 0; duration: svc.fdur(Math.max(30, svc.th.chipFallMs * lr.startP)); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve
                onFinished: Qt.callLater(() => svc.dropRailLeaving(lr.uid)) }
        }
    }

    // vertical / horizontal layout: chip band of the revealed slot, rising/retracting with its chips (one per slot)
    Repeater {
        id: vRailRep
        model: svc.vert && svc.revealed >= 0 && chipModel.count > 0 ? [svc.revealed] : []
        delegate: RailRect { svc: chipLayer.svc;
            th: svc.th; live: true
            rows: svc.vRows
            spawnX: svc.vSpawn ? svc.vSpawn.x : 0
            spawnY: svc.vSpawn ? svc.vSpawn.y : 0
            property real riseTarget: 0
            p: riseTarget
            Behavior on p {
                NumberAnimation { duration: svc.fdur(svc.chipsOpen ? svc.th.chipRiseMs : svc.th.chipFallMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve }
            }
            Component.onCompleted: riseTarget = Qt.binding(() => svc.chipsOpen ? 1 : 0)
        }
    }
    Repeater {
        model: vRailLeaveModel
        delegate: RailRect { svc: chipLayer.svc;
            id: vlr
            required property int uid
            required property string rows_json
            required property real spx
            required property real spy
            required property real startP
            th: svc.th
            rows: JSON.parse(rows_json)
            spawnX: vlr.spx; spawnY: vlr.spy
            p: startP
            NumberAnimation on p { from: vlr.startP; to: 0; duration: svc.fdur(Math.max(30, svc.th.chipFallMs * vlr.startP)); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve
                onFinished: Qt.callLater(() => svc.dropVRailLeaving(vlr.uid)) }
        }
    }

    // window chips: each emerges from its own petal's outer edge and retracts back into it
    Repeater {
        id: chipRep
        model: chipModel
        delegate: Item {
            id: chip
            required property int index
            required property string address
            required property string title
            required property string cls
            required property int ws
            required property bool floating
            required property bool fullscreen
            required property bool grouped
            readonly property bool hasSlot: !!svc.slots[index]
            readonly property var slot: svc.slots[index] || ({ x: 0, y: 0, ang: 0, r: 0 })
            // petal spawn point (polar, bloom-local): just inside the grown petal's outer edge
            readonly property var pl: svc.lay[svc.revealed]
            readonly property real spawnA: pl ? pl.mid : (svc.revealed >= 0 ? svc.baseMid(svc.revealed) : 0)
            readonly property real spawnR: pl ? pl.roH - svc.th.chipSpawnInset : svc.chipR0
            // slot (polar); no position animation until the first real placement is done
            property bool armed: false
            onHasSlotChanged: Qt.callLater(() => { if (chip.hasSlot) chip.armed = true })
            Component.onCompleted: {
                riseTarget = Qt.binding(() => svc.chipsOpen ? 1 : 0)
                Qt.callLater(() => { if (chip.hasSlot) chip.armed = true })
            }
            property real sr: hasSlot ? slot.r : spawnR
            property real sa: hasSlot ? slot.ang : spawnA
            // vertical layout: slot + spawn point in column-local px
            readonly property real spx: svc.vSpawn ? svc.vSpawn.x : 0
            readonly property real spy: svc.vSpawn ? svc.vSpawn.y : 0
            property real sx: hasSlot ? slot.x : spx
            property real sy: hasSlot ? slot.y : spy
            Behavior on sx { enabled: chip.armed && svc.vert; NumberAnimation { duration: svc.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            Behavior on sy { enabled: chip.armed && svc.vert; NumberAnimation { duration: svc.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            Behavior on sr { enabled: chip.armed; NumberAnimation { duration: svc.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            Behavior on sa { enabled: chip.armed; NumberAnimation { duration: svc.dur(140); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            property real riseTarget: 0
            property real rise: riseTarget
            Behavior on rise {
                NumberAnimation { duration: svc.fdur(svc.chipsOpen ? svc.th.chipRiseMs : svc.th.chipFallMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve }
            }
            readonly property real pr: Math.max(0, Math.min(1, rise))
            readonly property real curA: spawnA + G.wrap(sa - spawnA) * pr
            readonly property real curR: spawnR + (sr - spawnR) * pr
            readonly property real wantX: svc.vert ? spx + (sx - spx) * pr : curR * Math.cos(curA)
            readonly property real wantY: svc.vert ? spy + (sy - spy) * pr : curR * Math.sin(curA)
            // screen clamp (chips never leave the display)
            x: Math.max(svc.usable.x0 + 8 + width / 2 - chipLayer.x, Math.min(svc.usable.x1 - 8 - width / 2 - chipLayer.x, wantX)) - width / 2
            y: Math.max(svc.usable.y0 + 8 + height / 2 - chipLayer.y, Math.min(svc.usable.y1 - 8 - height / 2 - chipLayer.y, wantY)) - height / 2
            width: svc.th.chipSize; height: svc.th.chipSize
            readonly property bool isHover: svc.hoverChip === index
            readonly property bool ghosted: address === svc.dragAddr && (svc.dragging || svc.flying)
            opacity: ghosted ? (svc.flying ? 0 : 0.25) : pr
            Behavior on opacity { enabled: chip.ghosted || svc.dragging || svc.flying; NumberAnimation { duration: svc.dur(100) } }
            property real hoverK: (isHover || (svc.dragging && svc.insIdx === index)) ? 1.14 : 1
            Behavior on hoverK { NumberAnimation { duration: svc.hdur(svc.th.hoverMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
            scale: (svc.th.chipSpawnScale + (1 - svc.th.chipSpawnScale) * pr) * hoverK
            z: isHover ? 3 : 1

            Rectangle {
                anchors.fill: parent; radius: width / 2
                color: Qt.rgba(svc.th.glass.r + 0.02, svc.th.glass.g + 0.02, svc.th.glass.b + 0.03, svc.ga(svc.th.chipAlpha))
                border.width: 1; border.color: chip.isHover ? svc.th.accent : svc.th.line(0.22)
                Behavior on border.color { ColorAnimation { duration: svc.hdur(svc.th.hoverMs) } }
            }
            // side-by-side insertion: the target half glows
            Item {
                anchors.fill: parent
                opacity: svc.dragging && svc.insIdx === chip.index ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: svc.dur(90) } }
                Rectangle {
                    width: parent.width / 2; height: parent.height
                    x: svc.insSide === "l" ? 0 : width
                    radius: 6
                    color: Qt.rgba(svc.th.accent.r, svc.th.accent.g, svc.th.accent.b, 0.8)
                    Behavior on x { NumberAnimation { duration: svc.dur(90); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
                }
                Rectangle {
                    width: 4; height: parent.height + 14; radius: 2; y: -7
                    x: svc.insSide === "l" ? -7 : parent.width + 3
                    color: svc.th.accent
                    Behavior on x { NumberAnimation { duration: svc.dur(90); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
                }
            }
            property var entry: { DesktopEntries.applications.values; return DesktopEntries.heuristicLookup(chip.cls) }
            Image {
                anchors.centerIn: parent; width: 22; height: 22; sourceSize: Qt.size(44, 44)
                source: chip.entry && chip.entry.icon ? Quickshell.iconPath(chip.entry.icon, true) : ""
                visible: source !== ""
            }
            Text {
                anchors.centerIn: parent; visible: !chip.entry || !chip.entry.icon
                text: String(chip.cls || "?").slice(0, 1).toUpperCase()
                color: svc.th.text; font.family: svc.th.font; font.pixelSize: 15; font.weight: Font.DemiBold; textFormat: Text.PlainText
            }
            // title label
            Rectangle {
                id: lbl
                readonly property real wantX: (chip.width - width) / 2
                x: Math.max(svc.usable.x0 + 8 - chipLayer.x - chip.x, Math.min(svc.usable.x1 - 8 - chipLayer.x - chip.x - width, wantX))
                // above the chip; below it when the chips hang under a row, where it would cover the workspaces
                y: svc.vert && svc.horiz && svc.colLay.direction > 0 ? chip.height + 8 : -height - 8
                width: Math.min(labelText.implicitWidth + 18, 300); height: 24; radius: 12
                color: Qt.rgba(svc.th.glass.r, svc.th.glass.g, svc.th.glass.b, svc.ga(0.82))
                border.width: 1; border.color: svc.th.line(0.18)
                opacity: chip.isHover ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: svc.hdur(svc.th.hoverMs) } }
                Text {
                    id: labelText
                    anchors.fill: parent; anchors.leftMargin: 9; anchors.rightMargin: 9
                    verticalAlignment: Text.AlignVCenter
                    text: chip.title; elide: Text.ElideRight; textFormat: Text.PlainText
                    color: svc.th.text; font.family: svc.th.font; font.pixelSize: svc.th.labelPx
                }
            }
        }
    }

    // retiring chips: keep-alive copies that play the spawn in reverse into their petal, then vanish
    Repeater {
        model: leaveModel
        delegate: Item {
            id: lc
            required property int uid
            required property string cls
            required property int petal
            required property real sa
            required property real sr
            required property real sx
            required property real sy
            required property real spx
            required property real spy
            required property bool vert
            required property real startP
            property real p: startP
            NumberAnimation on p { from: lc.startP; to: 0; duration: svc.fdur(Math.max(30, svc.th.chipFallMs * lc.startP)); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve
                onFinished: Qt.callLater(() => svc.dropLeaving(lc.uid)) }
            readonly property var pl: svc.lay[petal]
            readonly property real spawnA: pl ? pl.mid : svc.baseMid(petal)
            readonly property real spawnR: pl ? pl.roH - svc.th.chipSpawnInset : svc.chipR0
            readonly property real curA: spawnA + G.wrap(sa - spawnA) * p
            readonly property real curR: spawnR + (sr - spawnR) * p
            width: svc.th.chipSize; height: svc.th.chipSize
            x: Math.max(svc.usable.x0 + 8 + width / 2 - chipLayer.x, Math.min(svc.usable.x1 - 8 - width / 2 - chipLayer.x, vert ? spx + (sx - spx) * p : curR * Math.cos(curA))) - width / 2
            y: Math.max(svc.usable.y0 + 8 + height / 2 - chipLayer.y, Math.min(svc.usable.y1 - 8 - height / 2 - chipLayer.y, vert ? spy + (sy - spy) * p : curR * Math.sin(curA))) - height / 2
            opacity: p
            scale: svc.th.chipSpawnScale + (1 - svc.th.chipSpawnScale) * p
            Rectangle {
                anchors.fill: parent; radius: width / 2
                color: Qt.rgba(svc.th.glass.r + 0.02, svc.th.glass.g + 0.02, svc.th.glass.b + 0.03, svc.ga(svc.th.chipAlpha))
                border.width: 1; border.color: svc.th.line(0.22)
            }
            property var entry: { DesktopEntries.applications.values; return DesktopEntries.heuristicLookup(lc.cls) }
            Image {
                anchors.centerIn: parent; width: 22; height: 22; sourceSize: Qt.size(44, 44)
                source: lc.entry && lc.entry.icon ? Quickshell.iconPath(lc.entry.icon, true) : ""
                visible: source !== ""
            }
            Text {
                anchors.centerIn: parent; visible: !lc.entry || !lc.entry.icon
                text: String(lc.cls || "?").slice(0, 1).toUpperCase()
                color: svc.th.text; font.family: svc.th.font; font.pixelSize: 15; font.weight: Font.DemiBold; textFormat: Text.PlainText
            }
        }
    }
}
