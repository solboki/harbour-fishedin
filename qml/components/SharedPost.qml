// A publication shared inside another one: author, text, first picture.
import QtQuick 2.6
import Sailfish.Silica 1.0

BackgroundItem {
    id: root

    property var post: ({})
    property bool full
    readonly property string excerpt: {
        var t = (post.text || "").split("\n").slice(0, 6).join("\n")
        if (t.length > 300) t = t.substring(0, 300).replace(/\s+\S*$/, "") + " …"
        return t
    }
    readonly property var images: post.images || []

    height: column.height + 2 * Theme.paddingMedium

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.color: Theme.rgba(Theme.primaryColor, 0.25)
        radius: Theme.paddingSmall
    }
    Column {
        id: column
        y: Theme.paddingMedium
        width: parent.width
        spacing: Theme.paddingMedium

        Item {
            x: Theme.paddingMedium
            width: parent.width - 2 * x
            height: avatar.height
            Avatar {
                id: avatar
                width: Theme.iconSizeMedium
                source: root.post.actorPicture || ""
                link: root.post.actorUrl || ""
            }
            Column {
                anchors {
                    left: avatar.right; leftMargin: Theme.paddingMedium; right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    font.bold: true
                    font.pixelSize: Theme.fontSizeSmall
                    text: root.post.actor || ""
                }
                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: root.post.actorDescription || ""
                }
            }
        }
        Label {
            x: Theme.paddingMedium
            width: parent.width - 2 * x
            wrapMode: Text.Wrap
            visible: text !== ""
            font.pixelSize: Theme.fontSizeSmall
            text: root.full ? (root.post.text || "") : root.excerpt
        }
        Label {
            x: Theme.paddingMedium
            width: parent.width - 2 * x
            wrapMode: Text.Wrap
            visible: text !== ""
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
            text: root.post.articleTitle || ""
        }
        Image {
            visible: root.images.length > 0
            width: parent.width
            height: !visible ? 0 : status === Image.Ready
                    ? Math.min(width * implicitHeight / Math.max(1, implicitWidth), width * 1.4)
                    : width * 0.5
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            source: visible ? root.images[0] : ""
        }
    }
}
