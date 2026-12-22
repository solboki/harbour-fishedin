// How often the member's profile appeared in searches, and who searched:
// LinkedIn's "search appearances". The headings are LinkedIn's own.
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"

Page {
    id: page

    property bool busy
    property string error
    property bool loaded
    property int count
    property string caption
    property var blocks: []        // { type, title, items }

    function load() {
        busy = true
        error = ""
        app.request("search_appearances", [], function(r) {
            busy = false
            loaded = true
            count = r.count
            caption = r.caption
            blocks = r.blocks
        }, function(e) { busy = false; error = e.message })
    }

    Component.onCompleted: load()

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        MainMenu {
            busy: page.busy
            canRefresh: false
            MenuItem { text: qsTr("Refresh"); onClicked: page.load() }
        }

        Column {
            id: column
            width: parent.width

            PageHeader { title: qsTr("Search appearances") }
            Column {
                visible: page.loaded
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                Label {
                    text: page.count
                    font.pixelSize: Theme.fontSizeHuge
                    color: Theme.highlightColor
                }
                Label {
                    width: parent.width
                    wrapMode: Text.Wrap
                    color: Theme.secondaryHighlightColor
                    text: page.caption
                }
            }
            Repeater {
                model: page.blocks
                Column {
                    id: block
                    property var entry: modelData
                    width: column.width
                    SectionHeader { text: block.entry.title }
                    Repeater {
                        model: block.entry.items
                        Column {
                            width: block.width
                            // A company, with its logo and its industry.
                            DetailLine {
                                visible: block.entry.type === "COMPANY"
                                title: modelData.title
                                subtitle: modelData.subtitle
                                caption: ""
                                logo: modelData.logo
                            }
                            // A job title, with its share of the searches.
                            Column {
                                visible: block.entry.type === "OCCUPATION"
                                x: Theme.horizontalPageMargin
                                width: parent.width - 2 * x
                                spacing: Theme.paddingSmall
                                bottomPadding: Theme.paddingMedium
                                Label {
                                    width: parent.width
                                    wrapMode: Text.Wrap
                                    text: modelData.percent + " %  ·  " + modelData.title
                                }
                                Rectangle {
                                    width: parent.width
                                    height: Theme.paddingSmall
                                    radius: height / 2
                                    color: Theme.rgba(Theme.highlightBackgroundColor, Theme.opacityFaint)
                                    Rectangle {
                                        width: parent.width * Math.min(100, modelData.percent) / 100
                                        height: parent.height
                                        radius: parent.radius
                                        color: Theme.highlightColor
                                    }
                                }
                            }
                            // A keyword: tapped, it is searched.
                            BackgroundItem {
                                visible: block.entry.type === "KEYWORD"
                                width: parent.width
                                height: visible ? Theme.itemSizeSmall : 0
                                onClicked: app.openSection("search", { keywords: modelData.title })
                                Icon {
                                    id: glass
                                    x: Theme.horizontalPageMargin
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: "image://theme/icon-m-search"
                                    width: Theme.iconSizeSmall; height: width
                                }
                                Label {
                                    anchors {
                                        left: glass.right; leftMargin: Theme.paddingMedium
                                        right: parent.right; rightMargin: Theme.horizontalPageMargin
                                        verticalCenter: parent.verticalCenter
                                    }
                                    truncationMode: TruncationMode.Fade
                                    text: modelData.title
                                }
                            }
                        }
                    }
                }
            }
        }

        ErrorNote {
            busy: page.busy; error: page.error; empty: false
            onRetry: page.load()
        }

        VerticalScrollDecorator {}
    }
}
