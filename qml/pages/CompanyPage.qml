// The page of a company, a showcase or a school: what it is, and its posts.
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"

Page {
    id: page

    property string identity       // the name in the address of its LinkedIn page
    property string name
    property string tagline
    property string facts          // industry, city, size: one line
    property string logo
    property string cover
    property string about
    property string website
    property string address
    property int followers
    property bool following
    property string companyId
    property string universalName
    property bool followBusy

    function follow(on) {
        followBusy = true
        app.request("follow_company", [companyId, on], function(now) {
            followBusy = false
            following = now
            followers += now ? 1 : -1
        }, function(e) { followBusy = false; app.toast(e.message + (e.detail ? " (" + e.detail + ")" : "")) })
    }
    property string staff
    property bool busy
    property string error
    // The "About" text shows its first lines; a tap opens or closes it.
    property bool aboutOpen
    readonly property string aboutStart: {
        var t = about.split("\n").slice(0, 4).join("\n")
        if (t.length > 260) t = t.substring(0, 260).replace(/\s+\S*$/, "")
        return t
    }
    readonly property bool aboutCut: aboutStart.length < about.length
    property bool postsBusy
    property bool postsEnd
    property int postsNext

    function loadPosts() {
        if (postsBusy || postsEnd) return
        postsBusy = true
        app.request("company_posts", [identity, postsNext, 5], function(r) {
            postsBusy = false
            var known = {}
            for (var i = 0; i < posts.count; i++) known[posts.get(i).urn] = true
            for (i = 0; i < r.items.length; i++) {
                var p = r.items[i]
                if (known[p.urn] || p.sponsored) continue
                posts.append({ urn: p.urn, json: JSON.stringify(p) })
            }
            postsNext = r.next
            postsEnd = r.items.length === 0
        }, function(e) { postsBusy = false; postsEnd = true })
    }

    function load() {
        busy = true
        error = ""
        app.request("company", [identity], function(c) {
            busy = false
            name = c.name
            tagline = c.tagline
            facts = c.facts
            logo = c.logo
            cover = c.cover
            about = c.about
            website = c.website
            address = c.url
            followers = c.followers
            following = c.following
            companyId = c.id
            universalName = c.universalName
            staff = c.staff
            loadPosts()
        }, function(e) { busy = false; error = e.message })
    }

    ListModel { id: posts }

    Component.onCompleted: load()

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        MainMenu {
            busy: page.busy
            canRefresh: false
            MenuItem {
                text: qsTr("Open in LinkedIn")
                onClicked: app.openWeb(page.address || "/company/" + page.identity + "/", page.name)
            }
        }

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader { title: qsTr("Company") }
            // The cover, when there is one, with the logo astride its lower
            // edge, as on the profile of a member.
            Item {
                width: parent.width
                height: (wide.visible ? wide.height - emblem.height / 2 : 0) + emblem.height
                visible: page.name !== ""
                Image {
                    id: wide
                    visible: page.cover !== "" && status === Image.Ready
                    width: parent.width
                    height: Math.round(width / 4)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    source: page.cover
                }
                Rectangle {
                    id: emblem
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                    width: Theme.itemSizeHuge; height: width
                    color: sign.status === Image.Ready ? "white"
                                                       : Theme.rgba(Theme.highlightBackgroundColor, Theme.opacityFaint)
                    Image {
                        id: sign
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        source: page.logo
                    }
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
                visible: text !== ""
                font.pixelSize: Theme.fontSizeSmall
                text: page.tagline
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                visible: page.name !== ""
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: {
                    var parts = []
                    if (page.facts) parts.push(page.facts)
                    if (page.staff) parts.push(qsTr("%1 employees").arg(page.staff))
                    if (page.followers > 0) parts.push(qsTr("%1 followers").arg(page.followers.toLocaleString(Qt.locale(), "f", 0)))
                    return parts.join("  ·  ")
                }
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: page.companyId !== ""
                enabled: !page.followBusy
                text: page.following ? qsTr("Unfollow") : qsTr("Follow")
                onClicked: page.follow(!page.following)
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingMedium
                visible: page.companyId !== ""
                Button {
                    width: Theme.buttonWidthExtraSmall
                    text: qsTr("Jobs")
                    onClicked: app.openSection("jobs", { company: page.companyId, companyName: page.name })
                }
                Button {
                    width: Theme.buttonWidthExtraSmall
                    text: qsTr("People")
                    onClicked: pageStack.push(Qt.resolvedUrl("CompanyPeoplePage.qml"),
                                              { identity: page.universalName, title: page.name })
                }
                Button {
                    width: Theme.buttonWidthExtraSmall
                    visible: page.website !== ""
                    text: qsTr("Website")
                    onClicked: Qt.openUrlExternally(page.website)
                }
            }

            SectionHeader { text: qsTr("About"); visible: page.about !== "" }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                visible: page.about !== ""
                font.pixelSize: Theme.fontSizeSmall
                text: page.aboutOpen || !page.aboutCut ? page.about : page.aboutStart
                MouseArea {
                    anchors.fill: parent
                    enabled: page.aboutCut
                    onClicked: page.aboutOpen = !page.aboutOpen
                }
            }
            Label {
                visible: page.aboutCut && !page.aboutOpen
                x: Theme.horizontalPageMargin
                color: Theme.highlightColor
                text: qsTr("… see more")
                MouseArea { anchors.fill: parent; onClicked: page.aboutOpen = true }
            }

            SectionHeader { text: qsTr("Posts"); visible: posts.count > 0 }
            Repeater {
                model: posts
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
                running: page.postsBusy || page.busy
                visible: running
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: posts.count > 0 && !page.postsEnd && !page.postsBusy
                text: qsTr("Show more")
                onClicked: page.loadPosts()
            }
        }

        ErrorNote {
            busy: false; error: page.error; empty: false
            onRetry: page.load()
        }

        VerticalScrollDecorator {}
    }
}
