// Search for people, by name.
import QtQuick 2.6
import Sailfish.Silica 1.0

SilicaListView {
    id: view

    property bool busy
    property string error
    property string keywords
    property bool searched

    function search() {
        if (keywords.trim() === "") return
        busy = true
        error = ""
        searched = true
        results.clear()
        app.request("search", [keywords.trim()], function(page) {
            busy = false
            for (var i = 0; i < page.items.length; i++) results.append(page.items[i])
        }, function(e) { busy = false; error = e.message })
    }

    model: ListModel { id: results }

    PullDownMenu {
        busy: view.busy
        MenuItem { text: "Vues du profil"; onClicked: pageStack.push(Qt.resolvedUrl("../pages/ProfileViewsPage.qml")) }
        MenuItem { text: "Accueil"; onClicked: app.goHome() }
    }

    header: Column {
        width: view.width
        PageHeader { title: "Recherche" }
        SearchField {
            width: parent.width
            placeholderText: "Nom d'une personne"
            EnterKey.iconSource: "image://theme/icon-m-enter-accept"
            EnterKey.enabled: text.trim() !== ""
            EnterKey.onClicked: { view.keywords = text; focus = false; view.search() }
        }
    }

    delegate: ListItem {
        id: item
        contentHeight: Math.max(Theme.itemSizeLarge, column.height + 2 * Theme.paddingMedium)
        onClicked: pageStack.push(Qt.resolvedUrl("../pages/ProfilePage.qml"),
                                  { identity: model.profileId, profileId: model.profileId,
                                    name: model.name, headline: model.headline,
                                    picture: model.picture, address: model.url })
        Avatar {
            id: avatar
            x: Theme.horizontalPageMargin
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.iconSizeLarge
            source: model.picture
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
                truncationMode: TruncationMode.Fade
                color: item.highlighted ? Theme.highlightColor : Theme.primaryColor
                text: model.name
            }
            Label {
                width: parent.width
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                visible: text !== ""
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: model.headline
            }
            Label {
                width: parent.width
                truncationMode: TruncationMode.Fade
                visible: text !== ""
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: model.location
            }
        }
    }

    Label {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom
                  bottomMargin: parent.height / 4 }
        width: parent.width - 2 * Theme.horizontalPageMargin
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        visible: !view.busy && results.count === 0 && view.searched
        color: Theme.secondaryHighlightColor
        text: view.error || "Aucun résultat"
    }
    BusyIndicator {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom
                  bottomMargin: parent.height / 4 }
        size: BusyIndicatorSize.Large
        running: view.busy
    }
    VerticalScrollDecorator {}
}
