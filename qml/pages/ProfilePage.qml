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
    property string cover          // the wide picture behind the portrait
    property string address
    property string summary
    property var experience: []
    property var education: []
    property bool busy
    // The "About" text shows its first lines; a tap opens or closes it.
    // Shortened here rather than with maximumLineCount and elide: see
    // PostItem.
    property bool summaryOpen
    readonly property string summaryStart: {
        var t = summary.split("\n").slice(0, 4).join("\n")
        if (t.length > 260) t = t.substring(0, 260).replace(/\s+\S*$/, "")
        return t
    }
    readonly property bool summaryCut: summaryStart.length < summary.length
    // The member's activity: what they published, reposted or reacted to.
    property bool activityBusy
    property bool activityEnd
    property int activityNext
    property string activityToken

    function loadActivity() {
        if (activityBusy || activityEnd || profileId === "") return
        activityBusy = true
        app.request("profile_activity", [profileId, activityNext, 5, activityToken], function(r) {
            activityBusy = false
            var known = {}
            for (var i = 0; i < activity.count; i++) known[activity.get(i).urn] = true
            for (i = 0; i < r.items.length; i++) {
                var p = r.items[i]
                if (known[p.urn] || p.sponsored) continue
                activity.append({ urn: p.urn, json: JSON.stringify(p) })
            }
            activityNext = r.next
            activityToken = r.token
            activityEnd = r.items.length === 0
        }, function(e) { activityBusy = false; activityEnd = true })
    }

    ListModel { id: activity }

    Component.onCompleted: {
        busy = true
        app.request("profile", [identity], function(p) {
            busy = false
            if (p.name) name = p.name
            if (p.headline) headline = p.headline
            if (p.location) location = p.location
            if (p.picture) picture = p.picture
            cover = p.cover || ""
            if (p.profileId) profileId = p.profileId
            if (p.url) address = p.url
            summary = p.summary || ""
            experience = p.experience || []
            education = p.education || []
            loadActivity()
        }, function(e) { busy = false })
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        MainMenu {
            busy: page.busy
            canRefresh: false
            MenuItem { text: qsTr("Open in LinkedIn"); onClicked: app.openWeb(page.address) }
            MenuItem {
                text: qsTr("Send a message")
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

            PageHeader { title: qsTr("Profile") }
            // The cover, when the member has one, with the portrait astride
            // its lower edge, as on LinkedIn.
            Item {
                width: parent.width
                height: (wide.visible ? wide.height - portrait.height / 2 : 0) + portrait.height
                Image {
                    id: wide
                    visible: page.cover !== "" && status === Image.Ready
                    width: parent.width
                    height: Math.round(width / 4)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    source: page.cover
                }
                Avatar {
                    id: portrait
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                    width: Theme.itemSizeHuge
                    source: page.picture
                }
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

            SectionHeader { text: qsTr("About"); visible: page.summary !== "" }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                visible: page.summary !== ""
                font.pixelSize: Theme.fontSizeSmall
                text: page.summaryOpen || !page.summaryCut ? page.summary : page.summaryStart
                MouseArea {
                    anchors.fill: parent
                    enabled: page.summaryCut
                    onClicked: page.summaryOpen = !page.summaryOpen
                }
            }
            Label {
                visible: page.summaryCut && !page.summaryOpen
                x: Theme.horizontalPageMargin
                color: Theme.highlightColor
                text: qsTr("… see more")
                MouseArea { anchors.fill: parent; onClicked: page.summaryOpen = true }
            }

            SectionHeader { text: qsTr("Experience"); visible: page.experience.length > 0 }
            Repeater {
                model: page.experience
                DetailLine { title: modelData.title; subtitle: modelData.subtitle; caption: modelData.caption; logo: modelData.logo || ""; link: modelData.link || "" }
            }
            SectionHeader { text: qsTr("Education"); visible: page.education.length > 0 }
            Repeater {
                model: page.education
                DetailLine { title: modelData.title; subtitle: modelData.subtitle; caption: modelData.caption; logo: modelData.logo || ""; link: modelData.link || "" }
            }

            SectionHeader { text: qsTr("Activity"); visible: activity.count > 0 }
            Repeater {
                model: activity
                Column {
                    width: column.width
                    spacing: Theme.paddingLarge
                    PostItem {
                        id: item
                        post: JSON.parse(model.json)
                        onOpened: pageStack.push(Qt.resolvedUrl("PostPage.qml"),
                                                 { post: post, reacted: item.reacted, likes: item.likes })
                    }
                    Separator {
                        width: parent.width
                        color: Theme.primaryColor
                        horizontalAlignment: Qt.AlignHCenter
                    }
                }
            }
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                size: BusyIndicatorSize.Medium
                running: page.activityBusy
                visible: running
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: activity.count > 0 && !page.activityEnd && !page.activityBusy
                text: qsTr("Show more")
                onClicked: page.loadActivity()
            }
        }
        VerticalScrollDecorator {}
    }
}
