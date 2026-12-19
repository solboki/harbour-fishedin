# FishedIn - a native LinkedIn client for Sailfish OS.
# Copyright (C) 2026 Boris Solodki - AGPL-3.0-or-later, see LICENSE.
"""Bridge between the QML interface and the LinkedIn client (PyOtherSide).

Every call from QML goes through `request`, runs in its own thread and
answers with a 'result' event, so that a slow call never holds up the
others. The realtime stream runs in a thread of its own and sends 'event'.
"""

import json
import os
import shutil
import threading
import traceback

import pyotherside

import linkedin
from linkedin import ApiError, AuthError, Client

client = None
_realtime_stop = None


def _answer(request_id, ok, data):
    pyotherside.send("result", request_id, ok, data)


def _run(request_id, method, args):
    global client
    try:
        if method in ("start", "login", "logout"):
            data = globals()["_" + method](*args)
        elif client is None:
            raise AuthError(401, "not logged in")
        else:
            data = getattr(client, method)(*args)
        _answer(request_id, True, data)
    except AuthError as e:
        _stop_realtime()
        client = None
        Client.forget()
        pyotherside.send("event", "logged-out", str(e))
        _answer(request_id, False, {"auth": True, "message": linkedin.TEXTS["session"]})
    except ApiError as e:
        _answer(request_id, False, {"auth": False, "message": linkedin.TEXTS["http"].replace("%1", str(e.status)),
                                    "detail": str(e)})
    except OSError as e:
        _answer(request_id, False, {"auth": False, "message": linkedin.TEXTS["offline"], "detail": str(e)})
    except Exception as e:  # a parsing surprise must not kill the interface
        traceback.print_exc()
        _answer(request_id, False, {"auth": False, "message": linkedin.TEXTS["internal"], "detail": repr(e)})


def configure(language, texts):
    """Called once by the interface, before anything else: the language of
    the phone (a locale name such as fr_FR) and the translated words."""
    if language and language != "C":
        linkedin.LANGUAGE = language
    linkedin.TEXTS.update({k: v for k, v in (texts or {}).items() if v})


def _read_state():
    try:
        with open(os.path.join(linkedin.DATA_DIR, "state.json")) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def _write_state(state):
    os.makedirs(linkedin.DATA_DIR, mode=0o700, exist_ok=True)
    with open(os.path.join(linkedin.DATA_DIR, "state.json"), "w") as f:
        json.dump(state, f)


def engine(pages_dir, profile_dirs):
    """Which web engine this run uses. Called once, before any web page
    exists. Returns {"available": the newer one is installed, "new": it is
    the one to use}.

    Looked up on disk: importing the newer engine's QML module to see if it
    is there would load it, and the two engines cannot share a process.

    The newer engine upgrades the web profile and the standard one cannot
    read it afterwards: going back starts from an empty profile, and from
    the login page, since the session lives in that profile."""
    state = _read_state()
    available = os.path.exists(os.path.join(pages_dir, "WebPage153.qml")) and any(
        os.path.exists(os.path.join(lib, "qt5/qml/SailfishNext153/WebView/qmldir"))
        for lib in ("/usr/lib64", "/usr/lib"))
    wanted = available and state.get("engine", "new") != "standard"
    if not wanted and state.get("profileEngine") == "new":
        for path in profile_dirs:
            shutil.rmtree(path, ignore_errors=True)
        Client.forget()
    _engine_prefs(profile_dirs[0], wanted)
    now = "new" if wanted else "standard"
    if state.get("profileEngine") != now:
        state["profileEngine"] = now
        _write_state(state)
    return {"available": available, "new": wanted}


ENGINE_PREFS = (
    # The newer engine blinks, and sometimes shows nothing until the next
    # touch, when it composites through the system's surfaces: it is told
    # to composite by itself, as WebNest does. Read when the engine starts,
    # hence a file in the profile.
    'user_pref("gfx.webrender.compositor", false);\n'
    'user_pref("gfx.webrender.compositor.force-enabled", false);\n'
    'user_pref("layers.acceleration.disabled", false);\n')


def _engine_prefs(profile, new):
    path = os.path.join(profile, "user.js")
    try:
        if new:
            os.makedirs(profile, mode=0o700, exist_ok=True)
            with open(path, "w") as f:
                f.write(ENGINE_PREFS)
        elif os.path.exists(path):
            os.remove(path)
    except OSError:
        pass


def background_choice():
    """Notifications while the application is closed: the background service
    reads this from the state file (service/src/main.rs, enabled())."""
    return _read_state().get("background", True) is not False


def set_background(on):
    state = _read_state()
    state["background"] = bool(on)
    _write_state(state)
    return True


def engine_choice():
    return _read_state().get("engine", "new") != "standard"


def set_engine(new):
    state = _read_state()
    state["engine"] = "new" if new else "standard"
    _write_state(state)
    return True


def request(request_id, method, args):
    threading.Thread(target=_run, args=(request_id, method, list(args or [])), daemon=True).start()


# ------------------------------------------------------------- lifecycle

def _start():
    """Loads the saved session. Returns the user's profile, or None."""
    global client
    client = Client.load()
    if client is None:
        return None
    if not client.me.get("id"):
        client.fetch_me()
    _start_realtime()
    return client.me


def _login(profile_dirs, user_agent):
    """Called while the login page is open: succeeds once the cookies exist."""
    global client
    cookies = linkedin.read_webview_cookies(profile_dirs)
    if not cookies:
        return None
    candidate = Client(cookies, user_agent)
    candidate.fetch_me()
    client = candidate
    _start_realtime()
    return client.me


def _logout():
    global client
    _stop_realtime()
    client = None
    Client.forget()
    return True


# -------------------------------------------------------------- realtime

def _on_event(kind, data):
    pyotherside.send("event", kind, data)


def _realtime_loop(current, stop):
    global client
    try:
        current.realtime(_on_event, stop)
    except AuthError as e:
        if client is current:
            client = None
            Client.forget()
            pyotherside.send("event", "logged-out", str(e))
    except Exception:
        traceback.print_exc()


def _start_realtime():
    global _realtime_stop
    _stop_realtime()
    _realtime_stop = threading.Event()
    threading.Thread(target=_realtime_loop, args=(client, _realtime_stop), daemon=True).start()


def _stop_realtime():
    global _realtime_stop
    if _realtime_stop is not None:
        _realtime_stop.set()
        _realtime_stop = None
