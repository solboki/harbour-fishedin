# FishedIn - a native LinkedIn client for Sailfish OS.
# Copyright (C) 2026 Boris Solodki - AGPL-3.0-or-later, see LICENSE.
"""Bridge between the QML interface and the LinkedIn client (PyOtherSide).

Every call from QML goes through `request`, runs in its own thread and
answers with a 'result' event, so that a slow call never holds up the
others. The realtime stream runs in a thread of its own and sends 'event'.
"""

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
