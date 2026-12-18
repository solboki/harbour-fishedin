// LinkedIn's daily games, played in LinkedIn's own page.
import QtQuick 2.6
import Sailfish.Silica 1.0

SilicaListView {
    id: view

    property bool current      // set by the main page: this section is on screen

    header: PageHeader { title: "Jeux"; description: "Les jeux quotidiens de LinkedIn" }

    model: app.games.concat([{ name: "Tous les jeux", hint: "La page des jeux de LinkedIn", path: "" }])

    MainMenu { onRefresh: app.refreshBadges(false) }

    delegate: ListItem {
        id: item
        contentHeight: Theme.itemSizeMedium
        onClicked: {
            if (modelData.path !== "" && app.gamesPlayed.indexOf(modelData.path) < 0) {
                app.request("mark_seen", ["game", modelData.path])
                app.gamesPlayed = app.gamesPlayed.concat([modelData.path])
            }
            app.openWeb("https://www.linkedin.com/games/" + (modelData.path ? modelData.path + "/" : ""),
                        modelData.name)
        }
        Dot {
            anchors { verticalCenter: parent.verticalCenter; right: parent.right }
            visible: modelData.path !== "" && app.gamesPlayed.indexOf(modelData.path) < 0
        }
        Icon {
            id: icon
            x: Theme.horizontalPageMargin
            anchors.verticalCenter: parent.verticalCenter
            source: Qt.resolvedUrl("../icons/puzzle.svg")
            width: Theme.iconSizeMedium
            height: width
            sourceSize.width: width
            sourceSize.height: height
            highlighted: item.highlighted
        }
        Column {
            anchors {
                left: icon.right; leftMargin: Theme.paddingLarge
                right: parent.right; rightMargin: Theme.horizontalPageMargin + Theme.paddingLarge * 2
                verticalCenter: parent.verticalCenter
            }
            Label {
                color: item.highlighted ? Theme.highlightColor : Theme.primaryColor
                text: modelData.name
            }
            Label {
                width: parent.width
                truncationMode: TruncationMode.Fade
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: modelData.hint
            }
        }
    }
    VerticalScrollDecorator {}
}
