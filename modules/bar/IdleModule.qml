// Status bar idle inhibitor toggle.
// Manages systemd-inhibit idle sleep locks without external pkill calls.

import QtQuick
import "../../config"
import "../../services"
import "../../components"

BarModule {
    id: root

    readonly property bool inhibited: SystemState.idleInhibited
    implicitWidth: implicitHeight
    horizontalPadding: 0
    moduleColor: inhibited ? Theme.primary_container : Theme.surface_container_high

    onClicked: SystemState.toggleIdleInhibit()

    BarModule.Icon {
        text: root.inhibited ? "" : ""
        color: root.inhibited ? Theme.on_primary_container : Theme.on_surface_variant
        scaleFactor: root.scaleFactor
    }
}
