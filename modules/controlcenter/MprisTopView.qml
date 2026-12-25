// Vertical media player banner layout.
// Displays centered cover art banner, track metadata, and bottom playback controls.

import QtQuick
import QtQuick.Layouts
import "../../config"
import "../../services"
import "../../components"

ColumnLayout {
    id: root

    property real scaleFactor: 1.0
    property real artRatio: 1.77
    signal toggleMode()

    readonly property bool isWide: artRatio > 1.25
    // root fills parent with margins already applied, so root.width is the card's inner width.
    readonly property real availW: Math.max(Math.round(120 * scaleFactor), Math.round(root.width))
    readonly property real bannerH: isWide
        ? Math.max(Math.round(96 * scaleFactor), Math.min(Math.round(150 * scaleFactor), Math.round(availW / artRatio)))
        : Math.round(152 * scaleFactor)
    readonly property real bannerW: isWide
        ? availW
        : Math.max(Math.round(90 * scaleFactor), Math.min(availW, Math.round(bannerH * artRatio)))

    anchors.fill: parent
    anchors.margins: Math.round(8 * scaleFactor)
    spacing: Math.round(4 * scaleFactor)

    Item {
        Layout.alignment: Qt.AlignHCenter
        Layout.preferredHeight: root.bannerH
        Layout.preferredWidth: root.bannerW

        Rectangle {
            anchors.fill: parent
            radius: Metrics.cornerRadius - 2
            color: Theme.surface_container_lowest
            clip: true

            Image {
                id: topImg
                anchors.fill: parent
                source: root.visible ? MediaState.artSource : ""
                fillMode: Image.PreserveAspectFit
                smooth: true
                asynchronous: true
                sourceSize: Qt.size(Math.max(1, Math.round(width * 2)), Math.max(1, Math.round(height * 2)))
                cache: true
                visible: status === Image.Ready && source !== ""
            }

            Text {
                anchors.centerIn: parent
                text: "󰎆"
                color: Theme.secondary
                font.family: Typography.family
                font.pixelSize: Math.round(28 * root.scaleFactor)
                font.bold: Typography.globalBold
                font.italic: Typography.globalItalic
                visible: topImg.status !== Image.Ready || MediaState.artSource === ""
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: { Logger.debug("MprisCard", "Top art click -> toggleMode"); root.toggleMode(); }
            }
        }
    }

    MarqueeText {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(18 * root.scaleFactor)
        text: MediaState.cleanTitle !== "" ? MediaState.cleanTitle : "No Media Active"
        color: Theme.on_surface
        pixelSize: Typography.size(root.scaleFactor)
        centerWhenFit: true
    }

    MarqueeText {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(16 * root.scaleFactor)
        readonly property string timeStr: MediaState.timeSummary
        text: MediaState.cleanArtist ? `${MediaState.cleanArtist}  •  ${timeStr}` : timeStr
        color: Theme.on_surface_variant
        pixelSize: Typography.sizeSmall(root.scaleFactor)
        centerWhenFit: true
    }

    Item {
        visible: MediaState.trackLen > 0
        Layout.fillWidth: true
        Layout.leftMargin: Math.round(10 * root.scaleFactor)
        Layout.rightMargin: Math.round(10 * root.scaleFactor)
        Layout.preferredHeight: Math.round(10 * root.scaleFactor)

        readonly property real progress: MediaState.trackLen > 0
            ? Math.max(0, Math.min(1, MediaState.trackPos / MediaState.trackLen))
            : 0

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: Math.max(3, Math.round(4 * root.scaleFactor))
            radius: height / 2
            color: Theme.surface_container_highest

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.round(parent.width * parent.parent.progress)
                radius: parent.radius
                color: Theme.primary
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: MediaState.canSeek && MediaState.trackLen > 0
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

            function seekAt(xPos) {
                if (width <= 0) return;
                let ratio = Math.max(0, Math.min(1, xPos / width));
                MediaState.seekTo(ratio * MediaState.trackLen);
            }

            onPressed: mouse => seekAt(mouse.x)
            onPositionChanged: mouse => { if (pressed) seekAt(mouse.x); }
        }
    }

    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        spacing: Math.round(20 * root.scaleFactor)
        Layout.bottomMargin: Math.round(2 * root.scaleFactor)

        IconButton {
            text: "󰒟"
            opacity: MediaState.canShuffle ? 1.0 : 0.4
            color: MediaState.isShuffled ? Theme.primary : Theme.outline
            pixelSize: Math.round(15 * root.scaleFactor)
            onClicked: MediaState.toggleShuffle()
        }

        IconButton {
            text: "󰒮"
            opacity: MediaState.canGoPrevious ? 1.0 : 0.4
            pixelSize: Math.round(18 * root.scaleFactor)
            onClicked: MediaState.previous()
        }

        IconButton {
            text: MediaState.isPlaying ? "󰏤" : "󰐊"
            color: MediaState.isPlaying ? Theme.primary : Theme.tertiary
            pixelSize: Math.round(20 * root.scaleFactor)
            onClicked: MediaState.togglePlay()
        }

        IconButton {
            text: "󰒭"
            opacity: MediaState.canGoNext ? 1.0 : 0.4
            pixelSize: Math.round(18 * root.scaleFactor)
            onClicked: MediaState.next()
        }

        IconButton {
            text: MediaState.loopMode === 1 ? "󰑘" : "󰑖"
            opacity: MediaState.canLoop ? 1.0 : 0.4
            color: MediaState.loopMode === 1 ? Theme.tertiary : (MediaState.loopMode === 2 ? Theme.primary : Theme.outline)
            pixelSize: Math.round(15 * root.scaleFactor)
            onClicked: MediaState.cycleLoop()
        }
    }
}
