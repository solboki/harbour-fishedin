// Members LinkedIn associates with a company: the first ones of the
// "People" tab of its page.
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"

Page {
    id: page

    property string identity       // the name in the address of the company page
    property string title
    property bool busy
    property string error

    function load() {
        busy = true
        error = ""
        people.clear()
        app.request("company_people", [identity], function(r) {
            busy = false
            for (var i = 0; i < r.items.length; i++) people.append(r.items[i])
        }, function(e) { busy = false; error = e.message })
    }

    Component.onCompleted: load()

    SilicaListView {
        id: list
        anchors.fill: parent
        model: ListModel { id: people }

        MainMenu {
            busy: page.busy
            canRefresh: false
            MenuItem {
                text: qsTr("Open in LinkedIn")
                onClicked: app.openWeb("/company/" + encodeURIComponent(page.identity) + "/people/", page.title)
            }
            MenuItem { text: qsTr("Refresh"); onClicked: page.load() }
        }

        header: PageHeader { title: qsTr("People"); description: page.title }

        delegate: ListItem {
            id: item
            contentHeight: Math.max(Theme.itemSizeMedium, texts.height + 2 * Theme.paddingMedium)
            onClicked: pageStack.push(Qt.resolvedUrl("ProfilePage.qml"), { identity: model.identity })
            Column {
                id: texts
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                anchors.verticalCenter: parent.verticalCenter
                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    text: model.name + (model.degree ? "  ·  " + model.degree : "")
                    color: item.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    visible: text !== ""
                    text: model.headline
                    font.pixelSize: Theme.fontSizeSmall
                    color: item.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                }
            }
        }

        ErrorNote {
            busy: page.busy; error: page.error; empty: people.count === 0
            onRetry: page.load()
        }

        VerticalScrollDecorator {}
    }
}
