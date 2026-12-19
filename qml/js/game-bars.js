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
    ".pr-game-web__back-button, " +
    "[role='toolbar'] button[aria-label='Retour'], " +
    "[role='toolbar'] button[aria-label='Back'], " +
    "[role='toolbar'] a[href='https://www.linkedin.com/'] " +
    "{ display: none !important; } " +
    // The room the page keeps at the top for the navigation bar hidden above.
    ".authentication-outlet { padding-top: 0 !important; } " +
    // One-letter fields (see FISHEDIN_CELLS): no input method, hence no
    // system keyboard rising when they take the focus.
    "input[data-crossclimb-guess-input-idx] { ime-mode: disabled !important; }";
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

// Games typed one letter per field (Crossclimb): the focus moves to the next
// field at each letter, the system keyboard closes and opens again each
// time, and the page is laid out again around it. These fields ask for no
// system keyboard; the application shows fixed rows of letters for as long
// as the game shows such fields, and sends each key here, to be typed as a
// real key press.
const FISHEDIN_CELLS = "input[data-crossclimb-guess-input-idx]";

function fishedinIsCell(node) {
    try {
        return !!(node && node.matches && node.matches(FISHEDIN_CELLS));
    } catch (e) {
        return false;
    }
}

function fishedinKey(key) {
    try {
        let doc = content.document;
        if (!fishedinIsCell(doc.activeElement)) {
            let cell = fishedinLastCell && fishedinLastCell.isConnected && !fishedinLastCell.disabled
                ? fishedinLastCell : doc.querySelector(FISHEDIN_CELLS + ":not([disabled])");
            if (cell) cell.focus();
        }
        let tip = Cc["@mozilla.org/text-input-processor;1"].createInstance(Ci.nsITextInputProcessor);
        if (!tip.beginInputTransactionForTests(content)) return;
        let init = key === "Backspace"
            ? { key: "Backspace", code: "Backspace", keyCode: 8 }
            : { key: key, code: "Key" + key.toUpperCase(), keyCode: key.toUpperCase().charCodeAt(0) };
        let event = new content.KeyboardEvent("", init);
        tip.keydown(event);
        tip.keyup(event);
    } catch (e) {
        sendAsyncMessage("fishedin:keys", { error: String(e) });
    }
}

// The letters stay for as long as the page shows such fields, whether one
// has the focus or not: told to the application when that changes, checked
// at regular intervals (the game builds and removes its grid by itself).
// The last field that had the focus is remembered: a key pressed while the
// focus is elsewhere goes back to it.
let fishedinCellsShown = false;
let fishedinLastCell = null;
function fishedinTellCells() {
    try {
        let doc = content.document;
        if (fishedinIsCell(doc.activeElement)) fishedinLastCell = doc.activeElement;
        let cells = doc.querySelectorAll(FISHEDIN_CELLS), on = false;
        for (let i = 0; i < cells.length && !on; i++) on = cells[i].getClientRects().length > 0;
        if (on === fishedinCellsShown) return;
        fishedinCellsShown = on;
        sendAsyncMessage("fishedin:keys", { on: on });
    } catch (e) {
    }
}
addEventListener("focus", fishedinTellCells, true);
addEventListener("DOMContentLoaded", function(event) {
    let win = event.target.defaultView;
    if (win && win.top === win) win.setInterval(fishedinTellCells, 400);
}, true);
addMessageListener("fishedin:key", function(message) {
    fishedinKey(String((message.data || message.json || {}).key || ""));
});

// LinkedIn's navigation bar has no stable name in the newer pages: it is the
// header that holds the navigation (links to the feed, a <nav>). Only that
// one is marked and hidden: a game may use header elements of its own, for
// the words to find for instance.
function fishedinMark(doc) {
    try {
        let cells = doc.querySelectorAll(FISHEDIN_CELLS + ":not([inputmode='none'])");
        for (let i = 0; i < cells.length; i++) cells[i].setAttribute("inputmode", "none");
    } catch (e) {
    }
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
