import QtQuick
import QtQuick.Shapes

// One of the bar's two soft lights: a glow of `light` wandering across
// `area` on a slow loop, `phase` along it.
ShapePath {
    id: path

    required property Item area
    required property real time
    required property color light
    required property real phase

    readonly property real cx: area.width * (0.5 + 0.5 * Math.sin(time * 0.55 + phase))
    readonly property real cy: area.height * (0.5 + 0.5 * Math.cos(time * 0.4 + phase * 0.7))

    strokeColor: "transparent"
    fillGradient: RadialGradient {
        centerX: path.cx
        centerY: path.cy
        focalX: path.cx
        focalY: path.cy
        centerRadius: Math.max(path.area.width, path.area.height) * 0.8
        focalRadius: 0
        GradientStop { position: 0; color: Qt.rgba(path.light.r, path.light.g, path.light.b, 0.5) }
        GradientStop { position: 1; color: Qt.rgba(path.light.r, path.light.g, path.light.b, 0) }
    }
    PathRectangle { width: path.area.width; height: path.area.height; radius: path.area.height / 2 }
}
