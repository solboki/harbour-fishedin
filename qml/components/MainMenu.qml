// The pull-down menu shared by the five sections.
import QtQuick 2.6
import Sailfish.Silica 1.0

PullDownMenu {
    id: menu
    signal refresh()

    MenuItem { text: "Paramètres"; onClicked: pageStack.push(Qt.resolvedUrl("../pages/SettingsPage.qml")) }
    MenuItem { text: "Vues du profil"; onClicked: pageStack.push(Qt.resolvedUrl("../pages/ProfileViewsPage.qml")) }
    MenuItem { text: "Emploi"; onClicked: pageStack.push(Qt.resolvedUrl("../pages/JobsPage.qml")) }
    MenuItem { text: "Recherche"; onClicked: pageStack.push(Qt.resolvedUrl("../pages/SearchPage.qml")) }
    MenuItem { text: "Accueil"; onClicked: app.goHome() }
    MenuItem { text: "Actualiser"; onClicked: menu.refresh() }
}
