// Writes a new publication: a text, public.
import QtQuick 2.6
import Sailfish.Silica 1.0

Dialog {
    id: page

    property string words
    canAccept: words.trim() !== ""

    onAccepted: app.request("create_post", [words.trim()],
                            function() { app.toast(qsTr("Published")) },
                            function(e) { app.toast(e.message + (e.detail ? " (" + e.detail + ")" : "")) })

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            DialogHeader { dialog: page; acceptText: qsTr("Publish") }
            TextArea {
                width: parent.width
                focus: true
                label: qsTr("New post")
                placeholderText: qsTr("What do you want to talk about?")
                // The dialog reads it when accepted.
                onTextChanged: page.words = text
            }
        }
    }
}
