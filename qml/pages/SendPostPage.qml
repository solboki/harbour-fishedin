// Sends a publication to contacts, each in a private message, with an
// optional word: LinkedIn's "send in a private message". Also sends what
// another application shared to FishedIn: files, a link or a text.
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"

Dialog {
    id: page

    property var post: null
    property var files: []         // paths of the shared files
    property string sharedText     // a shared link or text
    // What is being sent, in one line.
    readonly property string summary: {
        if (post) return post.actor + (post.text ? " – " + post.text.split("\n")[0] : "")
        var names = []
        for (var i = 0; i < files.length; i++) names.push(String(files[i]).replace(/^.*\//, ""))
        if (sharedText) names.push(sharedText.split("\n").join(" – "))
        return names.join(", ")
    }
    property bool busy
    // The contacts chosen, kept across searches: profile id -> name.
    property var chosen: ({})
    property int count
    property string names
    property string note       // the optional message, typed in the header

    function toggle(profileId, name) {
        var c = chosen
        if (c[profileId]) delete c[profileId]
        else c[profileId] = name
        chosen = c
        var list = []
        for (var id in c) list.push(c[id])
        count = list.length
        names = list.join(", ")
    }

    function load(keywords) {
        busy = true
        app.request("recipients", [keywords], function(r) {
            busy = false
            contacts.clear()
            for (var i = 0; i < r.items.length; i++)
                contacts.append({ profileId: r.items[i].profileId, name: r.items[i].name,
                                  headline: r.items[i].headline || "", picture: r.items[i].picture || "" })
        }, function(e) { busy = false })
    }

    canAccept: count > 0
    onAccepted: {
        var ids = []
        for (var id in chosen) ids.push(id)
        var done = function(n) { app.toast(qsTr("Sent")) }
        var failed = function(e) { app.toast(qsTr("Message not sent: %1").arg(e.message)) }
        if (post) {
            app.request("share_post", [post.urn, post.url, ids, note.trim()], done, failed)
        } else {
            var words = [note.trim(), sharedText]
            app.request("send_to", [ids, words.join("\n").trim(), files], done, failed)
        }
    }
    Component.onCompleted: load("")

    SilicaListView {
        id: view
        anchors.fill: parent
        model: ListModel { id: contacts }

        header: Column {
            width: view.width
            DialogHeader { dialog: page; acceptText: qsTr("Send") }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                truncationMode: TruncationMode.Fade
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                text: page.summary
            }
            TextArea {
                width: parent.width
                label: qsTr("Message")
                placeholderText: label
                // The dialog reads it when accepted.
                onTextChanged: page.note = text
            }
            Label {
                visible: page.count > 0
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.highlightColor
                text: page.names
            }
            SearchField {
                width: parent.width
                placeholderText: qsTr("Name of a person")
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: { focus = false; page.load(text) }
            }
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                size: BusyIndicatorSize.Medium
                running: page.busy
                visible: running
            }
        }

        delegate: ListItem {
            id: item
            readonly property bool picked: !!page.chosen[model.profileId]
            contentHeight: Math.max(Theme.itemSizeMedium, column.height + 2 * Theme.paddingSmall)
            highlighted: down || picked
            onClicked: page.toggle(model.profileId, model.name)
            Avatar {
                id: avatar
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.iconSizeMedium
                source: model.picture
            }
            Column {
                id: column
                anchors {
                    left: avatar.right; leftMargin: Theme.paddingMedium
                    right: tick.left; rightMargin: Theme.paddingMedium
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    color: item.highlighted ? Theme.highlightColor : Theme.primaryColor
                    text: model.name
                }
                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: model.headline
                }
            }
            Icon {
                id: tick
                anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                width: Theme.iconSizeSmall; height: width
                source: "image://theme/icon-s-checkmark"
                visible: item.picked
            }
        }
        VerticalScrollDecorator {}
    }
}
