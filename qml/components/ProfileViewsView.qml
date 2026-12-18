// Who viewed the member's profile.
import QtQuick 2.6
import Sailfish.Silica 1.0

Item {
    id: page

    property bool current      // set by the page or tab that shows this section

    property bool busy
    property string error
    property int views
    property int change
    property string period
    property bool loaded

    function periodText() {
        var m = /^LAST_(\d+)_DAYS$/.exec(period)
        return m ? "sur les " + m[1] + " derniers jours" : ""
    }

    function load() {
        busy = true
        error = ""
        app.request("profile_views", [], function(result) {
            busy = false
            loaded = true
            views = result.views
            change = result.change
            period = result.period
            viewers.clear()
            for (var i = 0; i < result.items.length; i++) viewers.append(result.items[i])
        }, function(e) { busy = false; error = e.message })
    }

    Component.onCompleted: load()

    SilicaListView {
        id: list
        anchors.fill: parent
        model: ListModel { id: viewers }

        MainMenu {
            busy: page.busy
            canRefresh: false
            MenuItem { text: "Actualiser"; onClicked: page.load() }
        }

        header: Column {
            width: list.width
            PageHeader { title: "Vues du profil" }
            Item {
                width: parent.width
                height: summary.height + Theme.paddingLarge
                visible: page.loaded
                Column {
                    id: summary
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    Label {
                        text: page.views
                        font.pixelSize: Theme.fontSizeHuge
                        color: Theme.highlightColor
                    }
                    Label {
                        width: parent.width
                        wrapMode: Text.Wrap
                        color: Theme.secondaryHighlightColor
                        text: (page.views > 1 ? "vues" : "vue") + " de votre profil " + page.periodText()
                              + (page.change !== 0 ? "\n" + (page.change > 0 ? "+" : "") + page.change
                                                     + " % par rapport à la période précédente" : "")
                    }
                }
            }
        }

        delegate: ListItem {
            id: item
            contentHeight: Math.max(Theme.itemSizeLarge, column.height + 2 * Theme.paddingMedium)
            enabled: model.known
            onClicked: pageStack.push(Qt.resolvedUrl("../pages/ProfilePage.qml"), { identity: model.identity })
            Avatar {
                id: avatar
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.iconSizeLarge
                source: model.picture
                fallback: "image://theme/icon-m-contact"
            }
            Column {
                id: column
                anchors {
                    left: avatar.right; leftMargin: Theme.paddingLarge
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: model.name + (model.degree ? "  ·  " + model.degree : "")
                    color: item.highlighted ? Theme.highlightColor : Theme.primaryColor
                    opacity: model.known ? 1.0 : Theme.opacityHigh
                }
                Label {
                    width: parent.width
                    wrapMode: Text.Wrap
                    visible: text !== ""
                    text: model.headline
                    font.pixelSize: Theme.fontSizeSmall
                    color: item.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                }
                Label {
                    width: parent.width
                    wrapMode: Text.Wrap
                    visible: text !== ""
                    text: model.note
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryHighlightColor
                }
                Label {
                    visible: model.time > 0
                    text: app.ago(model.time)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                }
            }
        }

        ErrorNote {
            busy: page.busy; error: page.error; empty: viewers.count === 0
            emptyText: "LinkedIn ne montre aucun visiteur de votre profil"
            onRetry: page.load()
        }

        VerticalScrollDecorator {}
    }
}
