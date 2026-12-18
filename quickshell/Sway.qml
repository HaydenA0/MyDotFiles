pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// What the bar needs from sway: the workspaces and their windows, whether
// mod is held, and when the focus moves.
Singleton {
    id: sway

    // Every workspace, by number: {num, name, output, focused, visible,
    // windows: [{app, title, focused}]}, windows left to right.
    property var workspaces: []
    // Mod is held: sway says so as the `overview` bar's state (see the bar
    // block in ~/.config/sway/config).
    property bool modHeld: false
    // A shortcut was used while mod was held (a screenshot, say): no
    // overview until mod is let go.
    property bool shortcutUsed: false

    // A window or workspace got the focus, or a window opened.
    signal focusMoved()

    property bool refreshAgain: false

    function refresh() {
        if (tree.running)
            refreshAgain = true;
        else
            tree.running = true;
    }

    function handle(event) {
        if (event.visible_by_modifier !== undefined) {
            modHeld = event.visible_by_modifier;
            if (!modHeld)
                shortcutUsed = false;
        } else if (event.binding !== undefined) {
            if (modHeld)
                shortcutUsed = true;
        } else {
            refresh();
            if (event.change === "focus" || event.change === "new")
                focusMoved();
        }
    }

    function windowsOf(node, into) {
        for (const child of node.nodes.concat(node.floating_nodes)) {
            if (child.nodes.length === 0 && child.floating_nodes.length === 0 && child.pid) {
                const x11 = child.window_properties || {};
                into.push({
                    app: child.app_id || x11.class || x11.instance || "",
                    title: child.name || "",
                    focused: child.focused,
                });
            } else {
                windowsOf(child, into);
            }
        }
        return into;
    }

    function hasFocus(node) {
        return node.focused || node.nodes.concat(node.floating_nodes).some(hasFocus);
    }

    function parse(root) {
        const found = [];
        for (const output of root.nodes) {
            if (output.name === "__i3")
                continue;
            for (const workspace of output.nodes) {
                found.push({
                    num: workspace.num,
                    name: workspace.name,
                    output: output.name,
                    focused: hasFocus(workspace),
                    visible: output.current_workspace === workspace.name,
                    windows: windowsOf(workspace, []),
                });
            }
        }
        return found.sort((a, b) => a.num - b.num);
    }

    Process {
        id: tree
        running: true
        command: ["swaymsg", "-r", "-t", "get_tree"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    sway.workspaces = sway.parse(JSON.parse(text));
                } catch (e) {}
            }
        }
        onExited: {
            if (sway.refreshAgain) {
                sway.refreshAgain = false;
                running = true;
            }
        }
    }

    Process {
        id: events
        running: true
        command: ["swaymsg", "-r", "-m", "-t", "subscribe", '["window","workspace","bar_state_update","binding"]']
        stdout: SplitParser {
            onRead: line => {
                try {
                    sway.handle(JSON.parse(line));
                } catch (e) {}
            }
        }
        // Sway restarted its IPC (a reload can): listen again.
        onExited: reconnect.start()
    }

    Timer {
        id: reconnect
        interval: 1000
        onTriggered: {
            events.running = true;
            sway.refresh();
        }
    }
}
