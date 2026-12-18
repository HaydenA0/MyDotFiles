import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// The screens panel, for a projector or a monitor: what's connected, and a
// choice of how to use it: the laptop's screen mirrored on the others, the
// others beside it (right or left), only the others, or only the laptop's.
// Opened with mod+p (`qs ipc call displays toggle`, in
// ~/.config/niri/config.kdl), and on its own when a screen is plugged in.
// Picked with the arrows and enter, a number, or a click; escape closes it.
//
// The choices last until niri restarts (`niri msg output`); a screen's
// usual place can go in config.kdl. Mirroring is wl-mirror's.
Scope {
    id: displays

    // The screens niri knows of, on or off: {name, laptop, on, width, about}.
    property var outputs: []
    property bool mirroring: false
    property bool loaded: false
    property bool open: false
    property int selected: 0
    // The screen it shows on: the one with the focus.
    property string screenName: ""

    readonly property var laptop: outputs.find(o => o.laptop) || null
    readonly property var others: outputs.filter(o => !o.laptop)
    readonly property var choices: [
        { id: "mirror", label: "Mirror", detail: "the laptop's screen on the other" },
        { id: "right", label: "Extend right", detail: "the other screen to the right" },
        { id: "left", label: "Extend left", detail: "the other screen to the left" },
        { id: "others", label: "Other screen only", detail: "the laptop's screen off" },
        { id: "laptop", label: "Laptop only", detail: "the other screen off" },
    ]
    readonly property string current: {
        if (!laptop || others.length === 0)
            return "laptop";
        if (mirroring)
            return "mirror";
        if (!laptop.on)
            return "others";
        if (!others.some(o => o.on))
            return "laptop";
        return others[0].x >= laptop.x ? "right" : "left";
    }

    function toggle() {
        if (open)
            open = false;
        else
            show();
    }

    function show() {
        selected = Math.max(0, choices.findIndex(c => c.id === current));
        focused.running = true;
    }

    IpcHandler {
        target: "displays"
        function toggle(): void {
            displays.toggle();
        }
    }

    // A shell command doing what a choice says. Screens are turned on before
    // others go off, so there's always one.
    function script(choice) {
        const sh = s => "'" + s.replace(/'/g, "'\\''") + "'";
        const out = (o, action) => "niri msg output " + sh(o.name) + " " + action;
        const lines = ["pkill -x wl-mirror"];
        const l = laptop;
        if (choice === "mirror") {
            for (const o of others)
                lines.push(out(o, "on"));
            lines.push("sleep 0.5");
            for (const o of others)
                lines.push("setsid -f wl-mirror --fullscreen-output " + sh(o.name) + " " + sh(l.name));
        } else if (choice === "right" || choice === "left") {
            const row = choice === "right" ? [l].concat(others) : others.concat([l]);
            let x = 0;
            for (const o of row) {
                lines.push(out(o, "on"), out(o, "position set " + x + " 0"));
                x += o.width;
            }
        } else if (choice === "others") {
            for (const o of others)
                lines.push(out(o, "on"));
            lines.push(out(l, "off"));
        } else {
            lines.push(out(l, "on"));
            for (const o of others)
                lines.push(out(o, "off"));
        }
        return lines.join("; ");
    }

    function choose(index) {
        if (!laptop || others.length === 0 || index < 0 || index >= choices.length)
            return;
        apply.command = ["sh", "-c", script(choices[index].id)];
        apply.running = true;
        open = false;
    }

    Process {
        id: apply
        onExited: poll.running = true
    }

    Process {
        id: focused
        command: ["niri", "msg", "-j", "focused-output"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    displays.screenName = JSON.parse(text).name;
                } catch (e) {}
                displays.open = true;
            }
        }
    }

    function parse(text) {
        const lines = text.trim().split("\n");
        const found = [];
        const all = JSON.parse(lines[0]);
        for (const name in all) {
            const o = all[name];
            const mode = o.modes[o.current_mode !== null ? o.current_mode : Math.max(0, o.modes.findIndex(m => m.is_preferred))];
            const size = mode ? mode.width + "×" + mode.height + " @ " + Math.round(mode.refresh_rate / 1000) + " Hz" : "";
            found.push({
                name: name,
                laptop: /^(eDP|LVDS|DSI)/.test(name),
                on: o.logical !== null,
                x: o.logical ? o.logical.x : 0,
                width: o.logical ? o.logical.width : (mode ? mode.width : 1920),
                about: [o.make, o.model].filter(s => s && s !== "Unknown").join(" ") + (size ? " · " + size : ""),
            });
        }
        found.sort((a, b) => (b.laptop - a.laptop) || a.name.localeCompare(b.name));
        // A screen plugged in: offer what to do with it.
        const before = outputs.map(o => o.name);
        if (loaded && found.some(o => !o.laptop && !before.includes(o.name)))
            show();
        outputs = found;
        mirroring = lines[1] === "mirroring";
        loaded = true;
    }

    Process {
        id: poll
        running: true
        command: ["sh", "-c", "niri msg -j outputs && (pgrep -x wl-mirror >/dev/null && echo mirroring || echo not)"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    displays.parse(text);
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: poll.running = true
    }

    PanelWindow {
        id: panel

        screen: Quickshell.screens.find(s => s.name === displays.screenName) || Quickshell.screens[0]
        visible: displays.open
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "displays"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        color: "transparent"
        implicitWidth: card.width
        implicitHeight: card.height

        readonly property real radius: 18
        readonly property bool usable: displays.laptop !== null && displays.others.length > 0

        Item {
            id: card
            width: 440
            height: content.height + 36
            focus: true

            Keys.onPressed: event => {
                const n = displays.choices.length;
                if (event.key === Qt.Key_Escape) {
                    displays.open = false;
                } else if (event.key === Qt.Key_Down || event.key === Qt.Key_J || event.key === Qt.Key_Tab) {
                    displays.selected = (displays.selected + 1) % n;
                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K || event.key === Qt.Key_Backtab) {
                    displays.selected = (displays.selected + n - 1) % n;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    displays.choose(displays.selected);
                } else if (event.key >= Qt.Key_1 && event.key < Qt.Key_1 + n) {
                    displays.choose(event.key - Qt.Key_1);
                } else {
                    return;
                }
                event.accepted = true;
            }

            // Clear frosted glass: the blur shows the colors behind it, under
            // a whisper of dark for the text, light on its top, a thin rim.
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: "transparent"
                    fillColor: Qt.rgba(0, 0, 0, 0.12)
                    PathRectangle { width: card.width; height: card.height; radius: panel.radius }
                }
                ShapePath {
                    strokeColor: Qt.rgba(1, 1, 1, 0.3)
                    strokeWidth: 1
                    fillGradient: LinearGradient {
                        x1: 0; y1: 0; x2: 0; y2: 60
                        GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.12) }
                        GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
                    }
                    PathRectangle { x: 0.5; y: 0.5; width: card.width - 1; height: card.height - 1; radius: panel.radius }
                }
            }

            Column {
                id: content
                x: 18
                y: 18
                width: card.width - 36
                spacing: 14

                Text {
                    text: "Screens"
                    font.family: "Inter"
                    font.bold: true
                    font.pixelSize: 17
                    color: "white"
                }

                // What's connected.
                Column {
                    width: parent.width
                    spacing: 8
                    Repeater {
                        model: displays.outputs
                        delegate: Column {
                            required property var modelData
                            width: parent.width
                            spacing: 2
                            Text {
                                text: (modelData.laptop ? "Laptop screen" : "Other screen") + "  ·  " + modelData.name
                                    + (modelData.on ? "" : "  ·  off")
                                font.family: "Inter"
                                font.bold: true
                                font.pixelSize: 13
                                color: Qt.rgba(1, 1, 1, modelData.on ? 1 : 0.6)
                            }
                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: modelData.about
                                font.family: "Inter"
                                font.pixelSize: 12
                                color: Qt.rgba(1, 1, 1, 0.6)
                            }
                        }
                    }
                }

                Text {
                    visible: !panel.usable
                    text: "No other screen is connected."
                    font.family: "Inter"
                    font.pixelSize: 13
                    color: Qt.rgba(1, 1, 1, 0.8)
                }

                // The choices.
                Column {
                    visible: panel.usable
                    width: parent.width
                    spacing: 4
                    Repeater {
                        model: displays.choices
                        delegate: Item {
                            id: choice
                            required property var modelData
                            required property int index
                            readonly property bool picked: displays.selected === index
                            width: parent.width
                            height: 40

                            Rectangle {
                                anchors.fill: parent
                                radius: 11
                                color: Qt.rgba(1, 1, 1, choice.picked ? 0.16 : (mouse.containsMouse ? 0.08 : 0))
                                border.color: Qt.rgba(1, 1, 1, choice.picked ? 0.35 : 0)
                                border.width: 1
                                Behavior on color { ColorAnimation { duration: 120 } }
                            }

                            Rectangle {
                                id: badge
                                x: 10
                                anchors.verticalCenter: parent.verticalCenter
                                width: 20
                                height: 20
                                radius: 10
                                color: choice.picked ? Qt.rgba(1, 1, 1, 0.9) : Qt.rgba(0, 0, 0, 0.4)
                                Text {
                                    anchors.centerIn: parent
                                    text: choice.index + 1
                                    font.family: "Inter"
                                    font.bold: true
                                    font.pixelSize: 11
                                    color: choice.picked ? "black" : "white"
                                }
                            }

                            Text {
                                anchors.left: badge.right
                                anchors.leftMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: choice.modelData.label
                                font.family: "Inter"
                                font.bold: true
                                font.pixelSize: 14
                                color: "white"
                            }

                            Text {
                                anchors.right: parent.right
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                text: choice.modelData.id === displays.current ? "now" : choice.modelData.detail
                                font.family: "Inter"
                                font.bold: choice.modelData.id === displays.current
                                font.pixelSize: 12
                                color: Qt.rgba(1, 1, 1, choice.modelData.id === displays.current ? 0.9 : 0.5)
                            }

                            MouseArea {
                                id: mouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onEntered: displays.selected = choice.index
                                onClicked: displays.choose(choice.index)
                            }
                        }
                    }
                }

                Text {
                    text: panel.usable ? "↑ ↓ or 1–5 to pick  ·  enter to apply  ·  esc to close" : "esc to close"
                    font.family: "Inter"
                    font.pixelSize: 11
                    color: Qt.rgba(1, 1, 1, 0.45)
                }
            }
        }
    }
}
