// One job offer.
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"

Page {
    id: page

    property string jobId
    property string title
    property string company
    property string location
    property string picture
    property var job: ({})
    property bool busy: true
    property string error

    Component.onCompleted: app.request("job", [jobId], function(j) {
        busy = false
        job = j
        if (j.title) title = j.title
        if (j.company) company = j.company
        if (j.location) location = j.location
        if (j.picture) picture = j.picture
    }, function(e) { busy = false; error = e.message })

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            busy: page.busy
            MenuItem { text: "Vues du profil"; onClicked: pageStack.push(Qt.resolvedUrl("ProfileViewsPage.qml")) }
            MenuItem { text: "Accueil"; onClicked: app.goHome() }
            MenuItem {
                text: "Copier le lien"
                onClicked: Clipboard.text = "https://www.linkedin.com/jobs/view/" + page.jobId + "/"
            }
            MenuItem {
                text: "Ouvrir dans LinkedIn"
                onClicked: app.openWeb("https://www.linkedin.com/jobs/view/" + page.jobId + "/", page.title)
            }
            MenuItem {
                text: "Postuler"
                visible: !!page.job.applyUrl && !page.job.closed
                onClicked: app.openWeb(page.job.applyUrl, "Postuler")
            }
        }

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader { title: "Offre d'emploi" }
            Avatar {
                x: Theme.horizontalPageMargin
                width: Theme.itemSizeLarge
                source: page.picture
                fallback: "image://theme/icon-m-company"
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeLarge
                color: Theme.highlightColor
                text: page.title
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                text: page.company
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
                text: {
                    var parts = [page.location]
                    if (page.job.status) parts.push(page.job.status)
                    if (page.job.level) parts.push(page.job.level)
                    if (page.job.remote) parts.push("Télétravail possible")
                    if (page.job.time) parts.push("Publiée il y a " + app.ago(page.job.time))
                    if (page.job.applies) parts.push(page.job.applies + " candidatures")
                    return parts.filter(function(p) { return p }).join(" · ")
                }
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                visible: !!page.job.closed
                color: Theme.errorColor
                text: "Cette offre n'accepte plus de candidatures."
            }
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                size: BusyIndicatorSize.Medium
                running: page.busy
                visible: running
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                visible: page.error !== ""
                color: Theme.secondaryHighlightColor
                text: page.error
            }
            SectionHeader { text: "Description"; visible: !!page.job.description }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                text: page.job.description || ""
            }
        }
        VerticalScrollDecorator {}
    }
}
