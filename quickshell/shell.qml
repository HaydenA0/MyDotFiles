import QtQuick
import Quickshell

// The bar, one on each screen, and the screens panel (mod+p); started by
// niri (~/.config/niri/config.kdl).
ShellRoot {
    Variants {
        model: Quickshell.screens
        delegate: Bar {}
    }

    Displays {}
}
