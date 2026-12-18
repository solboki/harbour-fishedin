// Job offers: LinkedIn's suggestions, or a search by keywords.
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"

Page {
    id: page

    property bool busy
    property string error
    property string keywords
    property int next
    property bool more
    property int total

    function load(again) {
        if (busy) return
        busy = true
        error = ""
        if (!again) jobs.clear()
        app.request("jobs", [keywords, again ? next : 0], function(result) {
            busy = false
            for (var i = 0; i < result.items.length; i++) jobs.append(result.items[i])
            next = result.next
            more = result.more && result.items.length > 0
            total = result.total
        }, function(e) { busy = false; error = e.message })
    }

    Component.onCompleted: load(false)

    SilicaListView {
        id: list
        anchors.fill: parent
        model: ListModel { id: jobs }

        PullDownMenu {
            busy: page.busy
            MenuItem { text: "Vues du profil"; onClicked: pageStack.push(Qt.resolvedUrl("ProfileViewsPage.qml")) }
            MenuItem { text: "Accueil"; onClicked: app.goHome() }
            MenuItem { text: "Actualiser"; onClicked: page.load(false) }
        }

        header: Column {
            width: list.width
            PageHeader {
                title: "Emploi"
                description: page.keywords === "" ? "Offres suggérées pour vous"
                           : page.total + (page.total > 1 ? " offres" : " offre")
            }
            SearchField {
                width: parent.width
                placeholderText: "Poste, mot-clé ou entreprise"
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: { page.keywords = text.trim(); focus = false; page.load(false) }
            }
        }

        delegate: ListItem {
            id: item
            contentHeight: Math.max(Theme.itemSizeLarge, column.height + 2 * Theme.paddingMedium)
            onClicked: pageStack.push(Qt.resolvedUrl("JobPage.qml"),
                                      { jobId: model.id, title: model.title, company: model.company,
                                        location: model.location, picture: model.picture })
            Avatar {
                id: avatar
                x: Theme.horizontalPageMargin
                y: Theme.paddingMedium
                source: model.picture
                fallback: "image://theme/icon-m-company"
            }
            Column {
                id: column
                anchors {
                    left: avatar.right; leftMargin: Theme.paddingLarge
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                }
                y: Theme.paddingMedium
                Label {
                    width: parent.width
                    wrapMode: Text.Wrap
                    color: item.highlighted ? Theme.highlightColor : Theme.primaryColor
                    text: model.title
                }
                Label {
                    width: parent.width
                    wrapMode: Text.Wrap
                    visible: text !== ""
                    font.pixelSize: Theme.fontSizeSmall
                    text: model.company
                }
                Label {
                    width: parent.width
                    wrapMode: Text.Wrap
                    visible: text !== ""
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryColor
                    text: model.location
                }
                Label {
                    visible: model.time > 0
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: app.ago(model.time)
                }
            }
        }

        onAtYEndChanged: if (atYEnd && page.more && jobs.count > 0) page.load(true)

        ErrorNote {
            busy: page.busy; error: page.error; empty: jobs.count === 0
            emptyText: "Aucune offre"
            onRetry: page.load(false)
        }
        VerticalScrollDecorator {}
    }
}
