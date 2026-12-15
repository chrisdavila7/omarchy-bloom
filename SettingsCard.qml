// The Settings card: opened from the gear petal / slot. Click outside it closes only the card; a click on the card
// background is swallowed. Sections Look and Trigger; one segmented-control delegate for every row.
import QtQuick
import "."
import "Geometry.js" as G
import "ColumnGeometry.js" as CG
import "Triggers.js" as TR

Item {
    id: settingsLayer
    anchors.fill: parent
    required property var svc
MouseArea {
    anchors.fill: parent
    enabled: svc.settingsOpen
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onPressed: function(m) { if (svc.onBarAnchor(m.x, m.y)) svc.closeBloom(); else svc.closeSettings() }
}
Rectangle {
    id: card
    readonly property real w: cardRows.width + svc.th.cardPad * 2
    readonly property real h: cardRows.height + svc.th.cardPad * 2
    // origin: the Settings item. bloom = the petal's outer edge midpoint, card sits just beyond it along the
    // petal's axis; vertical / horizontal = the slot's centre-facing side, card beside the column / row.
    readonly property point org: {
        const g = svc.landingPoint(svc.settingsIndex)
        return Qt.point(g.x, g.y)
    }
    readonly property var sp: svc.lay[svc.settingsIndex]
    // placement (Geometry.js cardPlace / ColumnGeometry.js cardPlace): bloom = adjacent to the ring (cardGap beyond
    // its outer edge incl. hover growth) at the on-screen angle nearest the gear petal; vertical / horizontal = beside the column / row
    readonly property var place: svc.vert
        ? CG.cardPlace(svc.colLay, svc.settingsIndex, w, h, svc.th.cardGap, svc.usable, svc.th.cardMargin)
        : G.cardPlace(svc.hx + svc.driftX, svc.hy + svc.driftY, (sp ? sp.roH : svc.th.outerR * svc.ringK + svc.th.hoverGrow), sp ? sp.mid : -Math.PI / 2,
                      w, h, svc.th.cardGap, svc.usable, svc.th.cardMargin)
    x: place.x
    y: place.y
    Behavior on x { enabled: svc.settingsK > 0.02; NumberAnimation { duration: svc.dur(220); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
    Behavior on y { enabled: svc.settingsK > 0.02; NumberAnimation { duration: svc.dur(220); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
    width: w; height: h; radius: svc.th.cardRadius
    visible: svc.settingsK > 0.004
    opacity: svc.settingsK
    color: Qt.rgba(svc.th.glass.r + 0.02, svc.th.glass.g + 0.02, svc.th.glass.b + 0.03, svc.ga(svc.th.cardAlpha))
    border.width: 1; border.color: svc.th.line(0.20)
    transform: Scale {
        origin.x: card.org.x - card.x; origin.y: card.org.y - card.y
        xScale: svc.th.cardScale0 + (1 - svc.th.cardScale0) * svc.settingsK
        yScale: xScale
    }
    SoftShadow { svc: settingsLayer.svc; radius: svc.th.cardRadius }
    // swallow clicks on the card background
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton }
    TextMetrics { id: labelMetrics; text: "Gesture"; font.family: svc.th.font; font.pixelSize: svc.th.cardLabelPx; font.weight: Font.Medium }
    Column {
        id: cardRows
        x: svc.th.cardPad; y: svc.th.cardPad
        spacing: svc.th.cardRowGap
        // One card, two captioned sections: Look (Layout, Theme, Pinned) and Trigger (Gesture, Mouse, setup / duplicate warning).
        // The Hints option is IPC only (`hints on|off`). One row per setting. kind: head = section caption, seg = segmented control (same delegate for all), setup = full-width "add the include line"
        // text + Copy button (shown until bloom-triggers.lua is included), caption = one full-width hint line.
        // Gesture needs a touchpad. Gesture/Mouse rows show the current state even before the include (dimmed, locked).
        Repeater {
            model: {
                const rows = [
                    { key: "layout", kind: "seg", label: "Layout", opts: [{ name: "bloom", label: "Bloom", w: 58 }, { name: "vertical", label: "Vertical", w: 65 }, { name: "horizontal", label: "Horizontal", w: 81 }] },
                    { key: "theme", kind: "seg", label: "Theme", opts: [{ name: "neutral", label: "Neutral" }, { name: "omarchy", label: "Omarchy" }] },
                    { key: "pinned", kind: "seg", label: "Pinned", opts: [{ name: "auto", label: "Auto" }, { name: "3", label: "3" }, { name: "5", label: "5" }, { name: "10", label: "10" }] },
                    { key: "trigger", kind: "head", label: "Trigger" }
                ]
                rows.unshift({ key: "look", kind: "head", label: "Look" })
                if (svc.detectedTouchpad === true) rows.push({ key: "gesture", kind: "seg", label: "Gesture", opts: TR.gestures })
                rows.push({ key: "mouse", kind: "seg", label: "Mouse", opts: TR.mice })
                if (svc.triggerState === "fresh") rows.push({ key: "setup", kind: "setup", label: "", text: "Add one line to bindings.lua" })
                else if (svc.triggerIncluded && svc.triggerManual) rows.push({ key: "caption", kind: "caption", label: "", text: "Bloom trigger also defined in bindings.lua" })
                return rows
            }
            delegate: Row {
                id: setRow
                required property var modelData
                readonly property string cur: modelData.key === "layout" ? svc.layoutMode : modelData.key === "theme" ? svc.themeMode : modelData.key === "pinned" ? String(svc.pinnedSetting)
                    : modelData.key === "gesture" ? svc.gestureShown : modelData.key === "mouse" ? svc.mouseShown : ""
                readonly property bool seg: modelData.kind === "seg"
                readonly property real totalW: svc.th.segW * 2    // segments share 148 px inside the 152 px control (2 px inset each side)
                readonly property real weightSum: seg ? modelData.opts.reduce((a, o) => a + (o.w || 1), 0) : 1
                function segX(i) { let a = 0; for (let k = 0; k < i; k++) a += (modelData.opts[k].w || 1); return a / weightSum * totalW }
                function segWd(i) { return (modelData.opts[i].w || 1) / weightSum * totalW }
                readonly property int curIdx: seg ? Math.max(0, modelData.opts.findIndex(o => o.name === cur)) : 0
                readonly property bool full: modelData.kind === "caption" || modelData.kind === "setup"
                readonly property bool head: modelData.kind === "head"
                height: head ? svc.th.cardHeadH + (modelData.key === "trigger" ? svc.th.cardSectionGap : 0) : svc.th.cardRow
                spacing: 14
                Text {
                    visible: setRow.head
                    x: 2; y: setRow.height - height
                    text: setRow.modelData.label; textFormat: Text.PlainText
                    color: svc.th.text; opacity: 0.5 + 0.14 * svc.th.lk
                    font.family: svc.th.font; font.pixelSize: svc.th.cardHeadPx; font.weight: Font.DemiBold
                    font.capitalization: Font.AllUppercase; font.letterSpacing: 0.9
                }
                Text {
                    visible: !setRow.full && !setRow.head
                    anchors.verticalCenter: parent.verticalCenter
                    width: labelMetrics.width
                    text: setRow.modelData.label; textFormat: Text.PlainText
                    color: svc.th.text; opacity: 0.85
                    font.family: svc.th.font; font.pixelSize: svc.th.cardLabelPx; font.weight: Font.Medium
                }
                Item {
                    visible: !setRow.head
                    anchors.verticalCenter: parent.verticalCenter
                    width: setRow.full ? svc.th.segW * 2 + 4 + labelMetrics.width + 14 : svc.th.segW * 2 + 4; height: setRow.full ? svc.th.cardRow : 24
                    Rectangle { visible: setRow.seg; anchors.fill: parent; radius: 8; color: Qt.rgba(0, 0, 0, svc.th.troughAlpha) }
                    Rectangle {
                        visible: setRow.seg
                        y: 2; height: parent.height - 4; width: setRow.seg ? setRow.segWd(setRow.curIdx) : 0; radius: 6
                        x: 2 + (setRow.seg ? setRow.segX(setRow.curIdx) : 0)
                        color: Qt.rgba(1, 1, 1, svc.th.pillAlpha)
                        Behavior on x { NumberAnimation { duration: svc.dur(svc.th.segMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
                        Behavior on width { NumberAnimation { duration: svc.dur(svc.th.segMs); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
                    }
                    Repeater {
                        model: setRow.seg ? setRow.modelData.opts : []
                        delegate: Item {
                            id: segItem
                            required property int index
                            required property var modelData
                            // a mouse combo bound to something that is not Bloom: dimmed, unclickable, reads "In use" on hover.
                            // locked: the include line is not installed yet, so the rows only show the current state.
                            readonly property bool taken: setRow.modelData.key === "mouse" && svc.mouseInUse(modelData.name)
                            readonly property bool locked: (setRow.modelData.key === "mouse" || setRow.modelData.key === "gesture") && !svc.triggerIncluded
                            x: 2 + setRow.segX(index); width: setRow.segWd(index); height: parent.height
                            readonly property bool on: setRow.cur === modelData.name
                            Text {
                                anchors.centerIn: parent
                                width: parent.width - 2; horizontalAlignment: Text.AlignHCenter
                                text: segItem.taken && segMouse.containsMouse ? "In use" : segItem.modelData.label; textFormat: Text.PlainText
                                color: svc.th.text; opacity: (segItem.taken ? 0.28 : parent.on ? 1 : (segMouse.containsMouse ? 0.85 + 0.1 * svc.th.lk : 0.6 + 0.16 * svc.th.lk)) * (segItem.locked ? 0.55 : 1)
                                font.family: svc.th.font; font.pixelSize: svc.th.segPx; font.weight: Font.Medium
                                Behavior on opacity { NumberAnimation { duration: svc.dur(120) } }
                            }
                            MouseArea {
                                id: segMouse
                                anchors.fill: parent; hoverEnabled: true
                                enabled: !segItem.taken
                                onClicked: {
                                    const k = setRow.modelData.key, n = segItem.modelData.name
                                    if (segItem.locked) { svc.toast("Add the line to bindings.lua first"); return }
                                    if (k === "layout") svc.setLayout(n); else if (k === "theme") svc.setTheme(n); else if (k === "pinned") svc.setPinned(n)
                                    else if (k === "gesture") { const e = svc.setGesture(n); if (e) svc.toast(e.charAt(0).toUpperCase() + e.slice(1)) }
                                    else if (k === "mouse") { const e = svc.setMouse(n); if (e) svc.toast(e.charAt(0).toUpperCase() + e.slice(1)) }
                                }
                            }
                        }
                    }
                    // setup status / caption: plain text across the row
                    Text {
                        visible: !setRow.seg
                        x: 6
                        width: parent.width - (setRow.modelData.kind === "setup" ? setBtn.width + 14 : 10); height: parent.height
                        verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight
                        wrapMode: Text.NoWrap
                        fontSizeMode: Text.HorizontalFit; minimumPixelSize: 9
                        text: setRow.modelData.text || ""; textFormat: Text.PlainText
                        color: setRow.modelData.kind === "setup" ? svc.th.accent : svc.th.text
                        opacity: setRow.modelData.kind === "setup" ? 1 : 0.65
                        font.family: svc.th.font; font.pixelSize: svc.th.segPx; font.weight: Font.Medium
                    }
                    Item {
                        id: setBtn
                        visible: setRow.modelData.kind === "setup"
                        anchors.right: parent.right; width: 48; height: 24; y: 2
                        Rectangle { anchors.fill: parent; radius: 8; color: Qt.rgba(0, 0, 0, svc.th.troughAlpha) }
                        Rectangle {
                            x: 2; y: 2; width: parent.width - 4; height: parent.height - 4; radius: 6
                            color: Qt.rgba(1, 1, 1, setMouse.pressed ? svc.th.pillAlpha * 1.6 : setMouse.containsMouse ? svc.th.pillAlpha * 1.25 : svc.th.pillAlpha)
                            Behavior on color { ColorAnimation { duration: svc.dur(120) } }
                        }
                        Text {
                            anchors.centerIn: parent
                            text: "Copy"; textFormat: Text.PlainText
                            color: svc.th.text; opacity: setMouse.containsMouse ? 1 : 0.85
                            font.family: svc.th.font; font.pixelSize: svc.th.segPx; font.weight: Font.Medium
                        }
                        MouseArea { id: setMouse; anchors.fill: parent; hoverEnabled: true; enabled: setBtn.visible; onClicked: svc.copyInclude() }
                    }
                }
            }
        }
    }
    Behavior on height { NumberAnimation { duration: svc.dur(160); easing.type: Easing.BezierSpline; easing.bezierCurve: svc.th.curve } }
}
}
