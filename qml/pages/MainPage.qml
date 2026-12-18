// The five sections of the application, behind a bar of tabs.
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"

Page {
    id: page

    property int tab: 0
    readonly property var tabs: [
        { icon: "icon-m-home", source: "FeedView.qml" },
        { icon: Qt.resolvedUrl("../icons/network.svg"), source: "NetworkView.qml" },
        { icon: "icon-m-message", source: "ConversationsView.qml" },
        { icon: "icon-m-notifications", source: "NotificationsView.qml" },
        { icon: Qt.resolvedUrl("../icons/puzzle.svg"), source: "GamesView.qml" }
    ]

    // Whether a tab has something new to show.
    function fresh(index) {
        return index === 1 ? app.newInvitations
             : index === 2 ? app.unreadMessages > 0
             : index === 3 ? app.newNotifications
             : index === 4 ? app.gamesPlayed.length < app.games.length : false
    }

    Connections {
        target: app
        onHomeRequested: page.select(0)
        onTabRequested: page.select(index)
    }

    function select(index) {
        views.itemAt(index).used = true
        tab = index
    }

    Item {
        id: content
        anchors { top: parent.top; left: parent.left; right: parent.right; bottom: bar.top }
        clip: true

        Repeater {
            id: views
            model: page.tabs
            Loader {
                property bool used: index === 0
                anchors.fill: parent
                active: used && app.me !== null
                visible: page.tab === index
                source: Qt.resolvedUrl("../components/" + modelData.source)
                // `current`: the section is the one on screen.
                onLoaded: item.current = Qt.binding(function() { return page.tab === index })
            }
        }

        Column {
            anchors.centerIn: parent
            width: parent.width - 2 * Theme.horizontalPageMargin
            spacing: Theme.paddingLarge
            visible: app.me === null
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                size: BusyIndicatorSize.Large
                running: !app.started
            }
            Label {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                visible: app.started
                color: Theme.secondaryHighlightColor
                font.pixelSize: Theme.fontSizeLarge
                text: "Non connecté à LinkedIn"
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: app.started
                text: "Se connecter"
                onClicked: app.showLogin(false)
            }
        }
    }

    Rectangle {
        id: bar
        anchors.bottom: parent.bottom
        width: parent.width
        height: Theme.itemSizeMedium
        color: Theme.rgba(Theme.highlightBackgroundColor, 0.12)
        visible: app.me !== null

        Row {
            anchors.fill: parent
            Repeater {
                model: page.tabs
                BackgroundItem {
                    width: bar.width / page.tabs.length
                    height: bar.height
                    onClicked: page.select(index)
                    Icon {
                        id: icon
                        anchors.centerIn: parent
                        source: modelData.icon.indexOf("icon-") === 0 ? "image://theme/" + modelData.icon
                                                                        : modelData.icon
                        width: Theme.iconSizeMedium
                        height: width
                        sourceSize.width: width
                        sourceSize.height: height
                        highlighted: page.tab === index || parent.highlighted
                        opacity: page.tab === index ? 1.0 : 0.6
                    }
                    Dot {
                        anchors { horizontalCenter: icon.right; verticalCenter: icon.top
                                  verticalCenterOffset: Theme.paddingSmall }
                        visible: page.fresh(index)
                    }
                }
            }
        }
    }
}
