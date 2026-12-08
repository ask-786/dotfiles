import QtQuick
import qs

// Header (icon + text on each side), a Graph of recent samples and a dim
// footer line; quick settings' network and GPU tiles.
Column {
    id: tile

    property string leftIcon
    property color leftIconColor: Theme.fgDim
    property string leftText
    property bool leftIsValue: false // styled as a reading, not a label
    property string rightIcon
    property string rightText
    property var series: []
    property real max: 0
    property real minMax: 1
    property string footer
    property string footerRight

    spacing: 6

    Item {
        width: parent.width
        height: 18

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            Icon { text: tile.leftIcon; size: 15; color: tile.leftIconColor }
            StyledText {
                text: tile.leftText
                color: tile.leftIsValue ? Theme.fg : Theme.fgDim
                font.pixelSize: tile.leftIsValue ? Theme.fontSize - 1 : Theme.fontSize - 2
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            Icon { visible: tile.rightIcon !== ""; text: tile.rightIcon; size: 15; color: Theme.fgDim }
            StyledText { text: tile.rightText; font.pixelSize: Theme.fontSize - 1 }
        }
    }

    Graph {
        width: parent.width
        height: 44
        series: tile.series
        max: tile.max
        minMax: tile.minMax
    }

    Item {
        width: parent.width
        height: 16

        StyledText {
            id: footRight
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: tile.footerRight
            color: Theme.fgDim
            font.pixelSize: Theme.fontSize - 2
        }

        // Cut from the left, like the address used to be, so the
        // useful end stays readable.
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, parent.width - (footRight.text ? footRight.width + 8 : 0))
            elide: Text.ElideLeft
            text: tile.footer
            color: Theme.fgDim
            font.pixelSize: Theme.fontSize - 2
        }
    }
}
