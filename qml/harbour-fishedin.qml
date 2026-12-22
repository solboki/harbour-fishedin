// FishedIn - a native LinkedIn client for Sailfish OS.
// Copyright (C) 2026 Boris Solodki - AGPL-3.0-or-later, see LICENSE.
import QtQuick 2.6
import Sailfish.Silica 1.0
import Nemo.Notifications 1.0
import Nemo.DBus 2.0
import io.thp.pyotherside 1.5
import "pages"

ApplicationWindow {
    id: app

    // Must match the User-Agent of the Python client: LinkedIn ties the
    // session cookies to the browser that logged in.
    readonly property string userAgent: "Mozilla/5.0 (X11; Linux x86_64; rv:115.0) Gecko/20100101 Firefox/115.0"

    readonly property string version: "0.6.0"    // keep equal to rpm/harbour-fishedin.spec
    // Identity sent by the embedded LinkedIn pages (the one Sailfish Browser
    // uses for linkedin.com): LinkedIn then serves its mobile layout.
    readonly property string mobileUserAgent: newEngine
        ? "Mozilla/5.0 (Android 14; Mobile; rv:153.0) Gecko/153.0 Firefox/153.0"
        : "Mozilla/5.0 (Android 8.1.0; U; Mobile; rv:115.0) Gecko/115.0 Firefox/115.0"

    // LinkedIn's newer games (Wend) are styled with features the web engine
    // of Sailfish OS (Gecko 115) does not know: they show without their
    // word boxes and button outlines. Where the newer engine is installed
    // (the "next153" packages of the browser preview), the web pages use
    // it: the package holds a second copy of them, made at build time, that
    // imports it. One engine per run: the two cannot share a process.
    property bool engineAvailable: false
    // Decided once, when the Python side is up and before any web page
    // exists: the user may prefer the standard engine (Settings).
    property bool newEngine: false
    function backgroundChoice() { return !!py.call_sync("backend.background_choice", []) }
    function setBackground(on) { py.call_sync("backend.set_background", [on]) }
    function engineChoice() { return !!py.call_sync("backend.engine_choice", []) }
    function setEngine(recent) { py.call_sync("backend.set_engine", [recent]) }
    function webPageUrl(name) {
        return Qt.resolvedUrl("pages/" + name + (newEngine ? "153" : "") + ".qml")
    }

    signal tabRequested(int index)

    // Not shown by the application: the description of the launcher, kept
    // here so that it is translated with the rest (tools/translations.py).
    readonly property string launcherComment: qsTr("Native client for LinkedIn")

    // Every section of the application. Those named in `bar` are the tabs of
    // the bottom bar, in that order; the others open as pages from the menu.
    readonly property var sections: [
        { key: "feed", title: qsTr("Home"), icon: "image://theme/icon-m-home", source: "FeedView.qml" },
        { key: "network", title: qsTr("Network"), icon: Qt.resolvedUrl("icons/network.svg"), source: "NetworkView.qml" },
        { key: "messages", title: qsTr("Messaging"), icon: "image://theme/icon-m-message", source: "ConversationsView.qml" },
        { key: "notifications", title: qsTr("Notifications"), icon: "image://theme/icon-m-notifications", source: "NotificationsView.qml" },
        { key: "games", title: qsTr("Games"), icon: Qt.resolvedUrl("icons/puzzle.svg"), source: "GamesView.qml" },
        { key: "jobs", title: qsTr("Jobs"), icon: Qt.resolvedUrl("icons/briefcase.svg"), source: "JobsView.qml" },
        { key: "search", title: qsTr("Search"), icon: "image://theme/icon-m-search", source: "SearchView.qml" },
        { key: "views", title: qsTr("Profile views"), icon: Qt.resolvedUrl("icons/eye.svg"), source: "ProfileViewsView.qml" }
    ]
    readonly property int barMaximum: 6
    property var bar: ["feed", "network", "messages", "notifications", "games"]
    property var mainPage: null       // set by the main page

    function section(key) {
        for (var i = 0; i < sections.length; i++) if (sections[i].key === key) return sections[i]
        return sections[0]
    }

    // Keeps the known keys, once each, within the allowed number.
    function cleanBar(keys) {
        var out = []
        for (var i = 0; keys && i < keys.length; i++)
            if (section(keys[i]).key === keys[i] && out.indexOf(keys[i]) < 0 && out.length < barMaximum)
                out.push(keys[i])
        return out
    }

    function setBar(keys) {
        var clean = cleanBar(keys)
        if (clean.length === 0) return
        bar = clean
        request("set_bar", [clean])
    }

    // Shows a section: its tab when it is in the bottom bar, a page otherwise.
    // With options (a search to run, say) it is always a page, on top of the
    // current one.
    function openSection(key, options) {
        var index = bar.indexOf(key)
        if (!options && index >= 0) {
            pageStack.pop(null)
            tabRequested(index)
        } else if (options || pageStack.currentPage === mainPage) {
            pageStack.push(Qt.resolvedUrl("pages/SectionPage.qml"), { section: key, options: options || {} })
        } else {
            pageStack.replaceAbove(mainPage, Qt.resolvedUrl("pages/SectionPage.qml"), { section: key })
        }
    }

    function goHome() {
        openSection("feed")
    }

    property var me: null             // profile of the logged-in user
    property bool started: false      // the saved session has been checked
    property bool online: false       // the realtime stream is connected
    property int unreadMessages: 0
    property bool newNotifications
    property bool newInvitations
    property double notificationsSeenAt: 0
    property double invitationsSeenAt: 0
    readonly property bool active: Qt.application.state === Qt.ApplicationActive
    // Today's games as LinkedIn lists them; until that list is known, the
    // usual ones, without their state.
    property var games: [
        { name: "Zip", hint: "", path: "zip" }, { name: "Tango", hint: "", path: "tango" },
        { name: "Queens", hint: "", path: "queens" }, { name: "Mini Sudoku", hint: "", path: "mini-sudoku" },
        { name: "Crossclimb", hint: "", path: "crossclimb" }
    ]
    property bool gamesKnown: false
    property int gamesLeft: 0          // games not finished today
    property bool gamesBusy: false
    property string gamesError

    function loadGames() {
        if (!me || gamesBusy) return
        gamesBusy = true
        request("games", [], function(result) {
            var left = 0
            for (var i = 0; i < result.items.length; i++) if (!result.items[i].done) left++
            gamesBusy = false
            gamesError = ""
            games = result.items
            gamesLeft = left
            gamesKnown = true
        }, function(e) { gamesBusy = false; gamesError = e.message })
    }

    property string openConversation: ""   // URN of the conversation on screen

    property var _callbacks: ({})
    property int _nextId: 1

    signal messageReceived(var message)
    signal conversationChanged(var conversation)

    // Calls a method of the Python client; onError is optional.
    // A short word on the screen, whatever the page.
    function toast(text) {
        notice.text = text
        notice.show()
    }

    function request(method, args, onOk, onError) {
        var id = _nextId++
        _callbacks[id] = [onOk, onError]
        py.call("backend.request", [id, method, args || []])
    }

    // Asks what is new (notifications, invitations, games; unread messages
    // too when `full`).
    function refreshBadges(full) {
        if (!me) return
        var asked = Date.now()
        request("badges", [!!full], function(b) {
            // An answer computed before the user looked must not relight the dot.
            if (asked > notificationsSeenAt) newNotifications = b.notifications
            if (asked > invitationsSeenAt) newInvitations = b.invitations
            if (b.messages >= 0) unreadMessages = b.messages
        }, function(e) {})
    }

    onMeChanged: if (me) { refreshBadges(true); loadGames(); openShared(); openPending() }

    Timer {
        interval: 10 * 60 * 1000
        repeat: true
        running: app.me !== null
        onTriggered: app.refreshBadges(false)
    }
    // LinkedIn signals a change of its counters: ask again, once.
    Timer { id: badgeTimer; interval: 5000; onTriggered: app.refreshBadges(false) }

    function showLogin(logout) {
        pageStack.push(webPageUrl("LoginPage"), { logout: !!logout })
    }

    function logout() {
        request("logout", [], function() {
            me = null
            unreadMessages = 0
            pageStack.pop(null, PageStackAction.Immediate)
            showLogin(true)
        })
    }

    // LinkedIn often gives addresses without the site ("/feed/...").
    function absolute(url) {
        var u = String(url || "")
        return u.charAt(0) === "/" ? "https://www.linkedin.com" + u : u
    }

    function openWeb(url, title) {
        pageStack.push(webPageUrl("WebPage"), { address: absolute(url), title: title || "" })
    }

    function parameter(path, name) {
        var m = new RegExp("[?&]" + name + "=([^&#]*)").exec(path)
        return m ? decodeURIComponent(m[1].replace(/\+/g, " ")) : ""
    }

    // Opens a LinkedIn address in the page of the application that shows the
    // same thing; LinkedIn's own page is the last resort.
    function openLink(url, title) {
        var u = absolute(url)
        if (u === "") return
        var path = u.replace(/^https?:\/\/([a-z]+\.)?linkedin\.com/, "")
        var m
        if (path === u) { openWeb(u, title); return }       // another site
        // The links of LinkedIn's mails: the same pages below /comm.
        path = path.replace(/^\/comm\//, "/")
        var post = parameter(path, "highlightedUpdateUrn")
        if (post === "" && (m = /^\/feed\/update\/([^\/?#]+)/.exec(path))) post = decodeURIComponent(m[1])
        if (post === "" && (m = /^\/video\/event\/([^\/?#]+)/.exec(path))) post = decodeURIComponent(m[1])
        if (post.indexOf("urn:li:") === 0) {
            pageStack.push(Qt.resolvedUrl("pages/PostPage.qml"), { urn: post, address: u })
        } else if ((m = /^\/in\/([^\/?#]+)\/?(\?.*)?$/.exec(path))) {
            pageStack.push(Qt.resolvedUrl("pages/ProfilePage.qml"), { identity: decodeURIComponent(m[1]) })
        } else if ((m = /^\/jobs\/view\/(\d+)/.exec(path)) || (m = /[?&]currentJobId=(\d+)/.exec(path))) {
            pageStack.push(Qt.resolvedUrl("pages/JobPage.qml"), { jobId: m[1] })
        } else if (/^\/jobs\/(search|search-results|collections)?\/?(\?|$)/.test(path) || /^\/jobs\/?$/.test(path)) {
            var keywords = parameter(path, "keywords")
            if (keywords) openSection("jobs", { keywords: keywords })
            else openSection("jobs")
        } else if ((m = /^\/(company|showcase|school)\/([^\/?#]+)\/?(posts\/?|about\/?)?(\?.*)?$/.exec(path))) {
            pageStack.push(Qt.resolvedUrl("pages/CompanyPage.qml"), { identity: decodeURIComponent(m[2]) })
        } else if (/^\/me\/search-appearances/.test(path)) {
            pageStack.push(Qt.resolvedUrl("pages/SearchAppearancesPage.qml"))
        } else if (/^\/(analytics|me)\/profile-views/.test(path)) {
            openSection("views")
        } else if (/^\/games\/?(\?|$)/.test(path)) {
            openSection("games")
        } else if (/^\/mynetwork\//.test(path)) {
            openSection("network")
        } else if (/^\/messaging\//.test(path)) {
            openSection("messages")
        } else {
            // LinkedIn's pages for phones have no "posts" tab address for a
            // company, a showcase or a school, which the feed links to:
            // their main page is opened instead.
            openWeb(u.replace(/(\/(company|showcase|school)\/[^\/?#]+)\/posts\/?($|[?#])/, "$1/$3"), title)
        }
    }

    function openProfileOrWeb(url) {
        if (url) openLink(url)
    }

    // "il y a 3 h" style timestamp from milliseconds since the epoch.
    function ago(ms) {
        if (!ms) return ""
        var s = Math.max(0, (Date.now() - ms) / 1000)
        if (s < 60) return qsTr("just now")
        if (s < 3600) return qsTr("%1 min").arg(Math.floor(s / 60))
        if (s < 86400) return qsTr("%1 h").arg(Math.floor(s / 3600))
        if (s < 7 * 86400) return qsTr("%1 d").arg(Math.floor(s / 86400))
        return Qt.formatDate(new Date(ms), "d MMM yyyy")
    }

    function clock(ms) {
        var d = new Date(ms), now = new Date()
        if (d.toDateString() === now.toDateString()) return Qt.formatTime(d, "HH:mm")
        return Qt.formatDateTime(d, "d MMM HH:mm")
    }

    // Tapping a notification brings the application to the front.
    DBusAdaptor {
        service: "fr.solodki.harbour-fishedin"
        iface: "fr.solodki.fishedin"
        path: "/"
        function activate() { app.activate() }
        // A link to LinkedIn tapped in another application.
        function openUrl(urls) {
            var url = String(urls instanceof Array || (urls && urls.length !== undefined && typeof urls !== "string")
                             ? (urls[0] || "") : (urls || ""))
            app.activate()
            if (url === "") return
            app.pendingLink = url
            app.openPending()
        }
    }

    // FishedIn in the sharing menu of Sailfish OS (the "message" method of
    // the launcher file): what was shared goes to contacts in a private
    // message. A resource is a file (its path or file:// address) or a
    // piece of data: a link or a text.
    DBusAdaptor {
        service: "fr.solodki.harbour-fishedin"
        iface: "org.sailfishos.share"
        path: "/share/message"
        function share(configuration) {
            var files = [], texts = []
            var resources = (configuration && configuration.resources) || []
            for (var i = 0; i < resources.length; i++) {
                var r = resources[i]
                if (typeof r === "string") {
                    if (/^https?:/.test(r)) texts.push(r)
                    else files.push(decodeURIComponent(r.replace(/^file:\/\//, "")))
                } else if (r) {
                    var words = [r.linkTitle || r.name || "", r.status || r.data || r.url || ""]
                    for (var j = 0; j < words.length; j++)
                        if (words[j] && texts.indexOf(String(words[j])) < 0) texts.push(String(words[j]))
                }
            }
            app.shared = { files: files, text: texts.join("\n") }
            app.activate()
            app.openShared()
        }
    }

    // What the sharing menu handed over, until the user is logged in and
    // the contacts can be chosen.
    property var shared: null
    // A link another application handed over, until the user is logged in.
    property string pendingLink
    function openPending() {
        if (pendingLink === "" || !me) return
        var url = pendingLink
        pendingLink = ""
        // A short link says nothing of where it leads: LinkedIn is asked.
        if (/^https?:\/\/lnkd\.in\//.test(url))
            request("resolve", [url], function(target) { openLink(target) }, function(e) { openWeb(url) })
        else openLink(url)
    }
    function openShared() {
        if (!shared || !me) return
        var content = shared
        shared = null
        pageStack.push(Qt.resolvedUrl("pages/SendPostPage.qml"),
                       { files: content.files, sharedText: content.text })
    }

    Notice { id: notice; duration: Notice.Short }

    Notification {
        id: banner
        appName: "FishedIn"
        appIcon: "/usr/share/icons/hicolor/172x172/apps/harbour-fishedin.png"
        category: "x-nemo.messaging.im"
        remoteActions: [{
            name: "default", service: "fr.solodki.harbour-fishedin", path: "/",
            iface: "fr.solodki.fishedin", method: "activate"
        }]
    }

    Python {
        id: py

        Component.onCompleted: {
            addImportPath(Qt.resolvedUrl("../python"))
            setHandler("result", function(id, ok, data) {
                var cb = app._callbacks[id]
                delete app._callbacks[id]
                if (!cb) return
                // The page or tab that asked may be gone by now (the bottom
                // bar was rearranged, say): its answer is then dropped.
                try {
                    if (ok) { if (cb[0]) cb[0](data) }
                    else if (cb[1]) cb[1](data)
                    else console.log("request failed: " + JSON.stringify(data))
                } catch (e) {
                    console.log("answer dropped: " + e)
                }
            })
            setHandler("event", function(kind, data) {
                if (kind === "connected") app.online = true
                else if (kind === "disconnected") app.online = false
                else if (kind === "logged-out") {
                    app.online = false
                    if (app.me) { app.me = null; app.showLogin(false) }
                } else if (kind === "message") {
                    app.messageReceived(data)
                    var visible = Qt.application.state === Qt.ApplicationActive
                            && app.openConversation === data.conversationUrn
                    // A message LinkedIn sends again is announced once.
                    if (!data.mine && !visible && !data.repeat) {
                        app.unreadMessages += 1
                        banner.summary = data.senderName
                        banner.body = data.text || qsTr("Attachment")
                        banner.previewSummary = banner.summary
                        banner.previewBody = banner.body
                        banner.publish()
                    }
                } else if (kind === "badge") {
                    badgeTimer.restart()
                } else if (kind === "conversation") {
                    app.conversationChanged(data)
                }
            })
            importModule("backend", function() {
                var engine = py.call_sync("backend.engine", [
                    Qt.resolvedUrl("pages").toString().replace(/^file:\/\//, ""),
                    [StandardPaths.cache + "/.mozilla", StandardPaths.data + "/.mozilla"]])
                app.engineAvailable = engine.available
                app.newEngine = engine["new"]
                // The Python side answers in the phone's language too.
                py.call("backend.configure", [Qt.locale().name, {
                    present: qsTr("present"),
                    degree1: qsTr("1st"), degree2: qsTr("2nd"), degree3: qsTr("3rd"),
                    common1: qsTr("%1 connection in common"), commonN: qsTr("%1 connections in common"),
                    session: qsTr("Session expired"), http: qsTr("LinkedIn answered %1"),
                    offline: qsTr("No connection"), internal: qsTr("Internal error")
                }])
                app.request("start", [], function(me) {
                    app.started = true
                    if (me) {
                        // The bar first: the main page builds its tabs once.
                        app.request("settings", [], function(saved) {
                            var keys = app.cleanBar(saved.bar)
                            if (keys.length > 0) app.bar = keys
                            app.me = me
                        }, function() { app.me = me })
                    } else {
                        app.showLogin(false)
                    }
                }, function(error) {
                    app.started = true
                    if (error.auth) app.showLogin(false)
                    else startError.show(error.message)
                })
            })
        }
        onError: console.log("python: " + traceback)
    }

    Notice { id: startError; duration: Notice.Long }

    initialPage: Component { MainPage {} }
    cover: Qt.resolvedUrl("cover/CoverPage.qml")
    allowedOrientations: defaultAllowedOrientations
}
