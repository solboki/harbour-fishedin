// The pull-down menu of every page: all the sections of the application,
// then the page's own entries (declared inside the MainMenu).
import QtQuick 2.6
import Sailfish.Silica 1.0

PullDownMenu {
    id: menu

    property bool canRefresh: true
    signal refresh()

    MenuItem { text: "Paramètres"; onClicked: pageStack.push(Qt.resolvedUrl("../pages/SettingsPage.qml")) }
    MenuItem { text: "Vues du profil"; onClicked: app.openSection("views") }
    MenuItem { text: "Recherche"; onClicked: app.openSection("search") }
    MenuItem { text: "Emploi"; onClicked: app.openSection("jobs") }
    MenuItem { text: "Jeux"; onClicked: app.openSection("games") }
    MenuItem { text: "Notifications"; onClicked: app.openSection("notifications") }
    MenuItem { text: "Messagerie"; onClicked: app.openSection("messages") }
    MenuItem { text: "Réseau"; onClicked: app.openSection("network") }
    MenuItem { text: "Accueil"; onClicked: app.openSection("feed") }
    MenuItem { text: "Actualiser"; visible: menu.canRefresh; onClicked: menu.refresh() }
}
