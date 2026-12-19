// Placeholder of a list: loading, empty or failed.
import QtQuick 2.6
import Sailfish.Silica 1.0

Item {
    id: root
    property bool busy
    property string error
    property string emptyText
    property bool empty
    signal retry()
    anchors.fill: parent

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: root.busy && root.empty
    }
    Column {
        anchors.centerIn: parent
        width: parent.width - 2 * Theme.horizontalPageMargin
        spacing: Theme.paddingLarge
        visible: !root.busy && root.empty
        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            color: Theme.secondaryHighlightColor
            font.pixelSize: Theme.fontSizeLarge
            text: root.error || root.emptyText
        }
        Button {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.error !== ""
            text: qsTr("Retry")
            onClicked: root.retry()
        }
    }
}
