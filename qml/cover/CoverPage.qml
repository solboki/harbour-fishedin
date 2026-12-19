import QtQuick 2.6
import Sailfish.Silica 1.0

CoverBackground {
    Column {
        anchors.centerIn: parent
        width: parent.width - 2 * Theme.paddingLarge
        spacing: Theme.paddingMedium
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            font.pixelSize: Theme.fontSizeHuge
            visible: app.unreadMessages > 0
            text: app.unreadMessages
        }
        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            color: Theme.secondaryColor
            text: app.unreadMessages > 1 ? qsTr("new messages")
                : app.unreadMessages === 1 ? qsTr("new message") : "FishedIn"
        }
    }
}
