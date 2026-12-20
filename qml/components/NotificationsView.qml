// LinkedIn's notifications (reactions, mentions, invitations...).
import QtQuick 2.6
import Sailfish.Silica 1.0

SilicaListView {
    id: view

    property bool current      // set by the main page: this section is on screen

    property bool busy
    property string error
    readonly property bool shown: current && app.active

    function load() {
        if (busy) return
        busy = true
        error = ""
        app.request("notifications", [], function(page) {
            busy = false
            cards.clear()
            for (var i = 0; i < page.items.length; i++) cards.append(page.items[i])
            if (view.shown) view.seen()
        }, function(e) { busy = false; error = e.message })
    }

    function seen() {
        app.request("mark_seen", ["notifications"])
        app.notificationsSeenAt = Date.now()
        app.newNotifications = false
    }

    Component.onCompleted: load()
    onShownChanged: if (shown && app.newNotifications) { if (cards.count === 0 || busy) seen(); else load() }

    model: ListModel { id: cards }
    header: PageHeader { title: qsTr("Notifications") }

    MainMenu { busy: view.busy; onRefresh: view.load() }

    delegate: ListItem {
        id: item
        contentHeight: Math.max(Theme.itemSizeLarge, column.height + 2 * Theme.paddingMedium)
        onClicked: if (model.url) app.openLink(model.url)
        Avatar {
            id: avatar
            x: Theme.horizontalPageMargin
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.iconSizeLarge
            source: model.picture
            link: model.pictureUrl || ""
            fallback: "image://theme/icon-m-notifications"
        }
        Column {
            id: column
            anchors {
                left: avatar.right; leftMargin: Theme.paddingLarge
                right: parent.right; rightMargin: Theme.horizontalPageMargin
                verticalCenter: parent.verticalCenter
            }
            Label {
                width: parent.width
                wrapMode: Text.Wrap
                maximumLineCount: 4
                elide: Text.ElideRight
                font.pixelSize: Theme.fontSizeSmall
                font.bold: !model.read
                color: item.highlighted || !model.read ? Theme.highlightColor : Theme.primaryColor
                text: model.text
            }
            Label {
                width: parent.width
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                visible: text !== ""
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: model.detail
            }
            Label {
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: app.ago(model.time)
            }
        }
    }

    ErrorNote {
        busy: view.busy; error: view.error; empty: cards.count === 0
        emptyText: qsTr("No notification")
        onRetry: view.load()
    }
    VerticalScrollDecorator {}
}
