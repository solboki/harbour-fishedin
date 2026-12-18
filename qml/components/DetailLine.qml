// A position or a diploma on a profile.
import QtQuick 2.6
import Sailfish.Silica 1.0

Column {
    property string title
    property string subtitle
    property string caption
    x: Theme.horizontalPageMargin
    width: parent.width - 2 * x
    Label {
        width: parent.width; wrapMode: Text.Wrap
        font.pixelSize: Theme.fontSizeSmall; font.bold: true
        text: title
    }
    Label {
        width: parent.width; wrapMode: Text.Wrap; visible: text !== ""
        font.pixelSize: Theme.fontSizeSmall
        text: subtitle
    }
    Label {
        width: parent.width; wrapMode: Text.Wrap; visible: text !== ""
        font.pixelSize: Theme.fontSizeExtraSmall; color: Theme.secondaryColor
        text: caption
    }
}
