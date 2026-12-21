// One publication of the feed. `full` shows the whole text.
import QtQuick 2.6
import Sailfish.Silica 1.0

Column {
    id: root

    property var post
    property bool full
    // The user's reaction, as LinkedIn names it; "" when none.
    property string reacted: post.reacted || ""
    property int likes: post.likes
    property bool picking          // the row of reactions is shown
    property string refusal        // why the last reaction was not taken
    // LinkedIn's six reactions, in its order: like, celebrate, support,
    // love, insightful, funny.
    readonly property var reactions: [
        { type: "LIKE", emoji: "\ud83d\udc4d" }, { type: "PRAISE", emoji: "\ud83d\udc4f" },
        { type: "APPRECIATION", emoji: "", icon: Qt.resolvedUrl("../icons/support.svg") }, { type: "EMPATHY", emoji: "\u2764\ufe0f" },
        { type: "INTEREST", emoji: "\ud83d\udca1" }, { type: "ENTERTAINMENT", emoji: "\ud83d\ude04" }
    ]

    function reaction(type) {
        for (var i = 0; i < reactions.length; i++)
            if (reactions[i].type === type) return reactions[i]
        return { type: type, emoji: "" }
    }

    // Sets the reaction, changes it, or removes it (type "").
    function react(type) {
        var before = reacted, count = likes
        if (type === before) return
        reacted = type
        likes = count + (type !== "" ? 1 : 0) - (before !== "" ? 1 : 0)
        app.request("react", [post.threadUrn, type || before, type !== "", type !== "" ? before : "", post.urn],
                    null, function(e) {
                        reacted = before
                        likes = count
                        refusal = e.message + (e.detail ? " (" + e.detail + ")" : "")
                    })
    }
    signal opened()

    // A publication of the user themself (not their repost of another's):
    // it can be deleted.
    readonly property bool mine: !!app.me && !!app.me.publicId && !post.header
            && (post.actorUrl || "").indexOf("/in/" + app.me.publicId) >= 0
    property bool deleted
    opacity: deleted ? Theme.opacityLow : 1.0
    enabled: !deleted

    function remove() {
        var p = { urn: post.urn, threadUrn: post.threadUrn, shareUrn: post.shareUrn, trackingId: post.trackingId }
        Remorse.popupAction(pageStack.currentPage, qsTr("Deleting the post"), function() {
            app.request("delete_post", [p], function() {
                root.deleted = true
                app.toast(qsTr("Post deleted"))
            }, function(e) { app.toast(e.message + (e.detail ? " (" + e.detail + ")" : "")) })
        })
    }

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
            link: root.post.actorUrl || ""
        }
        Column {
            id: who
            anchors {
                left: avatar.right; leftMargin: Theme.paddingMedium
                right: bin.visible ? bin.left : parent.right
                rightMargin: bin.visible ? Theme.paddingSmall : Theme.horizontalPageMargin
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
        IconButton {
            id: bin
            visible: root.mine
            anchors { right: parent.right; rightMargin: Theme.paddingMedium; verticalCenter: parent.verticalCenter }
            icon.source: "image://theme/icon-m-delete"
            onClicked: root.remove()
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

    // The six reactions, in place of the two buttons, after a long press
    // on the first one.
    Row {
        visible: root.picking
        x: Theme.horizontalPageMargin
        width: parent.width - 2 * x
        height: Theme.itemSizeSmall

        Repeater {
            model: root.reactions
            BackgroundItem {
                width: parent.width / root.reactions.length
                height: parent.height
                highlighted: down || root.reacted === modelData.type
                onClicked: {
                    root.picking = false
                    root.react(root.reacted === modelData.type ? "" : modelData.type)
                }
                Label {
                    anchors.centerIn: parent
                    font.pixelSize: Theme.fontSizeExtraLarge
                    color: parent.highlighted ? Theme.highlightColor : Theme.primaryColor
                    text: modelData.emoji
                }
                // Drawn here: no emoji shows a heart in a hand, and a plain
                // heart would be taken for "love".
                Icon {
                    visible: !!modelData.icon
                    anchors.centerIn: parent
                    width: Theme.iconSizeMedium; height: width
                    sourceSize.width: width; sourceSize.height: height
                    source: modelData.icon || ""
                    highlighted: parent.highlighted
                }
            }
        }
    }
    Timer { interval: 6000; running: root.picking; onTriggered: root.picking = false }

    Label {
        visible: root.refusal !== ""
        x: Theme.horizontalPageMargin
        width: parent.width - 2 * x
        wrapMode: Text.Wrap
        font.pixelSize: Theme.fontSizeExtraSmall
        color: Theme.secondaryHighlightColor
        text: root.refusal
    }
    Timer { interval: 15000; running: root.refusal !== ""; onTriggered: root.refusal = "" }

    Row {
        visible: !root.picking
        x: Theme.horizontalPageMargin
        width: parent.width - 2 * x
        height: Theme.itemSizeExtraSmall

        // A tap likes (or removes the reaction); a long press offers the
        // other reactions.
        BackgroundItem {
            width: parent.width * 0.3
            height: parent.height
            onClicked: root.react(root.reacted === "" ? "LIKE" : "")
            onPressAndHold: root.picking = true
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.paddingMedium
                Icon {
                    visible: root.reacted === "" || root.reacted === "LIKE"
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.iconSizeSmallPlus; height: width
                    source: root.reacted !== "" ? "image://theme/icon-m-like" : "image://theme/icon-m-outline-like"
                    highlighted: root.reacted !== ""
                }
                Label {
                    visible: text !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    font.pixelSize: Theme.fontSizeMedium
                    color: Theme.highlightColor
                    text: root.reacted === "LIKE" ? "" : root.reaction(root.reacted).emoji
                }
                Icon {
                    visible: !!root.reaction(root.reacted).icon
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.iconSizeSmallPlus; height: width
                    sourceSize.width: width; sourceSize.height: height
                    source: root.reaction(root.reacted).icon || ""
                    highlighted: true
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    font.pixelSize: Theme.fontSizeSmall
                    color: root.reacted !== "" ? Theme.highlightColor : Theme.secondaryColor
                    text: root.likes > 0 ? root.likes : qsTr("Like")
                }
            }
        }
        BackgroundItem {
            width: parent.width * 0.4
            height: parent.height
            onClicked: root.opened()
            Row {
                anchors.centerIn: parent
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
        // Reposts the publication, as it is or with a few words, or
        // removes the user's repost: on a page of its own, as a repost
        // shows to the whole network.
        BackgroundItem {
            width: parent.width * 0.15
            height: parent.height
            onClicked: pageStack.push(Qt.resolvedUrl("../pages/RepostPage.qml"), { post: root.post })
            Icon {
                anchors.centerIn: parent
                width: Theme.iconSizeSmallPlus; height: width
                sourceSize.width: width; sourceSize.height: height
                source: "image://theme/icon-m-repeat"
            }
        }
        // Sends the publication to contacts, in a private message.
        BackgroundItem {
            width: parent.width * 0.15
            height: parent.height
            onClicked: pageStack.push(Qt.resolvedUrl("../pages/SendPostPage.qml"), { post: root.post })
            Icon {
                anchors { verticalCenter: parent.verticalCenter; right: parent.right }
                width: Theme.iconSizeSmallPlus; height: width
                sourceSize.width: width; sourceSize.height: height
                source: "image://theme/icon-m-send"
            }
        }
    }
}
