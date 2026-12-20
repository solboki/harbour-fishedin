// The news feed.
import QtQuick 2.6
import Sailfish.Silica 1.0

SilicaListView {
    id: view

    property bool current      // set by the main page: this section is on screen

    property bool busy
    property string error
    property int next
    property string token
    property bool end

    function load(more) {
        if (busy) return
        busy = true
        error = ""
        app.request("feed", [more ? next : 0, 15, more ? token : ""], function(page) {
            busy = false
            if (!more) posts.clear()
            var known = {}
            for (var i = 0; i < posts.count; i++) known[posts.get(i).urn] = true
            var added = 0
            for (i = 0; i < page.items.length; i++) {
                var p = page.items[i]
                if (known[p.urn] || p.sponsored) continue
                posts.append({ urn: p.urn, json: JSON.stringify(p) })
                added++
            }
            next = page.next
            token = page.token
            end = page.items.length === 0
        }, function(e) { busy = false; error = e.message })
    }

    Component.onCompleted: load(false)

    model: ListModel { id: posts }
    header: PageHeader { title: qsTr("News feed"); description: app.me ? app.me.name : "" }
    spacing: Theme.paddingLarge

    MainMenu { busy: view.busy; onRefresh: view.load(false) }

    delegate: Column {
        width: view.width
        spacing: Theme.paddingLarge
        PostItem {
            id: item
            post: JSON.parse(model.json)
            onOpened: pageStack.push(Qt.resolvedUrl("../pages/PostPage.qml"),
                                     { post: post, reacted: item.reacted, likes: item.likes })
        }
        Separator {
            width: parent.width
            color: Theme.primaryColor
            horizontalAlignment: Qt.AlignHCenter
        }
    }

    footer: Item {
        width: view.width
        height: Theme.itemSizeLarge
        BusyIndicator { anchors.centerIn: parent; running: view.busy && posts.count > 0 }
    }

    onAtYEndChanged: if (atYEnd && !end && posts.count > 0) load(true)

    ErrorNote {
        busy: view.busy; error: view.error; empty: posts.count === 0
        emptyText: qsTr("Nothing to show")
        onRetry: view.load(false)
    }
    VerticalScrollDecorator {}
}
