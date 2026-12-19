// One publication of the feed. `full` shows the whole text.
import QtQuick 2.6
import Sailfish.Silica 1.0

Column {
    id: root

    property var post
    property bool full
    property bool liked: post.liked
    property int likes: post.likes
    signal opened()

    // The text is shortened here rather than with maximumLineCount and
    // elide: on some long texts that combination freezes the text layout
    // of Qt 5.6.
    readonly property string excerpt: {
        var t = (post.text || "").split("\n").slice(0, 8).join("\n")
        if (t.length > 420) t = t.substring(0, 420).replace(/\s+\S*$/, "")
        return t
    }
    readonly property bool cut: excerpt.length < (post.text || "").length

    width: parent ? parent.width : 0
    spacing: Theme.paddingMedium

    Label {
        visible: text !== ""
        x: Theme.horizontalPageMargin
        width: parent.width - 2 * x
        wrapMode: Text.Wrap
        font.pixelSize: Theme.fontSizeExtraSmall
        color: Theme.secondaryColor
        text: root.post.header || (root.post.sponsored ? qsTr("Sponsored") : "")
    }

    BackgroundItem {
        width: parent.width
        height: Math.max(avatar.height, who.height) + Theme.paddingSmall
        onClicked: app.openProfileOrWeb(root.post.actorUrl)

        Avatar {
            id: avatar
            x: Theme.horizontalPageMargin
            source: root.post.actorPicture
        }
        Column {
            id: who
            anchors {
                left: avatar.right; leftMargin: Theme.paddingMedium
                right: parent.right; rightMargin: Theme.horizontalPageMargin
            }
            Label {
                width: parent.width
                truncationMode: TruncationMode.Fade
                font.bold: true
                text: root.post.actor
            }
            Label {
                width: parent.width
                truncationMode: TruncationMode.Fade
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                visible: text !== ""
                text: root.post.actorDescription
            }
            Label {
                width: parent.width
                truncationMode: TruncationMode.Fade
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                visible: text !== ""
                text: root.post.when
            }
        }
    }

    Label {
        id: body
        visible: text !== ""
        x: Theme.horizontalPageMargin
        width: parent.width - 2 * x
        wrapMode: Text.Wrap
        text: root.full || !root.cut ? root.post.text : root.excerpt
        MouseArea { anchors.fill: parent; onClicked: root.opened() }
    }
    Label {
        visible: !root.full && root.cut
        x: Theme.horizontalPageMargin
        color: Theme.highlightColor
        text: qsTr("… see more")
        MouseArea { anchors.fill: parent; onClicked: root.opened() }
    }

    Repeater {
        model: root.full ? root.post.images : root.post.images.slice(0, 1)
        Image {
            width: root.width
            height: status === Image.Ready
                    ? Math.min(width * sourceSize.height / Math.max(1, sourceSize.width), width * 1.4)
                    : width * 0.5
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            source: modelData

            Rectangle {
                anchors.fill: parent
                color: Theme.rgba(Theme.highlightBackgroundColor, 0.1)
                visible: parent.status !== Image.Ready
            }
            Icon {
                anchors.centerIn: parent
                visible: root.post.video
                source: "image://theme/icon-l-play"
            }
            Label {
                anchors { right: parent.right; bottom: parent.bottom; margins: Theme.paddingMedium }
                visible: !root.full && root.post.images.length > 1
                font.pixelSize: Theme.fontSizeExtraSmall
                text: "1/" + root.post.images.length
            }
            MouseArea {
                anchors.fill: parent
                onClicked: (root.post.video || root.post.document) ? app.openWeb(root.post.url) : root.opened()
            }
        }
    }

    BackgroundItem {
        visible: root.post.articleTitle !== ""
        width: parent.width
        height: article.height + 2 * Theme.paddingMedium
        onClicked: root.post.articleUrl ? Qt.openUrlExternally(root.post.articleUrl) : root.opened()
        Rectangle { anchors.fill: parent; color: Theme.rgba(Theme.primaryColor, 0.07) }
        Column {
            id: article
            x: Theme.horizontalPageMargin
            y: Theme.paddingMedium
            width: parent.width - 2 * x
            Label {
                width: parent.width
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                text: root.post.articleTitle
            }
            Label {
                width: parent.width
                truncationMode: TruncationMode.Fade
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: root.post.articleSubtitle
            }
        }
    }

    SharedPost {
        visible: !!root.post.reshared
        x: Theme.paddingLarge
        width: parent.width - 2 * x
        post: root.post.reshared || ({})
        full: root.full
        onClicked: root.opened()
    }

    Row {
        x: Theme.horizontalPageMargin
        width: parent.width - 2 * x
        height: Theme.itemSizeExtraSmall

        BackgroundItem {
            width: parent.width / 2
            height: parent.height
            onClicked: {
                var on = !root.liked
                root.liked = on
                root.likes += on ? 1 : -1
                app.request("react", [root.post.threadUrn, "LIKE", on], null, function(e) {
                    root.liked = !on
                    root.likes += on ? -1 : 1
                })
            }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.paddingMedium
                Icon {
                    width: Theme.iconSizeSmallPlus; height: width
                    source: root.liked ? "image://theme/icon-m-like" : "image://theme/icon-m-outline-like"
                    highlighted: root.liked
                }
                Label {
                    font.pixelSize: Theme.fontSizeSmall
                    color: root.liked ? Theme.highlightColor : Theme.secondaryColor
                    text: root.likes > 0 ? root.likes : qsTr("Like")
                }
            }
        }
        BackgroundItem {
            width: parent.width / 2
            height: parent.height
            onClicked: root.opened()
            Row {
                anchors { verticalCenter: parent.verticalCenter; right: parent.right }
                spacing: Theme.paddingMedium
                Icon {
                    width: Theme.iconSizeSmallPlus; height: width
                    source: "image://theme/icon-m-chat"
                }
                Label {
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryColor
                    text: root.post.comments > 0
                          ? (root.post.comments > 1 ? qsTr("%1 comments") : qsTr("%1 comment")).arg(root.post.comments)
                          : qsTr("Comment")
                }
            }
        }
    }
}
