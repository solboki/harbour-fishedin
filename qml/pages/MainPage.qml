// The sections chosen for the bottom bar, behind a bar of tabs.
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"

Page {
    id: page

    property int tab: 0
    readonly property var tabs: app.bar       // keys of the sections, in order

    onTabsChanged: tab = 0
    Component.onCompleted: app.mainPage = page

    // Whether a section has something new to show.
    function fresh(key) {
        return key === "network" ? app.newInvitations
             : key === "messages" ? app.unreadMessages > 0
             : key === "notifications" ? app.newNotifications
             : key === "games" ? app.gamesLeft > 0 : false
    }

    Connections {
        target: app
        onTabRequested: page.select(index)
    }

    function select(index) {
        var loader = views.itemAt(index)
        if (!loader) return
        loader.used = true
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
                source: Qt.resolvedUrl("../components/" + app.section(modelData).source)
                // `current`: the section is the one on screen, with no page above.
                onLoaded: item.current = Qt.binding(function() {
                    return page.tab === index && page.status === PageStatus.Active })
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
                text: qsTr("Not logged in to LinkedIn")
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: app.started
                text: qsTr("Log in")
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
                        source: app.section(modelData).icon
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
                        visible: page.fresh(modelData)
                    }
                }
            }
        }
    }
}
