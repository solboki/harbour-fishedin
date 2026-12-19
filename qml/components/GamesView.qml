// LinkedIn's daily games: the list and its state are shown here, the games
// themselves and their results are played and read in LinkedIn's own page.
import QtQuick 2.6
import Sailfish.Silica 1.0

SilicaListView {
    id: view

    property bool current      // set by the page or tab that shows this section
    readonly property bool shown: current && app.active

    // Coming back from a game: its state has probably changed.
    onShownChanged: if (shown) app.loadGames()

    header: Column {
        width: view.width
        PageHeader {
            title: "Jeux"
            description: !app.gamesKnown ? "Les jeux quotidiens de LinkedIn"
                       : app.gamesLeft === 0 ? "Tous les jeux du jour sont terminés"
                       : app.gamesLeft + (app.gamesLeft > 1 ? " jeux à faire aujourd'hui" : " jeu à faire aujourd'hui")
        }
        Label {
            x: Theme.horizontalPageMargin
            width: parent.width - 2 * x
            wrapMode: Text.Wrap
            visible: app.gamesError !== "" && !app.gamesBusy
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.secondaryHighlightColor
            text: "Liste des jeux non actualisée : " + app.gamesError
        }
    }

    model: app.games

    MainMenu {
        busy: app.gamesBusy
        onRefresh: app.loadGames()
        MenuItem {
            text: "Page des jeux de LinkedIn"
            onClicked: app.openWeb("https://www.linkedin.com/games/", "Jeux")
        }
    }

    delegate: ListItem {
        id: item
        readonly property bool done: modelData.done === true
        contentHeight: Math.max(Theme.itemSizeLarge, column.height + 2 * Theme.paddingMedium)
        onClicked: pageStack.push(Qt.resolvedUrl("../pages/WebPage.qml"), {
            address: modelData.url || "https://www.linkedin.com/games/" + modelData.path + "/",
            title: modelData.name, game: true })
        Rectangle {
            id: tile
            x: Theme.horizontalPageMargin
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.iconSizeLarge
            height: width
            radius: Theme.paddingMedium
            color: Theme.rgba(Theme.highlightBackgroundColor, 0.2)
            Icon {
                anchors.centerIn: parent
                visible: picture.status !== Image.Ready
                source: Qt.resolvedUrl("../icons/puzzle.svg")
                width: Theme.iconSizeMedium
                height: width
                sourceSize.width: width
                sourceSize.height: height
            }
            Image {
                id: picture
                anchors.centerIn: parent
                width: parent.width - Theme.paddingMedium
                height: width
                fillMode: Image.PreserveAspectFit
                source: modelData.picture || ""
                sourceSize.width: width
                sourceSize.height: height
                asynchronous: true
                opacity: item.done ? Theme.opacityHigh : 1.0
            }
        }
        Dot {
            anchors { horizontalCenter: tile.right; verticalCenter: tile.top }
            visible: app.gamesKnown && !item.done
        }
        Column {
            id: column
            anchors {
                left: tile.right; leftMargin: Theme.paddingLarge
                right: parent.right; rightMargin: Theme.horizontalPageMargin
                verticalCenter: parent.verticalCenter
            }
            Label {
                width: parent.width
                truncationMode: TruncationMode.Fade
                color: item.highlighted ? Theme.highlightColor : Theme.primaryColor
                text: modelData.name
            }
            Label {
                width: parent.width
                wrapMode: Text.Wrap
                visible: text !== ""
                font.pixelSize: Theme.fontSizeExtraSmall
                color: item.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                text: modelData.hint || ""
            }
            Label {
                width: parent.width
                wrapMode: Text.Wrap
                visible: app.gamesKnown
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryHighlightColor
                text: (item.done ? "Terminé · voir les résultats" : "À faire")
                      + (modelData.note ? "  ·  " + modelData.note : "")
            }
        }
    }
    VerticalScrollDecorator {}
}
