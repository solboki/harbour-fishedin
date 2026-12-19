// The network: invitations received, then the connections.
import QtQuick 2.6
import Sailfish.Silica 1.0

SilicaListView {
    id: view

    property bool current      // set by the main page: this section is on screen

    property bool busy
    property string error
    property int next
    property bool more
    readonly property bool shown: current && app.active

    function seen() {
        var ids = []
        for (var i = 0; i < rows.count; i++)
            if (rows.get(i).kind === "invitation") ids.push(rows.get(i).id)
        if (ids.length > 0) app.request("mark_seen", ["invitations", ids])
        app.invitationsSeenAt = Date.now()
        app.newInvitations = false
    }

    function load() {
        if (busy) return
        busy = true
        error = ""
        app.request("invitations", [], function(page) {
            rows.clear()
            for (var i = 0; i < page.items.length; i++) {
                var v = page.items[i]
                rows.append({ kind: "invitation", section: qsTr("Invitations"), id: v.id, secret: v.secret,
                              generic: v.generic, name: v.name, headline: v.headline,
                              message: v.message, picture: v.picture, profileId: v.profileId,
                              url: "", when: v.when || app.ago(v.time) })
            }
            if (view.shown) view.seen()
            next = 0
            loadConnections()
        }, function(e) { busy = false; error = e.message })
    }

    function loadConnections() {
        busy = true
        app.request("connections", [next], function(page) {
            busy = false
            for (var i = 0; i < page.items.length; i++) {
                var c = page.items[i]
                rows.append({ kind: "connection", section: qsTr("Connections"), id: c.profileId, secret: "",
                              generic: false, name: c.name, headline: c.headline, message: "",
                              picture: c.picture, profileId: c.profileId, url: c.url, when: "" })
            }
            next = page.next
            more = page.more
        }, function(e) { busy = false; if (rows.count === 0) error = e.message })
    }

    function reply(index, accept) {
        var row = rows.get(index)
        app.request("reply_invitation", [row.id, row.secret, accept, row.generic], function() {
            for (var i = 0; i < rows.count; i++)
                if (rows.get(i).kind === "invitation" && rows.get(i).id === row.id) { rows.remove(i); break }
        }, function(e) { notice.show(qsTr("Answer not sent: %1").arg(e.message)) })
    }

    Component.onCompleted: load()
    onShownChanged: if (shown && app.newInvitations) { if (rows.count === 0 || busy) seen(); else load() }

    Notice { id: notice; duration: Notice.Long }

    model: ListModel { id: rows }
    header: PageHeader { title: qsTr("Network") }
    section.property: "section"
    section.delegate: SectionHeader { text: section }

    MainMenu { busy: view.busy; onRefresh: view.load() }

    delegate: ListItem {
        id: item
        contentHeight: Math.max(Theme.itemSizeLarge, column.height + 2 * Theme.paddingMedium)
        onClicked: {
            if (model.profileId !== "")
                pageStack.push(Qt.resolvedUrl("../pages/ProfilePage.qml"),
                               { identity: model.profileId, profileId: model.profileId,
                                 name: model.name, headline: model.headline, picture: model.picture,
                                 address: model.url })
        }
        Avatar {
            id: avatar
            x: Theme.horizontalPageMargin
            y: Theme.paddingMedium
            source: model.picture
            fallback: model.generic ? "image://theme/icon-m-company" : "image://theme/icon-m-person"
        }
        Column {
            id: column
            anchors {
                left: avatar.right; leftMargin: Theme.paddingLarge
                right: parent.right; rightMargin: Theme.horizontalPageMargin
            }
            y: Theme.paddingMedium
            spacing: Theme.paddingSmall
            Label {
                width: parent.width
                truncationMode: TruncationMode.Fade
                color: item.highlighted ? Theme.highlightColor : Theme.primaryColor
                text: model.name
            }
            Label {
                width: parent.width
                wrapMode: Text.Wrap
                maximumLineCount: 2
                visible: text !== ""
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
                text: model.headline
            }
            Label {
                width: parent.width
                wrapMode: Text.Wrap
                visible: text !== ""
                font.pixelSize: Theme.fontSizeSmall
                font.italic: true
                text: model.message
            }
            Label {
                visible: text !== ""
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: model.when
            }
            Row {
                visible: model.kind === "invitation"
                spacing: Theme.paddingLarge
                Button {
                    width: Theme.buttonWidthExtraSmall
                    text: qsTr("Accept")
                    onClicked: view.reply(index, true)
                }
                Button {
                    width: Theme.buttonWidthExtraSmall
                    text: qsTr("Ignore")
                    onClicked: view.reply(index, false)
                }
            }
        }
    }

    onAtYEndChanged: if (atYEnd && more && !busy && rows.count > 0) loadConnections()

    ErrorNote {
        busy: view.busy; error: view.error; empty: rows.count === 0
        emptyText: qsTr("No connections yet")
        onRetry: view.load()
    }
    VerticalScrollDecorator {}
}
