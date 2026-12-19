// Settings: the account, the bottom bar and the "about" section.
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"

Page {
    id: page

    // The rows of the "bottom bar" setting: the sections of the bar in their
    // order, then the others.
    property var rows: []

    function build() {
        var out = [], i
        for (i = 0; i < app.bar.length; i++) out.push({ key: app.bar[i], on: true })
        for (i = 0; i < app.sections.length; i++)
            if (app.bar.indexOf(app.sections[i].key) < 0) out.push({ key: app.sections[i].key, on: false })
        rows = out
    }

    function toggle(key) {
        var keys = app.bar.slice(), at = keys.indexOf(key)
        if (at >= 0) keys.splice(at, 1)
        else keys.push(key)
        if (keys.length === 0 || keys.length > app.barMaximum) return
        app.setBar(keys)
        build()
    }

    function move(key, by) {
        var keys = app.bar.slice(), at = keys.indexOf(key), to = at + by
        if (at < 0 || to < 0 || to >= keys.length) return
        keys.splice(at, 1)
        keys.splice(to, 0, key)
        app.setBar(keys)
        build()
    }

    Component.onCompleted: build()

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        MainMenu {
            canRefresh: false
        }

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader { title: qsTr("Settings") }

            SectionHeader { text: qsTr("Account") }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                text: app.me ? qsTr("Logged in as %1").arg(app.me.name) : qsTr("Not logged in")
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: app.me !== null
                text: qsTr("Log out")
                onClicked: Remorse.popupAction(pageStack.currentPage, qsTr("Logging out"), app.logout)
            }

            SectionHeader { text: qsTr("Notifications") }
            TextSwitch {
                automaticCheck: false
                text: qsTr("Notify when FishedIn is closed")
                description: qsTr("A small background service keeps a connection to LinkedIn open and announces new messages. A change takes effect within two minutes.")
                Component.onCompleted: checked = app.backgroundChoice()
                onClicked: {
                    checked = !checked
                    app.setBackground(checked)
                }
            }

            SectionHeader { text: qsTr("Bottom bar") }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                text: qsTr("The ticked pages appear in the bottom bar, in this order (%1 at most). The arrows change the order. All the pages stay in the pull-down menu.").arg(app.barMaximum)
            }
            Repeater {
                model: page.rows
                Item {
                    width: column.width
                    height: Theme.itemSizeSmall
                    readonly property var entry: app.section(modelData.key)
                    readonly property int place: app.bar.indexOf(modelData.key)
                    TextSwitch {
                        id: toggle
                        anchors { left: parent.left; right: arrows.left; verticalCenter: parent.verticalCenter }
                        automaticCheck: false
                        checked: modelData.on
                        text: entry.title
                        enabled: modelData.on ? app.bar.length > 1 : app.bar.length < app.barMaximum
                        onClicked: page.toggle(modelData.key)
                    }
                    Row {
                        id: arrows
                        anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin
                                  verticalCenter: parent.verticalCenter }
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            source: entry.icon
                            width: Theme.iconSizeSmallPlus
                            height: width
                            sourceSize.width: width
                            sourceSize.height: height
                            opacity: modelData.on ? 1.0 : Theme.opacityLow
                        }
                        IconButton {
                            icon.source: "image://theme/icon-m-up"
                            enabled: modelData.on && place > 0
                            onClicked: page.move(modelData.key, -1)
                        }
                        IconButton {
                            icon.source: "image://theme/icon-m-down"
                            enabled: modelData.on && place < app.bar.length - 1
                            onClicked: page.move(modelData.key, 1)
                        }
                    }
                }
            }

            SectionHeader { text: qsTr("Web pages") }
            Label {
                visible: !app.engineAvailable
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                color: Theme.secondaryHighlightColor
                font.pixelSize: Theme.fontSizeSmall
                text: qsTr("LinkedIn's recent games need a more recent web engine than the one of Sailfish OS to show fully. FishedIn uses the “next153” engine when its packages are installed: the README of FishedIn explains how to get them.")
            }
            TextSwitch {
                id: engineSwitch
                visible: app.engineAvailable
                automaticCheck: false
                text: qsTr("Recent web engine")
                description: qsTr("Shows LinkedIn's recent games fully. A change applies the next time FishedIn starts; going back to the standard engine requires logging in again.")
                Component.onCompleted: checked = app.engineChoice()
                onClicked: {
                    checked = !checked
                    app.setEngine(checked)
                }
            }

            SectionHeader { text: qsTr("About") }
            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Theme.iconSizeExtraLarge
                height: width
                sourceSize.width: width
                sourceSize.height: height
                source: Qt.resolvedUrl("../icons/harbour-fishedin.png")
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                font.pixelSize: Theme.fontSizeLarge
                color: Theme.highlightColor
                text: "FishedIn"
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                color: Theme.secondaryHighlightColor
                text: qsTr("Version %1").arg(app.version)
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: Theme.fontSizeSmall
                text: qsTr("Native LinkedIn client for Sailfish OS.")
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("Unofficial application, not affiliated with LinkedIn. It uses the private interface of LinkedIn's web site with your own session: this is against LinkedIn's terms of use, and LinkedIn may restrict an account that uses it.")
            }

            SectionHeader { text: qsTr("Credits") }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                text: qsTr("Author: %1.").arg("Boris Solodki") + "\n\n"
                      + qsTr("The messaging and realtime protocol follows the work of the mautrix-linkedin bridge (Sumner Evans and contributors).") + "\n\n"
                      + qsTr("Free software under the GNU Affero General Public License, version 3 or later.")
            }
        }
        VerticalScrollDecorator {}
    }
}
