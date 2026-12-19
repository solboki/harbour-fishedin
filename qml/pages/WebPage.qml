// A LinkedIn page shown as is, with the session of the login page: used
// for the games and for what the native pages do not cover.
//
// LinkedIn gets the mobile browser identity Sailfish Browser itself uses
// for it: with a desktop identity the page is laid out 980 pixels wide and
// keeps rescaling. The page is locked in portrait and cannot be swiped
// away, so that the drags of the games reach the games; the header has
// buttons instead.
import QtQuick 2.6
import Sailfish.Silica 1.0
import Sailfish.WebView 1.0
import Sailfish.WebEngine 1.0

WebViewPage {
    id: page

    property string address
    property string title
    // A game: LinkedIn's own bars are hidden, so that nothing leads out of
    // the game, and the header only has a cross that closes the page.
    property bool game
    // The page shows a game typed one letter per field: the letters show.
    property bool letters

    // Portrait only, and no swipe back to the previous page: a drag in a
    // game must reach the game. The header's buttons close the page.
    allowedOrientations: Orientation.Portrait
    backNavigation: false

    // In a game, the swipes from the edges of the screen belong to the game:
    // the system no longer takes them to switch application or close this
    // one. The window flag is the one Silica's own gesture override sets.
    Item {
        id: gestures
        readonly property bool wanted: page.game && page.status === PageStatus.Active
        property var gameWindow: null
        function update() {
            if (!gameWindow) return
            if (wanted) gameWindow.flags |= Qt.WindowOverridesSystemGestures
            else gameWindow.flags &= ~Qt.WindowOverridesSystemGestures
        }
        onWantedChanged: update()
        onWindowChanged: if (window) { gameWindow = window; update() }
        Component.onDestruction: if (gameWindow) gameWindow.flags &= ~Qt.WindowOverridesSystemGestures
    }

    // LinkedIn's pages lead from one game to another: the header names the
    // game the view is showing.
    function gameName() {
        var m = /\/games\/([a-z0-9\-]+)/.exec(String(web.url))
        if (!m) return ""
        for (var i = 0; i < app.games.length; i++)
            if (app.games[i].path === m[1]) return app.games[i].name
        return ""
    }

    Component.onCompleted: {
        WebEngineSettings.setPreference(
            "ui.systemUsesDarkTheme", Theme.colorScheme === Theme.LightOnDark ? 1 : 0)
        if (app.newEngine) {
            // Against the blinking of the newer engine: see ENGINE_PREFS in
            // python/backend.py.
            WebEngineSettings.setPreference("gfx.webrender.compositor", false, WebEngineSettings.BoolPref)
            WebEngineSettings.setPreference("gfx.webrender.compositor.force-enabled", false, WebEngineSettings.BoolPref)
            WebEngineSettings.setPreference("layers.acceleration.disabled", false, WebEngineSettings.BoolPref)
        }
    }

    PageHeader {
        id: header
        title: (page.game && page.gameName()) || page.title || web.title
        leftMargin: buttons.width + Theme.paddingLarge
    }
    Row {
        id: buttons
        x: Theme.paddingMedium
        anchors.verticalCenter: header.verticalCenter
        IconButton {
            visible: page.game
            icon.source: "image://theme/icon-m-cancel"
            onClicked: pageStack.pop()
        }
        IconButton {
            visible: !page.game
            icon.source: "image://theme/icon-m-back"
            onClicked: web.canGoBack ? web.goBack() : pageStack.pop()
        }
        IconButton {
            visible: !page.game
            icon.source: "image://theme/icon-m-home"
            onClicked: app.goHome()
        }
        IconButton {
            visible: !page.game
            icon.source: web.loading ? "image://theme/icon-m-reset" : "image://theme/icon-m-refresh"
            onClicked: web.loading ? web.stop() : web.reload()
        }
    }

    WebView {
        id: web
        // A fixed height: the page shrinks when the keyboard opens, and a
        // web view that followed it would lay the game out again at each
        // key press. In a game the engine is not told about the keyboard
        // either: it would shorten the viewport, and games sized on the
        // viewport height (Crossclimb) would squeeze and stretch.
        onVirtualKeyboardMarginChanged: if (page.game && virtualKeyboardMargin !== 0) virtualKeyboardMargin = 0
        y: header.height
        width: parent.width
        height: Screen.height - header.height
        httpUserAgent: app.mobileUserAgent
        url: page.address
        // Links meant for a new window (results, leaderboards): same view.
        onLinkClicked: web.load(url)
        onViewInitialized: if (page.game) {
            web.addMessageListener("fishedin:keys")
            web.loadFrameScript(Qt.resolvedUrl("../js/game-bars.js"))
        }
        onRecvAsyncMessage: if (message === "fishedin:keys") {
            if (data.error) console.log("game keys:", data.error)
            else page.letters = !!data.on
        }
        onUrlChanged: page.letters = false
    }

    // The letters of a game typed one letter per field (see game-bars.js):
    // fixed at the bottom of the page, in place of the system keyboard.
    Connections {
        target: Qt.inputMethod
        onVisibleChanged: if (page.letters && Qt.inputMethod.visible) Qt.inputMethod.hide()
    }
    Rectangle {
        id: letterKeys
        visible: page.letters
        anchors.bottom: parent.bottom
        width: parent.width
        height: keyRows.height + 2 * Theme.paddingLarge
        // The ambience's own colours, like the system keyboard.
        color: Theme.rgba(Theme.highlightDimmerColor, 0.96)
        Rectangle {
            width: parent.width
            height: Math.max(1, Math.round(Theme.pixelRatio * 2))
            color: Theme.rgba(Theme.highlightColor, 0.4)
        }
        readonly property var rows: {
            var language = Qt.locale().name.substring(0, 2)
            if (language === "fr") return ["AZERTYUIOP", "QSDFGHJKLM", "WXCVBN<"]
            if (language === "de") return ["QWERTZUIOP", "ASDFGHJKL", "YXCVBNM<"]
            return ["QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM<"]
        }
        readonly property real keyWidth: width / 10
        MouseArea { anchors.fill: parent }   // nothing reaches the page through the gaps
        Column {
            id: keyRows
            y: Theme.paddingLarge
            width: parent.width
            Repeater {
                model: letterKeys.rows
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    Repeater {
                        model: modelData.split("")
                        BackgroundItem {
                            width: modelData === "<" ? letterKeys.keyWidth * 1.5 : letterKeys.keyWidth
                            height: Theme.itemSizeLarge
                            onClicked: web.sendAsyncMessage("fishedin:key",
                                                            { key: modelData === "<" ? "Backspace" : modelData.toLowerCase() })
                            Label {
                                visible: modelData !== "<"
                                anchors.centerIn: parent
                                text: modelData
                                font.pixelSize: Theme.fontSizeExtraLarge
                                color: parent.highlighted ? Theme.highlightColor : Theme.primaryColor
                            }
                            Icon {
                                visible: modelData === "<"
                                anchors.centerIn: parent
                                source: "image://theme/icon-m-backspace-keypad"
                                highlighted: parent.highlighted
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        anchors.top: web.top
        width: parent.width * web.loadProgress / 100
        height: Theme.paddingSmall
        color: Theme.highlightColor
        visible: web.loading
    }
}
