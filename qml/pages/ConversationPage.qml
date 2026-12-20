// One conversation: the messages and the field to answer.
import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"

Page {
    id: page

    property string urn            // empty for a new conversation
    property string profileId      // recipient of a new conversation
    // Publications sent in the messages, by urn: fetched once each.
    property var previews: ({})
    property string title
    property string picture
    property bool unread
    property bool canReply: true
    property bool group            // several people: show who wrote each message
    property bool busy
    property bool more
    property string error
    property bool sending

    function has(messageUrn) {
        for (var i = messages.count - 1; i >= 0 && i > messages.count - 30; i--)
            if (messages.get(i).urn === messageUrn) return true
        return false
    }

    function add(m, front) {
        var row = { urn: m.urn, text: m.text, time: m.time, mine: m.mine, senderName: m.senderName,
                    senderPicture: m.senderPicture, system: m.system, edited: m.edited,
                    recalled: m.recalled, reactions: m.reactions, subject: m.subject,
                    attachments: JSON.stringify(m.attachments || []) }
        if (front) messages.insert(0, row); else messages.append(row)
    }

    function load(older) {
        if (busy || urn === "") return
        busy = true
        error = ""
        var before = older && messages.count > 0 ? messages.get(0).time : 0
        app.request("messages", [urn, before], function(result) {
            busy = false
            more = result.more
            if (older) {
                for (var i = result.items.length - 1; i >= 0; i--)
                    if (result.items[i].time < before) add(result.items[i], true)
            } else {
                messages.clear()
                for (i = 0; i < result.items.length; i++) add(result.items[i], false)
                toEnd.restart()
            }
        }, function(e) { busy = false; error = e.message })
    }

    function send() {
        var text = input.text.trim()
        if (text === "" || sending) return
        sending = true
        app.request("send_message", [text, urn, profileId], function(m) {
            sending = false
            input.text = ""
            if (urn === "") urn = m.conversationUrn
            if (!has(m.urn)) add(m, false)
            toEnd.restart()
        }, function(e) { sending = false; notice.show(qsTr("Message not sent: %1").arg(e.message)) })
    }

    Component.onCompleted: {
        load(false)
        if (unread && urn !== "") app.request("mark_read", [urn, true])
    }
    onStatusChanged: {
        if (status === PageStatus.Active) app.openConversation = urn
        else if (status === PageStatus.Inactive && app.openConversation === urn) app.openConversation = ""
    }

    Connections {
        target: app
        onMessageReceived: {
            if (message.conversationUrn !== page.urn || page.has(message.urn)) return
            var atEnd = list.atYEnd
            page.add(message, false)
            if (atEnd) toEnd.restart()
            if (!message.mine && Qt.application.state === Qt.ApplicationActive)
                app.request("mark_read", [page.urn, true])
        }
    }

    Notice { id: notice; duration: Notice.Long }

    // Scrolling to the last message from inside a model change crashes the
    // list view (Qt 5.6): it is done once the delegates are laid out.
    Timer { id: toEnd; interval: 80; onTriggered: list.positionViewAtEnd() }

    SilicaListView {
        id: list
        anchors { top: parent.top; left: parent.left; right: parent.right; bottom: composer.top }
        clip: true
        spacing: Theme.paddingMedium
        model: ListModel { id: messages }

        header: PageHeader { title: page.title }

        MainMenu {
            busy: page.busy
            canRefresh: false
            MenuItem { text: qsTr("Refresh"); onClicked: page.load(false) }
            MenuItem { text: qsTr("Earlier messages"); visible: page.more; onClicked: page.load(true) }
        }

        delegate: Item {
            id: row
            property var files: JSON.parse(model.attachments)
            width: list.width
            height: model.system ? note.height : bubble.height + (name.visible ? name.height : 0)

            Label {
                id: note
                visible: model.system
                width: parent.width - 2 * Theme.horizontalPageMargin
                x: Theme.horizontalPageMargin
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: model.text
            }
            Label {
                id: name
                visible: !model.system && !model.mine && page.group
                x: Theme.horizontalPageMargin
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryHighlightColor
                text: model.senderName
            }
            Rectangle {
                id: bubble
                visible: !model.system
                y: name.visible ? name.height : 0
                x: model.mine ? parent.width - width - Theme.horizontalPageMargin : Theme.horizontalPageMargin
                width: Math.min(parent.width * 0.82,
                                Math.max(body.implicitWidth, foot.implicitWidth,
                                         row.files.length > 0 ? parent.width * 0.6 : 0)
                                + 2 * Theme.paddingMedium)
                height: inner.height + 2 * Theme.paddingMedium
                radius: Theme.paddingMedium
                color: Theme.rgba(model.mine ? Theme.highlightBackgroundColor : Theme.primaryColor,
                                  model.mine ? 0.3 : 0.1)

                Column {
                    id: inner
                    x: Theme.paddingMedium
                    y: Theme.paddingMedium
                    width: parent.width - 2 * Theme.paddingMedium
                    spacing: Theme.paddingSmall

                    Label {
                        visible: model.subject !== ""
                        width: parent.width
                        wrapMode: Text.Wrap
                        font.bold: true
                        font.pixelSize: Theme.fontSizeSmall
                        text: model.subject
                    }
                    Repeater {
                        model: row.files
                        Column {
                            width: inner.width
                            Image {
                                visible: modelData.type === "image" || modelData.type === "video"
                                width: parent.width
                                height: visible && status === Image.Ready
                                        ? Math.min(width * sourceSize.height / Math.max(1, sourceSize.width), width * 1.3)
                                        : (visible ? width * 0.6 : 0)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                // LinkedIn serves the pictures of the messages
                                // to the logged-in member only: those come
                                // through the client, as a file of the cache.
                                property string local
                                readonly property bool mine: /^https:\/\/www\.linkedin\.com\//.test(modelData.url || "")
                                source: !visible ? "" : mine ? local : modelData.url
                                Component.onCompleted: if (visible && mine) {
                                    var picture = this
                                    app.request("private_file", [modelData.url],
                                                function(path) { picture.local = "file://" + path },
                                                function(e) {})
                                }
                            }
                            // A publication sent in the message: its author,
                            // the start of its text and its first picture,
                            // fetched once the message shows.
                            Loader {
                                id: preview
                                property var shared: null
                                width: parent.width
                                active: shared !== null
                                sourceComponent: SharedPost {
                                    width: preview.width
                                    post: preview.shared
                                    onClicked: pageStack.push(Qt.resolvedUrl("PostPage.qml"), { urn: modelData.url })
                                }
                                Component.onCompleted: {
                                    if (modelData.type !== "post") return
                                    if (page.previews[modelData.url]) { shared = page.previews[modelData.url]; return }
                                    var urn = modelData.url
                                    app.request("update", [urn], function(p) {
                                        page.previews[urn] = p
                                        preview.shared = p
                                    }, function(e) {})
                                }
                            }
                            Label {
                                visible: text !== "" && !preview.active
                                width: parent.width
                                wrapMode: Text.Wrap
                                font.pixelSize: Theme.fontSizeExtraSmall
                                font.italic: modelData.type === "reply"
                                color: modelData.type === "post" ? Theme.highlightColor : Theme.secondaryColor
                                text: modelData.type === "post" ? "▸ " + qsTr("Post")
                                    : modelData.type === "reply" ? "« " + modelData.name + " »"
                                    : modelData.type === "file" ? "📎 " + modelData.name
                                    : modelData.type === "audio" ? "🎤 " + qsTr("Voice message")
                                    : modelData.type === "video" ? "▶ " + qsTr("Video") : modelData.name
                                // A publication sent in the message.
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: modelData.type === "post"
                                    onClicked: pageStack.push(Qt.resolvedUrl("PostPage.qml"), { urn: modelData.url })
                                }
                            }
                        }
                    }
                    Label {
                        id: body
                        visible: text !== ""
                        width: parent.width
                        wrapMode: Text.Wrap
                        font.italic: model.recalled
                        color: model.recalled ? Theme.secondaryColor : Theme.primaryColor
                        text: model.recalled ? qsTr("Message deleted") : model.text
                    }
                    Label {
                        id: foot
                        anchors.right: parent.right
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                        text: (model.reactions ? model.reactions + "  " : "")
                              + (model.edited ? qsTr("edited") + " · " : "") + app.clock(model.time)
                    }
                }
            }
        }

        ErrorNote {
            busy: page.busy; error: page.error; empty: messages.count === 0
            emptyText: qsTr("No message")
            onRetry: page.load(false)
        }
        VerticalScrollDecorator {}
    }

    Item {
        id: composer
        anchors.bottom: parent.bottom
        width: parent.width
        height: page.canReply ? input.height + Theme.paddingSmall : locked.height + 2 * Theme.paddingLarge

        TextArea {
            id: input
            visible: page.canReply
            anchors { left: parent.left; right: sendButton.left; bottom: parent.bottom }
            placeholderText: qsTr("Message")
            labelVisible: false
            enabled: !page.sending
        }
        IconButton {
            id: sendButton
            visible: page.canReply
            anchors { right: parent.right; rightMargin: Theme.paddingMedium; bottom: parent.bottom
                      bottomMargin: Theme.paddingMedium }
            icon.source: "image://theme/icon-m-send"
            enabled: input.text.trim() !== "" && !page.sending
            onClicked: page.send()
        }
        Label {
            id: locked
            visible: !page.canReply
            anchors.centerIn: parent
            width: parent.width - 2 * Theme.horizontalPageMargin
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.secondaryColor
            text: qsTr("It is not possible to reply to this conversation.")
        }
    }
}
