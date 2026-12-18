// Settings: for now the account and the "about" section.
import QtQuick 2.6
import Sailfish.Silica 1.0

Page {
    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            MenuItem { text: "Vues du profil"; onClicked: pageStack.push(Qt.resolvedUrl("ProfileViewsPage.qml")) }
            MenuItem { text: "Accueil"; onClicked: app.goHome() }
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
