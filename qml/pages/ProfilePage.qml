// A member's profile card.
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"

Page {
    id: page

    property string identity       // public identifier or profile id
    property string profileId
    property string name
    property string headline
    property string location
    property string picture
    property string address
    property string summary
    property var experience: []
    property var education: []
    property bool busy

    Component.onCompleted: {
        busy = true
        app.request("profile", [identity], function(p) {
            busy = false
            if (p.name) name = p.name
            if (p.headline) headline = p.headline
            if (p.location) location = p.location
            if (p.picture) picture = p.picture
            if (p.profileId) profileId = p.profileId
            if (p.url) address = p.url
            summary = p.summary || ""
            experience = p.experience || []
            education = p.education || []
        }, function(e) { busy = false })
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            busy: page.busy
            MenuItem { text: "Vues du profil"; onClicked: pageStack.push(Qt.resolvedUrl("ProfileViewsPage.qml")) }
            MenuItem { text: "Accueil"; onClicked: app.goHome() }
            MenuItem { text: "Ouvrir dans LinkedIn"; onClicked: app.openWeb(page.address) }
            MenuItem {
                text: "Envoyer un message"
                enabled: page.profileId !== ""
                onClicked: app.request("conversation_with", [page.profileId], function(urn) {
                    pageStack.push(Qt.resolvedUrl("ConversationPage.qml"),
                                   { urn: urn, profileId: page.profileId, title: page.name,
                                     picture: page.picture })
                }, function(e) {
                    pageStack.push(Qt.resolvedUrl("ConversationPage.qml"),
                                   { profileId: page.profileId, title: page.name, picture: page.picture })
                })
            }
        }

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader { title: "Profil" }
            Avatar {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Theme.itemSizeHuge
                source: page.picture
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeLarge
                color: Theme.highlightColor
                text: page.name
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                text: page.headline
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: page.location
            }

            SectionHeader { text: "Infos"; visible: page.summary !== "" }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                visible: page.summary !== ""
                font.pixelSize: Theme.fontSizeSmall
                text: page.summary
            }

            SectionHeader { text: "Expérience"; visible: page.experience.length > 0 }
            Repeater {
                model: page.experience
                DetailLine { title: modelData.title; subtitle: modelData.subtitle; caption: modelData.caption }
            }
            SectionHeader { text: "Formation"; visible: page.education.length > 0 }
            Repeater {
                model: page.education
                DetailLine { title: modelData.title; subtitle: modelData.subtitle; caption: modelData.caption }
            }
        }
        VerticalScrollDecorator {}
    }
}
