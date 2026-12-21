// The pull-down menu of every page: all the sections of the application,
// then the page's own entries (declared inside the MainMenu).
import QtQuick 2.6
import Sailfish.Silica 1.0

PullDownMenu {
    id: menu

    property bool canRefresh: true
    signal refresh()

    MenuItem { text: qsTr("Settings"); onClicked: pageStack.push(Qt.resolvedUrl("../pages/SettingsPage.qml")) }
    MenuItem {
        text: qsTr("My profile")
        visible: !!app.me
        onClicked: pageStack.push(Qt.resolvedUrl("../pages/ProfilePage.qml"), { identity: app.me.id })
    }
    MenuItem { text: qsTr("Profile views"); onClicked: app.openSection("views") }
    MenuItem { text: qsTr("Search"); onClicked: app.openSection("search") }
    MenuItem { text: qsTr("Jobs"); onClicked: app.openSection("jobs") }
    MenuItem { text: qsTr("Games"); onClicked: app.openSection("games") }
    MenuItem { text: qsTr("Notifications"); onClicked: app.openSection("notifications") }
    MenuItem { text: qsTr("Messaging"); onClicked: app.openSection("messages") }
    MenuItem { text: qsTr("Network"); onClicked: app.openSection("network") }
    MenuItem {
        text: qsTr("New post")
        visible: !!app.me
        onClicked: pageStack.push(Qt.resolvedUrl("../pages/ComposePage.qml"))
    }
    MenuItem { text: qsTr("Home"); onClicked: app.openSection("feed") }
    MenuItem { text: qsTr("Refresh"); visible: menu.canRefresh; onClicked: menu.refresh() }
}
