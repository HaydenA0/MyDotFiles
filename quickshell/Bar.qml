import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

// A screen's bar, at its top left, hidden until wanted. Switching windows
// shows it for a moment with the current workspace's windows: their icons,
// and the title of the one with the focus. Holding mod shows every
// workspace with windows, numbered (mod+that number goes there), with all
// their titles.
//
// The glass is frosted (niri blurs behind it, see the `bar` layer rule in
// ~/.config/niri/config.kdl), tinted with the current app's icon color,
// with light on its top and a thin bright rim.
PanelWindow {
    id: bar

    required property ShellScreen modelData
    screen: modelData

    readonly property int barHeight: 28
    // How long it stays after a switch, and how long mod has to be held for
    // the overview, so a quick shortcut doesn't flash it.
    readonly property int hold: 1500
    readonly property int overviewDelay: 200

    readonly property var workspaces: Niri.screens[modelData.name] ? Niri.screens[modelData.name].workspaces : []
    readonly property var current: workspaces.find(w => w.current) || null
    readonly property bool hasFocus: Niri.screens[modelData.name] ? Niri.screens[modelData.name].focused : false
    readonly property var focusedWindow: current ? current.windows.find(w => w.focused) || current.windows[0] || null : null

    property bool flashing: false
    property bool overviewReady: false
    readonly property bool overview: Niri.modHeld && !Niri.shortcutUsed && overviewReady
    readonly property bool wanted: (overview || flashing) && groups.length > 0
    // The workspaces it shows: the current one, or in the overview all with
    // windows.
    readonly property var groups: overview
        ? workspaces.filter(w => w.windows.length > 0)
        : (current && current.windows.length > 0 ? [current] : [])

    anchors.top: true
    anchors.left: true
    margins.top: 12
    margins.left: 12
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "bar"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // Clicks go through to the windows under it.
    mask: Region {}
    color: "transparent"
    implicitWidth: Math.max(glass.width, barHeight)
    implicitHeight: barHeight
    visible: wanted || glass.opacity > 0

    Connections {
        target: Niri
        function onFocusMoved() {
            if (bar.hasFocus) {
                bar.flashing = true;
                flash.restart();
            }
        }
        function onModHeldChanged() {
            if (Niri.modHeld) {
                delay.restart();
            } else {
                delay.stop();
                bar.overviewReady = false;
            }
        }
    }

    Timer {
        id: flash
        interval: bar.hold
        onTriggered: bar.flashing = false
    }

    Timer {
        id: delay
        interval: bar.overviewDelay
        onTriggered: bar.overviewReady = true
    }

    function iconFor(app) {
        if (!app)
            return "";
        DesktopEntries.applications.values; // look again once they're loaded
        const entry = DesktopEntries.heuristicLookup(app);
        return Quickshell.iconPath(entry && entry.icon ? entry.icon : app.toLowerCase(), true);
    }

    function shorten(text, max) {
        return text.length > max ? text.slice(0, max - 1) + "…" : text;
    }

    // The glass's tint: the current app's icon's main color, the most
    // present colorful one, kept calm enough for white text. Icons with no
    // color, and apps with no icon, get a neutral dark one.
    readonly property color neutral: Qt.rgba(0.08, 0.08, 0.1, 1)
    property color tint: neutral
    Behavior on tint { ColorAnimation { duration: 300 } }

    readonly property string focusedApp: focusedWindow ? focusedWindow.app : ""

    // The color picker reads only files, not icons from the theme: the
    // focused app's icon is drawn out of sight and saved in Quickshell's
    // cache for it.
    IconImage {
        id: sample
        x: -64
        implicitSize: 32
        source: bar.iconFor(bar.focusedApp)
        onStatusChanged: bar.sampleColors()
    }

    onVisibleChanged: sampleColors()
    onFocusedAppChanged: {
        if (iconFor(focusedApp) === "")
            tint = neutral;
    }

    function sampleColors() {
        if (!visible || sample.source == "" || sample.status !== Image.Ready)
            return;
        const app = focusedApp;
        sample.grabToImage(result => {
            const path = Quickshell.cachePath("icon-" + app.replace(/[^\w.-]/g, "_") + ".png");
            if (app === bar.focusedApp && result.saveToFile(path))
                quantizer.source = "file://" + path;
        });
    }

    ColorQuantizer {
        id: quantizer
        depth: 3
        rescaleSize: 32
        onColorsChanged: bar.pickTint(colors)
    }

    function pickTint(colors) {
        const colorful = [];
        for (let i = 0; i < colors.length; i++) {
            if (colors[i].a > 0.5 && colors[i].hsvSaturation >= 0.2 && colors[i].hsvHue >= 0)
                colorful.push(colors[i]);
        }
        if (colorful.length === 0) {
            tint = neutral;
            return;
        }
        // The quantizer's colors each stand for about as many pixels: a
        // color is as present as the colors of about its hue.
        const near = (a, b) => Math.min(Math.abs(a - b) % 1, 1 - Math.abs(a - b) % 1) < 0.06;
        const presence = c => colorful.filter(o => near(o.hsvHue, c.hsvHue)).length * (0.3 + c.hsvSaturation);
        const main = colorful.reduce((a, b) => presence(b) > presence(a) ? b : a);
        tint = Qt.hsva(main.hsvHue, Math.min(Math.max(main.hsvSaturation, 0.35), 0.7),
            Math.min(Math.max(main.hsvValue, 0.35), 0.6), 1);
    }

    Item {
        id: glass
        height: bar.barHeight
        width: tabs.width + 8
        opacity: bar.wanted ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: bar.wanted ? 120 : 300 } }
        Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.InOutCubic } }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            // The app's color over the blur.
            ShapePath {
                strokeColor: "transparent"
                fillColor: Qt.rgba(bar.tint.r, bar.tint.g, bar.tint.b, 0.45)
                PathRectangle { width: glass.width; height: glass.height; radius: glass.height / 2 }
            }
            // Light falling on its top, and a thin bright rim.
            ShapePath {
                strokeColor: Qt.rgba(1, 1, 1, 0.3)
                strokeWidth: 1
                fillGradient: LinearGradient {
                    x1: 0; y1: 0; x2: 0; y2: glass.height
                    GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.14) }
                    GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
                }
                PathRectangle { x: 0.5; y: 0.5; width: glass.width - 1; height: glass.height - 1; radius: (glass.height - 1) / 2 }
            }
        }

        Row {
            id: tabs
            x: 4
            height: parent.height
            spacing: 6

            Repeater {
                model: bar.groups
                delegate: Row {
                    id: group
                    required property var modelData
                    height: tabs.height
                    spacing: 4

                    // The workspace's number, in the overview: lit for the
                    // current one.
                    Item {
                        visible: bar.overview
                        width: 20
                        height: parent.height
                        Rectangle {
                            anchors.centerIn: parent
                            width: 17
                            height: 17
                            radius: 8.5
                            color: group.modelData.current ? Qt.rgba(1, 1, 1, 0.9) : Qt.rgba(0, 0, 0, 0.45)
                        }
                        Text {
                            anchors.centerIn: parent
                            text: group.modelData.num
                            font.family: "Inter"
                            font.bold: true
                            font.pixelSize: 11
                            color: group.modelData.current ? "black" : "white"
                        }
                    }

                    Repeater {
                        model: group.modelData.windows
                        delegate: Row {
                            id: tab
                            required property var modelData
                            readonly property bool lit: modelData.focused && group.modelData.current
                            readonly property string icon: bar.iconFor(modelData.app)
                            height: tabs.height
                            spacing: 2

                            // Its app's icon, or else a dot; the focused
                            // one bigger, with a soft glow.
                            Item {
                                width: 22
                                height: parent.height
                                Rectangle {
                                    visible: tab.lit
                                    anchors.centerIn: parent
                                    width: 24
                                    height: 24
                                    radius: 12
                                    color: Qt.rgba(1, 1, 1, 0.18)
                                }
                                IconImage {
                                    visible: tab.icon !== ""
                                    anchors.centerIn: parent
                                    source: tab.icon
                                    implicitSize: tab.lit ? 20 : 18
                                    opacity: tab.lit ? 1 : 0.6
                                }
                                Rectangle {
                                    visible: tab.icon === ""
                                    anchors.centerIn: parent
                                    width: tab.lit ? 11 : 8
                                    height: width
                                    radius: width / 2
                                    color: Qt.rgba(1, 1, 1, tab.lit ? 1 : 0.75)
                                    border.color: Qt.rgba(0, 0, 0, 0.35)
                                    border.width: 1.5
                                }
                            }

                            // The focused window's title; in the overview,
                            // every window's, shorter, the others dimmer.
                            Text {
                                visible: bar.overview || tab.lit
                                anchors.verticalCenter: parent.verticalCenter
                                rightPadding: 6
                                text: bar.shorten(tab.modelData.title, bar.overview ? 28 : 60)
                                font.family: "Inter"
                                font.bold: true
                                font.pixelSize: bar.overview ? 13 : 14
                                color: Qt.rgba(1, 1, 1, tab.lit || !bar.overview ? 1 : 0.55)
                            }
                        }
                    }
                }
            }
        }
    }
}
