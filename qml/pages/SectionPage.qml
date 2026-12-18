// One section of the application as a page of its own: used for the
// sections that are not in the bottom bar.
import QtQuick 2.6
import Sailfish.Silica 1.0

Page {
    id: page

    property string section
    property var options: ({})

    Loader {
        id: loader
        anchors.fill: parent
        onLoaded: item.current = Qt.binding(function() { return page.status === PageStatus.Active })
    }

    Component.onCompleted: loader.setSource(
        Qt.resolvedUrl("../components/" + app.section(section).source), options)
}
