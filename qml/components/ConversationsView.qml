// List of the conversations of the inbox.
import QtQuick 2.6
import Sailfish.Silica 1.0

SilicaListView {
    id: view

    property bool current      // set by the main page: this section is on screen

    property bool busy
    property string error
    property string cursor
    property bool stale     // something changed while the list was hidden

    function load(more) {
        if (busy) return
        busy = true
        error = ""
        app.request("conversations", [more ? cursor : ""], function(page) {
            busy = false
            if (!more) conversations.clear()
            var unread = 0
            for (var i = 0; i < page.items.length; i++)
                conversations.append(page.items[i])
            for (i = 0; i < conversations.count; i++)
                if (!conversations.get(i).read) unread++
            app.unreadMessages = unread
            cursor = page.cursor
        }, function(e) { busy = false; error = e.message })
    }

    Component.onCompleted: load(false)
    onCurrentChanged: if (current && stale) { stale = false; load(false) }

    Connections {
        target: app
        onMessageReceived: if (view.current) reload.restart(); else view.stale = true
        onConversationChanged: if (view.current) reload.restart(); else view.stale = true
    }
    // Several events arrive together for one message: one reload is enough.
    Timer { id: reload; interval: 1500; onTriggered: view.load(false) }

    model: ListModel { id: conversations }
    header: PageHeader { title: qsTr("Messaging"); description: app.online ? "" : qsTr("Offline") }

    MainMenu { busy: view.busy; onRefresh: view.load(false) }

    delegate: ListItem {
        id: item
        contentHeight: Theme.itemSizeExtraLarge
        onClicked: {
            pageStack.push(Qt.resolvedUrl("../pages/ConversationPage.qml"),
                           { urn: model.urn, title: model.title, picture: model.picture,
                             unread: !model.read, canReply: model.canReply,
                             group: model.group })
            if (!model.read) {
                conversations.setProperty(index, "read", true)
                app.unreadMessages = Math.max(0, app.unreadMessages - 1)
            }
        }
        menu: ContextMenu {
            MenuItem {
                text: model.read ? qsTr("Mark as unread") : qsTr("Mark as read")
                onClicked: {
                    var read = !model.read
                    app.request("mark_read", [model.urn, read])
                    conversations.setProperty(index, "read", read)
                    app.unreadMessages = Math.max(0, app.unreadMessages + (read ? -1 : 1))
                }
            }
        }

        Avatar {
            id: avatar
            x: Theme.horizontalPageMargin
            anchors.verticalCenter: parent.verticalCenter
            source: model.picture
            identity: model.profileId || ""
            fallback: model.group ? "image://theme/icon-m-users" : "image://theme/icon-m-person"
        }
        Column {
            anchors {
                left: avatar.right; leftMargin: Theme.paddingLarge
                right: parent.right; rightMargin: Theme.horizontalPageMargin
                verticalCenter: parent.verticalCenter
            }
            Item {
                width: parent.width
                height: name.height
                Label {
                    id: name
                    anchors { left: parent.left; right: when.left; rightMargin: Theme.paddingMedium }
                    truncationMode: TruncationMode.Fade
                    font.bold: !model.read
                    color: item.highlighted || !model.read ? Theme.highlightColor : Theme.primaryColor
                    text: model.title
                }
                Label {
                    id: when
                    anchors { right: parent.right; baseline: name.baseline }
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: app.ago(model.time)
                }
            }
            Label {
                width: parent.width
                maximumLineCount: 2
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                font.pixelSize: Theme.fontSizeSmall
                font.bold: !model.read
                color: item.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                text: (model.snippetMine ? qsTr("You: %1") : "%1").arg(model.snippet || (model.snippetAttachment ? qsTr("Attachment") : ""))
            }
        }
    }

    onAtYEndChanged: if (atYEnd && cursor !== "" && conversations.count > 0) load(true)

    ErrorNote {
        busy: view.busy; error: view.error; empty: conversations.count === 0
        emptyText: qsTr("No conversation")
        onRetry: view.load(false)
    }
    VerticalScrollDecorator {}
}
