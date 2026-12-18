import QtQuick
import Quickshell

// The bar, one on each screen; started by niri (~/.config/niri/config.kdl).
ShellRoot {
    Variants {
        model: Quickshell.screens
        delegate: Bar {}
    }
}
