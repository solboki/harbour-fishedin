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
        onViewInitialized: if (page.game) web.loadFrameScript(Qt.resolvedUrl("../js/game-bars.js"))
    }

    Rectangle {
        anchors.top: web.top
        width: parent.width * web.loadProgress / 100
        height: Theme.paddingSmall
        color: Theme.highlightColor
        visible: web.loading
    }
}
