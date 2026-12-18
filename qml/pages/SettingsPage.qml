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

            PageHeader { title: "Paramètres" }

            SectionHeader { text: "Compte" }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                text: app.me ? "Connecté en tant que " + app.me.name : "Non connecté"
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: app.me !== null
                text: "Se déconnecter"
                onClicked: Remorse.popupAction(pageStack.currentPage, "Déconnexion", app.logout)
            }

            SectionHeader { text: "Barre du bas" }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                text: "Les pages cochées apparaissent dans la barre du bas, dans cet ordre ("
                      + app.barMaximum + " au plus). Les flèches changent l'ordre. Toutes les pages "
                      + "restent dans le menu déroulant."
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

            SectionHeader { text: "À propos" }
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
                text: "Version " + app.version
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: Theme.fontSizeSmall
                text: "Client natif pour LinkedIn sur Sailfish OS."
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: "Application non officielle, sans lien avec LinkedIn. Elle utilise l'interface "
                      + "privée du site de LinkedIn avec votre propre session : cet usage est contraire "
                      + "à ses conditions d'utilisation et LinkedIn peut restreindre un compte qui s'en sert."
            }

            SectionHeader { text: "Crédits" }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                text: "Auteur : Boris Solodki.\n\n"
                      + "Le protocole de messagerie et de temps réel suit le travail du pont "
                      + "mautrix-linkedin (Sumner Evans et contributeurs).\n\n"
                      + "Logiciel libre sous licence GNU Affero General Public License, version 3 "
                      + "ou ultérieure."
            }
        }
        VerticalScrollDecorator {}
    }
}
