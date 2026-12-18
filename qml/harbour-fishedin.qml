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

    readonly property string version: "0.1.0"    // keep equal to rpm/harbour-fishedin.spec
    // Identity sent by the embedded LinkedIn pages (the one Sailfish Browser
    // uses for linkedin.com): LinkedIn then serves its mobile layout.
    readonly property string mobileUserAgent: "Mozilla/5.0 (Android 8.1.0; U; Mobile; rv:115.0) Gecko/115.0 Firefox/115.0"

    signal homeRequested()
    signal tabRequested(int index)

    // Back to the main page, on the news feed.
    function goHome() {
        pageStack.pop(null)
        homeRequested()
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
    property var gamesPlayed: []       // paths of the games opened today
    readonly property var games: [
        { name: "Zip", hint: "Relier les points dans l'ordre", path: "zip" },
        { name: "Tango", hint: "Équilibrer soleils et lunes", path: "tango" },
        { name: "Queens", hint: "Une reine par ligne, colonne et région", path: "queens" },
        { name: "Mini Sudoku", hint: "Un sudoku de six cases", path: "mini-sudoku" },
        { name: "Pinpoint", hint: "Trouver la catégorie commune", path: "pinpoint" },
        { name: "Crossclimb", hint: "Une échelle de mots", path: "crossclimb" }
    ]
    property string openConversation: ""   // URN of the conversation on screen

    property var _callbacks: ({})
    property int _nextId: 1

    signal messageReceived(var message)
    signal conversationChanged(var conversation)

    // Calls a method of the Python client; onError is optional.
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
            gamesPlayed = b.gamesPlayed
            if (b.messages >= 0) unreadMessages = b.messages
        }, function(e) {})
    }

    onMeChanged: if (me) refreshBadges(true)

    Timer {
        interval: 10 * 60 * 1000
        repeat: true
        running: app.me !== null
        onTriggered: app.refreshBadges(false)
    }
    // LinkedIn signals a change of its counters: ask again, once.
    Timer { id: badgeTimer; interval: 5000; onTriggered: app.refreshBadges(false) }

    function showLogin(logout) {
        pageStack.push(Qt.resolvedUrl("pages/LoginPage.qml"), { logout: !!logout })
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
        pageStack.push(Qt.resolvedUrl("pages/WebPage.qml"), { address: absolute(url), title: title || "" })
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
            pageStack.push(Qt.resolvedUrl("pages/JobsPage.qml"), { keywords: parameter(path, "keywords") })
        } else if (/^\/(analytics|me)\/profile-views/.test(path)) {
            pageStack.push(Qt.resolvedUrl("pages/ProfileViewsPage.qml"))
        } else if (/^\/games\/?(\?|$)/.test(path)) {
            showTab(4)
        } else if (/^\/mynetwork\//.test(path)) {
            showTab(1)
        } else if (/^\/messaging\//.test(path)) {
            showTab(2)
        } else {
            openWeb(u, title)
        }
    }

    function showTab(index) {
        pageStack.pop(null)
        tabRequested(index)
    }

    function openProfileOrWeb(url) {
        if (url) openLink(url)
    }

    // "il y a 3 h" style timestamp from milliseconds since the epoch.
    function ago(ms) {
        if (!ms) return ""
        var s = Math.max(0, (Date.now() - ms) / 1000)
        if (s < 60) return "à l'instant"
        if (s < 3600) return Math.floor(s / 60) + " min"
        if (s < 86400) return Math.floor(s / 3600) + " h"
        if (s < 7 * 86400) return Math.floor(s / 86400) + " j"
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
    }

    Notification {
        id: banner
        appName: "FishedIn"
        appIcon: "icon-lock-chat"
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
                if (ok) { if (cb[0]) cb[0](data) }
                else if (cb[1]) cb[1](data)
                else console.log("request failed: " + JSON.stringify(data))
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
                    if (!data.mine && !visible) {
                        app.unreadMessages += 1
                        banner.summary = data.senderName
                        banner.body = data.text || "Pièce jointe"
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
                app.request("start", [], function(me) {
                    app.started = true
                    if (me) app.me = me
                    else app.showLogin(false)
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
