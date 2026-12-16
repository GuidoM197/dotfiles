//@ pragma UseQApplication
//@ pragma IconTheme kora
// Spotlight-style search bar.
// Toggle: qs -c spotlight ipc call spotlight toggle
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects

ShellRoot {
    id: root

    // ---- Settings ----
    readonly property int barWidth: 720
    readonly property int barHeight: 62
    readonly property int rowHeight: 50
    readonly property int maxListHeight: 460
    readonly property string uiFont: "Adwaita Sans"
    readonly property string iconFont: "JetBrainsMono Nerd Font"
    readonly property string terminal: "kitty"
    readonly property var modes: [
        { id: "apps",  glyph: "\uf009", label: "Aplicaciones" },
        { id: "files", glyph: "\uf07b", label: "Archivos" },
        { id: "clip",  glyph: "\uf0ea", label: "Portapapeles" }
    ]

    // ---- State ----
    property bool open: true          // the first launch comes from the keybind
    property string mode: "all"
    property string query: ""
    property var files: []
    property var clips: []
    property string unitResult: ""
    readonly property string home: Quickshell.env("HOME")
    readonly property string q: query.trim()
    readonly property var results: buildResults()

    // ---- Wallust colors (reload when the wallpaper changes) ----
    FileView {
        path: root.home + "/.config/quickshell/qml_color.json"
        watchChanges: true
        onFileChanged: reload()
        JsonAdapter {
            id: pal
            property string windowBackground: "#0f0f15"
            property string surfaceText: "#EAE0E7"
            property string secondaryText: "#CFC3CD"
            property string accentPrimary: "#A18E98"
        }
    }
    function tint(c, a) { const k = Qt.color(c); return Qt.rgba(k.r, k.g, k.b, a) }

    // ---- Open / close ----
    function show(newMode, text) {
        const mon = Hyprland.focusedMonitor
        const scr = mon ? Quickshell.screens.find(s => s.name === mon.name) : null
        if (scr) win.screen = scr
        input.text = text
        setMode(newMode)
        open = true
        input.forceActiveFocus()
    }
    function hide() { open = false }
    function setMode(m) {
        mode = m
        files = []
        if (m === "clip") { clipProc.running = false; clipProc.running = true }
        else clips = []
        refresh()
    }
    function toggleMode(m) { setMode(mode === m ? "all" : m) }

    IpcHandler {
        target: "spotlight"
        function toggle(): void { root.open ? root.hide() : root.show("all", "") }
        function search(text: string): void { root.show("all", text) }
        function mode(name: string): void { root.show(name, "") }
        function close(): void { root.hide() }
        function accept(): void { root.activate(root.results[list.currentIndex], false) }
        function count(): int { return root.results.length }
    }

    // ---- Search sources ----
    function refresh() {
        list.currentIndex = 0
        unitResult = ""
        debounce.restart()
    }
    Timer {
        id: debounce
        interval: 130
        onTriggered: {
            const wantFiles = (root.mode === "all" || root.mode === "files") && root.q.length >= 2
            if (!wantFiles) root.files = []
            fdProc.request(wantFiles ? root.q : "")
            // Conversions such as "10 km to mi" need the optional qalc
            if (root.mode === "all" && /^\d.*\s(to|a|en)\s+\S+/i.test(root.q)) {
                qalcProc.running = false
                qalcProc.command = ["sh", "-c", "command -v qalc >/dev/null && exec qalc -t -- \"$1\"", "sh",
                                    root.q.replace(/\s(a|en)\s+/i, " to ")]
                qalcProc.running = true
            }
        }
    }

    Process {
        id: fdProc
        property string next: ""
        property bool restart: false
        function request(text) {
            next = text
            if (running) { restart = true; running = false }
            else start()
        }
        function start() {
            restart = false
            if (!next) return
            command = ["fd", "--ignore-case", "--fixed-strings", "--max-results", "5000",
                       "--exclude", "node_modules", "--exclude", "__pycache__", "--exclude", "go/pkg",
                       "--", next, root.home]
            running = true
        }
        onExited: if (restart) start()
        stdout: StdioCollector {
            onStreamFinished: if (!fdProc.restart) root.files = root.rankFiles(text)
        }
    }
    Process {
        id: clipProc
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.mode !== "clip") return
                root.clips = text.split("\n").filter(l => l).map(l => {
                    const t = l.indexOf("\t")
                    return { id: l.slice(0, t), text: l.slice(t + 1) }
                })
            }
        }
    }
    Process {
        id: qalcProc
        stdout: StdioCollector { onStreamFinished: root.unitResult = text.trim() }
    }

    // ---- Ranking ----
    function score(name, text) {
        const n = name.toLowerCase(), t = text.toLowerCase()
        if (n === t) return 100
        if (n.startsWith(t)) return 90
        if (n.split(/[\s\-_.]+/).some(w => w.startsWith(t))) return 75
        if (n.includes(t)) return 60
        return 0
    }
    function fuzzy(name, text) {
        const n = name.toLowerCase(), t = text.toLowerCase().replace(/\s/g, "")
        let i = 0
        for (const c of n) if (c === t[i]) i++
        return t.length >= 2 && i === t.length
    }
    function searchApps(text) {
        const all = [...DesktopEntries.applications.values]
        if (!text) return all.sort((a, b) => a.name.localeCompare(b.name))
        return all.map(e => {
            let s = score(e.name, text)
            if (!s && score(e.genericName || "", text) >= 75) s = 45
            if (!s && [...(e.keywords || [])].some(k => k.toLowerCase().startsWith(text.toLowerCase()))) s = 35
            if (!s && fuzzy(e.name, text)) s = 15
            return { e: e, s: s }
        }).filter(r => r.s > 0)
          .sort((a, b) => b.s - a.s || a.e.name.length - b.e.name.length)
          .map(r => r.e)
    }
    function rankFiles(text) {
        return text.split("\n").filter(p => p).map(p => {
            const dir = p.endsWith("/")
            const path = dir ? p.slice(0, -1) : p
            const name = path.slice(path.lastIndexOf("/") + 1)
            return { path: path, name: name, dir: dir,
                     s: score(name, q) - path.split("/").length * 2 }
        }).sort((a, b) => b.s - a.s || a.name.length - b.name.length)
    }
    function calculate(text) {
        // Only digits and operators ever reach eval()
        if (!/^[\d\s.,+\-*\/^%()x×÷]+$/.test(text) || !/\d\s*[)%]*\s*[+\-*\/^%x×÷]/.test(text)) return ""
        const expr = text.replace(/,/g, ".").replace(/[x×]/g, "*").replace(/÷/g, "/").replace(/\^/g, "**")
            .replace(/%(?!\s*[\d(])/g, "/100").replace(/(^|[^\d.])0+(?=\d)/g, "$1")
        if (expr.includes("//") || expr.includes("/*")) return ""
        try {
            const r = eval(expr)
            return typeof r === "number" && isFinite(r) ? String(Number(r.toPrecision(12))) : ""
        } catch (e) { return "" }
    }
    function fileIcon(f) {
        if (f.dir) return "folder"
        const ext = f.name.includes(".") ? f.name.split(".").pop().toLowerCase() : ""
        const kinds = {
            "image-x-generic": ["png", "jpg", "jpeg", "gif", "webp", "svg"],
            "video-x-generic": ["mp4", "mkv", "webm", "mov", "avi"],
            "audio-x-generic": ["mp3", "flac", "ogg", "wav", "m4a"],
            "application-pdf": ["pdf"],
            "package-x-generic": ["zip", "gz", "xz", "zst", "rar", "7z", "tar"],
            "text-x-script": ["sh", "py", "js", "ts", "lua", "qml", "rs", "go", "java", "c", "cpp"]
        }
        for (const k in kinds) if (kinds[k].includes(ext)) return k
        return "text-x-generic"
    }

    function buildResults() {
        const out = []
        if (mode === "clip") {
            const t = q.toLowerCase()
            for (const c of clips) {
                if (t && !c.text.toLowerCase().includes(t)) continue
                const img = c.text.match(/^\[\[ binary data (.+) \]\]$/)
                out.push({ kind: "clip", section: "Portapapeles", glyph: img ? "\uf03e" : "\uf0ea",
                           title: img ? "Imagen" : c.text, sub: img ? img[1] : "", id: c.id })
                if (out.length >= 100) break
            }
            return out
        }
        if (mode === "all" && !q) return out
        if (mode === "all") {
            const value = calculate(q) || unitResult
            if (value) out.push({ kind: "calc", section: "Calculadora", glyph: "\uf1ec", title: value, sub: q })
        }
        const appRows = [], fileRows = []
        if (mode !== "files")
            for (const e of searchApps(q).slice(0, mode === "all" ? 6 : 500))
                appRows.push({ kind: "app", section: "Aplicaciones", icon: e.icon, glyph: "\uf009",
                           title: e.name, sub: e.genericName || e.comment || "", entry: e })
        if (mode !== "apps" && q.length >= 2)
            for (const f of files.slice(0, mode === "all" ? 6 : 100))
                fileRows.push({ kind: "file", section: "Archivos", icon: fileIcon(f), glyph: f.dir ? "\uf07b" : "\uf15b", title: f.name,
                           sub: f.path.slice(0, f.path.lastIndexOf("/")).replace(home, "~"), path: f.path })
        // A file matching by name beats apps that only match by keyword
        const filesFirst = appRows.length && fileRows.length
            && score(appRows[0].title, q) < 60 && score(fileRows[0].title, q) >= 90
        return filesFirst ? out.concat(fileRows, appRows) : out.concat(appRows, fileRows)
    }

    function activate(item, reveal) {
        if (!item) return
        if (item.kind === "app") {
            if (item.entry.runInTerminal) Quickshell.execDetached([terminal, "-e", ...item.entry.command])
            else item.entry.execute()
        } else if (item.kind === "file") {
            Quickshell.execDetached(["xdg-open", reveal ? item.path.slice(0, item.path.lastIndexOf("/")) : item.path])
        } else if (item.kind === "calc") {
            Quickshell.execDetached(["wl-copy", "--", item.title])
        } else if (item.kind === "clip") {
            Quickshell.execDetached(["sh", "-c", "cliphist decode \"$1\" | wl-copy", "sh", item.id])
        }
        hide()
    }

    // ---- UI ----
    component Glass: Rectangle {
        color: root.tint(pal.windowBackground, 0.55)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.16)
        // Light falling on the upper edge
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: parent.radius - 1
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.09) }
                GradientStop { position: Math.min(1, 60 / Math.max(60, parent.height)); color: Qt.rgba(1, 1, 1, 0.015) }
            }
        }
    }

    PanelWindow {
        id: win
        visible: root.open || stage.opacity > 0.01
        color: "transparent"
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell:spotlight"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        MouseArea { anchors.fill: parent; onClicked: root.hide() }

        Item {
            id: stage
            readonly property bool expanded: root.results.length > 0 || emptyText.visible
            readonly property bool showButtons: root.mode === "all" && root.query === ""
            width: root.barWidth
            height: panel.height
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.24)
            opacity: root.open ? 1 : 0
            scale: root.open ? 1 : 0.96
            transformOrigin: Item.Top
            Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

            // Kept fainter than the compositor's ignore_alpha so it is not blurred
            RectangularShadow {
                anchors.fill: panel
                radius: panel.radius
                blur: 40
                offset.y: 10
                color: Qt.rgba(0, 0, 0, 0.24)
            }

            Glass {
                id: panel
                width: stage.showButtons ? root.barWidth - buttons.width - 12 : root.barWidth
                height: root.barHeight + (stage.expanded ? body.height : 0)
                radius: root.barHeight / 2
                clip: true
                Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                MouseArea { anchors.fill: parent }   // clicks here do not close the bar

                Item {
                    id: bar
                    width: parent.width
                    height: root.barHeight

                    Text {
                        id: lens
                        anchors { left: parent.left; leftMargin: 22; verticalCenter: parent.verticalCenter }
                        text: "\uf002"
                        font { family: root.iconFont; pixelSize: 20 }
                        color: pal.secondaryText
                    }
                    Rectangle {
                        id: chip
                        readonly property var info: root.modes.find(m => m.id === root.mode)
                        visible: !!info
                        anchors { left: lens.right; leftMargin: 14; verticalCenter: parent.verticalCenter }
                        width: visible ? chipText.implicitWidth + 22 : 0
                        height: 30
                        radius: 15
                        color: root.tint(pal.accentPrimary, 0.35)
                        Text {
                            id: chipText
                            anchors.centerIn: parent
                            text: chip.info ? chip.info.label : ""
                            font { family: root.uiFont; pixelSize: 14; weight: Font.Medium }
                            color: pal.surfaceText
                        }
                    }
                    TextInput {
                        id: input
                        anchors {
                            left: chip.visible ? chip.right : lens.right; leftMargin: 14
                            right: parent.right; rightMargin: 24
                            verticalCenter: parent.verticalCenter
                        }
                        focus: root.open  // destroying a focused input crashes Qt on exit
                        clip: true
                        font { family: root.uiFont; pixelSize: 23 }
                        color: pal.surfaceText
                        selectionColor: root.tint(pal.accentPrimary, 0.6)
                        selectedTextColor: pal.surfaceText
                        onTextChanged: { root.query = text; root.refresh() }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !input.text
                            text: "Buscar"
                            font: input.font
                            color: root.tint(pal.secondaryText, 0.55)
                        }

                        Keys.onPressed: event => {
                            const n = root.results.length
                            const ctrl = event.modifiers & Qt.ControlModifier
                            event.accepted = true
                            if (event.key === Qt.Key_Escape) {
                                if (input.text) input.text = ""
                                else if (root.mode !== "all") root.setMode("all")
                                else root.hide()
                            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                                if (n) list.currentIndex = (list.currentIndex + 1) % n
                            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
                                if (n) list.currentIndex = (list.currentIndex - 1 + n) % n
                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                root.activate(root.results[list.currentIndex], ctrl)
                            } else if (ctrl && event.key >= Qt.Key_1 && event.key <= Qt.Key_3) {
                                root.toggleMode(root.modes[event.key - Qt.Key_1].id)
                            } else if (event.key === Qt.Key_Backspace && !input.text && root.mode !== "all") {
                                root.setMode("all")
                            } else event.accepted = false
                        }
                    }
                }

                Item {
                    id: body
                    anchors { top: bar.bottom; left: parent.left; right: parent.right }
                    height: emptyText.visible ? 64 : Math.min(list.contentHeight, root.maxListHeight) + 22

                    Rectangle {
                        width: parent.width - 40
                        height: 1
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: stage.expanded
                        color: Qt.rgba(1, 1, 1, 0.10)
                    }
                    Text {
                        id: emptyText
                        anchors.centerIn: parent
                        visible: root.results.length === 0 && (root.q !== "" || root.mode !== "all")
                        text: root.mode === "files" && root.q.length < 2 ? "Escribí al menos 2 letras" : "Sin resultados"
                        font { family: root.uiFont; pixelSize: 15 }
                        color: root.tint(pal.secondaryText, 0.7)
                    }
                    ListView {
                        id: list
                        anchors { fill: parent; topMargin: 8; bottomMargin: 14; leftMargin: 12; rightMargin: 12 }
                        clip: true
                        model: root.results
                        boundsBehavior: Flickable.StopAtBounds
                        highlightMoveDuration: 0
                        onModelChanged: currentIndex = 0

                        delegate: Item {
                            id: row
                            required property var modelData
                            required property int index
                            readonly property bool current: ListView.isCurrentItem
                            readonly property bool first: index === 0
                                || root.results[index - 1]?.section !== modelData.section
                            width: list.width
                            height: root.rowHeight + (first ? 28 : 0)

                            Text {
                                visible: row.first
                                x: 12; y: 8
                                text: row.modelData.section
                                font { family: root.uiFont; pixelSize: 12; weight: Font.DemiBold }
                                color: root.tint(pal.secondaryText, 0.65)
                            }
                            Rectangle {
                                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                                height: root.rowHeight
                                radius: 14
                                color: row.current ? root.tint(pal.accentPrimary, 0.32) : "transparent"

                                Item {
                                    id: iconBox
                                    readonly property string source: row.modelData.icon
                                        ? Quickshell.iconPath(row.modelData.icon, true) : ""
                                    anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                                    width: 32; height: 32
                                    IconImage {
                                        anchors.fill: parent
                                        visible: iconBox.source !== ""
                                        source: iconBox.source
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        visible: iconBox.source === ""
                                        text: row.modelData.glyph
                                        font { family: root.iconFont; pixelSize: 20 }
                                        color: pal.secondaryText
                                    }
                                }
                                Column {
                                    anchors {
                                        left: iconBox.right; leftMargin: 12
                                        right: hint.left; rightMargin: 12
                                        verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        width: parent.width
                                        text: row.modelData.title
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                        font { family: root.uiFont; pixelSize: row.modelData.kind === "calc" ? 20 : 15; weight: Font.Medium }
                                        color: pal.surfaceText
                                    }
                                    Text {
                                        width: parent.width
                                        visible: text !== ""
                                        text: row.modelData.sub
                                        textFormat: Text.PlainText
                                        elide: Text.ElideMiddle
                                        maximumLineCount: 1
                                        font { family: root.uiFont; pixelSize: 12 }
                                        color: root.tint(pal.secondaryText, 0.65)
                                    }
                                }
                                Text {
                                    id: hint
                                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                    opacity: row.current ? 1 : 0
                                    text: ["calc", "clip"].includes(row.modelData.kind) ? "Copiar ↵" : "Abrir ↵"
                                    font { family: root.uiFont; pixelSize: 12 }
                                    color: root.tint(pal.secondaryText, 0.8)
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    // Movement only: a list appearing under a still pointer must not steal the selection
                                    property point last: Qt.point(-1, -1)
                                    onPositionChanged: m => {
                                        const p = mapToItem(null, m.x, m.y)
                                        if (last.x >= 0 && (p.x !== last.x || p.y !== last.y)) list.currentIndex = row.index
                                        last = p
                                    }
                                    onClicked: m => root.activate(row.modelData, m.modifiers & Qt.ControlModifier)
                                }
                            }
                        }
                    }
                }
            }

            Row {
                id: buttons
                anchors { right: parent.right; top: parent.top }
                spacing: 10
                opacity: stage.showButtons ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 140 } }
                Repeater {
                    model: root.modes
                    Glass {
                        id: btn
                        required property var modelData
                        width: root.barHeight; height: root.barHeight; radius: height / 2
                        scale: area.containsMouse ? 1.06 : 1
                        Behavior on scale { NumberAnimation { duration: 120 } }
                        Text {
                            anchors.centerIn: parent
                            text: btn.modelData.glyph
                            font { family: root.iconFont; pixelSize: 21 }
                            color: area.containsMouse ? pal.surfaceText : pal.secondaryText
                        }
                        MouseArea {
                            id: area
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: { root.setMode(btn.modelData.id); input.forceActiveFocus() }
                        }
                    }
                }
            }
        }
    }
}
