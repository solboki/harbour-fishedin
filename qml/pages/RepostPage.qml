// Reposts a publication to the user's network: as it is (LinkedIn's
// "repost instantly"), or with a few words above it ("repost with your
// thoughts"). Also removes the user's own instant repost of it.
import QtQuick 2.6
import Sailfish.Silica 1.0

Dialog {
    id: page

    property var post: null
    property string thoughts
    // The user's instant repost of this publication, when there is one.
    property bool reposted: false
    property bool busy: false

    function failed(e) { app.toast(e.message + (e.detail ? " (" + e.detail + ")" : "")) }

    Component.onCompleted: app.request("my_repost", [post.threadUrn],
                                       function(found) { page.reposted = !!found },
                                       function(e) {})

    onAccepted: {
        var words = thoughts.trim()
        var done = function() { app.toast(qsTr("Reposted")) }
        if (words) app.request("repost_with", [post.shareUrn, post.urn, words], done, failed)
        else app.request("repost", [post.urn, post.threadUrn], done, failed)
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            DialogHeader { dialog: page; acceptText: qsTr("Repost") }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                maximumLineCount: 3
                truncationMode: TruncationMode.Elide
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                text: page.post ? page.post.actor + (page.post.text ? " – " + page.post.text.split("\n")[0] : "") : ""
            }
            TextArea {
                width: parent.width
                label: qsTr("Your thoughts (optional)")
                placeholderText: label
                // The dialog reads it when accepted.
                onTextChanged: page.thoughts = text
            }
            Label {
                visible: page.reposted
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.highlightColor
                text: qsTr("You have already reposted this post.")
            }
            Button {
                visible: page.reposted
                enabled: !page.busy
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Remove my repost")
                onClicked: {
                    page.busy = true
                    app.request("unrepost", [page.post.threadUrn], function() {
                        app.toast(qsTr("Repost removed"))
                        page.busy = false
                        page.reposted = false
                    }, function(e) { page.busy = false; page.failed(e) })
                }
            }
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                size: BusyIndicatorSize.Medium
                running: page.busy
                visible: running
            }
        }
    }
}
