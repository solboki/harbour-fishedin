// A publication in full, with its comments.
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"

Page {
    id: page

    property var post
    property bool liked
    property int likes
    property bool busy
    property string error
    property bool sending

    function send() {
        var text = input.text.trim()
        if (text === "" || sending) return
        sending = true
        app.request("comment", [post.threadUrn, text], function(c) {
            sending = false
            input.text = ""
            input.focus = false
            comments.append(c)
            toEnd.restart()
        }, function(e) { sending = false; notice.show("Commentaire non publié : " + e.message) })
    }

    function load() {
        busy = true
        error = ""
        app.request("comments", [post.urn], function(result) {
            busy = false
            comments.clear()
            for (var i = 0; i < result.items.length; i++) comments.append(result.items[i])
        }, function(e) { busy = false; error = e.message })
    }

    Component.onCompleted: load()

    Notice { id: notice; duration: Notice.Long }
    Timer { id: toEnd; interval: 80; onTriggered: list.positionViewAtEnd() }

    SilicaListView {
        id: list
        anchors { top: parent.top; left: parent.left; right: parent.right; bottom: composer.top }
        clip: true
        model: ListModel { id: comments }
        spacing: Theme.paddingLarge

        PullDownMenu {
            MenuItem { text: "Accueil"; onClicked: app.goHome() }
            MenuItem { text: "Ouvrir dans LinkedIn"; onClicked: app.openWeb(page.post.url) }
            MenuItem { text: "Copier le lien"; onClicked: Clipboard.text = page.post.url }
        }

        header: Column {
            width: list.width
            spacing: Theme.paddingLarge
            PageHeader { title: "Publication" }
            PostItem {
                post: page.post
                full: true
                Component.onCompleted: { liked = page.liked; likes = page.likes }
            }
            SectionHeader { text: "Commentaires" }
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: page.busy
                visible: running
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                visible: !page.busy && comments.count === 0
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeSmall
                text: page.error || "Aucun commentaire"
            }
        }

        delegate: ListItem {
            id: row
            width: list.width
            contentHeight: Math.max(avatar.height, column.height)
            _backgroundColor: "transparent"

            function remove() {
                var urn = model.urn
                remorseAction("Suppression du commentaire", function() {
                    app.request("delete_comment", [urn], function() {
                        for (var i = 0; i < comments.count; i++)
                            if (comments.get(i).urn === urn) { comments.remove(i); break }
                    }, function(e) { notice.show("Commentaire non supprimé : " + e.message) })
                })
            }

            menu: model.canDelete ? deleteMenu : null
            Component {
                id: deleteMenu
                ContextMenu { MenuItem { text: "Supprimer"; onClicked: row.remove() } }
            }

            Avatar {
                id: avatar
                x: Theme.horizontalPageMargin
                width: Theme.iconSizeMedium
                source: model.picture
            }
            Column {
                id: column
                anchors {
                    left: avatar.right; leftMargin: Theme.paddingMedium
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                }
                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    font.bold: true
                    font.pixelSize: Theme.fontSizeSmall
                    text: model.name
                }
                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    visible: text !== ""
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: model.headline
                }
                Label {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: model.text
                }
            }
        }
        footer: Item { width: 1; height: Theme.paddingLarge }
        VerticalScrollDecorator {}
    }

    Item {
        id: composer
        anchors.bottom: parent.bottom
        width: parent.width
        height: input.height + Theme.paddingSmall

        TextArea {
            id: input
            anchors { left: parent.left; right: sendButton.left; bottom: parent.bottom }
            placeholderText: "Ajouter un commentaire"
            labelVisible: false
            enabled: !page.sending
        }
        IconButton {
            id: sendButton
            anchors { right: parent.right; rightMargin: Theme.paddingMedium; bottom: parent.bottom
                      bottomMargin: Theme.paddingMedium }
            icon.source: "image://theme/icon-m-send"
            enabled: input.text.trim() !== "" && !page.sending
            onClicked: page.send()
        }
    }
}
