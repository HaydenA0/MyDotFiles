import QtQuick
import Quickshell

// The bar, one on each screen; started by sway (~/.config/sway/config).
ShellRoot {
    Variants {
        model: Quickshell.screens
        delegate: Bar {}
    }
}
