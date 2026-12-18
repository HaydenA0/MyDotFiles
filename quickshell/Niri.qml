pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// What the bar needs from niri: each screen's workspaces and their windows,
// whether mod is held, and when the focus moves.
Singleton {
    id: niri

    // Each screen's workspaces, by output name: {focused, workspaces: [{num,
    // current, windows: [{app, title, focused}]}]}, by number (as
    // `focus-workspace` counts them), windows left to right (floating ones
    // last). `current` is the one the screen shows; `focused`, the window a
    // workspace has the focus on.
    property var screens: ({})
    // Mod is held (modkey.py tells), for the overview.
    property bool modHeld: false
    // A shortcut was used while mod was held (a screenshot, say): no
    // overview until mod is let go.
    property bool shortcutUsed: false

    // A window or workspace got the focus; sent once `screens` has caught up.
    signal focusMoved()

    property bool refreshAgain: false
    property bool focusPending: false

    function refresh() {
        if (state.running)
            refreshAgain = true;
        else
            state.running = true;
    }

    function handle(event) {
        const kind = Object.keys(event)[0];
        if (kind === "WindowFocusChanged" || kind === "WorkspaceActivated")
            focusPending = true;
        if (kind.startsWith("Window") || kind.startsWith("Workspace"))
            refresh();
    }

    function parse(windows, workspaces) {
        const found = {};
        const byId = {};
        for (const workspace of workspaces) {
            if (!workspace.output)
                continue;
            const screen = found[workspace.output] || (found[workspace.output] = { focused: false, workspaces: [] });
            const entry = { num: workspace.idx, current: workspace.is_active, active: workspace.active_window_id, windows: [] };
            screen.workspaces.push(entry);
            if (workspace.is_focused)
                screen.focused = true;
            byId[workspace.id] = entry;
        }
        // Floating windows have no place in the strip: after the others.
        const place = w => w.layout && w.layout.pos_in_scrolling_layout || [1e6, w.id];
        const sorted = windows.slice().sort((a, b) => place(a)[0] - place(b)[0] || place(a)[1] - place(b)[1]);
        for (const window of sorted) {
            const workspace = byId[window.workspace_id];
            if (workspace) {
                workspace.windows.push({
                    app: window.app_id || "",
                    title: window.title || "",
                    focused: window.id === workspace.active,
                });
            }
        }
        for (const output in found)
            found[output].workspaces.sort((a, b) => a.num - b.num);
        return found;
    }

    Process {
        id: modkey
        running: true
        command: ["python3", "-I", Quickshell.shellDir + "/modkey.py"]
        stdout: SplitParser {
            onRead: line => {
                if (line === "down") {
                    niri.modHeld = true;
                } else if (line === "up") {
                    niri.modHeld = false;
                    niri.shortcutUsed = false;
                } else if (line === "key") {
                    niri.shortcutUsed = true;
                }
            }
        }
        onExited: restartModkey.start()
    }

    Timer {
        id: restartModkey
        interval: 2000
        onTriggered: modkey.running = true
    }

    Process {
        id: state
        running: true
        command: ["sh", "-c", "niri msg -j windows && niri msg -j workspaces"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const lines = text.trim().split("\n");
                    niri.screens = niri.parse(JSON.parse(lines[0]), JSON.parse(lines[1]));
                } catch (e) {}
                if (niri.focusPending && !niri.refreshAgain) {
                    niri.focusPending = false;
                    niri.focusMoved();
                }
            }
        }
        onExited: {
            if (niri.refreshAgain) {
                niri.refreshAgain = false;
                running = true;
            }
        }
    }

    Process {
        id: events
        running: true
        command: ["niri", "msg", "-j", "event-stream"]
        stdout: SplitParser {
            onRead: line => {
                try {
                    niri.handle(JSON.parse(line));
                } catch (e) {}
            }
        }
        onExited: reconnect.start()
    }

    Timer {
        id: reconnect
        interval: 1000
        onTriggered: {
            events.running = true;
            niri.refresh();
        }
    }
}
