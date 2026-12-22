// A position or a diploma on a profile, with the logo of the company or
// the school when LinkedIn has one.
import QtQuick 2.6
import Sailfish.Silica 1.0

Row {
    property string title
    property string subtitle
    property string caption
    property string logo
    property string link       // the LinkedIn page of the company or the school
    x: Theme.horizontalPageMargin
    width: parent.width - 2 * x
    spacing: Theme.paddingMedium

    // The place of the logo is kept when there is none, so that the lines
    // of a section stay aligned.
    Rectangle {
        id: frame
        width: Theme.iconSizeMedium
        height: width
        radius: Theme.paddingSmall / 2
        color: picture.status === Image.Ready ? "white" : Theme.rgba(Theme.highlightBackgroundColor, 0.15)
        Image {
            id: picture
            anchors { fill: parent; margins: 2 }
            fillMode: Image.PreserveAspectFit
            sourceSize.width: width
            sourceSize.height: height
            asynchronous: true
            source: logo
        }
        // The logo opens the page of the organisation, when it has one.
        MouseArea {
            anchors { fill: parent; margins: -Theme.paddingMedium }
            enabled: link !== ""
            onClicked: app.openLink(link)
        }
    }
    Column {
        width: parent.width - frame.width - parent.spacing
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
}
