import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Ui
import qs.Commons
import qs.Commons as Host

BarWidget {
  id: root
  moduleName: "io.github.chrisdavila7.bloom"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property var screen: root.QsWindow.window ? root.QsWindow.window.screen : null
  readonly property var monitor: screen ? Hyprland.monitorFor(screen) : null
  readonly property int current: monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
  readonly property var service: bar && bar.shell && bar.shell.serviceFor ? bar.shell.serviceFor(moduleName) : null
  property string storedTheme: "omarchy"
  readonly property color baseAccent: Host.Color.accent || "#7daea3"
  // Bloom's own service supplies the accent (darkened on a light bar). Without it: a light bar (background lightness > 0.6) gets a dark accent too.
  readonly property bool lightBar: (Host.Color.background || "#101315").hslLightness > 0.6
  readonly property color accent: service ? service.widgetAccent : lightBar ? Qt.hsla(Math.max(0, baseAccent.hslHue), Math.min(baseAccent.hslSaturation, 0.65), Math.min(baseAccent.hslLightness, 0.30), 1) : (storedTheme === "neutral" ? "#e4e8ed" : Qt.hsla(Math.max(0, baseAccent.hslHue), Math.min(baseAccent.hslSaturation, 0.65), Math.max(baseAccent.hslLightness, 0.62), 1))

  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/bloom/settings.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: { try { root.storedTheme = JSON.parse(text()).theme || "omarchy" } catch (e) {} }
  }

  function occupied(id) {
    const values = Hyprland.workspaces.values
    for (let i = 0; i < values.length; ++i) {
      const w = values[i]
      if (w.id === id && w.monitor && w.monitor.name === root.screen?.name)
        return w.toplevels.values.length > 0
    }
    return false
  }

  function activate(settings) {
    if (!screen) return
    const p = root.mapToGlobal(root.width / 2, root.height / 2)
    if (service) service.toggleAt(p.x, p.y, screen.name, settings, bar.position, bar.barSize)
    else Quickshell.execDetached(["quickshell", "-n", "-p", "/usr/share/omarchy/shell/shell.qml", "ipc", "call", moduleName, "toggleAt", String(p.x), String(p.y), screen.name, String(settings), bar.position, String(bar.barSize)])
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      const name = event ? String(event.name) : ""
      if (name === "workspacev2" || name === "moveworkspacev2" || name === "changeworkspaceid") {
        Hyprland.refreshMonitors(); Hyprland.refreshWorkspaces()
      }
    }
  }

  BarIconButton {
    id: button
    bar: root.bar
    tooltipText: "Bloom — click to open, right-click for settings"
    onPressed: function(button) {
      if (button === Qt.LeftButton || button === Qt.RightButton) root.activate(button === Qt.RightButton)
    }
    iconComponent: Component {
      Item {
        width: 16; height: 16
        Repeater {
          model: 5
          Rectangle {
            required property int index
            readonly property bool isCurrent: root.current === index + 1
            readonly property real a: -Math.PI / 2 + index * Math.PI * 2 / 5
            readonly property real d: isCurrent ? 4.4 : 3.6
            width: d; height: d; radius: d / 2
            x: 8 + 5.4 * Math.cos(a) - d / 2
            y: 8 + 5.4 * Math.sin(a) - d / 2
            color: isCurrent ? root.accent : button.foreground
            opacity: isCurrent || root.occupied(index + 1) ? 1 : 0.55
          }
        }
        Rectangle {
          visible: root.current > 5 || root.current < 1
          width: 4.4; height: 4.4; radius: width / 2
          anchors.centerIn: parent
          color: root.accent
        }
      }
    }
  }
}
