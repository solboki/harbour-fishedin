// Job offers: LinkedIn's suggestions, or a search by keywords.
import QtQuick 2.6
import Sailfish.Silica 1.0

Item {
    id: page

    property bool current      // set by the page or tab that shows this section

    property bool busy
    property string error
    property string keywords
    property string company        // the number of a company: its offers only
    property string companyName
    property int next
    property bool more
    property int total

    function load(again) {
        if (busy) return
        busy = true
        error = ""
        if (!again) jobs.clear()
        app.request("jobs", [keywords, again ? next : 0, 20, company], function(result) {
            busy = false
            for (var i = 0; i < result.items.length; i++) jobs.append(result.items[i])
            next = result.next
            more = result.more && result.items.length > 0
            total = result.total
        }, function(e) { busy = false; error = e.message })
    }

    Component.onCompleted: load(false)

    SilicaListView {
        id: list
        anchors.fill: parent
        model: ListModel { id: jobs }

        MainMenu {
            busy: page.busy
            canRefresh: false
            MenuItem { text: qsTr("Refresh"); onClicked: page.load(false) }
        }

        header: Column {
            width: list.width
            PageHeader {
                title: page.companyName || qsTr("Jobs")
                description: page.keywords === "" && page.company === "" ? qsTr("Offers suggested for you")
                           : (page.total > 1 ? qsTr("%1 offers") : qsTr("%1 offer")).arg(page.total)
            }
            SearchField {
                width: parent.width
                placeholderText: qsTr("Job title, keyword or company")
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: { page.keywords = text.trim(); focus = false; page.load(false) }
            }
        }

        delegate: ListItem {
            id: item
            contentHeight: Math.max(Theme.itemSizeLarge, column.height + 2 * Theme.paddingMedium)
            onClicked: pageStack.push(Qt.resolvedUrl("../pages/JobPage.qml"),
                                      { jobId: model.id, title: model.title, company: model.company,
                                        location: model.location, picture: model.picture })
            Avatar {
                id: avatar
                x: Theme.horizontalPageMargin
                y: Theme.paddingMedium
                source: model.picture
                fallback: "image://theme/icon-m-company"
            }
            Column {
                id: column
                anchors {
                    left: avatar.right; leftMargin: Theme.paddingLarge
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                }
                y: Theme.paddingMedium
                Label {
                    width: parent.width
                    wrapMode: Text.Wrap
                    color: item.highlighted ? Theme.highlightColor : Theme.primaryColor
                    text: model.title
                }
                Label {
                    width: parent.width
                    wrapMode: Text.Wrap
                    visible: text !== ""
                    font.pixelSize: Theme.fontSizeSmall
                    text: model.company
                }
                Label {
                    width: parent.width
                    wrapMode: Text.Wrap
                    visible: text !== ""
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryColor
                    text: model.location
                }
                Label {
                    visible: model.time > 0
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: app.ago(model.time)
                }
            }
        }

        onAtYEndChanged: if (atYEnd && page.more && jobs.count > 0) page.load(true)

        ErrorNote {
            busy: page.busy; error: page.error; empty: jobs.count === 0
            emptyText: qsTr("No offer")
            onRetry: page.load(false)
        }
        VerticalScrollDecorator {}
    }
}
