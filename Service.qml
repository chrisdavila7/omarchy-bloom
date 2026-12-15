import QtQuick
import "."
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons as Host
import "Geometry.js" as G
import "ColumnGeometry.js" as CG
import "Onboarding.js" as OB
import "Triggers.js" as TR
import "Pinned.js" as PN
import "Support.js" as SP
import "HyprLook.js" as HL
import "Light.js" as LT
import "XMon.js" as XM

// Bloom: a mouse-first workspace switcher grown from the cursor as one smoked-glass object.
// A hub, a continuous ring of wedge petals (workspaces) and, on hover, window chips on the petal's outer edge.
// A vertical layout (an Omarchy-style workspace column) and a horizontal one (the same slots as a row) are available as a global setting.
Item {
    id: root
    property var shell: null
    property var manifest: null

    // Theme.qml: every size, colour and duration (th), the glass / light rules and the Inter font.
    readonly property QtObject theme: Theme { svc: root }
    readonly property QtObject th: theme

    // ---------------------------------------------------------------- Hyprland look
    // One batched read (`backend.py hypr` = a single hyprctl --batch: animation leaves + beziers, active_opacity, shadow, blur) at
    // startup, after every Hyprland config reload (rawEvent `configreloaded`) and in the background after each open (refreshLook: `hyprctl eval`,
    // which HyprMod uses for live edits, fires no event at all). An open always draws from the cached look first, never waiting for the read. HyprLook.js resolves it into
    // root.look: animation scale + curve, glass opacity / blur density (root.ga) and the shadow. Until the first answer (or if
    // hyprctl fails) the look is Bloom's own: scale 1, easeOutQuint, no opacity change, no shadow, strong blur.
    // Omarchy's theme mode (`mode = "light"|"dark"` in the current theme's colors.toml); empty = decide from the background colour
    property string hostMode: ""
    FileView {
        id: modeFile
        path: Host.Color.currentThemePath ? Host.Color.currentThemePath + "/colors.toml" : ""
        watchChanges: true; printErrors: false
        onLoaded: root.hostMode = LT.parseMode(text())
        onLoadFailed: root.hostMode = ""
        onFileChanged: reload()
    }
    Connections { target: Host.Color; function onBackgroundChanged() { modeFile.reload() } }
    property var hyprRaw: null
    property string hyprSig: ""
    readonly property var look: HL.resolve(hyprRaw)
    function reloadLook() { if (!hyprProc.running) hyprProc.running = true; else hyprAgain = true }
    property bool hyprAgain: false
    property real lastLookRead: 0
    // Background re-read at each open: never overlaps a running read and is rate-limited, so rapid toggles spawn at most one process per 500 ms.
    // A changed answer replaces hyprRaw: durations and curves apply from the next animation, fill alpha / blur density crossfade (fillOpacity, fillBlur).
    function refreshLook() { if (hyprProc.running || Date.now() - lastLookRead < 500) return; reloadLook() }
    // glass fill inputs, eased so a live change (HyprMod) crossfades the open Bloom instead of jumping
    property real fillOpacity: look.opacity
    property real fillBlur: look.blurStrength
    Behavior on fillOpacity { NumberAnimation { duration: root.dur(200); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
    Behavior on fillBlur { NumberAnimation { duration: root.dur(200); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
    // glass fill alpha for a Bloom base alpha: blur density, then active_opacity, never under the blur threshold (HyprLook.fill)
    function ga(base) { return HL.fill({ opacity: fillOpacity, blurStrength: fillBlur }, base + (1 - base) * 0.3 * th.lk) }   // light glass is denser: it has no darkness to hide the wallpaper
    // same without the blur-density boost (the seams: near-black hairlines that must stay hairlines)
    function gs(base) { return HL.fill({ opacity: fillOpacity, blurStrength: fillBlur }, base, true) }
    Process {
        id: hyprProc
        command: ["python3", "-B", root.backend, "hypr"]
        stdout: StdioCollector { id: hyprOut }
        stderr: StdioCollector { id: hyprErr }
        onExited: function (code) {
            root.lastLookRead = Date.now()
            if (code === 0 && hyprOut.text !== root.hyprSig) try { const v = JSON.parse(hyprOut.text); root.hyprSig = hyprOut.text; root.hyprRaw = v } catch (e) { console.warn("Bloom look: " + e) }
            else if (code !== 0) console.warn("Bloom look: " + hyprErr.text)
            if (root.hyprAgain) { root.hyprAgain = false; root.reloadLook() }
        }
    }
    Timer { id: lookTimer; interval: 150; onTriggered: root.reloadLook() }   // a reload fires several events: read once

    // ---- glyph font. Omarchy's bar draws the layout glyphs (U+F14FB / U+F0765 / U+F0536) and Bloom the gear (U+F0493) in
    // Style.fontFamily, the fontconfig "monospace" alias, which only reaches a Nerd Font through fallback. Bloom asks
    // fontconfig once which installed families really contain all four code points and draws them in that family
    // (the shell's own family first when it qualifies). If none qualifies (no Nerd Font installed) the current slot
    // shows its number plus the accent tick, and the gear a plain symbol, instead of a missing-glyph box.
    property string glyphFamily: Host.Style.fontFamily || "monospace"
    property bool glyphOk: true            // stays true until fontconfig answered with an empty list
    function pickGlyphFont(text) {
        const fams = String(text || "").split("\n").map(x => x.trim()).filter(x => x.length > 0)
        if (fams.length === 0) { glyphOk = false; return }
        const own = [Host.Style.fontFamily, Host.Style.resolvedFontFamily]
        let pick = fams.find(f => own.includes(f)) || fams.find(f => /nerd/i.test(f)) || fams[0]
        glyphFamily = pick; glyphOk = true
    }
    Connections { target: Host.Style; function onResolvedFontFamilyChanged() { glyphProc.running = true } }
    Process {
        id: glyphProc
        command: ["fc-list", "-f", "%{family[0]}\\n", ":charset=f14fb f0765 f0536 f0493"]
        stdout: StdioCollector { id: glyphOut }
        onExited: function (code) { if (code === 0) root.pickGlyphFont(glyphOut.text) }
    }

    // ------------------------------------------------------------ layout setting
    // Settings, persisted in ~/.local/state/bloom/settings.json as {"layout": "bloom"|"vertical"|"horizontal", "theme": "neutral"|"omarchy"}.
    // layoutMode = the setting; lm = the layout the open switcher is showing (follows layoutMode when the
    // switcher is closed, or through the morph while it is open).
    readonly property string settingsDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/bloom"
    readonly property string settingsPath: settingsDir + "/settings.json"
    property string layoutMode: "bloom"
    // Theme setting: "omarchy" (default, matchTheme on) | "neutral"; settings.json key "theme"
    property string themeMode: "omarchy"
    function validTheme(n) { return n === "neutral" || n === "omarchy" }
    function setTheme(name) {
        if (!validTheme(name)) return false
        if (name !== themeMode) { themeMode = name; persistSettings() }
        return true
    }
    property string lm: "bloom"
    readonly property bool vert: lm !== "bloom"     // a rail of slots (column or row) instead of the ring
    // The drawn rail is a row. Kept while the rail morphs into the ring, so a row does not turn into a column on its way out.
    property bool horiz: false
    onLmChanged: if (lm !== "bloom") horiz = lm === "horizontal"
    function validLayout(n) { return n === "bloom" || n === "vertical" || n === "horizontal" }
    function setLayout(name) {
        if (!validLayout(name)) return false
        const changed = name !== layoutMode
        layoutMode = name
        if (changed) persistSettings()
        if (shown && active) requestMorph(); else applyLayout()
        return true
    }
    function applyLayout() { if (!shown) { lm = layoutMode; vK = vert ? 1 : 0 } }
    // ---- morph: vK = how much of a rail the drawn switcher is (0 bloom .. 1 column / row), animated; lm flips at the start.
    // turning: column <-> row, where vK stays 1 and the slots glide to their new places instead
    property real vK: 0
    property bool morphing: false
    property bool turning: false
    NumberAnimation { id: morphAnim; target: root; property: "vK"; duration: root.dur(root.th.morphMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve
        onFinished: { root.morphing = false; root.turning = false; if (root.shown && root.active && root.lm !== root.layoutMode) root.requestMorph() } }
    Timer { id: morphTimer; interval: th.morphWaitMs; onTriggered: root.startMorph() }
    function requestMorph() {
        if (!shown || !active || lm === layoutMode || morphing || morphTimer.running) return
        // chips and bands retract into their slot / petal first, then everything moves
        hovered = -1; pressedIdx = -1
        revealTimer.stop(); hideTimer.stop()
        const wait = chipList.count > 0 || leaveList.count > 0
        if (revealed >= 0) { if (chipList.count > 0) setReveal(-1); else applyReveal(-1) }
        morphing = true
        if (wait) morphTimer.restart(); else startMorph()
    }
    function startMorph() {
        if (!shown || !active) { morphing = false; return }
        if (revealed >= 0 || chipList.count > 0) { swapTimer.stop(); applyReveal(-1) }
        turning = vert && layoutMode !== "bloom"
        lm = layoutMode
        clockAnim.stop(); clock = clockTotal
        rimPos = horiz ? px : py
        morphAnim.stop(); morphAnim.from = vK; morphAnim.to = vert ? 1 : 0; morphAnim.start()
    }
    property bool hintsOn: true
    property int hintOpens: 0 // retained for compatibility
    property var learned: OB.progress(null, false, false)
    property var hintShows: OB.progress(null, false, true)
    property bool hintReady: false
    property var hintSeen: ({})
    property bool ipcTriggerSeen: false
    // Pinned workspaces: 'auto' (follows the Omarchy bar, see Pinned.js) | 3 | 5 | 10; settings.json key "pinned"
    property var pinnedSetting: "auto"
    property var barWsCount: null
    readonly property int pinnedCount: PN.resolve(pinnedSetting, barWsCount)
    readonly property string pinnedSource: pinnedSetting !== "auto" ? "setting" : barWsCount ? "bar" : "default"
    function setPinned(v) {
        const n = PN.valid(v)
        if (n === null) return false
        if (n !== pinnedSetting) { pinnedSetting = n; persistSettings(); reflowWorkspaces() }
        return true
    }
    // the open ring follows a changed count at once (ids are rebuilt from windows + the new pinned range)
    function reflowWorkspaces() {
        if (!shown || !active) return
        hovered = -1; pressedIdx = -1; revealTimer.stop(); hideTimer.stop()
        if (revealed >= 0) applyReveal(-1)
        frozen = []; extendWorkspaces()
        const ci = frozen.indexOf(currentWs)
        anchorIdx = ci >= 0 ? ci : 0
        const mid = ci >= 0 ? baseMid(ci) : -Math.PI / 2
        aimRaw = mid; aimAngle = mid
    }
    FileView {
        id: shellFile
        path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/shell.json"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: root.barWsCount = PN.barCount(text())
        onLoadFailed: root.barWsCount = null
    }
    // Unsupported setup (Bloom needs Hyprland >= 0.55 with a Lua config): probed once at start (Support.js)
    property string supportState: "pending"      // pending | ok | unsupported | unknown
    property string supportReason: ""
    property string unsupportedNoticeFor: ""     // Bloom version the notification was shown for (settings.json)
    property bool settingsReady: false
    property bool welcomePending: false
    property int supportTries: 0
    readonly property bool unsupported: supportState === "unsupported"
    readonly property string bloomVersion: manifest && manifest.version ? String(manifest.version) : "unknown"
    function guardUnsupported() { if (!unsupported) return false; toast(SP.TITLE); return true }
    function afterProbe() {
        if (supportState === "pending" || !settingsReady) return
        if (welcomePending) { welcomePending = false; if (!unsupported) welcome() }
        if (unsupported && SP.shouldNotify(unsupportedNoticeFor, bloomVersion)) {
            unsupportedNoticeFor = bloomVersion
            Quickshell.execDetached(["notify-send", "-a", "Bloom", SP.TITLE, SP.message(supportReason)])
            writeSettings()
        }
    }
    Process {
        id: supportProc
        command: ["sh", "-c", 'command -v hyprctl >/dev/null 2>&1 || { echo nohyprctl; exit 0; }; timeout 3s hyprctl -j version 2>/dev/null; printf "\\n---\\n"; timeout 3s hyprctl eval "return 1" 2>&1']
        stdout: StdioCollector { id: supportOut }
        onExited: function () {
            const r = SP.check(supportOut.text)
            root.supportTries += 1
            if (r.state === "unsupported" && r.reason !== "nohyprctl" && root.supportTries < 2) { supportRetry.restart(); return }   // a busy compositor can miss one probe
            root.supportState = r.state; root.supportReason = r.reason
            root.afterProbe()
        }
    }
    Timer { id: supportRetry; interval: 3000; onTriggered: supportProc.running = true }
    function learn(action) {
        if (learned[action]) return
        const next = Object.assign({}, learned); next[action] = true; learned = next; persistSettings()
    }
    function setHints(on) {
        if (on !== true && on !== false) return false
        hintReady = false
        hintsOn = on
        if (on) { learned = OB.progress(null, false, false); hintShows = OB.progress(null, false, true); hintSeen = ({}); hintOpens = 0 }
        Qt.callLater(() => { hintReady = true })
        persistSettings(); return true
    }
    function beginHints() { hintSeen = ({}); hintOpens += 1; persistSettings() }
    readonly property string contextualHint: OB.hint(hintsOn, learned, hintShows, hintSeen,
        hovered >= 0, hovered >= 0 && hovered !== settingsIndex && winCount(wsAt(hovered)) > 0,
        hoverWell, settingsOpen || flying || !shown || !active || !hintReady, vert, dragging, placeEligible)
    onContextualHintChanged: {
        const key = contextualHint
        if (!key || hintSeen[key]) return
        Qt.callLater(() => {      // deferred: hintShows/hintSeen feed contextualHint itself (binding loop otherwise)
            if (hintSeen[key]) return
            const seen = Object.assign({}, hintSeen); seen[key] = true; hintSeen = seen
            const counts = Object.assign({}, hintShows); counts[key] += 1; hintShows = counts
            persistSettings()
        })
    }
    // A drag is in progress, the pointer is on the revealed petal (or its chip corridor) but not over a chip yet, and
    // some chip there accepts side-by-side placement (same rule as insertionAt).
    readonly property bool placeEligible: {
        if (!dragging || !chipsOpen || revealed < 0 || revealed === settingsIndex || insIdx >= 0) return false
        if (!(hovered === revealed || inRevealRegion(px, py))) return false
        const n = chipList.count; modes
        for (let j = 0; j < n; j++) {
            const w = chipList.get(j)
            if (w.address !== dragAddr && !w.floating && !w.fullscreen && !w.grouped && modes[String(w.ws)] === "dwindle") return true
        }
        return false
    }
    function persistSettings() { settingsTimer.restart() }
    Timer { id: settingsTimer; interval: th.settingsDebounceMs; onTriggered: root.writeSettings() }
    function writeSettings() {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && printf "%s\\n" "$2" > "$3.tmp" && mv "$3.tmp" "$3"', "sh", settingsDir, JSON.stringify({ layout: layoutMode, theme: themeMode, hints: hintsOn, hintOpens: hintOpens, learned: learned, hintShows: hintShows, ipcTriggerSeen: ipcTriggerSeen, pinned: pinnedSetting, gesture: gestureSetting || null, mouse: mouseSetting || null, unsupportedNoticeFor: unsupportedNoticeFor }), settingsPath])
    }
    FileView {
        id: settingsFile
        path: root.settingsPath
        printErrors: false
        onLoaded: {
            root.learned = OB.progress(null, true, false)
            root.hintShows = OB.progress(null, true, true)
            try {
                const o = JSON.parse(text())
                if (root.validTheme(o.theme)) root.themeMode = o.theme
                if (root.validLayout(o.layout)) { root.layoutMode = o.layout; root.applyLayout() }
                root.learned = OB.progress(o.learned, true, false)
                root.hintShows = OB.progress(o.hintShows, true, true)
                root.ipcTriggerSeen = o.ipcTriggerSeen === true
                const pv = PN.valid(o.pinned); root.pinnedSetting = pv === null ? "auto" : pv
                const gv = TR.validGesture(o.gesture); root.gestureSetting = gv === null ? "" : gv
                const mv = TR.validMouse(o.mouse); root.mouseSetting = mv === null ? "" : mv
                root.unsupportedNoticeFor = typeof o.unsupportedNoticeFor === "string" ? o.unsupportedNoticeFor : ""
                if (typeof o.hints === "boolean") root.hintsOn = o.hints
                if (Number.isInteger(o.hintOpens) && o.hintOpens >= 0) root.hintOpens = o.hintOpens
            } catch (e) { console.warn("Bloom: settings.json: " + e) }
            root.settingsReady = true; root.afterProbe()
        }
        // No settings file at all = a fresh install: say hello once (the file written below makes it never repeat)
        onLoadFailed: function (error) { if (error === FileViewError.FileNotFound) root.welcomePending = true; root.settingsReady = true; root.afterProbe() }
    }
    // ---- triggers: Bloom writes ONLY its own bloom-triggers.lua (Triggers.js), after the user picked something; the user
    // includes it once from bindings.lua. Bloom never edits the user's own Hyprland files (it only reads them to detect state).
    // Saved choice (settings.json "gesture": off | 3up | 4up, "mouse": off | super-middle | super-alt-middle); "" = never chosen,
    // then Settings shows what the user's own lines already provide (manualGesture / manualMouse), else off.
    property string gestureSetting: ""
    property string mouseSetting: ""
    readonly property string hyprDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/hypr"
    readonly property string triggersPath: hyprDir + "/" + TR.FILE
    property var triggerScan: null            // {include, manual, file, fingers} from the read-only scan of hypr/*.lua
    property var rawBinds: []
    property var detectedBinds: null
    property var detectedTouchpad: null
    property bool applying: false
    property var pendingPick: null
    readonly property string triggerState: TR.state(triggerScan)       // unknown | fresh (not included yet) | included
    readonly property bool triggerIncluded: triggerState === "included"
    readonly property bool triggerManual: TR.manual(triggerScan, rawBinds)     // the user's own Bloom lines are in their config
    readonly property bool triggerFile: triggerScan ? triggerScan.file : false
    readonly property string triggersFile: !triggerFile ? "missing" : triggerIncluded ? "included" : "managed"
    readonly property string manualGesture: TR.manualGesture(triggerScan)
    readonly property string manualMouse: TR.manualMouse(rawBinds)
    readonly property string gestureShown: gestureSetting || manualGesture || "off"
    readonly property string mouseShown: mouseSetting || manualMouse || "off"
    // Lua binds are opaque to hyprctl (dispatcher "__lua"); a bind counts as Bloom's only by its description (see Onboarding.js).
    readonly property string triggerStatus: detectedBinds && detectedBinds.confirmed ? detectedBinds.confirmed + " ✓"
        : detectedBinds && detectedBinds.labeled ? detectedBinds.labeled + " ✓"
        : ipcTriggerSeen ? "Gesture or script" : "Not set"
    function detectTriggers() {
        if (!devicesProc.running) devicesProc.running = true
        if (!bindsProc.running) bindsProc.running = true
        if (!scanProc.running) { scanProc.command = ["sh", "-c", TR.SCAN, "sh", hyprDir]; scanProc.running = true }
    }
    function mouseInUse(name) { return name !== mouseShown && TR.inUse(rawBinds, name) }
    function setGesture(name) { return TR.validGesture(name) === null ? "gesture must be off, 3up or 4up" : pickTrigger("gesture", name) }
    function setMouse(name) { return TR.validMouse(name) === null ? "mouse must be off, super-middle or super-alt-middle" : pickTrigger("mouse", name) }
    // A trigger the user's own lines provide is not Bloom's to add or remove: it maps to "off" in the managed set.
    function managedG(v) { return v === manualGesture ? "off" : (v || "off") }
    function managedM(v) { return v === manualMouse ? "off" : (v || "off") }
    // Returns "" when accepted (applied asynchronously; the choice is saved once Hyprland accepted it), else the reason.
    function pickTrigger(kind, name) {
        const gest = kind === "gesture"
        if (triggerState === "unknown") return "can't read your Hyprland config yet"
        if (!triggerIncluded) return "add the line to bindings.lua first"       // before it is included the only action is copying the line
        if (applying) return "busy"
        if (name === (gest ? gestureShown : mouseShown)) return ""
        if (name === "off" && (gest ? manualGesture : manualMouse)) return "defined in bindings.lua, remove it there to turn it off"
        if (!gest && name !== "off" && mouseInUse(name)) return "that mouse combo is in use"
        if (gest && name !== "off" && detectedTouchpad !== true) return "no touchpad found"
        const newG = gest ? name : gestureSetting, newM = gest ? mouseSetting : name
        const pl = TR.plan({ oldG: managedG(gestureSetting), oldM: managedM(mouseSetting), newG: managedG(newG), newM: managedM(newM), first: !triggerFile })
        pendingPick = { g: newG, m: newM }
        applying = true
        // Gesture first (the only step Hyprland can refuse: a gesture shadowed by another is not saved), then the bind (removed live only when a fresh binds read shows
        // exactly one bind on the combo, Bloom's managed one; see Triggers.js), then the file.
        applyProc.command = ["sh", "-c", TR.APPLY, "sh"].concat(TR.applyArgs(pl, hyprDir, TR.fileText(managedG(newG), managedM(newM)), triggersPath))
        applyProc.running = true
        return ""
    }
    function afterApply(code, out) {
        const p = pendingPick; pendingPick = null
        if (!p) return
        if (code === 0) {
            gestureSetting = p.g; mouseSetting = p.m; persistSettings()
            // an old trigger Bloom cannot prove it registered (lost in a reload) is left alone until the next reload
            toast(TR.parseApply(out).deferred ? "Saved. The old shortcut stays until the next hyprctl reload" : "Trigger updated")
        } else toast(code === 3 ? "Couldn't apply: " + TR.errorLine(out) : "Couldn't write " + TR.FILE)
        detectTriggers()
    }
    // The only setup action: copy the one include line (Bloom never edits bindings.lua).
    function copyInclude() {
        Quickshell.execDetached(["wl-copy", "--", TR.INCLUDE_TEXT])
        toast("Copied. Add it to ~/.config/hypr/bindings.lua once")
    }
    Process {
        id: devicesProc
        command: ["timeout", "3s", "hyprctl", "-j", "devices"]
        stdout: StdioCollector { id: devicesOut }
        onExited: function(code) {
            root.detectedTouchpad = null
            if (code === 0) try { root.detectedTouchpad = OB.touchpad(JSON.parse(devicesOut.text)) } catch(e) {}
        }
    }
    Process {
        id: bindsProc
        command: ["timeout", "3s", "hyprctl", "-j", "binds"]
        stdout: StdioCollector { id: bindsOut }
        onExited: function(code) {
            root.detectedBinds = null
            if (code === 0) try { const b = JSON.parse(bindsOut.text); root.rawBinds = b; root.detectedBinds = OB.inspect(b) } catch(e) {}
        }
    }
    Process {
        id: scanProc
        stdout: StdioCollector { id: scanOut }
        onExited: function(code) {
            root.triggerScan = code === 0 ? TR.parseScan(scanOut.text) : null
        }
    }
    Process {
        id: applyProc
        stdout: StdioCollector { id: applyOut }
        onExited: function(code) { root.applying = false; root.afterApply(code, applyOut.text) }
    }
    readonly property color widgetAccent: th.hostLight ? th.themeAccentLight : th.accent   // the bar icon sits on the host's bar: a light bar needs the dark accent whatever Bloom's own theme setting is
    function welcome() {
        writeSettings()
        welcomeProc.running = true
    }
    // notify-send with an action blocks (--wait) and prints the chosen action's name; the daemon advertises 'actions'
    Process {
        id: welcomeProc
        command: ["notify-send", "-a", "Bloom", "--action=try=Try it now", "--action=copy=Copy setup", "--wait", "Bloom is installed",
                  "Open it from the bar icon, or try it now. Copy setup copies the one line that lets you pick a gesture or mouse button in Settings."]
        stdout: StdioCollector { id: welcomeOut }
        onExited: function () {
            if (welcomeOut.text.trim() === "copy") root.copyInclude()
            else if (welcomeOut.text.trim() === "try") root.openFocusedCenter()
        }
    }
    Component.onCompleted: { Quickshell.execDetached(["mkdir", "-p", root.settingsDir]); glyphProc.running = true; detectTriggers(); supportProc.running = true; reloadLook() }
    Component.onDestruction: if (settingsTimer.running) { settingsTimer.stop(); writeSettings() }

    // ------------------------------------------------------------------ state
    readonly property int persistentWorkspaces: pinnedCount
    readonly property string backend: decodeURIComponent(String(Qt.resolvedUrl("backend.py")).replace(/^file:\/\//, ""))
    property bool shown: false           // panels mapped
    property bool active: false          // open target (false while folding)
    property bool pending: false
    property real clock: 0               // animation clock in ms; drives every unfold
    property bool phaseReduced: false    // the running open / close is the short fade (latched at open and at close; see closeBloom)
    readonly property real clockTotal: phaseReduced ? th.reducedFadeMs : vert ? Math.max(colDistance(0), colDistance(itemCount - 1)) * th.colStagger + th.petalMs : (count - 1) * th.stagger + th.petalMs
    property var targetScreen: null
    property string monitorName: ""
    // curX/curY = the pointer at open (kept 28 px from the edge). The vertical and horizontal layouts are centred on it; the bloom's hub (bhx/bhy)
    // is that point clamped inward so the whole ring incl. hover growth stays on screen. hx/hy = the hub of what is drawn now
    // (they glide between the two during a layout morph).
    property real curX: 0
    property real curY: 0
    readonly property var bloomHub: G.hubClamp(curX, curY, G.ringExtent(count, th), usable, th.edgeMargin)
    readonly property real bhx: bloomHub.x
    readonly property real bhy: bloomHub.y
    readonly property real hx: curX + (bhx - curX) * (1 - vK)
    readonly property real hy: curY + (bhy - curY) * (1 - vK)
    property real sw: 1280
    property real sh: 800
    // Zones reserved on this monitor by layer-shell bars (Omarchy's bar): Hyprland monitor `reserved` = [left, top, right, bottom].
    // Read natively from the already-synced monitor object (no extra process, no latency on open; it follows monitor events
    // through Hyprland.refreshMonitors()). All clamping (hub, column, chips, card, toast) uses `usable`, the screen minus these.
    readonly property var reserved: {
        const m = Hyprland.monitors.values.find(x => x.name === monitorName)
        const r = m && m.lastIpcObject ? m.lastIpcObject.reserved : null
        return r && r.length >= 4 ? [r[0], r[1], r[2], r[3]] : [0, 0, 0, 0]
    }
    readonly property var usable: G.area(sw, sh, reserved)
    property real driftX: 0
    property real driftY: 0
    property real px: 0
    property real py: 0
    property bool inputReady: false

    property var frozen: []
    property int currentWs: 1
    property var windows: []             // [{address,ws,title,cls,floating,fullscreen,grouped}]
    property var modes: ({})
    property var usedIds: []
    property var busyIds: []             // workspaces Hyprland reports with windows (any monitor)
    property var overrides: ({})         // optimistic moves: address -> {ws, until}
    readonly property int count: frozen.length + 1

    property int hovered: -1
    property int revealed: -1
    property int pressedIdx: -1
    property bool hoverWell: false          // pointer over the centre well (bloom): click = new workspace, drop = move there
    property bool pressedWell: false
    property int pulse: -1
    property bool chipsOpen: false
    property int hoverChip: -1
    property real aimRaw: -Math.PI / 2
    property real aimAngle: -Math.PI / 2
    property bool aimHold: false
    // frame-driven: shortest-path approach to aimRaw, speed-capped, no overshoot; runs only while open and off-target
    FrameAnimation {
        running: root.shown && Math.abs(G.wrap(root.aimRaw - root.aimAngle)) > 0.0005
        onTriggered: {
            if (root.th.reduced) { root.aimAngle = root.aimRaw; return }
            const d = G.wrap(root.aimRaw - root.aimAngle)
            const dt = Math.min(frameTime, 0.05)
            const maxStep = root.th.aimMaxDegPerSec * Math.PI / 180 * dt
            const step = Math.min(Math.abs(d), maxStep, Math.abs(d) * (1 - Math.exp(-root.th.aimEaseRate * dt)) + 0.0005)
            root.aimAngle += (d < 0 ? -step : step)
        }
    }
    Behavior on driftX { SpringAnimation { spring: th.driftSpring; damping: th.driftDamping; epsilon: 0.05 } }
    Behavior on driftY { SpringAnimation { spring: th.driftSpring; damping: th.driftDamping; epsilon: 0.05 } }

    // drag
    property string dragAddr: ""
    property var dragWin: null
    property int dragSrcWs: -1
    property int dragSrcSlot: -1
    property int dragSrcPetal: -1
    property real downX: 0
    property real downY: 0
    property bool dragging: false
    property bool flying: false
    property real gx: 0
    property real gy: 0
    property int insIdx: -1
    property string insSide: ""
    property real fadeGhost: 1
    // cross-monitor drag (XMon.js, XMonStrip.qml): the shared edges of this monitor, snapshotted at drag start; the strip of
    // the neighbour whose edge the pointer is near (xIdx = index into xSegs, -1 = none) with its geometry (global px), the
    // workspaces it lists (xIds / xInfo: id, window count, current), the slot under the pointer (xHover), the slot that
    // pulses after a drop, and the check that Hyprland really moved the window.
    property var xSegs: []
    property int xIdx: -1
    property var xLayout: null
    property var xInfo: []
    property var xIds: []
    property int xHover: -1
    property int xPulse: -1
    property var xVerify: null
    readonly property real originX: targetScreen ? targetScreen.x : 0     // panel-local px -> global logical px
    readonly property real originY: targetScreen ? targetScreen.y : 0

    // toast
    property string toastText: ""
    property bool toastShown: false

    // ------------------------------------------------------------- geometry
    // always a complete ring at a fixed orientation (workspace 1 at 12 o'clock, Settings last): it never rotates
    readonly property var arc: G.fullArc()
    readonly property real ringK: G.ringScale(count, th)
    readonly property var lay: G.layout(count, arc, th, ringK)
    // vertical / horizontal layout: items = workspaces, then Settings. The full rail is centered at open.
    property int anchorIdx: 0
    readonly property int itemCount: frozen.length + 1
    readonly property int settingsIndex: frozen.length
    function blockOf(id) { return Math.floor((id - 1) / 10) }
    function wsLabel(id) { const s = (id - 1) % 10 + 1; return s === 10 ? "0" : String(s) }
    readonly property var colBreaks: {
        const b = []
        for (let i = 1; i < frozen.length; i++) if (blockOf(frozen[i]) !== blockOf(frozen[0]) && blockOf(frozen[i - 1]) === blockOf(frozen[0])) { b.push(i); break }
        b.push(frozen.length)       // separator before Settings
        return b
    }
    readonly property var colLay: (horiz ? CG.row : CG.column)(hx, hy, itemCount, anchorIdx, usable, th, colBreaks)
    property real rimPos: 0             // smoothed pointer y (x in a row) driving the rail's rim catch
    Behavior on rimPos { NumberAnimation { duration: root.hdur(th.aimMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
    readonly property real vigX: hx + (colLay.x + colLay.width / 2 - hx) * vK
    readonly property real vigY: hy + (colLay.y + colLay.height / 2 - hy) * vK
    // layout glyph of the current workspace, read natively (files under ~/.local/state/omarchy/workspace-layouts)
    readonly property string omarchyState: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/omarchy/workspace-layouts"
    property string wsFileMode: ""
    property string defFileMode: ""
    property bool defFileExists: false
    readonly property string activeMode: wsFileMode || (defFileExists ? defFileMode : "") || modes[String(currentWs)] || "dwindle"
    function modeGlyph(m) { return m === "scrolling" ? th.glyphScrolling : (m === "floating" ? th.glyphFloating : th.glyphDwindle) }
    FileView {
        id: wsModeFile
        path: root.omarchyState + "/" + root.currentWs + ".lua"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { const m = /mode = "([a-z]*)"/.exec(text()); root.wsFileMode = m ? m[1] : "" }
        onLoadFailed: root.wsFileMode = ""
    }
    FileView {
        id: defModeFile
        path: root.omarchyState + "/default.lua"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { const m = /default = "([a-z]*)"/.exec(text()); root.defFileMode = m ? m[1] : ""; root.defFileExists = true }
        onLoadFailed: { root.defFileMode = ""; root.defFileExists = false }
    }
    function reloadModes() { wsModeFile.reload(); defModeFile.reload() }
    // reduced motion: the unfold collapses to one short fade (prog stays 1, opacity follows the clock)
    // the plain-symbol fallback gear (no Nerd Font installed) is a small glyph in text fonts: draw it larger so it matches the cog's visual size
    function gearPx(px) { return glyphOk ? px : Math.round(px * th.gearFallbackScale) }
    // durations: dur() follows the full Hyprland animation scale, hdur() (hover / press / rim catch / aim) the clamped one
    function dur(ms) { return th.reduced ? 0 : ms * th.animScale }
    function hdur(ms) { return th.reduced ? 0 : ms * look.hoverScale }
    // reduced motion keeps a short fade (th.reducedChipMs) for things that appear / disappear (chips, bands, settings card) instead of popping
    function fdur(ms) { return th.reduced ? th.reducedChipMs : ms * th.animScale }
    function openFade(prog, k) { return phaseReduced ? Math.max(0, Math.min(1, clock / Math.max(1, clockTotal))) : Math.max(0, Math.min(1, prog * k)) }
    // the rail's groups (slots joined by hairlines; separators between groups): each is one glass silhouette
    readonly property var colGroups: {
        const L = colLay, out = []
        let st = 0
        for (let i = 1; i <= L.count; i++) if (i === L.count || L.isBreak[i]) {
            const at = L.offsets[st], len = L.offsets[i - 1] + L.size - at
            out.push(L.horizontal ? { x: L.x + at, y: L.y, w: len, h: L.size } : { x: L.x, y: L.y + at, w: L.size, h: len }); st = i
        }
        return out
    }
    // Unfold easing: Hyprland's layersIn bezier (th.curveIn) forward when opening; closing mirrors layersOut's (1 - ease(1 - t)) so the
    // petals leave fast and settle softly into the hub, like Hyprland's own layer close. If the bezier itself overshoots (y > 1) so does the unfold.
    function unfoldEase(t) { return active ? HL.ease(th.curveIn, t) : 1 - HL.ease(th.curveOut, 1 - t) }
    function colDistance(i) {
        const c = CG.itemCenter(colLay, i)
        return c ? Math.hypot(c.x - (colLay.x + colLay.width / 2), c.y - (colLay.y + colLay.height / 2)) / (th.slotSize + th.slotGap) : 0
    }
    function petalProg(i, clk) {
        if (phaseReduced) return 1
        if (vert) {   // rail: slots unfold outward from the rail center
            const tv = Math.max(0, Math.min(1, (clk - colDistance(i) * th.colStagger) / th.petalMs))
            return unfoldEase(tv)
        }
        const t = Math.max(0, Math.min(1, (clk - i * th.stagger) / th.petalMs))
        return unfoldEase(t)
    }
    function baseMid(i) { const b = arc.span / count; return arc.start + arc.dir * (i + 0.5) * b }
    function wsAt(i) { return i === frozen.length ? -1 : frozen[i] }   // the last item is Settings (no workspace)
    function winCount(id) { let n = 0; for (const w of windows) if (w.ws === id) n++; return n }
    function winsOf(id) { return windows.filter(w => w.ws === id) }

    // Slots of the revealed petal's chips: stable (fully grown radius, base mid angle)
    // Chip arc: concentric with the dial, chipEdgeGap beyond the hovered petal's grown edge to the chip's inner edge
    readonly property real chipR0: th.outerR * ringK + th.hoverGrow + th.chipEdgeGap + th.chipSize / 2
    readonly property var slots: revealed < 0 ? [] : (vert ? CG.chipSlots(colLay, revealed, chipList.count, usable, th) : G.chipSlots(chipList.count, baseMid(revealed), chipR0, hx, hy, usable, th))
    readonly property var vRows: vert && slots.rows ? slots.rows : []
    readonly property var vSpawn: vert && revealed >= 0 && revealed < itemCount ? CG.spawnPoint(colLay, revealed, th) : null
    readonly property var railRows: {
        const out = []
        for (const s of slots) {
            let r = out[s.row]
            if (!r) { r = { r: s.r, a0: s.ang, a1: s.ang }; out[s.row] = r }
            r.a0 = Math.min(r.a0, s.ang); r.a1 = Math.max(r.a1, s.ang)
        }
        return out
    }

    function chipPanel(j) {
        const s = slots[j]
        if (!s) return Qt.point(-999, -999)
        const bx = vert ? driftX : hx + driftX, by = vert ? driftY : hy + driftY
        return Qt.point(Math.max(usable.x0 + 8 + th.chipSize / 2, Math.min(usable.x1 - 8 - th.chipSize / 2, bx + s.x)),
                        Math.max(usable.y0 + 8 + th.chipSize / 2, Math.min(usable.y1 - 8 - th.chipSize / 2, by + s.y)))
    }
    function chipAt(x, y) {
        if (!chipsOpen || revealed < 0) return -1
        const cx = hx + driftX, cy = hy + driftY
        const ok = []
        for (let j = 0; j < slots.length; j++) {
            const it = chips.chipRepeater.itemAt(j)
            ok.push(!!it && it.rise >= th.chipHitRise)
        }
        if (vert) return CG.chipHit(x - driftX, y - driftY, slots, th.chipSize / 2 + 2, ok)
        return G.chipHit(Math.hypot(x - cx, y - cy), Math.atan2(y - cy, x - cx), slots, th.chipSize / 2 + 2, ok)
    }
    function hitPetal(r, ang) {
        if (r < th.innerR * ringK - th.hitSlop) return -1
        const i = G.petalAt(r, ang, count, arc, th, ringK)
        if (i >= 0 && lay[i] && r > lay[i].ro + (i === hovered ? th.hoverGrow : 0)) return -1
        return i
    }
    // ---- layout interface (per layout: Geometry.js = bloom, ColumnGeometry.js = vertical and horizontal) ----
    // itemHit(x, y)        item under the pointer or -1
    // landingPoint(i)      where a window dropped on item i vanishes into
    // inRevealRegion(x, y) pointer is on the open chip band / the corridor to it
    // slots / chipPanel(j) / chipAt(x, y)  chip slots of the revealed item and their hit test
    function itemHit(x, y) {
        if (vert) return CG.hitTest(colLay, x - driftX, y - driftY, hovered, th)
        const cx = hx + driftX, cy = hy + driftY
        return hitPetal(Math.hypot(x - cx, y - cy), Math.atan2(y - cy, x - cx))
    }
    function landingPoint(i) {
        if (vert) { const c = CG.itemCenter(colLay, i); return c ? Qt.point(c.x + driftX, c.y + driftY) : Qt.point(hx, hy) }
        const p = G.landingPoint(hx + driftX, hy + driftY, lay, i)
        return p ? Qt.point(p[0], p[1]) : Qt.point(hx + driftX, hy + driftY)
    }
    function inRevealRegion(x, y) {
        if (vert) return revealed >= 0 && chipsOpen && vRows.length > 0 && CG.inReveal(colLay, revealed, slots, x - driftX, y - driftY, 10, th)
        const cx = hx + driftX, cy = hy + driftY
        const r = Math.hypot(x - cx, y - cy), ang = Math.atan2(y - cy, x - cx)
        if (revealed < 0 || !chipsOpen || railRows.length === 0) return false
        const mid = baseMid(revealed)
        const half = lay[revealed] ? (lay[revealed].a1 - lay[revealed].a0) / 2 : 0.3
        if (r >= th.innerR * ringK && r <= chipR0 - th.chipSize && Math.abs(G.wrap(ang - mid)) <= half + 0.12) return true
        for (const row of railRows) {
            if (!row) continue
            const c = (row.a0 + row.a1) / 2, ext = (row.a1 - row.a0) / 2 + 26 / row.r
            if (Math.abs(r - row.r) <= th.railWidth / 2 + 10 && Math.abs(G.wrap(ang - c)) <= ext) return true
        }
        return false
    }

    // ---- context text: what the living well (bloom) / caption pill (vertical, horizontal) says right now.
    // Priority: dragging (the verb the release will perform, from dropPlan) > hovered item > first-run hint > nothing (plain glass).
    function wsName(id) { return vert ? wsLabel(id) : String(id) }
    function appName(cls) {
        const e = cls ? DesktopEntries.heuristicLookup(cls) : null
        if (e && e.name) return e.name
        const c = String(cls || "").split(".").pop()
        return c.charAt(0).toUpperCase() + c.slice(1)
    }
    readonly property var ctx: {
        if (flying && dropSuccess) return { p: "Moving\u2026", s: "", kind: "drag" }
        if (dragging && dropInfo) {
            const d = dropInfo
            if (d.strip >= 0) return { p: "Move to " + String(d.dest), s: "on " + d.monitor, kind: "drag" }   // a neighbour's strip (cross-monitor)
            if (d.success && d.placing) return { p: d.side === "l" ? "Place left" : "Place right", s: appName(chipList.get(d.idx).cls), kind: "drag" }
            if (d.well) return { p: "New workspace", s: "\u2192 " + d.dest, strong: true, kind: "drag" }
            // The primary line is always what release does right now (dropPlan); the placement hint is only ever the second line.
            const tip = contextualHint === "place" ? "or on a window" : ""
            if (d.success) return tip ? { p: "Move to " + String(d.dest), s: tip, kind: "hint" } : { p: "Move to", s: String(d.dest), strong: true, kind: "drag" }
            return { p: "Cancel", s: tip, kind: tip ? "hint" : "drag" }
        }
        if (contextualHint === "switch") return { p: "Hover to peek", s: "Click to switch", kind: "hint" }
        if (contextualHint === "move") return { p: "Drag a window", s: "to move it", kind: "hint" }
        if (contextualHint === "well") return { p: "Centre", s: "new workspace", kind: "hint" }
        return { p: "", s: "", kind: "rest" }
    }
    // New workspace id: the lowest number above the persistent ones that is not shown in the ring and has no windows
    // (the original Bloom '+' rule). Never a special workspace (ids are > 0 and only plain numbers are considered).
    function newWsId() {
        const busy = {}
        for (const id of frozen) busy[id] = true
        for (const w of windows) busy[w.ws] = true
        for (const id of busyIds) busy[id] = true
        for (let i = persistentWorkspaces + 1; i < 1000; i++) if (!busy[i]) return i
        return -1
    }
    function joinWs(id) {
        if (frozen.includes(id)) return
        const ids = frozen.slice(); ids.push(id); ids.sort((a, b) => a - b); frozen = ids
    }

    // ---------------------------------------------------------- Hyprland data
    function currentOf(mon) {
        return mon && mon.activeWorkspace ? mon.activeWorkspace.id : currentWs
    }
    property string windowSig: ""
    function rebuild() {
        const mon = Hyprland.monitors.values.find(m => m.name === monitorName)
        if (!mon) return
        const monId = mon.id
        currentWs = currentOf(mon)
        const list = []
        for (const t of Hyprland.toplevels.values) {
            const o = t.lastIpcObject
            if (!o || !o.address || o.monitor !== monId || !o.mapped) continue
            const ws = o.workspace
            if (!ws || ws.id <= 0 || String(ws.name).startsWith("special:")) continue
            list.push({ address: o.address, ws: ws.id, title: o.title || "", cls: o.class || "",
                        floating: !!o.floating, fullscreen: !!o.fullscreen,
                        grouped: !!(o.grouped && o.grouped.length), x: o.at ? o.at[0] : 0, y: o.at ? o.at[1] : 0, w: o.size ? o.size[0] : 0, h: o.size ? o.size[1] : 0 })
        }
        list.sort((a, b) => a.ws - b.ws || a.x - b.x || a.y - b.y || (a.address < b.address ? -1 : 1))
        // optimistic moves stay applied until Hyprland confirms or they expire. A window sent to another monitor's strip
        // leaves this ring at once (xmon) and is decided by confirmCrossMove(), not by this list.
        const now = Date.now(), ov = Object.assign({}, overrides)
        const here = list.filter(w => !(ov[w.address] && ov[w.address].xmon && now < ov[w.address].until))
        for (const w of here) {
            const o = ov[w.address]
            if (!o) continue
            if (w.ws === o.ws) { if (o.action) learn(o.action); delete ov[w.address] }
            else if (now < o.until) w.ws = o.ws
            else { delete ov[w.address]; if (!o.xmon) toast("Move didn't apply") }    // a cross-monitor move is judged by confirmCrossMove
        }
        overrides = ov
        const nm = {}, used = [], busy = []
        for (const w of Hyprland.workspaces.values) {
            nm[String(w.id)] = (w.lastIpcObject && w.lastIpcObject.tiledLayout) || "dwindle"
            if (w.id > 0) { used.push(w.id); if (w.lastIpcObject && w.lastIpcObject.windows > 0) busy.push(w.id) }
        }
        modes = nm; usedIds = used; busyIds = busy
        const sig = here.map(w => w.address + ":" + w.ws + ":" + w.title + ":" + w.floating + w.fullscreen + w.grouped).join("|")
        if (sig !== windowSig) { windowSig = sig; windows = here }
        extendWorkspaces()
        if (!dragging && !flying) syncChips()
    }
    function extendWorkspaces() {
        const ids = frozen.slice()
        let changed = false
        if (ids.length === 0) {
            const wl = []
            for (const w of Hyprland.workspaces.values) wl.push({ id: w.id, monitor: w.monitor ? w.monitor.name : "" })
            for (const i of PN.ringIds(persistentWorkspaces, wl, monitorName)) ids.push(i)
            changed = true
        }
        for (const w of windows) if (w.ws > persistentWorkspaces && !ids.includes(w.ws)) { ids.push(w.ws); changed = true }
        if (currentWs > 0 && !ids.includes(currentWs)) { ids.push(currentWs); changed = true }
        if (changed) { ids.sort((a, b) => a - b); frozen = ids }
    }

    // Stable chip model: diff against the target instead of rebuilding delegates.
    ListModel { id: chipList }
    function syncChips() {
        const target = revealed >= 0 && revealed < frozen.length ? winsOf(wsAt(revealed)) : []
        for (let i = chipList.count - 1; i >= 0; i--)
            if (!target.some(w => w.address === chipList.get(i).address)) chipList.remove(i)
        for (let i = 0; i < target.length; i++) {
            const w = target[i]
            if (i < chipList.count && chipList.get(i).address === w.address) {
                const c = chipList.get(i)
                if (c.title !== w.title) chipList.setProperty(i, "title", w.title)
                if (c.ws !== w.ws) chipList.setProperty(i, "ws", w.ws)
                if (c.floating !== w.floating) chipList.setProperty(i, "floating", w.floating)
                if (c.fullscreen !== w.fullscreen) chipList.setProperty(i, "fullscreen", w.fullscreen)
                if (c.grouped !== w.grouped) chipList.setProperty(i, "grouped", w.grouped)
                continue
            }
            let j = -1
            for (let k = i + 1; k < chipList.count; k++) if (chipList.get(k).address === w.address) { j = k; break }
            if (j >= 0) chipList.move(j, i, 1)
            else chipList.insert(i, { address: w.address, title: w.title, cls: w.cls, ws: w.ws,
                                      floating: w.floating, fullscreen: w.fullscreen, grouped: w.grouped })
        }
    }
    property int pendingReveal: -1
    property int leaveSeq: 0
    // Keep-alive: chips of the petal being left retract on their own into it.
    ListModel { id: leaveList }
    function snapshotLeaving() {
        if (revealed < 0) return
        for (let i = 0; i < chipList.count; i++) {
            const it = chips.chipRepeater.itemAt(i)
            if (!it || it.ghosted || it.rise < 0.02) continue
            const c = chipList.get(i)
            leaveList.append({ uid: ++leaveSeq, address: c.address, cls: c.cls, petal: revealed,
                               sa: it.sa, sr: it.sr, sx: it.sx, sy: it.sy, spx: it.spx, spy: it.spy, vert: vert, startP: Math.min(1, it.rise) })
        }
    }
    function dropLeaving(uid) {
        for (let k = 0; k < leaveList.count; k++) if (leaveList.get(k).uid === uid) { leaveList.remove(k); return }
    }
    // The rail (glass track behind the chips) belongs to its petal: it rides the same rise progress as the
    // chips (rail instance below) and, on a petal switch, a keep-alive copy retracts into the old petal.
    ListModel { id: railLeaveList }
    function dropRailLeaving(uid) {
        for (let k = 0; k < railLeaveList.count; k++) if (railLeaveList.get(k).uid === uid) { railLeaveList.remove(k); return }
    }
    ListModel { id: vRailLeaveList }
    function dropVRailLeaving(uid) {
        for (let k = 0; k < vRailLeaveList.count; k++) if (vRailLeaveList.get(k).uid === uid) { vRailLeaveList.remove(k); return }
    }
    function snapshotRail() {
        if (vert) {
            const vit = chips.vRailOwner.itemAt(0)
            if (!vit || vit.p < 0.02 || vRows.length === 0 || !vSpawn) return
            vRailLeaveList.append({ uid: ++leaveSeq, rows_json: JSON.stringify(vRows), spx: vSpawn.x, spy: vSpawn.y, startP: Math.min(1, vit.p) })
            return
        }
        const it = chips.railOwner.itemAt(0)
        if (!it || it.p < 0.02 || railRows.length === 0) return
        const rows = []
        for (const r of railRows) if (r) rows.push({ r: r.r, a0: r.a0, a1: r.a1 })
        railLeaveList.append({ uid: ++leaveSeq, petal: revealed, rows_json: JSON.stringify(rows), startP: Math.min(1, it.p) })
    }
    function setReveal(i) {
        if (i < 0 && (dragging || flying)) return      // a dragged chip's petal stays open
        if (i === revealed) { swapTimer.stop(); if (i >= 0 && !chipsOpen) chipsOpen = true; return }
        if (i < 0 && revealed >= 0 && chipList.count > 0) {
            chipsOpen = false                          // retract in place, then clear
            pendingReveal = -1
            swapTimer.restart()
        } else applyReveal(i)
    }
    function applyReveal(i) {
        swapTimer.stop()
        insIdx = -1; insSide = ""; hoverChip = -1
        if (i !== revealed) { snapshotLeaving(); snapshotRail() }
        // Destroy the old owner before changing petals: its cached row geometry
        // must never be retargeted to the next petal, even briefly.
        chipList.clear()
        revealed = i
        if (i >= 0) { syncChips(); chipsOpen = true } else chipsOpen = false
        if (dragging) updateInsertion()
    }

    // ------------------------------------------------------------ open / close
    property real barAnchorX: -10000
    property real barAnchorY: -10000
    property real barAnchorSize: 0
    function onBarAnchor(x, y) {
        return Math.abs(x - barAnchorX) <= barAnchorSize / 2 && Math.abs(y - barAnchorY) <= barAnchorSize / 2
    }
    function toggle() {
        barAnchorSize = 0
        if (pending) return
        if (shown && active) { closeBloom(); return }
        if (guardUnsupported()) return
        if (shown) { shown = false; clockAnim.stop() }
        beginOpen()
    }
    function beginOpen() {
        pending = true
        Hyprland.refreshToplevels(); Hyprland.refreshWorkspaces(); Hyprland.refreshMonitors()
        cursorProc.running = true
    }
    function openFocusedCenter() {
        barAnchorSize = 0
        if (guardUnsupported()) return
        const m = Hyprland.focusedMonitor
        const s = m ? Quickshell.screens.find(x => x.name === m.name) : null
        if (!s) return
        if (shown && active) closeBloom()
        if (shown) { shown = false; clockAnim.stop() }
        Hyprland.refreshToplevels(); Hyprland.refreshWorkspaces(); Hyprland.refreshMonitors()
        openAt(s.x + s.width / 2, s.y + s.height / 2, s.name, false)
    }
    function toggleAt(cx, cy, screenName, withSettings, edge, barSize) {
        if (pending) return
        if (shown && active) { closeBloom(); return }
        if (guardUnsupported()) return
        if (shown) { shown = false; clockAnim.stop() }
        Hyprland.refreshToplevels(); Hyprland.refreshWorkspaces(); Hyprland.refreshMonitors()
        const screen = Quickshell.screens.find(x => x.name === screenName)
        barAnchorX = screen ? cx - screen.x : -10000
        barAnchorY = screen ? cy - screen.y : -10000
        barAnchorSize = Math.max(0, Number(barSize) || 0)
        openAt(cx, cy, screenName, withSettings, edge, barSize)
    }
    function openAt(cx, cy, screenName, withSettings, edge, barSize) {
        hintReady = false
        const s = screenName ? Quickshell.screens.find(x => x.name === screenName) : Quickshell.screens.find(x => cx >= x.x && cx < x.x + x.width && cy >= x.y && cy < x.y + x.height)
        if (!s) { console.warn("Bloom: cursor is not on a known screen"); pending = false; return }
        lm = layoutMode
        morphTimer.stop(); morphAnim.stop(); morphing = false; turning = false; vK = vert ? 1 : 0
        targetScreen = s; monitorName = s.name; sw = s.width; sh = s.height
        const pl = G.pointerLocal(cx, cy, s, usable, th.hubR + 6)
        curX = pl.x; curY = pl.y
        px = curX; py = curY; driftX = 0; driftY = 0
        hovered = -1; hoverWell = false; pressedWell = false; pressedIdx = -1; pulse = -1; dragAddr = ""; dragging = false; flying = false; settingsOpen = false; dropInfo = null; dropSuccess = false
        clearStrip(); xLayout = null
        beginHints()
        insIdx = -1; hoverChip = -1; toastShown = false; overrides = ({}); windowSig = ""
        frozen = []; windows = []
        aimRaw = -Math.PI / 2; aimAngle = aimRaw; aimHold = false
        revealed = -1; chipsOpen = false; chipList.clear(); leaveList.clear(); railLeaveList.clear(); vRailLeaveList.clear()
        rebuild(); reloadModes()
        // An auto-hidden bar may reserve no space. Move the anchor inward by
        // the full ring extent (a row under a top or bottom bar: its own half height), so the switcher still clears the icon/bar.
        if (edge) {
            const flat = vert && horiz && (edge === "top" || edge === "bottom")
            const distance = (flat ? th.slotSize / 2 + th.hoverGrow : G.ringExtent(count, th)) + th.edgeMargin + Math.max(0, Number(barSize) || 0) / 2
            if (edge === "top") curY += distance
            else if (edge === "bottom") curY -= distance
            else if (edge === "left") curX += distance
            else if (edge === "right") curX -= distance
            px = curX; py = curY
        }
        // start the aim ring on the current workspace's petal
        const ci = frozen.indexOf(currentWs)
        if (ci >= 0) { aimRaw = baseMid(ci); aimAngle = aimRaw }
        anchorIdx = ci >= 0 ? ci : 0
        rimPos = horiz ? curX : curY
        pending = false; active = true; shown = true; inputReady = true; everOpened = true
        phaseReduced = th.reducedIn
        clockAnim.stop(); clockAnim.from = 0; clockAnim.to = clockTotal; clockAnim.duration = clockTotal; clockAnim.start()
        settleTimer.restart()
        if (withSettings) openSettings()
        Qt.callLater(() => { hintReady = true; root.refreshLook() })
    }
    function closeBloom() {
        if (!shown || !active) return
        active = false; inputReady = false; settingsOpen = false
        if (morphing || morphTimer.running) { morphTimer.stop(); morphAnim.stop(); morphing = false; turning = false; lm = layoutMode; clock = clockTotal; vK = vert ? 1 : 0 }
        dragging = false; dragAddr = ""; flying = false; pressedIdx = -1; hoverWell = false; pressedWell = false; dropInfo = null
        clearStrip(); xLayout = null
        revealTimer.stop(); hideTimer.stop(); swapTimer.stop()
        chipsOpen = false
        // the fold is a layersOut animation: if it differs in kind from the open (fade vs unfold) keep the same fraction of the other clock
        const frac = Math.max(0, Math.min(1, clock / Math.max(1, clockTotal)))
        if (phaseReduced !== th.reducedOut) { phaseReduced = th.reducedOut; clock = frac * clockTotal }
        clockAnim.stop(); clockAnim.from = clock; clockAnim.to = 0; clockAnim.duration = HL.foldDuration(th.scaleOut, th.reducedOut, clock / clockTotal); clockAnim.start()
    }
    NumberAnimation { id: clockAnim; target: root; property: "clock"; easing.type: Easing.Linear
        onFinished: { if (!root.active) { root.shown = false; chipList.clear(); leaveList.clear(); railLeaveList.clear(); vRailLeaveList.clear(); root.revealed = -1; root.applyLayout() } } }

    // ---------------------------------------------------------------- actions
    function hypr(code) { Hyprland.dispatch(code) }
    // Toasts (errors, fallbacks, unsupported setup, Copy setup) live in their own small overlay window (toastWin), so they
    // survive Bloom closing; it takes no input (click-through).
    function toast(msg) {
        const fm = Hyprland.focusedMonitor
        const s = everOpened && targetScreen ? targetScreen : (fm ? Quickshell.screens.find(x => x.name === fm.name) : null) || Quickshell.screens[0]
        if (!s) { Quickshell.execDetached(["notify-send", "-a", "Bloom", msg]); return }
        if (!everOpened || s !== targetScreen) { monitorName = s.name; sw = s.width; sh = s.height }
        toastScreen = s; toastText = msg
        toastShown = true
        toastTimer.interval = th.toastMs
        toastTimer.restart()
    }
    property var toastScreen: null
    property bool everOpened: false
    property int verifyWs: -1
    property string verifyAction: "switch"
    function doSwitch(ws, action) {
        verifyAction = action || "switch"
        currentWs = ws
        hypr('hl.dsp.focus({ workspace = "' + ws + '" })')
        verifyWs = ws; verifyTimer.restart()
    }
    function applyMove(addr, ws, beforeAddr, side) {
        const ov = Object.assign({}, overrides); ov[addr] = { ws: ws, action: beforeAddr ? "" : "move", until: Date.now() + th.reconcileMs }; overrides = ov
        const list = windows.slice()
        const at = list.findIndex(w => w.address === addr)
        if (at < 0) return
        const moving = Object.assign({}, list[at], { ws: ws })
        list.splice(at, 1)
        if (beforeAddr) { const t = list.findIndex(w => w.address === beforeAddr); list.splice(t + (side === "r" ? 1 : 0), 0, moving) }
        else list.push(moving)
        windows = list
    }
    function doMove(addr, ws, follow) {
        hypr('hl.dsp.window.move({ workspace = "' + ws + '", window = "address:' + addr + '", follow = ' + (follow ? "true" : "false") + ' })')
        if (follow) currentWs = ws
        refreshTimer.restart()
    }
    function doPlace(a, b, side) {
        if (placeProc.running) { placeQueue.push([a, b, side]); return }   // one placement at a time; run the next on exit
        runPlace(a, b, side)
    }
    property var placeQueue: []
    function runPlace(a, b, side) {
        placeProc.command = ["python3", "-B", backend, "place", a, b, side]
        placeProc.running = true
    }
    function nextPlace() {
        const n = placeQueue.shift()
        if (n) runPlace(n[0], n[1], n[2])
    }

    // ---------------------------------------------------------------- pointer
    // ---- settings card
    property bool settingsOpen: false
    property real settingsK: settingsOpen ? 1 : 0
    Behavior on settingsK { NumberAnimation { duration: root.fdur(root.settingsOpen ? root.th.cardInMs : root.th.cardOutMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve } }
    function openSettings() {
        if (!shown || !active || settingsOpen) return
        hovered = -1; pressedIdx = -1; dragAddr = ""; dragWin = null
        revealTimer.stop(); hideTimer.stop()
        if (revealed >= 0) setReveal(-1)
        detectTriggers()
        settingsOpen = true
    }
    function closeSettings() { settingsOpen = false }
    function wellHitAt(x, y) { return !vert && !morphing && G.wellAt(Math.hypot(x - (hx + driftX), y - (hy + driftY)), th, ringK) }
    function aimTo(angle) { if (!aimHold) aimRaw += G.wrap(angle - aimRaw) }
    function pointerMoved(x, y, pressed) {
        if (!inputReady || settingsOpen || morphing) return
        px = x; py = y
        const cx = hx + driftX, cy = hy + driftY
        const dx = x - cx, dy = y - cy, r = Math.hypot(dx, dy), ang = Math.atan2(dy, dx)
        let ox = (x - hx) * th.driftGain, oy = (y - hy) * th.driftGain
        const m = Math.hypot(ox, oy)
        if (m > th.driftMax) { ox *= th.driftMax / m; oy *= th.driftMax / m }
        driftX = ox; driftY = oy
        if (pressed && dragAddr !== "" && !dragging && Math.hypot(x - downX, y - downY) > th.dragThreshold) beginDrag()
        if (dragging) { gx = x; gy = y - th.ghostLift; updateStrip(x, y) }
        if (pressed && !dragging) return
        const idx = xHover >= 0 ? -1 : itemHit(x, y)      // over a neighbour's strip the petals are not targets
        hoverWell = idx < 0 && wellHitAt(x, y)
        const region = idx < 0 && inRevealRegion(x, y)
        if (vert) rimPos = horiz ? x : y
        else {
            aimHold = aimHold ? r < th.aimDeadZone + th.aimDeadHyst : r < th.aimDeadZone
            if (idx >= 0) aimTo(ang)
            else if (region) { aimTo(baseMid(revealed)) }
            else aimTo(ang)
        }
        if (idx >= 0) {
            hideTimer.stop()
            if (idx !== hovered) { hovered = idx; revealTimer.stop(); if (idx !== revealed) revealTimer.restart() }
            // leaving the revealed petal for another one: its chips start retracting at once;
            // coming back reverses them from wherever they are
            if (!dragging && revealed >= 0) {
                if (idx !== revealed && chipsOpen) chipsOpen = false
                else if (idx === revealed && !chipsOpen) setReveal(idx)
            }
        } else {
            hovered = -1; revealTimer.stop()
            if (region) hideTimer.stop()
            else if (revealed >= 0 && !hideTimer.running) hideTimer.start()
        }
        hoverChip = dragging ? -1 : chipAt(x, y)
        if (dragging) updateInsertion()
    }
    // side-by-side target under (x, y): the chip index and the side of it, or idx -1
    function insertionAt(x, y) {
        const j = chipAt(x, y)
        if (j >= 0) {
            const w = chipList.get(j)
            if (w.address !== dragAddr && !w.floating && !w.fullscreen && !w.grouped && modes[String(w.ws)] === "dwindle")
                return { idx: j, side: x < chipPanel(j).x ? "l" : "r" }
        }
        return { idx: -1, side: "" }
    }
    // What releasing the dragged chip at (x, y) does. The release handler AND the well text both read this, so
    // the verb shown is always the action taken: { t: target item, placing, idx/side (chip), dest, success }.
    function dropPlan(x, y) {
        // a neighbour monitor's strip (cross-monitor): the window moves to that workspace, this ring stays as it is
        const k = stripHitAt(x, y)
        if (k >= 0) return { t: -1, well: false, placing: false, idx: -1, side: "", dest: xIds[k], success: true, strip: k, monitor: xSegs[xIdx].monitor }
        let t = itemHit(x, y)
        if (t === settingsIndex) t = -1         // Settings is not a drop target: a drop there cancels
        const ins = insertionAt(x, y)
        const placing = ins.idx >= 0
        if (placing) t = revealed
        else if (t < 0 && chipAt(x, y) >= 0) t = revealed
        // the centre well (bloom): a drop there moves the window to the new workspace
        if (!placing && t < 0 && chipAt(x, y) < 0 && wellHitAt(x, y)) {
            const id = newWsId()
            return { t: -1, well: id > 0, placing: false, idx: -1, side: "", dest: id, success: id > 0, strip: -1, monitor: "" }
        }
        const dest = t >= 0 ? wsAt(t) : dragSrcWs
        return { t: t, well: false, placing: placing, idx: ins.idx, side: ins.side, dest: dest, success: placing || (t >= 0 && dest !== dragSrcWs), strip: -1, monitor: "" }
    }
    property var dropInfo: null                 // dropPlan() under the pointer while dragging (drives the well text)
    property bool dropSuccess: false            // the last release moved / placed a window
    function updateInsertion() {
        const r = stripHitAt(px, py) >= 0 ? { idx: -1, side: "" } : insertionAt(px, py)
        insIdx = r.idx; insSide = r.side
        dropInfo = dragging ? dropPlan(px, py) : null
    }
    function pointerPressed(x, y) {
        if (settingsOpen || morphing) return
        downX = x; downY = y; px = x; py = y
        const j = chipAt(x, y)
        if (j >= 0) {
            const w = chipList.get(j)
            dragWin = { address: w.address, cls: w.cls, title: w.title, ws: w.ws }
            dragAddr = w.address; dragSrcWs = w.ws; dragSrcSlot = j
            dragSrcPetal = revealed
        } else { dragWin = null; dragAddr = ""; dragSrcSlot = -1; dragSrcWs = -1 }
        dragging = false
        pressedIdx = dragAddr === "" ? itemHit(x, y) : -1
        pressedWell = dragAddr === "" && pressedIdx < 0 && wellHitAt(x, y)
    }
    function beginDrag() {
        dragging = true; hoverChip = -1
        gx = px; gy = py - th.ghostLift
        fadeGhost = 1
        xSegs = crossEdges(); xIdx = -1; xHover = -1
    }
    // ---- cross-monitor drag: a strip of a neighbour's workspaces at the shared edge the pointer is near (XMonStrip.qml)
    function monObj(name) { const m = Hyprland.monitors.values.find(x => x.name === name); return m && m.lastIpcObject ? m.lastIpcObject : null }
    // the usable part of each edge this monitor shares with a neighbour (Hyprland IPC geometry; mirrors and disabled ones skipped)
    function crossEdges() {
        const src = monObj(monitorName)
        if (!src) return []
        const all = []
        for (const m of Hyprland.monitors.values) if (m.lastIpcObject) all.push(m.lastIpcObject)
        return XM.segments(src, all).map(s => XM.usableSegment(s, src)).filter(s => s.end > s.start)
    }
    // the neighbour's own workspaces, as Hyprland reports them (existing ones only: a drop never creates a workspace elsewhere)
    function neighbourInfo(name) {
        const m = monObj(name)
        const cur = m && m.activeWorkspace ? m.activeWorkspace.id : -1
        const list = []
        for (const w of Hyprland.workspaces.values) if (w.id > 0 && w.monitor && w.monitor.name === name) {
            list.push({ id: w.id, n: w.lastIpcObject ? w.lastIpcObject.windows : 0, cur: w.id === cur })
        }
        return list.sort((a, b) => a.id - b.id)
    }
    // open the strip of edge i; the pointer's local px are converted to global px in updateStrip / stripHitAt
    function openStrip(i) {
        const seg = xSegs[i], src = monObj(monitorName)
        const info = seg && src ? neighbourInfo(seg.monitor) : []
        if (info.length === 0) { xIdx = -1; return }
        xInfo = info
        xIds = info.map(w => w.id)
        xLayout = XM.strip(seg, src, info.length, { caption: 0, slot: th.xSlotPx, width: th.xWidthPx })
        xIdx = i
    }
    // called on every pointer move while dragging (and on release): nearest edge with hysteresis, then the slot under the pointer
    function updateStrip(x, y) {
        const i = XM.nearest(xSegs, x + originX, y + originY, xIdx, th.xEnterPx, th.xExitPx)
        if (i < 0) xIdx = -1
        else if (i !== xIdx) openStrip(i)
        xHover = xIdx >= 0 ? stripHitAt(x, y) : -1
    }
    // the strip slot under panel-local (x, y), or -1; the hovered slot is hit with its growth (XMon.hit)
    function stripHitAt(x, y) { return xIdx >= 0 && xLayout ? XM.hit(xLayout, x + originX, y + originY, xHover, th.hoverGrow) : -1 }
    function stripCenter(k) { const s = xLayout.slots[k]; return Qt.point(s.x + s.w / 2 - originX, s.y + s.h / 2 - originY) }
    // Move the dropped window to a workspace on the neighbour: no follow (silent), the ring keeps its petal open, the
    // slot pulses; the window's move is confirmed from Hyprland's own report after reconcileMs (confirmCrossMove).
    function dropToStrip(addr, ws, k) {
        const ov = Object.assign({}, overrides); ov[addr] = { ws: ws, action: "move", until: Date.now() + th.reconcileMs, xmon: true }; overrides = ov
        windows = windows.filter(w => w.address !== addr)
        syncChips()
        xPulse = k; xHover = -1
        xCloseTimer.restart()
        xVerify = { addr: addr, ws: ws }; xVerifyTimer.restart()
        doMove(addr, ws, false)
    }
    function confirmCrossMove() {
        const v = xVerify; xVerify = null
        if (!v || !overrides[v.addr]) return      // rebuild() already settled it
        const ov = Object.assign({}, overrides); delete ov[v.addr]; overrides = ov
        const t = Hyprland.toplevels.values.find(x => x.lastIpcObject && x.lastIpcObject.address === v.addr)
        const ws = t && t.lastIpcObject && t.lastIpcObject.workspace ? t.lastIpcObject.workspace.id : -1
        if (ws === v.ws) learn("move")
        else toast("Move didn't apply")
        refreshTimer.restart()
    }
    function clearStrip() { xIdx = -1; xHover = -1; xPulse = -1; xSegs = [] }
    function chipIndexOf(addr) {
        for (let k = 0; k < chipList.count; k++) if (chipList.get(k).address === addr) return k
        return -1
    }
    function pointerReleased(x, y, shift) {
        if (settingsOpen || morphing) return
        let t = itemHit(x, y)
        const onSettings = t === settingsIndex     // Settings is not a drop target: a drop there cancels
        if (onSettings) t = -1
        pressedIdx = -1
        const wasWell = pressedWell; pressedWell = false
        if (dragging && dragWin) {
            px = x; py = y
            updateStrip(x, y)
            const plan = dropPlan(x, y)
            const placing = plan.placing, side = plan.side
            const targetAddr = placing ? chipList.get(plan.idx).address : ""
            t = plan.t
            const dest = plan.dest, success = plan.success
            dropSuccess = success; dropInfo = null
            const addr = dragAddr
            let landX = x, landY = y, vanish = false
            const crossed = success && plan.strip >= 0
            if (crossed) {
                // another monitor: the ghost lands in the strip slot and the window leaves this ring (no follow)
                const c = stripCenter(plan.strip)
                landX = c.x; landY = c.y; vanish = true
                dropToStrip(addr, dest, plan.strip)
            } else if (success) {
                applyMove(addr, dest, placing ? targetAddr : "", side)
                if (plan.well) {
                    const ov = Object.assign({}, overrides); ov[addr].action = "well"; overrides = ov
                    // the new workspace joins the ring (stable-layout rule); the ring re-spaces, the new petal opens on the moved window
                    snapshotLeaving(); snapshotRail(); chipList.clear()
                    joinWs(dest); t = frozen.indexOf(dest)
                    hovered = -1; revealed = t; chipsOpen = true
                } else if (t !== revealed) { hovered = t; snapshotLeaving(); snapshotRail(); chipList.clear(); revealed = t; chipsOpen = true }
                syncChips()
                if (placing) doPlace(addr, targetAddr, side); else doMove(addr, dest, shift)
                pulse = t; pulseTimer.restart()
                const j = chipIndexOf(addr)
                if (j >= 0) { const c = chipPanel(j); landX = c.x; landY = c.y }
                else if (t >= 0) { const p = landingPoint(t); landX = p.x; landY = p.y; vanish = true }
                if (placing || shift) closeTimer.restart()
            } else {
                // cancel: fly straight back into the source slot
                if (revealed !== dragSrcPetal) { swapTimer.stop(); applyReveal(dragSrcPetal) }
                const j = chipIndexOf(addr)
                const c = chipPanel(j >= 0 ? j : dragSrcSlot)
                landX = c.x; landY = c.y
            }
            insIdx = -1; insSide = ""
            if (!crossed) clearStrip()          // a strip drop keeps its slot pulsing (xCloseTimer clears it)
            flying = true; dragging = false
            flyX.to = landX; flyY.to = landY; flyFade.to = vanish ? 0 : 1
            flyAnim.stop(); flyAnim.start()
        } else if (dragAddr === "") {
            if (onSettings) openSettings()
            else if (t >= 0) { doSwitch(wsAt(t)); closeBloom() }
            else if (wellHitAt(x, y)) {
                // centre well = new workspace (only if the press began there too, so a drag-out-and-release doesn't switch)
                const id = newWsId()
                if (wasWell && id > 0) { doSwitch(id, "well"); closeBloom() }
            }
            else closeBloom()
        } else { dragAddr = ""; dragWin = null }
    }

    // ---------------------------------------------------------------- plumbing
    IpcHandler {
        target: "io.github.chrisdavila7.bloom"
        function toggle(): void { root.ipcTriggerSeen = true; root.persistSettings(); root.toggle() }
        function toggleAt(x: string, y: string, screen: string, settings: string, edge: string, barSize: string): void {
            const cx = Number(x), cy = Number(y)
            if (isFinite(cx) && isFinite(cy)) root.toggleAt(cx, cy, screen, settings === "true", edge, Number(barSize))
        }
        function layout(name: string): string { return root.setLayout(name) ? root.layoutMode : "error: layout must be bloom, vertical or horizontal" }
        function theme(name: string): string { return root.setTheme(name) ? root.themeMode : "error: theme must be neutral or omarchy" }
        function hints(state: string): string { return root.setHints(state === "on" ? true : state === "off" ? false : null) ? (root.hintsOn ? "on" : "off") : "error: hints must be on or off" }
        function pinned(value: string): string { return root.setPinned(value) ? String(root.pinnedSetting) : "error: pinned must be auto, 3, 5 or 10" }
        function gesture(name: string): string { const e = root.setGesture(name); return e ? "error: " + e : name }
        function mouse(name: string): string { const e = root.setMouse(name); return e ? "error: " + e : name }
        function reloadLook(): string { root.reloadLook(); return "ok" }
        function status(): string { return JSON.stringify({pinned: root.pinnedSetting, pinnedCount: root.pinnedCount, pinnedSource: root.pinnedSource, barWorkspaces: root.barWsCount, support: root.supportState, supportReason: root.supportReason, unsupportedNoticeFor: root.unsupportedNoticeFor, version: root.bloomVersion, open: root.shown && root.active, shown: root.shown, pending: root.pending, layout: root.layoutMode, theme: root.themeMode, hints: root.hintsOn, hintOpens: root.hintOpens, learned: root.learned, hintShows: root.hintShows, gesture: root.gestureShown, mouse: root.mouseShown, gestureSaved: root.gestureSetting || null, mouseSaved: root.mouseSetting || null, triggersFile: root.triggersFile, triggerState: root.triggerState, triggerManual: root.triggerManual, triggerApplying: root.applying, ipcTriggerSeen: root.ipcTriggerSeen, triggerStatus: root.triggerStatus, touchpad: root.detectedTouchpad, triggerDetection: root.detectedBinds, reducedMotion: root.th.reduced, hypr: Object.assign({loaded: root.hyprRaw !== null}, HL.summary(root.look))}) }
    }
    Process {
        id: cursorProc
        command: ["hyprctl", "-j", "cursorpos"]
        stdout: StdioCollector { id: cursorOut }
        onExited: function (code) {
            if (code !== 0) { console.warn("Bloom: cursorpos failed"); root.pending = false; return }
            try { const c = JSON.parse(cursorOut.text); root.openAt(c.x, c.y) } catch (e) { console.warn("Bloom: " + e); root.pending = false }
        }
    }
    Process {
        id: placeProc
        stdout: StdioCollector { id: placeOut }
        stderr: StdioCollector { id: placeErr }
        onExited: function (code) {
            if (code !== 0) { root.toast("Couldn't place window"); console.warn("Bloom place: " + placeErr.text) }
            else try {
                const r = JSON.parse(placeOut.text)
                if (r.result === "fallback") root.learn("move"); else if (r.result === "placed") root.learn("place")
                if (r.result === "fallback") root.toast("Moved here (" + r.reason + ")")
            } catch (e) {}
            Qt.callLater(root.nextPlace)
        }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) { if (root.shown) eventTimer.restart(); if (event && event.name === "configreloaded") { root.detectTriggers(); lookTimer.restart() } }
    }
    Timer { id: eventTimer; interval: th.eventDebounceMs; onTriggered: { Hyprland.refreshToplevels(); Hyprland.refreshWorkspaces(); Hyprland.refreshMonitors(); settleTimer.restart() } }
    Timer { id: settleTimer; interval: th.settleMs; onTriggered: if (root.shown) root.rebuild() }
    Timer { id: refreshTimer; interval: th.refreshMs; onTriggered: { Hyprland.refreshToplevels(); settleTimer.restart() } }
    Timer { id: revealTimer; interval: th.revealMs; onTriggered: if (root.hovered >= 0) root.setReveal(root.hovered === root.settingsIndex ? -1 : root.hovered) }
    Timer { id: hideTimer; interval: th.hideMs; onTriggered: root.setReveal(-1) }
    Timer { id: swapTimer; interval: th.chipFallMs + 15; onTriggered: root.applyReveal(root.pendingReveal) }
    Timer { id: pulseTimer; interval: th.pulseHoldMs; onTriggered: root.pulse = -1 }
    Timer { id: closeTimer; interval: th.doneCloseMs; onTriggered: root.closeBloom() }
    Timer { id: xCloseTimer; interval: th.pulseHoldMs; onTriggered: root.clearStrip() }          // the strip stays for its slot's pulse after a drop
    Timer { id: xVerifyTimer; interval: th.reconcileMs; onTriggered: root.confirmCrossMove() }
    Timer { id: toastTimer; interval: th.toastMs; onTriggered: root.toastShown = false }
    Timer { id: verifyTimer; interval: th.reconcileMs
        onTriggered: { const m = Hyprland.monitors.values.find(x => x.name === root.monitorName); if (m && root.currentOf(m) === root.verifyWs) root.learn(root.verifyAction); else if (m) root.toast("Couldn't switch to workspace " + root.verifyWs) } }
    ParallelAnimation {
        id: flyAnim
        NumberAnimation { id: flyX; target: root; property: "gx"; duration: root.dur(th.flyMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve }
        NumberAnimation { id: flyY; target: root; property: "gy"; duration: root.dur(th.flyMs); easing.type: Easing.BezierSpline; easing.bezierCurve: root.th.curve }
        NumberAnimation { id: flyFade; target: root; property: "fadeGhost"; duration: root.dur(th.flyMs); easing.type: Easing.InQuad }
        onFinished: { root.flying = false; root.dragAddr = ""; root.dragWin = null; root.fadeGhost = 1; root.syncChips() }
    }

    // ------------------------------------------------------------------ veil
    // Input-transparent vignette on the Top layer; not blurred.
    PanelWindow {
        id: veil
        visible: root.shown
        screen: root.targetScreen
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "bloom-veil"
        Shape {
            anchors.fill: parent
            opacity: Math.max(0, Math.min(1, root.clock / (root.clockTotal * 0.85)))
            ShapePath {
                strokeWidth: -1
                fillGradient: RadialGradient {
                    centerX: root.vigX; centerY: root.vigY; focalX: root.vigX; focalY: root.vigY
                    centerRadius: Math.hypot(root.sw, root.sh) * 0.82
                    GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0) }
                    GradientStop { position: root.th.vignetteClear; color: Qt.rgba(0, 0, 0, 0) }
                    GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, root.th.vignetteMax) }
                }
                PathSvg { path: "M0 0 H" + root.sw + " V" + root.sh + " H0 Z" }
            }
        }
    }

    // ----------------------------------------------------------------- bloom
    PanelWindow {
        id: panel
        visible: root.shown
        screen: root.targetScreen
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "bloom"

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onPositionChanged: function (m) { root.pointerMoved(m.x, m.y, pressed) }
            onPressed: function (m) { if (root.onBarAnchor(m.x, m.y)) root.closeBloom(); else if (m.button === Qt.LeftButton) root.pointerPressed(m.x, m.y) }
            onReleased: function (m) { root.pointerReleased(m.x, m.y, (m.modifiers & Qt.ShiftModifier) !== 0) }
        }

        // bloom layout (Ring.qml), vertical and horizontal layouts (WorkspaceColumn.qml), chips + rails (Chips.qml)
        Ring { svc: root }

        WorkspaceColumn { svc: root }

        Chips {
            id: chips
            svc: root
            chipModel: chipList
            leaveModel: leaveList
            railLeaveModel: railLeaveList
            vRailLeaveModel: vRailLeaveList
        }

        // a neighbour monitor's workspaces at a shared edge, while a chip is dragged near it (drawn on this monitor's overlay)
        XMonStrip { svc: root }

        Ghost { svc: root }

        SettingsCard { svc: root }
    }
    // ------------------------------------------------------------------ toast
    // Its own layer window (not Bloom's panel): it outlives Bloom closing, and it takes no input at all (empty mask), so clicks
    // anywhere go to the desktop.
    PanelWindow {
        id: toastWin
        visible: root.toastShown || toastPill.opacity > 0.01
        screen: root.toastScreen
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "bloom"

        Toast { id: toastPill; svc: root }
    }
}