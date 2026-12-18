// Login in LinkedIn's own web page: the password never reaches this
// application, only the session cookies the page leaves behind.
import QtQuick 2.6
import Sailfish.Silica 1.0
import Sailfish.WebView 1.0

WebViewPage {
    id: page

    property bool logout: false       // close the web session first
    property bool checking: false
    backNavigation: false

    function onLoginPage() {
        var u = web.url.toString()
        return u === "" || /\/(login|uas|checkpoint|m\/logout|logout|signup|authwall)/.test(u)
                || !/linkedin\.com/.test(u) || /linkedin\.com\/?(\?.*)?$/.test(u)
    }

    WebView {
        id: web
        anchors.fill: parent
        httpUserAgent: app.userAgent
        url: page.logout ? "https://www.linkedin.com/m/logout/" : "https://www.linkedin.com/login"
        onUrlChanged: {
            // After the logout page, come back to the login form.
            if (page.logout && !/logout/.test(url.toString())) page.logout = false
        }
    }

    // The cookies reach the profile's database a few seconds after login.
    Timer {
        interval: 2500
        repeat: true
        running: page.status === PageStatus.Active && !page.checking && !page.logout
                 && !page.onLoginPage()
        onTriggered: {
            page.checking = true
            app.request("login", [[StandardPaths.cache + "/.mozilla",
                                   StandardPaths.data + "/.mozilla"], app.userAgent],
                function(me) {
                    page.checking = false
                    if (me) {
                        app.me = me
                        page.backNavigation = true
                        pageStack.pop()
                    }
                }, function(error) { page.checking = false })
        }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: web.loading && web.loadProgress < 30
    }
}
