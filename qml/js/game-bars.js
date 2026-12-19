// Frame script of the web view when it shows a game: hides LinkedIn's
// navigation bar, the bar of the results page and the ways out of the bar
// of the game, so that nothing leads out of the game.
//
// The rules are loaded as a user style sheet of each document, which the
// page's security policy does not forbid (it blocks injected scripts).

const FISHEDIN_RULES =
    "[data-fishedin-bar], #global-nav, .global-nav, #msg-overlay, " +
    ".pr-game-results__toolbar, .pr-game-results-toolbar, " +
    ".pr-game-web__toolbar-linkedin-icon, " +
    "[role='toolbar'] button[aria-label='Retour'], " +
    "[role='toolbar'] button[aria-label='Back'], " +
    "[role='toolbar'] a[href='https://www.linkedin.com/'] " +
    "{ display: none !important; }";
const FISHEDIN_SHEET = "data:text/css;charset=utf-8," + encodeURIComponent(FISHEDIN_RULES);

function fishedinStyle(win) {
    try {
        if (!win || win.top !== win) return;
        let utils = win.windowUtils;
        utils.loadSheetUsingURIString(FISHEDIN_SHEET, utils.USER_SHEET);
    } catch (e) {
        // Already loaded in this document, or no document yet.
    }
}

// LinkedIn's navigation bar has no stable name in the newer pages: it is the
// header that holds the navigation (links to the feed, a <nav>). Only that
// one is marked and hidden: a game may use header elements of its own, for
// the words to find for instance.
function fishedinMark(doc) {
    try {
        let headers = doc.querySelectorAll("header:not([data-fishedin-bar])");
        for (let i = 0; i < headers.length; i++) {
            let h = headers[i];
            if (h.closest("[role='dialog'], [class*='modal']")) continue;
            if (h.querySelector("nav, a[href*='/feed/'], a[href*='/mynetwork/'], a[href*='/notifications/']"))
                h.setAttribute("data-fishedin-bar", "");
        }
    } catch (e) {
    }
}

function fishedinWatch(win) {
    try {
        if (!win || win.top !== win) return;
        let doc = win.document;
        fishedinMark(doc);
        let observer = new win.MutationObserver(function() { fishedinMark(doc); });
        observer.observe(doc.documentElement, { childList: true, subtree: true });
    } catch (e) {
    }
}

// What the page looks like once styled: read by the application's tests.
function fishedinReport() {
    try {
        let doc = content.document;
        let shown = function(query) {
            let found = doc.querySelectorAll(query), out = [];
            for (let i = 0; i < found.length && i < 3; i++)
                out.push(content.getComputedStyle(found[i]).display);
            return query + "=" + found.length + ":" + out.join("/");
        };
        sendAsyncMessage("fishedin:bars", {
            path: content.location.pathname,
            state: [shown("header"), shown("[data-fishedin-bar]"), shown("#global-nav"), shown(".pr-game-results__toolbar"),
                    shown("[role='toolbar']"), shown("[role='toolbar'] button[aria-label='Retour']")].join("  "),
            text: doc.body ? doc.body.innerText.length : 0
        });
    } catch (e) {
        sendAsyncMessage("fishedin:bars", { error: String(e) });
    }
}

addEventListener("DOMWindowCreated", function(event) {
    fishedinStyle(event.target.defaultView);
}, true);
addEventListener("DOMContentLoaded", function(event) {
    fishedinWatch(event.target.defaultView);
}, true);
addMessageListener("fishedin:report", fishedinReport);
fishedinStyle(content);
fishedinWatch(content);
