// Round picture of a member or a company, with a placeholder icon.
import QtQuick 2.6
import Sailfish.Silica 1.0
import QtGraphicalEffects 1.0

Item {
    id: root
    property string source
    property string fallback: "image://theme/icon-m-person"
    width: Theme.iconSizeLarge
    height: width

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: Theme.rgba(Theme.highlightBackgroundColor, 0.2)
        visible: picture.status !== Image.Ready
        Icon {
            anchors.centerIn: parent
            width: parent.width * 0.6
            height: width
            source: root.fallback
        }
    }
    Image {
        id: picture
        anchors.fill: parent
        source: root.source
        sourceSize.width: width
        sourceSize.height: height
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: false
    }
    Rectangle { id: mask; anchors.fill: parent; radius: width / 2; visible: false }
    OpacityMask {
        anchors.fill: parent
        source: picture
        maskSource: mask
        visible: picture.status === Image.Ready
    }
}
