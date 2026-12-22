# FishedIn - a native LinkedIn client for Sailfish OS.
# Copyright (C) 2026 Boris Solodki
#
# This program is free software: you can redistribute it and/or modify it
# under the terms of the GNU Affero General Public License as published by
# the Free Software Foundation, either version 3 of the License, or (at your
# option) any later version. See the LICENSE file.
#
# The messaging and realtime calls follow the protocol documented by the
# mautrix-linkedin bridge (pkg/linkedingo, AGPL-3.0, Sumner Evans).
"""Client for the private web API of LinkedIn ("Voyager").

Standard library only: the phone has no pip. The session is the set of
cookies of a browser login; LinkedIn ties them to the User-Agent that made
the login, so the same one is sent here.
"""

import http.client
import html
import hashlib
import html
import json
import mimetypes
import re
import os
import random
import shutil
import sqlite3
import ssl
import string
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid

BASE = "https://www.linkedin.com"
API = BASE + "/voyager/api"
MESSAGING_GRAPHQL = API + "/voyagerMessagingGraphQL/graphql"
GRAPHQL = API + "/graphql"

USER_AGENT = "Mozilla/5.0 (X11; Linux x86_64; rv:115.0) Gecko/20100101 Firefox/115.0"
SERVICE_VERSION = "1.13.40953"

ACCEPT_NORMALIZED = "application/vnd.linkedin.normalized+json+2.1"
ACCEPT_GRAPHQL = "application/graphql"
ACCEPT_JSON = "application/json"
TEXT_PLAIN = "text/plain;charset=UTF-8"

Q_CONVERSATIONS = "messengerConversations.9501074288a12f3ae9e3c7ea243bccbf"
Q_CONVERSATIONS_BY_RECIPIENTS = "messengerConversations.63990ee9d2202d495e1dbbbbbc7b330c"
Q_MESSAGES_BY_ANCHOR = "messengerMessages.d8ea76885a52fd5dc5c317078ab7c977"
Q_TYPEAHEAD = "voyagerMessagingDashMessagingTypeahead.7f566173ac0c94b510b3dc2b2a6763d4"

DATA_DIR = os.path.expanduser("~/.local/share/fr.solodki/harbour-fishedin")
CACHE_DIR = os.path.expanduser("~/.cache/fr.solodki/harbour-fishedin")
SESSION_FILE = os.path.join(DATA_DIR, "session.json")
HERE = os.path.dirname(os.path.abspath(__file__))


# The language LinkedIn is asked to answer in, and the few words this module
# puts into what it returns: both are set by the interface (see
# backend.configure), which holds the translations.
LANGUAGE = "en_US"
TEXTS = {
    "present": "present",
    "degree1": "1st", "degree2": "2nd", "degree3": "3rd",
    "common1": "%1 connection in common", "commonN": "%1 connections in common",
    "session": "Session expired", "http": "LinkedIn answered %1",
    "offline": "No connection", "internal": "Internal error",
}


class ApiError(Exception):
    def __init__(self, status, message=""):
        super().__init__("HTTP %s %s" % (status, message))
        self.status = status


class AuthError(ApiError):
    """The session is no longer accepted: the user has to log in again."""


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    # A redirect is never an answer of the API: it means "go and log in".
    def redirect_request(self, *args, **kwargs):
        return None


def quote(value):
    return urllib.parse.quote(str(value), safe="")


def urn_id(urn):
    """Last part of a URN: 'urn:li:fsd_profile:ABC' -> 'ABC'."""
    urn = urn or ""
    if urn.endswith(")"):
        return urn[urn.index("("):]
    return urn.rsplit(":", 1)[-1]


# ---------------------------------------------------------------- cookies

def read_webview_cookies(profile_dirs):
    """Reads the linkedin.com cookies of the embedded browser profile.

    li_at is HttpOnly, so the page itself cannot hand it over: it is read
    from the cookie database of the web view. The database may be locked
    by the engine; a copy is read in that case.
    """
    for directory in profile_dirs:
        path = os.path.join(directory, "cookies.sqlite")
        if not os.path.isfile(path):
            continue
        for attempt in ("direct", "copy"):
            tmp = None
            try:
                if attempt == "direct":
                    uri = "file:%s?mode=ro" % urllib.parse.quote(path)
                else:
                    tmp = tempfile.mkdtemp(prefix="harbour-fishedin-")
                    for suffix in ("", "-wal", "-shm"):
                        if os.path.exists(path + suffix):
                            shutil.copy(path + suffix, os.path.join(tmp, "c.sqlite" + suffix))
                    uri = "file:%s" % urllib.parse.quote(os.path.join(tmp, "c.sqlite"))
                db = sqlite3.connect(uri, uri=True, timeout=2)
                try:
                    rows = db.execute(
                        "SELECT name, value FROM moz_cookies WHERE host LIKE '%linkedin.com'"
                    ).fetchall()
                finally:
                    db.close()
                cookies = dict(rows)
                if cookies.get("li_at"):
                    # JSESSIONID is a session cookie, never written to the
                    # database. It is only the CSRF token: LinkedIn checks
                    # that the header equals the cookie, so a fresh one does.
                    if not cookies.get("JSESSIONID"):
                        cookies["JSESSIONID"] = '"ajax:%019d"' % random.randrange(10 ** 19)
                    return cookies
                break
            except sqlite3.Error:
                continue
            finally:
                if tmp:
                    shutil.rmtree(tmp, ignore_errors=True)
    return None


# ------------------------------------------------------- response helpers

def artifact_url(image, want=200):
    """URL of a com.linkedin.common.VectorImage, at about `want` pixels wide."""
    if not isinstance(image, dict):
        return ""
    if "com.linkedin.common.VectorImage" in image:
        image = image["com.linkedin.common.VectorImage"]
    if image.get("vectorImage"):
        image = image["vectorImage"]
    artifacts = image.get("artifacts") or []
    root = image.get("rootUrl") or ""
    if not artifacts:
        # A picture sent in a message has one size only: its root address.
        return image.get("url") or root
    best = None
    for a in sorted(artifacts, key=lambda a: a.get("width") or 0):
        best = a
        if (a.get("width") or 0) >= want:
            break
    return root + (best.get("fileIdentifyingUrlPathSegment") or "")


def text_of(value):
    """Text of a string, an AttributedText or a TextViewModel."""
    if isinstance(value, str):
        return value
    if isinstance(value, dict):
        return value.get("text") if isinstance(value.get("text"), str) else text_of(value.get("text"))
    return ""


class Included:
    """Index of the `included` entities of a normalized response.

    Normalized responses replace nested objects by "*field": "urn" pairs;
    `get` and `walk` follow them.
    """

    def __init__(self, response):
        self.items = (response or {}).get("included") or []
        self.by_urn = {}
        for item in self.items:
            if isinstance(item, dict) and item.get("entityUrn"):
                self.by_urn[item["entityUrn"]] = item

    def get(self, obj, field):
        if not isinstance(obj, dict):
            return None
        if obj.get(field) is not None:
            return obj[field]
        ref = obj.get("*" + field)
        if isinstance(ref, str):
            return self.by_urn.get(ref)
        if isinstance(ref, list):
            return [self.by_urn.get(r) for r in ref if r in self.by_urn]
        return None

    def path(self, obj, *fields):
        for field in fields:
            if isinstance(obj, list):
                obj = obj[0] if obj else None
            obj = self.get(obj, field)
            if obj is None:
                return None
        return obj

    def find_image(self, obj, want=200, depth=7):
        """First image found below obj, following references."""
        if depth < 0 or obj is None:
            return ""
        if isinstance(obj, list):
            for item in obj:
                url = self.find_image(item, want, depth - 1)
                if url:
                    return url
            return ""
        if not isinstance(obj, dict):
            return ""
        if obj.get("rootUrl") and obj.get("artifacts"):
            return artifact_url(obj, want)
        # A member comes with two pictures, the cover first: the portrait
        # is the one wanted. And the picture as displayed, which is public,
        # rather than the original, which only its owner is served.
        def late(pair):
            name = pair[0].lstrip("*").lower()
            return name.startswith("background") or name.startswith("original")
        for key, value in sorted(obj.items(), key=late):
            if key.startswith("*") and isinstance(value, str):
                value = self.by_urn.get(value)
            if isinstance(value, (dict, list)):
                url = self.find_image(value, want, depth - 1)
                if url:
                    return url
        return ""


# ----------------------------------------------------------------- client

class Client:
    def __init__(self, cookies=None, user_agent=USER_AGENT, me=None):
        self.cookies = dict(cookies or {})
        self.user_agent = user_agent or USER_AGENT
        self.me = me or {}
        self.debug = bool(os.environ.get("FISHEDIN_DEBUG"))
        self.realtime_session = str(uuid.uuid4())
        self._arrived = {}   # messages the event stream already brought
        self.page_instance = "urn:li:page:d_flagship3_feed;" + _random_token(22) + "=="
        self.track = json.dumps({
            "clientVersion": SERVICE_VERSION, "mpVersion": SERVICE_VERSION,
            "osName": "web", "timezoneOffset": round(-time.timezone / 3600),
            "timezone": "Europe/Paris", "deviceFormFactor": "DESKTOP",
            "mpName": "voyager-web", "displayDensity": 2,
            "displayWidth": 2880, "displayHeight": 1800,
        }, separators=(",", ":"))
        self._lock = threading.Lock()
        self._last_request = 0.0
        self._opener = urllib.request.build_opener(_NoRedirect)

    # -- session ----------------------------------------------------------

    @classmethod
    def load(cls):
        try:
            with open(SESSION_FILE) as f:
                data = json.load(f)
        except (OSError, ValueError):
            return None
        if not data.get("cookies", {}).get("li_at"):
            return None
        return cls(data["cookies"], data.get("user_agent"), data.get("me"))

    def save(self):
        os.makedirs(DATA_DIR, mode=0o700, exist_ok=True)
        tmp = SESSION_FILE + ".tmp"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as f:
            json.dump({"cookies": self.cookies, "user_agent": self.user_agent, "me": self.me}, f)
        os.replace(tmp, SESSION_FILE)

    @staticmethod
    def forget():
        try:
            os.remove(SESSION_FILE)
        except OSError:
            pass

    @property
    def csrf(self):
        return self.cookies.get("JSESSIONID", "").strip('"')

    @property
    def profile_urn(self):
        return "urn:li:fsd_profile:" + self.me.get("id", "")

    # -- transport --------------------------------------------------------

    def headers(self, accept=ACCEPT_NORMALIZED, content_type=None, extra=None):
        headers = {
            "User-Agent": self.user_agent,
            "Accept": accept,
            "Accept-Language": "%s,%s;q=0.9,en;q=0.8" % (LANGUAGE.replace("_", "-"), LANGUAGE[:2]),
            "Cookie": "; ".join("%s=%s" % kv for kv in self.cookies.items()),
            "csrf-token": self.csrf,
            "x-li-lang": LANGUAGE,
            "x-li-track": self.track,
            "x-li-page-instance": self.page_instance,
            "x-restli-protocol-version": "2.0.0",
            "Referer": BASE + "/feed/",
        }
        if content_type:
            headers["Content-Type"] = content_type
            headers["Origin"] = BASE
        headers.update(extra or {})
        return headers

    def _store_cookies(self, response_headers):
        changed = False
        for header in response_headers.get_all("Set-Cookie") or []:
            pair = header.split(";", 1)[0]
            if "=" not in pair:
                continue
            name, value = pair.strip().split("=", 1)
            gone = value.strip('"') == "delete me" or "max-age=0" in header.lower()
            if gone:
                if name == "li_at":
                    raise AuthError(401, "session closed by LinkedIn")
                changed |= self.cookies.pop(name, None) is not None
            elif self.cookies.get(name) != value:
                self.cookies[name] = value
                changed = True
        if changed:
            self.save()

    def request(self, method, url, body=None, accept=ACCEPT_NORMALIZED,
                content_type=None, extra=None, timeout=30, name=None, as_bytes=False):
        """One API call. Returns the decoded JSON (None for an empty body),
        or the bytes of the answer when as_bytes."""
        if isinstance(body, (dict, list)):
            body = json.dumps(body, separators=(",", ":")).encode()
            content_type = content_type or "application/json; charset=UTF-8"
        with self._lock:
            # Requests are spaced out: a burst looks like a robot.
            wait = self._last_request + 0.35 - time.monotonic()
            if wait > 0:
                time.sleep(wait)
            self._last_request = time.monotonic()
        req = urllib.request.Request(
            url, data=body, method=method, headers=self.headers(accept, content_type, extra))
        try:
            with self._opener.open(req, timeout=timeout) as resp:
                status, raw, resp_headers = resp.status, resp.read(), resp.headers
        except urllib.error.HTTPError as e:
            status, raw, resp_headers = e.code, e.read(), e.headers
        self._store_cookies(resp_headers)
        if self.debug and name:
            os.makedirs(os.path.join(CACHE_DIR, "debug"), exist_ok=True)
            with open(os.path.join(CACHE_DIR, "debug", name + ".json"), "wb") as f:
                f.write(raw)
        if status in (301, 302, 303, 307, 401):
            raise AuthError(status, "session refused")
        if status >= 400:
            raise ApiError(status, raw[:300].decode("utf-8", "replace"))
        if as_bytes:
            return raw
        if not raw.strip():
            return None
        try:
            return json.loads(raw)
        except ValueError:
            raise ApiError(status, "unexpected answer: " + raw[:120].decode("utf-8", "replace"))

    def get(self, path, query="", **kwargs):
        url = path if path.startswith("http") else API + path
        if isinstance(query, dict):
            query = urllib.parse.urlencode(query, safe="(),:")
        return self.request("GET", url + ("?" + query if query else ""), **kwargs)

    def post(self, path, body, query="", **kwargs):
        url = path if path.startswith("http") else API + path
        return self.request("POST", url + ("?" + query if query else ""), body=body, **kwargs)

    def graphql(self, query_id, variables, messaging=False, **kwargs):
        """variables: dict of already encoded values; empty ones are left out."""
        packed = ",".join("%s:%s" % (k, v) for k, v in variables.items() if v != "")
        kwargs.setdefault("accept", ACCEPT_GRAPHQL)
        return self.get(MESSAGING_GRAPHQL if messaging else GRAPHQL,
                        "queryId=%s&variables=(%s)" % (query_id, packed), **kwargs)

    # -- identity ---------------------------------------------------------

    def fetch_me(self):
        data = self.get("/me", accept=ACCEPT_JSON, name="me") or {}
        mini = data.get("miniProfile") or {}
        self.me = {
            "id": urn_id(mini.get("dashEntityUrn") or mini.get("entityUrn")),
            "firstName": mini.get("firstName", ""),
            "lastName": mini.get("lastName", ""),
            "name": ("%s %s" % (mini.get("firstName", ""), mini.get("lastName", ""))).strip(),
            "headline": mini.get("occupation", ""),
            "publicId": mini.get("publicIdentifier", ""),
            "picture": artifact_url(mini.get("picture"), 200),
        }
        if not self.me["id"]:
            raise ApiError(200, "profile not found in /me")
        self.save()
        return self.me

    # -- messaging --------------------------------------------------------

    def _participant(self, p):
        p = p or {}
        kind = p.get("participantType") or {}
        urn = p.get("entityUrn") or ""
        out = {"urn": urn, "name": "", "picture": "", "headline": "", "profileId": "",
               "me": bool(self.me.get("id")) and urn.endswith(":" + self.me["id"])}
        if kind.get("member"):
            m = kind["member"]
            out["name"] = ("%s %s" % (text_of(m.get("firstName")), text_of(m.get("lastName")))).strip()
            out["picture"] = artifact_url(m.get("profilePicture"), 200)
            out["headline"] = text_of(m.get("headline"))
            out["profileId"] = urn_id(urn)
        else:
            other = kind.get("organization") or kind.get("custom") or kind.get("agent") or {}
            out["name"] = text_of(other.get("name"))
            out["picture"] = artifact_url(
                other.get("logo") or other.get("image") or other.get("profilePicture"), 200)
        return out

    def _message(self, m):
        m = m or {}
        sender = self._participant(m.get("sender"))
        fmt = m.get("messageBodyRenderFormat") or "DEFAULT"
        attachments = []
        for rc in m.get("renderContent") or []:
            if rc.get("vectorImage"):
                attachments.append({"type": "image", "url": artifact_url(rc["vectorImage"], 800),
                                    "name": ""})
            elif rc.get("file"):
                attachments.append({"type": "file", "url": rc["file"].get("url", ""),
                                    "name": rc["file"].get("name", "")})
            elif rc.get("externalMedia"):
                media = rc["externalMedia"]
                attachments.append({"type": "image", "name": media.get("title", ""),
                                    "url": (media.get("media") or {}).get("url", "")})
            elif rc.get("audio"):
                attachments.append({"type": "audio", "url": rc["audio"].get("url", ""), "name": ""})
            elif rc.get("video"):
                attachments.append({"type": "video", "name": "", "url": artifact_url(
                    rc["video"].get("thumbnail"), 800)})
            elif rc.get("repliedMessageContent"):
                original = rc["repliedMessageContent"].get("originalMessage") or {}
                attachments.append({"type": "reply", "url": "",
                                    "name": text_of(original.get("body"))})
            elif (rc.get("hostUrnData") or {}).get("type") == "FEED_UPDATE":
                # A publication sent in the message: opened by its urn.
                shared = re.search(r"urn:li:(?:activity|ugcPost|share):\d+",
                                   rc["hostUrnData"].get("hostUrn") or "")
                if shared:
                    attachments.append({"type": "post", "url": shared.group(0), "name": ""})
            elif rc.get("forwardedMessageContent"):
                attachments.append({"type": "reply", "url": "", "name": text_of(
                    rc["forwardedMessageContent"].get("forwardedBody"))})
        text = text_of(m.get("body"))
        if not text and not attachments:
            text = m.get("renderContentFallbackText") or ""
        return {
            "urn": m.get("entityUrn", ""),
            "conversationUrn": (m.get("conversation") or {}).get("entityUrn")
                               or m.get("conversationUrn") or "",
            "text": text,
            "subject": m.get("subject") or "",
            "time": m.get("deliveredAt") or 0,
            "mine": sender["me"],
            "senderName": sender["name"],
            "senderPicture": sender["picture"],
            "system": fmt == "SYSTEM",
            "edited": fmt == "EDITED",
            "recalled": fmt == "RECALLED",
            "attachments": attachments,
            "reactions": " ".join("%s%s" % (r.get("emoji", ""), r.get("count", "") if (r.get("count") or 0) > 1 else "")
                                  for r in m.get("reactionSummaries") or []),
        }

    def _conversation(self, c):
        c = c or {}
        people = [self._participant(p) for p in c.get("conversationParticipants") or []]
        others = [p for p in people if not p["me"]] or people
        last = [self._message(m) for m in (c.get("messages") or {}).get("elements") or []]
        last = last[-1] if last else None
        snippet = ""
        if last:
            snippet = last["text"] or ""
        return {
            "urn": c.get("entityUrn", ""),
            "title": c.get("title") or ", ".join(p["name"] for p in others),
            "picture": others[0]["picture"] if others else "",
            "headline": others[0]["headline"] if len(others) == 1 else "",
            "profileId": others[0]["profileId"] if len(others) == 1 else "",
            "group": bool(c.get("groupChat")),
            "read": bool(c.get("read")),
            "unread": c.get("unreadCount") or (0 if c.get("read") else 1),
            "time": c.get("lastActivityAt") or 0,
            # The interface adds "You: " and names a bare attachment itself.
            "snippet": snippet,
            "snippetMine": bool(last and last["mine"]),
            "snippetAttachment": bool(last and not last["text"] and last["attachments"]),
            "sponsored": "INMAIL" in (c.get("categories") or []) and "PRIMARY_INBOX" not in (c.get("categories") or []),
            "canReply": not any(f.get("disabledFeature") == "REPLY" if isinstance(f, dict) else f == "REPLY"
                                for f in c.get("disabledFeatures") or []),
        }

    def conversations(self, cursor=""):
        data = self.graphql(Q_CONVERSATIONS, {
            "mailboxUrn": quote(self.profile_urn),
            "count": "20",
            "query": "(predicateUnions:List((conversationCategoryPredicate:(category:PRIMARY_INBOX))))",
            "nextCursor": quote(cursor) if cursor else "",
        }, messaging=True, name="conversations")
        page = ((data or {}).get("data") or {}).get("messengerConversationsByCategoryQuery") or {}
        return {
            "items": [self._conversation(c) for c in page.get("elements") or []],
            "cursor": (page.get("metadata") or {}).get("nextCursor") or "",
        }

    def messages(self, conversation_urn, before=0, count=20):
        data = self.graphql(Q_MESSAGES_BY_ANCHOR, {
            "deliveredAt": str(int(before or time.time() * 1000 + 60000)),
            "conversationUrn": quote(conversation_urn),
            "countBefore": str(count),
            "countAfter": "0",
        }, messaging=True, name="messages")
        page = ((data or {}).get("data") or {}).get("messengerMessagesByAnchorTimestamp") or {}
        items = [self._message(m) for m in page.get("elements") or []]
        items.sort(key=lambda m: m["time"])
        return {"items": items, "more": len(items) >= count}

    def conversation_with(self, profile_id):
        """URN of the existing one-to-one conversation with a member, or ''."""
        data = self.graphql(Q_CONVERSATIONS_BY_RECIPIENTS, {
            "mailboxUrn": quote(self.profile_urn),
            "recipients": "List(%s)" % quote("urn:li:fsd_profile:" + profile_id),
        }, messaging=True, name="conversation-with")
        page = ((data or {}).get("data") or {}).get("messengerConversationsByRecipients") or {}
        for c in page.get("elements") or []:
            if not c.get("groupChat"):
                return c.get("entityUrn", "")
        return ""

    def resolve(self, url):
        """Where a short link (lnkd.in) leads: the address it redirects
        to, or the link itself when it does not say."""
        request = urllib.request.Request(url, method="HEAD",
                                         headers={"User-Agent": self.user_agent})
        try:
            urllib.request.build_opener(_NoRedirect).open(request, timeout=20).close()
        except urllib.error.HTTPError as e:
            return e.headers.get("Location") or url
        except OSError:
            pass
        return url

    def private_file(self, url):
        """A picture LinkedIn serves to the logged-in member only (those of
        the messages): downloaded with the session into the cache. Returns
        the path of the copy."""
        folder = os.path.join(CACHE_DIR, "media")
        os.makedirs(folder, mode=0o700, exist_ok=True)
        path = os.path.join(folder, hashlib.sha1(url.split("?")[0].encode()).hexdigest())
        if not os.path.exists(path):
            request = urllib.request.Request(url, headers=self.headers("image/*,*/*"))
            try:
                with self._opener.open(request, timeout=60) as answer:
                    data = answer.read()
            except urllib.error.HTTPError as e:
                raise ApiError(e.code, "picture refused")
            with open(path + ".part", "wb") as f:
                f.write(data)
            os.replace(path + ".part", path)
        return path

    def upload(self, path):
        """Uploads a file for a message. Returns the part of the message
        that shows it: a picture, or a document to download."""
        with open(path, "rb") as f:
            data = f.read()
        name = os.path.basename(path)
        kind = mimetypes.guess_type(name)[0] or "application/octet-stream"
        picture = kind in ("image/jpeg", "image/png", "image/gif")
        slot = (self.post("/voyagerVideoDashMediaUploadMetadata", {
            "mediaUploadType": "MESSAGING_PHOTO_ATTACHMENT" if picture else "MESSAGING_FILE_ATTACHMENT",
            "fileSize": len(data), "filename": name}, "action=upload",
            accept=ACCEPT_JSON, name="upload") or {}).get("value") or {}
        if not slot.get("singleUploadUrl"):
            raise ApiError(400, "no upload address for %s" % name)
        headers = self.headers("*/*", kind)
        headers.update(slot.get("singleUploadHeaders") or {})
        request = urllib.request.Request(slot["singleUploadUrl"], data=data, method="PUT",
                                         headers=headers)
        try:
            with self._opener.open(request, timeout=300) as answer:
                answer.read()
        except urllib.error.HTTPError as e:
            raise ApiError(e.code, "upload of %s refused" % name)
        if picture:
            return {"vectorImage": {"digitalmediaAsset": slot["urn"]}}
        return {"file": {"assetUrn": slot["urn"], "byteSize": len(data),
                         "mediaType": kind, "name": name}}

    def send_to(self, profile_ids, text="", files=()):
        """Sends a text (a link, a word) and files to members, each in
        their own conversation. The files are uploaded once."""
        parts = [self.upload(path) for path in files]
        for profile_id in profile_ids:
            self.send_message(text, self.conversation_with(profile_id), profile_id, parts=parts)
        return len(profile_ids)

    def send_message(self, text, conversation_urn="", profile_id="", post_urn="", parts=()):
        """post_urn: a publication to attach, as LinkedIn's "send in a
        private message" does (urn:li:activity:...). parts: uploaded files,
        as upload() returns them."""
        render = list(parts)
        if post_urn:
            render.append({"hostUrnData": {"type": "FEED_UPDATE", "hostUrn":
                           "urn:li:fsd_update:(%s,MESSAGING_RESHARE,EMPTY,DEFAULT,false)" % post_urn}})
        message = {"body": {"text": text, "attributes": []}, "renderContentUnions": render,
                   "originToken": str(uuid.uuid4())}
        payload = {"message": message, "mailboxUrn": self.profile_urn,
                   "trackingId": _random_token(16), "dedupeByClientGeneratedToken": False}
        if conversation_urn:
            message["conversationUrn"] = conversation_urn
        else:
            payload["hostRecipientUrns"] = ["urn:li:fsd_profile:" + profile_id]
        data = self.post("/voyagerMessagingDashMessengerMessages", payload, "action=createMessage",
                         accept=ACCEPT_JSON, content_type=TEXT_PLAIN, name="send")
        sent = (data or {}).get("value") or {}
        out = self._message(sent)
        out.update(text=out["text"] or text, mine=True, time=out["time"] or int(time.time() * 1000))
        out["conversationUrn"] = out["conversationUrn"] or sent.get("backendConversationUrn") or conversation_urn
        return out

    def share_post(self, post_urn, post_url, profile_ids, text=""):
        """Sends a publication to members, each in their own conversation,
        with an optional message. A publication without an activity number
        goes as its address in the text."""
        found = re.search(r"urn:li:activity:\d+", post_urn or "")
        if not found:
            text = (text + "\n" + post_url).strip()
        for profile_id in profile_ids:
            self.send_message(text, self.conversation_with(profile_id), profile_id,
                              found.group(0) if found else "")
        return len(profile_ids)

    def recipients(self, keywords=""):
        """Whom a publication can be sent to: the connections matching a
        name, or the most recent ones without a name."""
        if not keywords.strip():
            return {"items": self.connections(0, 40)["items"]}
        found = self.search(keywords.strip(), "CONNECTIONS")["items"]
        for item in found:
            item["name"] = item["name"].split(" • ")[0]    # without the degree
        return {"items": found}

    def mark_read(self, conversation_urn, read=True):
        self.post("/voyagerMessagingDashMessengerConversations",
                  {"entities": {conversation_urn: {"patch": {"$set": {"read": bool(read)}}}}},
                  "ids=List(%s)" % quote(conversation_urn),
                  accept=ACCEPT_JSON, content_type=TEXT_PLAIN, name="mark-read")
        return True

    # -- realtime ---------------------------------------------------------

    def realtime(self, on_event, stop):
        """Reads the server-sent event stream until `stop` (an Event) is set.

        on_event(kind, data): kind is 'connected', 'disconnected', 'message',
        'conversation', 'badge' or 'other'. Raises AuthError when the
        session is refused; reconnects by itself otherwise.
        """
        with open(os.path.join(HERE, "realtime-query-map.json")) as f:
            query_map = json.dumps(json.load(f), separators=(",", ":"))
        with open(os.path.join(HERE, "realtime-recipe-map.json")) as f:
            recipe_map = json.dumps(json.load(f), separators=(",", ":"))
        backoff = 2
        while not stop.is_set():
            started = time.monotonic()
            try:
                self._realtime_once(on_event, stop, query_map, recipe_map)
            except AuthError:
                raise
            except (OSError, http.client.HTTPException, ApiError, ValueError) as e:
                on_event("disconnected", str(e))
            if time.monotonic() - started > 60:
                backoff = 2
            stop.wait(backoff / 2 + random.random() * backoff / 2)
            backoff = min(backoff * 2, 300)

    def _realtime_once(self, on_event, stop, query_map, recipe_map):
        headers = self.headers(accept="text/event-stream", extra={
            "x-li-accept": ACCEPT_NORMALIZED,
            "x-li-query-accept": ACCEPT_GRAPHQL,
            "x-li-query-map": query_map,
            "x-li-recipe-accept": ACCEPT_NORMALIZED,
            "x-li-recipe-map": recipe_map,
            "x-li-realtime-session": self.realtime_session,
            "Referer": BASE + "/messaging/",
        })
        conn = http.client.HTTPSConnection("www.linkedin.com", timeout=150,
                                           context=ssl.create_default_context())
        try:
            conn.request("GET", "/realtime/connect?rc=1", headers=headers)
            resp = conn.getresponse()
            if resp.status in (401, 302):
                raise AuthError(resp.status, "realtime refused")
            if resp.status != 200:
                if resp.status == 400:
                    self.realtime_session = str(uuid.uuid4())
                raise ApiError(resp.status, "realtime")
            beat_stop = threading.Event()
            threading.Thread(target=self._heartbeats, args=(beat_stop, stop), daemon=True).start()
            try:
                while not stop.is_set():
                    line = resp.readline()
                    if not line:
                        raise ApiError(200, "stream closed")
                    if not line.startswith(b"data:"):
                        continue
                    self._dispatch(json.loads(line[5:].strip() or b"{}"), on_event)
            finally:
                beat_stop.set()
        finally:
            conn.close()

    def _heartbeats(self, beat_stop, stop):
        first = True
        while not (beat_stop.is_set() or stop.is_set()):
            try:
                self.post(BASE + "/realtime/realtimeFrontendClientConnectivityTracking", {
                    "isFirstHeartbeat": first, "isLastHeartbeat": False,
                    "realtimeSessionId": self.realtime_session,
                    "mpName": "voyager-web", "mpVersion": SERVICE_VERSION,
                    "clientId": "voyager-web", "actorUrn": self.profile_urn,
                    "contextUrns": [self.profile_urn],
                }, "action=sendHeartbeat", accept="*/*", content_type=TEXT_PLAIN)
            except (ApiError, OSError):
                pass
            first = False
            beat_stop.wait(60)

    def _dispatch(self, event, on_event):
        if "com.linkedin.realtimefrontend.ClientConnection" in event:
            on_event("connected", None)
            return
        decorated = event.get("com.linkedin.realtimefrontend.DecoratedEvent")
        if not decorated:
            return
        topic = decorated.get("topic") or ""
        data = (decorated.get("payload") or {}).get("data") or {}
        if data.get("doDecorateMessageMessengerRealtimeDecoration"):
            result = data["doDecorateMessageMessengerRealtimeDecoration"].get("result")
            message = self._message(result)
            # LinkedIn sends a message again as long as it is unread, and
            # on two topics: only its first arrival is news. Kept by urn,
            # and by sender and text for a few minutes in case the urn of
            # a repeat differs.
            now = time.monotonic()
            words = (message["senderName"], message["text"])
            known = self._arrived.get(message["urn"]) or self._arrived.get(words)
            message["repeat"] = bool(known and (known[0] == "urn" or now - known[1] < 300))
            if not message["repeat"]:
                if len(self._arrived) > 400:
                    self._arrived.clear()
                self._arrived[message["urn"]] = ("urn", now)
                self._arrived[words] = ("words", now)
            on_event("message", message)
        elif data.get("doDecorateConversationMessengerRealtimeDecoration"):
            result = data["doDecorateConversationMessengerRealtimeDecoration"].get("result")
            on_event("conversation", self._conversation(result))
        elif "tabBadgeUpdateTopic" in topic:
            on_event("badge", decorated.get("payload"))
        else:
            on_event("other", topic)

    # -- feed -------------------------------------------------------------

    def _update(self, inc, u):
        actor = u.get("actor") or {}
        commentary = u.get("commentary") or {}
        content = u.get("content") or {}
        meta = u.get("updateMetadata") or u.get("metadata") or {}
        social = inc.get(u, "socialDetail") or {}
        counts = inc.get(social, "totalSocialActivityCounts") or {}
        urn = meta.get("urn") or meta.get("backendUrn") or u.get("entityUrn") or ""
        post = {
            "urn": urn,
            "entityUrn": u.get("entityUrn") or "",
            "threadUrn": social.get("threadUrn") or counts.get("urn") or urn,
            "actor": text_of(actor.get("name")),
            "actorDescription": text_of(actor.get("description")),
            "when": text_of(actor.get("subDescription")).replace(" • ", " ").strip(" •"),
            "actorPicture": inc.find_image(actor.get("image"), 100),
            "actorUrl": (actor.get("navigationContext") or {}).get("actionTarget") or "",
            "header": text_of((u.get("header") or {}).get("text")),
            "text": text_of(commentary.get("text")),
            "images": [], "articleTitle": "", "articleSubtitle": "", "articleUrl": "",
            "video": False, "document": False,
            "likes": counts.get("numLikes") or 0,
            "comments": counts.get("numComments") or 0,
            "shares": counts.get("numShares") or 0,
            "liked": bool(counts.get("liked")),
            # Which reaction, among REACTIONS; "" when none.
            "reacted": counts.get("reacted") or ("LIKE" if counts.get("liked") else ""),
            "url": BASE + "/feed/update/" + urn + "/" if urn else "",
            "reshared": None,
            # What LinkedIn's menu of the publication asks for.
            "shareUrn": meta.get("shareUrn") or "",
            "trackingId": (meta.get("trackingData") or {}).get("trackingId") or "",
        }
        post["sponsored"] = "sponsored" in urn.lower() or post["when"].lower() in (
            "promoted", "sponsorisé", "post sponsorisé")
        # Normalized answers give the component itself, tagged by $type.
        kind = (content.get("$type") or "").rsplit(".", 1)[-1].lower()
        if "image" in kind:
            for image in content.get("images") or []:
                url = inc.find_image(image, 800)
                if url:
                    post["images"].append(url)
        elif "article" in kind or "entity" in kind:
            post["articleTitle"] = text_of(content.get("title"))
            post["articleSubtitle"] = text_of(content.get("subtitle"))
            post["articleUrl"] = (content.get("navigationContext") or {}).get("actionTarget") or ""
            url = inc.find_image(content.get("largeImage") or content.get("image")
                                 or content.get("smallImage"), 800)
            if url:
                post["images"].append(url)
        elif "video" in kind:
            post["video"] = True
            video = inc.get(content, "videoPlayMetadata") or {}
            url = inc.find_image(video.get("thumbnail"), 800) or inc.find_image(content, 800)
            if url:
                post["images"].append(url)
        elif "document" in kind or "carousel" in kind:
            post["document"] = True
            post["articleTitle"] = text_of((content.get("document") or {}).get("title"))
            url = inc.find_image(content, 800)
            if url:
                post["images"].append(url)
        reshared = inc.get(u, "resharedUpdate")
        if isinstance(reshared, dict):
            post["reshared"] = self._update(inc, reshared)
        return post

    def _updates(self, data):
        inc = Included(data)
        root = (data or {}).get("data") or {}
        order = _find_key(root, "*elements") or []
        updates = {}
        for item in inc.items:
            kind = item.get("$type", "")
            if kind.endswith(".UpdateV2") or kind.endswith(".feed.Update"):
                updates[item.get("entityUrn")] = item
        ordered = [updates[u] for u in order if u in updates] or list(updates.values())
        nested = set()
        for u in ordered:
            ref = u.get("*resharedUpdate")
            if ref:
                nested.add(ref)
        posts = [self._update(inc, u) for u in ordered if u.get("entityUrn") not in nested]
        return [p for p in posts if p["actor"] or p["text"]], root

    def feed(self, start=0, count=15, token=""):
        query = {"count": str(count), "q": "chronFeed", "start": str(start)}
        if token:
            query["paginationToken"] = token
        data = self.get("/feed/updatesV2", query, name="feed")
        posts, root = self._updates(data)
        meta = _find_key(root, "metadata") or {}
        return {"items": posts, "token": meta.get("paginationToken") or "",
                "next": start + count}

    def update(self, urn):
        """One publication, by its urn (urn:li:activity:..., ugcPost, share)."""
        data = self.get("/feed/updates/" + quote(urn), name="update")
        posts, _root = self._updates(data)
        for post in posts:
            if post["urn"] == urn:
                return post
        if posts:
            return posts[0]
        raise ApiError(404, "post not found")

    def react(self, thread_urn, reaction="LIKE", on=True, previous="", post_urn=""):
        """Sets, changes or removes the user's reaction to a publication.
        To change it, the former one (previous) is removed first: a second
        reaction sent over the first is not always taken."""
        try:
            if on and previous:
                self._unreact(thread_urn, post_urn, previous)
            if on:
                self.post("/voyagerSocialDashReactions", {"reactionType": reaction},
                          "threadUrn=" + quote(thread_urn), accept=ACCEPT_JSON, name="react")
            else:
                self._unreact(thread_urn, post_urn, reaction)
        except AuthError:
            raise
        except ApiError as e:
            # LinkedIn gives no reason in its answers: kept in the cache folder.
            self._note_reaction("%s %s on %s: %s" % ("react" if on else "unreact", reaction, thread_urn, e))
            raise
        return True

    def _server_request(self, name, payload):
        """A request of LinkedIn's current web pages (their "server-driven
        UI"), for what the Voyager API no longer does. The answer is a
        stream, not JSON: it carries the list of errors."""
        arguments = {
            "$type": "proto.sdui.actions.requests.RequestedArguments",
            "requestedStateKeys": [], "payload": payload,
            "requestMetadata": {"$type": "proto.sdui.common.RequestMetadata"}}
        body = {
            "requestId": name,
            "serverRequest": {"requestId": name, "requestedArguments": arguments,
                              "isApfcEnabled": False, "isStreaming": False, "rumPageKey": ""},
            "states": [],
            "requestedArguments": dict(
                arguments, states=[], knownTemplateIds=[],
                screenId="com.linkedin.sdui.flagshipnav.feed.UpdateDetail")}
        answer = self.request(
            "POST", BASE + "/flagship-web/rsc-action/actions/server-request?sduiid=" + name,
            body=body, accept="*/*", extra={"x-li-rsc-stream": "true"},
            name=name.rsplit(".", 1)[-1], as_bytes=True)
        if b'"errors":[]' not in answer:
            raise ApiError(400, answer[:200].decode("utf-8", "replace"))
        return answer

    @staticmethod
    def _activity_thread(*urns):
        """The way these requests name a publication: its activity number."""
        for urn in urns:
            found = re.search(r"urn:li:activity:(\d+)", urn or "")
            if found:
                return {"threadUrnActivityThreadUrn": {"activityUrn": {"activityId": found.group(1)}}}
        raise ApiError(400, "no activity number in %s" % (urns[0] if urns else ""))

    def _unreact(self, thread_urn, post_urn, reaction):
        """Removes a reaction. The Voyager API refuses every DELETE on a
        reaction."""
        self._server_request("com.linkedin.sdui.reactions.delete", {
            "threadUrn": self._activity_thread(post_urn, thread_urn),
            "reactionType": "ReactionType_" + reaction, "reactionSource": "Update"})

    def repost(self, post_urn, thread_urn=""):
        """Reposts a publication as it is, to the user's network:
        LinkedIn's "repost instantly"."""
        self._server_request("com.linkedin.sdui.feed.requests.createInstantRepost", {
            "threadUrn": self._activity_thread(post_urn, thread_urn)})
        return True

    def create_post(self, text):
        """Publishes a text, public like LinkedIn's own default."""
        self.post("/contentcreation/normShares", {
            "visibleToConnectionsOnly": False, "externalAudienceProviders": [],
            "commentaryV2": {"text": text, "attributes": []},
            "origin": "FEED", "allowedCommentersScope": "ALL", "postState": "PUBLISHED"},
            accept=ACCEPT_JSON, name="create_post")
        return True

    def repost_with(self, share_urn, post_urn, text):
        """Reposts a publication with the user's words above it: a new
        publication of theirs, public like LinkedIn's own default."""
        if not share_urn:
            # The feed does not always name the share behind an activity.
            share_urn = (self.update(post_urn) or {}).get("shareUrn") or ""
        if not share_urn:
            raise ApiError(400, "no share behind %s" % post_urn)
        self.post("/contentcreation/normShares", {
            "visibleToConnectionsOnly": False, "externalAudienceProviders": [],
            "commentaryV2": {"text": text, "attributes": []},
            "origin": "FEED", "allowedCommentersScope": "ALL",
            "postState": "PUBLISHED", "parentUrn": share_urn},
            accept=ACCEPT_JSON, name="repost_with")
        return True

    def my_repost(self, thread_urn):
        """The user's own instant repost of a publication, looked for in
        their recent activity: the entry of the activity, or None."""
        me = self.profile_urn.split(":")[-1]
        for post in self.profile_activity(me, 0, 20)["items"]:
            if post["threadUrn"] == thread_urn and post["urn"] != thread_urn and post["header"]:
                return post
        return None

    def _menu(self, post, repost=False):
        """LinkedIn's menu of a publication of the user: it holds the
        requests that delete it, with their arguments."""
        return self._server_request("feedUpdateControlMenuRequest", {
            "updateKey": {
                "feedType": 3,
                "items": [dict(self._update_key(post["urn"]), trackingId=post["trackingId"])],
                "aggregationType": 0, "aggregationReasonTypes": [], "isVideoCarousel": False},
            "requestId": "no-request-id", "collapseBehaviorType": "UpdateDetail",
            "isSponsored": False, "isRepost": repost, "isUpdateInCarousel": False,
            "moduleKey": "FeedItem", "contentReplaceableRef": "feedControlMenu",
            "viewerProfileId": self.profile_urn.split(":")[-1],
            "threadUrn": self._activity_thread(post["threadUrn"], post["urn"]),
            "rootUrn": post["shareUrn"]}).decode("utf-8", "replace")

    @staticmethod
    def _update_key(urn):
        return {"feedUpdateUrn": {"updateUrnActivityUrn": {"activityUrn": {
            "activityId": re.search(r"urn:li:activity:(\d+)", urn).group(1)}}}}

    @staticmethod
    def _menu_request(menu, name):
        """The arguments the menu gives to one of its requests."""
        at = menu.find('"requestId":"%s"' % name)
        at = menu.find('"payload":', at) if at >= 0 else -1
        if at < 0:
            raise ApiError(400, "%s is not offered" % name.rsplit(".", 1)[-1])
        return json.JSONDecoder().raw_decode(menu, at + len('"payload":'))[0]

    def delete_post(self, post):
        """Deletes a publication of the user (urn, threadUrn, shareUrn and
        trackingId of the post, as the lists give them)."""
        name = "com.linkedin.sdui.update.deletePost"
        self._server_request(name, self._menu_request(self._menu(post), name))
        return True

    def unrepost(self, thread_urn):
        """Removes the user's instant repost of a publication."""
        post = self.my_repost(thread_urn)
        if not post:
            raise ApiError(404, "repost not found")
        name = "com.linkedin.sdui.update.deleteInstantPost"
        self._server_request(name, self._menu_request(self._menu(post, True), name))
        return True

    @staticmethod
    def _note_reaction(text):
        try:
            os.makedirs(CACHE_DIR, mode=0o700, exist_ok=True)
            with open(os.path.join(CACHE_DIR, "reactions.log"), "a") as f:
                f.write("%s %s\n" % (time.strftime("%Y-%m-%d %H:%M:%S"), text))
        except OSError:
            pass

    def comments(self, post_urn, start=0, count=20):
        update_id = post_urn.split("urn:li:")[-1] if "urn:li:" in post_urn else post_urn
        data = self.get("/feed/comments", "count=%d&start=%d&q=comments&sortOrder=RELEVANCE&updateId=%s"
                        % (count, start, quote(update_id)), name="comments")
        inc = Included(data)
        out = []
        for item in inc.items:
            if not item.get("$type", "").endswith(".Comment"):
                continue
            commenter = item.get("commenter") or {}
            mini = inc.get(commenter, "miniProfile") or inc.get(commenter, "miniCompany") or {}
            name = ("%s %s" % (mini.get("firstName") or "", mini.get("lastName") or "")).strip()
            out.append({
                "name": name or mini.get("name") or text_of(commenter.get("title")),
                "headline": mini.get("occupation") or "",
                "picture": inc.find_image(mini.get("picture") or mini.get("logo"), 100),
                "text": text_of(item.get("commentV2") or item.get("comment")),
                "time": item.get("createdTime") or 0,
                "profileId": urn_id(mini.get("entityUrn")) if mini.get("firstName") else "",
                "urn": item.get("dashEntityUrn") or "",
                "canDelete": bool(item.get("canDelete")) and bool(item.get("dashEntityUrn")),
            })
        out.sort(key=lambda c: c["time"])
        return {"items": out}

    def comment(self, thread_urn, text):
        """Adds a comment to a publication. Returns it in the shape of `comments`."""
        urn = ""
        try:
            data = self.post("/voyagerSocialDashNormComments", {
                "commentary": {"text": text, "attributesV2": [],
                               "$type": "com.linkedin.voyager.dash.common.text.TextViewModel"},
                "threadUrn": thread_urn,
            }, "decorationId=com.linkedin.voyager.dash.deco.social.NormComment-43",
                accept=ACCEPT_NORMALIZED, name="comment")
            for item in (data or {}).get("included") or []:
                if item.get("$type", "").endswith(".social.Comment"):
                    urn = item.get("entityUrn") or ""
        except AuthError:
            raise
        except ApiError as e:
            # A refusal (nothing was posted): try the older form of the call.
            if not 400 <= e.status < 500:
                raise
            self.post("/feed/comments", {
                "threadUrn": thread_urn,
                "commentV2": {"text": text, "attributes": []},
            }, accept=ACCEPT_NORMALIZED, name="comment-legacy")
        return {"name": self.me.get("name", ""), "headline": self.me.get("headline", ""),
                "picture": self.me.get("picture", ""), "text": text,
                "time": int(time.time() * 1000), "profileId": self.me.get("id", ""),
                "urn": urn, "canDelete": bool(urn)}

    def delete_comment(self, comment_urn):
        """comment_urn: urn:li:fsd_comment:(id,thread)."""
        self.request("DELETE", API + "/voyagerSocialDashNormComments/" + quote(comment_urn),
                     accept=ACCEPT_NORMALIZED, name="delete-comment")
        return True

    # -- search and profiles ---------------------------------------------

    def search(self, keywords, types="CONNECTIONS,PEOPLE,COWORKERS"):
        """People, by name. (The full search of the web site is no longer
        served by this API; the member typeahead still is.)"""
        data = self.get(GRAPHQL, "includeWebMetadata=true&variables=(keyword:%s,types:List("
                        "%s))&queryId=%s" % (quote(keywords), types, Q_TYPEAHEAD),
                        name="search")
        inc = Included(data)
        page = _find_key((data or {}).get("data") or {}, "elements") or []
        out, seen = [], set()
        for element in page:
            view = element.get("targetEntityViewModel") or element
            profile_id = _profile_id(json.dumps(element))
            name = text_of(view.get("title"))
            if not name or not profile_id or profile_id in seen:
                continue
            seen.add(profile_id)
            out.append({
                "name": name,
                "headline": text_of(view.get("subtitle") or view.get("primarySubtitle")),
                "location": text_of(element.get("contextText")),
                "picture": inc.find_image(view.get("image"), 200),
                "profileId": profile_id,
                "url": BASE + "/in/" + profile_id + "/",
            })
        return {"items": out}

    def profile(self, identity):
        """identity: public identifier or fsd_profile id."""
        data = self.get("/identity/dash/profiles", "q=memberIdentity&memberIdentity=%s&decorationId="
                        "com.linkedin.voyager.dash.deco.identity.profile.FullProfileWithEntities-93"
                        % quote(identity), name="profile")
        inc = Included(data)
        profiles = [i for i in inc.items if i.get("$type", "").endswith(".profile.Profile")]
        mine = [p for p in profiles if identity in (p.get("publicIdentifier"), urn_id(p.get("entityUrn")))]
        p = (mine or sorted(profiles, key=len, reverse=True) or [{}])[0]

        def period(item):
            def date(d):
                if not d or not d.get("year"):
                    return ""
                return ("%02d/%d" % (d["month"], d["year"])) if d.get("month") else str(d["year"])
            r = item.get("dateRange") or {}
            start, end = date(r.get("start")), date(r.get("end"))
            return "%s – %s" % (start, end or TEXTS["present"]) if start else end

        def started(item):
            d = (item.get("dateRange") or {}).get("start") or {}
            return (d.get("year") or 0, d.get("month") or 0)

        def logo(item, *fields):
            """Logo of the company or school of a position or a diploma."""
            for field in fields:
                picture = inc.find_image((inc.get(item, field) or {}).get("logo"), 100)
                if picture:
                    return picture
            return ""

        def page(item, *fields):
            """Address of the LinkedIn page of that company or school."""
            for field in fields:
                url = (inc.get(item, field) or {}).get("url")
                if url:
                    return url
            return ""

        positions = [i for i in inc.items if i.get("$type", "").endswith(".Position")]
        schools = [i for i in inc.items if i.get("$type", "").endswith(".Education")]
        geo = inc.get(p.get("geoLocation") or {}, "geo") or {}
        return {
            "profileId": urn_id(p.get("entityUrn")),
            "publicId": p.get("publicIdentifier") or "",
            "name": ("%s %s" % (p.get("firstName") or "", p.get("lastName") or "")).strip(),
            "headline": p.get("headline") or "",
            "summary": p.get("summary") or "",
            "location": geo.get("defaultLocalizedName") or "",
            "picture": inc.find_image(p.get("profilePicture"), 400),
            "cover": next((url for url in (
                inc.find_image((q.get("backgroundPicture") or {}).get("displayImageReference"), 800)
                for q in [p] + mine) if url), ""),
            "url": BASE + "/in/" + (p.get("publicIdentifier") or identity) + "/",
            "experience": [{
                "title": i.get("title") or "",
                "subtitle": i.get("companyName") or "",
                "caption": " · ".join(x for x in (period(i), i.get("locationName") or "") if x),
                "logo": logo(i, "company"),
                "link": page(i, "company"),
            } for i in sorted(positions, key=started, reverse=True)],
            "education": [{
                "title": i.get("schoolName") or "",
                "subtitle": ", ".join(x for x in (i.get("degreeName"), i.get("fieldOfStudy")) if x),
                "caption": period(i),
                "logo": logo(i, "school", "company"),
                "link": page(i, "school", "company"),
            } for i in sorted(schools, key=started, reverse=True)],
        }

    def profile_activity(self, profile_id, start=0, count=5, token=""):
        """What a member published, reposted or reacted to, most recent
        first: the "Activity" of LinkedIn's profile pages."""
        query = {"q": "memberShareFeed", "moduleKey": "member-shares:phone",
                 "profileUrn": "urn:li:fsd_profile:" + profile_id,
                 "includeLongTermHistory": "true", "count": str(count), "start": str(start)}
        if token:
            query["paginationToken"] = token
        data = self.request("GET", API + "/identity/profileUpdatesV2?" + "&".join(
            "%s=%s" % (key, quote(value)) for key, value in query.items()), name="activity")
        posts, root = self._updates(data)
        meta = _find_key(root, "metadata") or {}
        return {"items": posts, "token": meta.get("paginationToken") or "",
                "next": start + count}

    def notifications(self, start=0):
        data = self.get("/voyagerIdentityDashNotificationCards", "decorationId=com.linkedin.voyager."
                        "dash.deco.identity.notifications.CardsCollectionWithInjectionsNoPills-24"
                        "&count=20&q=filterVanityName&start=%d" % start, name="notifications")
        inc = Included(data)
        root = (data or {}).get("data") or {}
        cards = {i.get("entityUrn"): i for i in inc.items if i.get("$type", "").endswith(".Card")}
        order = _find_key(root, "*elements") or []
        out = []
        for card in [cards[u] for u in order if u in cards] or list(cards.values()):
            out.append({
                "text": text_of(card.get("headline")),
                "detail": text_of(card.get("subHeadline")) or text_of(card.get("contentPrimaryText")),
                "picture": inc.find_image(card.get("headerImage"), 200),
                # Whose picture it is: the member's (or company's) page.
                "pictureUrl": (card.get("headerImage") or {}).get("actionTarget") or "",
                "url": (card.get("cardAction") or {}).get("actionTarget") or "",
                "time": card.get("publishedAt") or 0,
                "read": bool(card.get("read")),
            })
        return {"items": [c for c in out if c["text"]],
                "unseen": (_find_key(root, "metadata") or {}).get("numUnseen") or 0}

    # -- network --------------------------------------------------------

    def invitations(self, start=0, count=20):
        """Invitations received: from members, and to follow pages or events."""
        data = self.get("/relationships/invitationViews",
                        "start=%d&count=%d&includeInsights=true&q=receivedInvitation" % (start, count),
                        name="invitations")
        inc = Included(data)
        out = []
        for view in inc.items:
            kind = view.get("$type", "")
            if kind.endswith(".GenericInvitationView"):
                out.append({
                    "id": urn_id(view.get("entityUrn")), "secret": view.get("sharedSecret") or "",
                    "generic": True, "name": text_of(view.get("title")),
                    "headline": text_of(view.get("subtitle")), "message": "",
                    "picture": inc.find_image(view.get("primaryImage"), 200),
                    "profileId": "", "time": 0, "when": view.get("sentTime") or "",
                })
            elif kind.endswith(".InvitationView"):
                inv = inc.get(view, "invitation") or {}
                who = inc.get(inv, "fromMember") or {}
                out.append({
                    "id": urn_id(inv.get("entityUrn")), "secret": inv.get("sharedSecret") or "",
                    "generic": False,
                    "name": ("%s %s" % (who.get("firstName") or "", who.get("lastName") or "")).strip(),
                    "headline": who.get("occupation") or "",
                    "message": inv.get("message") or "",
                    "picture": inc.find_image(who.get("picture"), 200),
                    "profileId": urn_id(who.get("entityUrn")), "time": inv.get("sentTime") or 0,
                    "when": "",
                })
        out = [i for i in out if i["id"] and i["name"]]
        out.sort(key=lambda i: (i["generic"], -i["time"]))
        return {"items": out}

    def reply_invitation(self, invitation_id, secret, accept=True, generic=False):
        self.post("/relationships/invitations/" + quote(invitation_id), {
            "invitationId": invitation_id, "invitationSharedSecret": secret,
            "isGenericInvitation": bool(generic),
        }, "action=" + ("accept" if accept else "ignore"), accept=ACCEPT_NORMALIZED,
            name="reply-invitation")
        return True

    def connections(self, start=0, count=40):
        data = self.get("/relationships/dash/connections", "decorationId=com.linkedin.voyager.dash."
                        "deco.web.mynetwork.ConnectionListWithProfile-16&count=%d&q=search"
                        "&sortType=RECENTLY_ADDED&start=%d" % (count, start), name="connections")
        inc = Included(data)
        order = _find_key((data or {}).get("data") or {}, "*elements") or []
        out = []
        for urn in order:
            connection = inc.by_urn.get(urn) or {}
            p = inc.get(connection, "connectedMemberResolutionResult") or {}
            name = ("%s %s" % (p.get("firstName") or "", p.get("lastName") or "")).strip()
            if not name:
                continue
            out.append({
                "name": name, "headline": p.get("headline") or "",
                "picture": inc.find_image(p.get("profilePicture"), 200),
                "profileId": urn_id(p.get("entityUrn")),
                "url": BASE + "/in/" + (p.get("publicIdentifier") or urn_id(p.get("entityUrn"))) + "/",
            })
        return {"items": out, "next": start + count, "more": len(order) >= count}

    def company(self, name):
        """The page of a company, a showcase or a school, by the name in
        the address of its LinkedIn page."""
        data = self.get("/organization/companies", "q=universalName&universalName=" + quote(name),
                        name="company")
        inc = Included(data)
        found = [i for i in inc.items if i.get("$type", "").endswith(".Company")]
        if not found:
            raise ApiError(404, "company not found")
        c = max(found, key=len)
        industries = [i.get("localizedName") for i in inc.items
                      if i.get("$type", "").endswith(".Industry") and i.get("localizedName")]
        size = c.get("staffCountRange") or {}

        def number(n):
            return "{:,}".format(n).replace(",", "\u202f")
        staff = ""
        if size.get("start") and size.get("end"):
            staff = "%s–%s" % (number(size["start"]), number(size["end"]))
        elif size.get("start"):
            staff = "%s+" % number(size["start"])
        following = inc.get(c, "followingInfo") or {}
        about = c.get("description") or ""
        if c.get("specialities"):
            about = (about + "\n\n" + ", ".join(c["specialities"])).strip()
        return {
            "name": c.get("name") or "",
            "tagline": c.get("tagline") or "",
            "facts": "  ·  ".join(x for x in (industries[0] if industries else "",
                                              (c.get("headquarter") or {}).get("city") or "") if x),
            "logo": inc.find_image((c.get("logo") or {}).get("image"), 200),
            "cover": inc.find_image((c.get("backgroundCoverImage") or {}).get("image"), 800),
            "about": about,
            "website": c.get("companyPageUrl") or "",
            "url": c.get("url") or "",
            "followers": following.get("followerCount") or 0,
            "following": bool(following.get("following")),
            "staff": staff,
            "id": urn_id(c.get("entityUrn")),
            "universalName": c.get("universalName") or name,
        }

    def follow_company(self, company_id, on=True):
        """Follows a company, or stops following it."""
        self.post("/feed/follows", {"urn": "urn:li:fs_followingInfo:urn:li:company:%s" % company_id},
                  "action=followByEntityUrn" if on else "action=unfollowByEntityUrn",
                  accept=ACCEPT_JSON, name="follow")
        return on

    def company_people(self, name):
        """Members LinkedIn associates with a company: the first ones of
        its "People" tab. The API no longer serves them: they are read in
        LinkedIn's own page, which may change without notice."""
        request = urllib.request.Request(
            BASE + "/company/%s/people/" % quote(name),
            headers={"Cookie": self.headers()["Cookie"], "User-Agent": self.user_agent,
                     "Accept": "text/html", "Accept-Language": self.headers()["Accept-Language"]})
        try:
            with self._opener.open(request, timeout=60) as answer:
                page = answer.read().decode("utf-8", "replace")
        except urllib.error.HTTPError as e:
            raise ApiError(e.code, "people of %s" % name)
        parts = re.split(r'<a [^>]*href="https://www\.linkedin\.com/in/([^/"]+)/"', page)
        out, seen = [], set()
        for at in range(1, len(parts) - 1, 2):
            slug = urllib.parse.unquote(parts[at])
            body = re.sub(r"<svg.*?</svg>", "", parts[at + 1][:6000], flags=re.S)
            texts = [t for t in (html.unescape(x).strip() for x in re.findall(r">([^<>]+)<", body)) if t]
            # A person card: the name, then the degree ("· 2nd"), then the headline.
            if slug in seen or len(texts) < 2 or not texts[1].startswith("·"):
                continue
            seen.add(slug)
            out.append({"identity": slug, "name": texts[0], "degree": texts[1].lstrip("· ").strip(),
                        "headline": texts[2] if len(texts) > 2 else ""})
        return {"items": out}

    def company_posts(self, name, start=0, count=5):
        """What a company published, most recent first."""
        data = self.get("/organization/updatesV2", "companyUniversalName=%s&q=companyFeedByUniversalName"
                        "&moduleKey=member-share&count=%d&start=%d" % (quote(name), count, start),
                        name="company-posts")
        posts, _root = self._updates(data)
        return {"items": posts, "next": start + count}

    def search_appearances(self):
        """How often the member's profile appeared in searches over the last
        week, and LinkedIn's three views of who searched: their companies,
        their job titles, their keywords."""
        data = self.get("/identity/searchAppearances", name="search-appearances")
        inc = Included(data)
        root = (data or {}).get("data") or {}
        meta = root.get("metadata") or {}
        blocks = []
        for element in root.get("elements") or []:
            items = []
            for info in element.get("searchInfos") or []:
                company = inc.get(info, "miniCompany") or {}
                title = company.get("name") or info.get("searcherTitle") or info.get("keyword") or ""
                if title:
                    items.append({
                        "title": title,
                        "subtitle": (inc.get(info, "industry") or {}).get("localizedName") or "",
                        "logo": inc.find_image(company.get("logo"), 100),
                        "percent": info.get("appearancePercentage") or 0})
            if items:
                blocks.append({"type": element.get("type") or "",
                               "title": text_of(element.get("title")), "items": items})
        caption = meta.get("headerTitle") or ""
        return {"count": meta.get("numAppearances") or 0, "caption": caption, "blocks": blocks}

    def profile_views(self):
        """Who viewed the member's profile: the count over the period and the
        viewers LinkedIn agrees to show (some are anonymous or aggregated)."""
        data = self.get("/identity/wvmpCards", name="profile-views")
        inc = Included(data)
        result = {"views": 0, "change": 0, "period": "", "items": []}
        # The summary lists the latest viewers; the other insight cards (notable
        # viewers, by company, by job title, by source) name some more.
        order = []
        for item in inc.items:
            if not item.get("$type", "").endswith(".WvmpCard"):
                continue
            for wrapper in (item.get("value") or {}).get("insightCards") or []:
                insight = wrapper.get("value") or {}
                if insight.get("$type", "").endswith("WvmpSummaryInsightCard"):
                    result["views"] = insight.get("numViews") or 0
                    result["change"] = insight.get("numViewsChangeInPercentage") or 0
                    result["period"] = insight.get("timeFrame") or ""
                order += [u for u in insight.get("*cards") or [] if u not in order]
        cards = [inc.by_urn[u] for u in order if u in inc.by_urn] or [
            i for i in inc.items if i.get("$type", "").endswith(".me.Card")]
        seen = set()
        for card in cards:
            value = card.get("value") or {}
            viewer = value.get("viewer") or {}
            entry = {"name": "", "headline": "", "picture": "", "profileId": "", "identity": "",
                     "degree": "", "note": "", "time": value.get("viewedAt") or 0, "known": False}
            mini = inc.get(viewer.get("profile") or {}, "miniProfile")
            if mini:
                entry["name"] = ("%s %s" % (mini.get("firstName") or "", mini.get("lastName") or "")).strip()
                entry["headline"] = mini.get("occupation") or ""
                entry["picture"] = inc.find_image(mini.get("picture"), 200)
                entry["profileId"] = urn_id(mini.get("entityUrn"))
                entry["identity"] = mini.get("publicIdentifier") or entry["profileId"]
                entry["known"] = True
                distance = ((viewer.get("profile") or {}).get("distance") or {}).get("value") or ""
                entry["degree"] = TEXTS.get({"DISTANCE_1": "degree1", "DISTANCE_2": "degree2",
                                            "DISTANCE_3": "degree3"}.get(distance), "")
            elif viewer.get("obfuscationString"):
                # A member in private mode: LinkedIn only gives a description.
                entry["name"] = viewer["obfuscationString"]
                entry["headline"] = (viewer.get("occupation") or {}).get("entityName") or ""
                entry["picture"] = inc.find_image(viewer.get("organizationLogo"), 200)
            else:
                entry["name"] = text_of(value.get("headline"))
            notes = [text_of((i.get("value") or {}).get("relevanceReason"))
                     for i in value.get("insights") or []]
            insight = (value.get("insight") or {}).get("value") or {}
            notes.append(text_of(insight.get("headline")))
            common = insight.get("numConnectionsInCommon") or 0
            if common:
                notes.append(TEXTS["commonN" if common > 1 else "common1"].replace("%1", str(common)))
            entry["note"] = " · ".join(n for n in notes if n)
            key = entry["profileId"] or card.get("entityUrn")
            if entry["name"] and key not in seen:
                seen.add(key)
                result["items"].append(entry)
        result["items"].sort(key=lambda e: -e["time"])
        return result

    # -- jobs -----------------------------------------------------------

    def jobs(self, keywords="", start=0, count=20, company=""):
        """Job search; without keywords, LinkedIn's suggestions for the member.
        company: the number of a company, for its own offers."""
        if company:
            query = "(origin:COMPANY_PAGE_JOBS_CLUSTER_EXPANSION,%sselectedFilters:(company:List(%s))," \
                "spellCorrectionEnabled:true)" % ("keywords:%s," % quote(keywords) if keywords else "",
                                                  quote(company))
        elif keywords:
            query = "(origin:JOB_SEARCH_PAGE_QUERY_EXPANSION,keywords:%s,spellCorrectionEnabled:true)" \
                % quote(keywords)
        else:
            query = "(origin:JOBS_HOME_SEARCH_BUTTON,spellCorrectionEnabled:true)"
        data = self.get("/voyagerJobsDashJobCards", "decorationId=com.linkedin.voyager.dash.deco.jobs."
                        "search.JobSearchCardsCollection-174&count=%d&q=jobSearch&query=%s&start=%d"
                        % (count, query, start), name="jobs")
        inc = Included(data)
        root = (data or {}).get("data") or {}
        out, seen = [], set()
        for element in root.get("elements") or []:
            card = inc.get(element.get("jobCardUnion") or {}, "jobPostingCard") or {}
            job_id = urn_id(card.get("entityUrn")).strip("()").split(",")[0]
            title = card.get("jobPostingTitle") or text_of(card.get("title"))
            if not job_id or not title or job_id in seen:
                continue
            seen.add(job_id)
            when = 0
            for item in card.get("footerItems") or []:
                when = when or item.get("timeAt") or 0
            out.append({
                "id": job_id, "title": title,
                "company": text_of(card.get("primaryDescription")),
                "location": text_of(card.get("secondaryDescription")),
                "detail": text_of(card.get("tertiaryDescription")),
                "picture": inc.find_image(card.get("logo"), 200),
                "time": when,
            })
        total = (root.get("paging") or {}).get("total") or 0
        return {"items": out, "next": start + count, "more": start + count < total, "total": total}

    def job(self, job_id):
        data = self.get("/jobs/jobPostings/" + quote(job_id), "decorationId=com.linkedin.voyager.deco."
                        "jobs.web.shared.WebFullJobPosting-65", name="job")
        inc = Included(data)
        j = (data or {}).get("data") or {}
        company = _find_key(j.get("companyDetails") or {}, "*companyResolutionResult", 3)
        company = inc.by_urn.get(company) or {}
        apply = j.get("applyMethod") or {}
        return {
            "id": job_id, "title": j.get("title") or "",
            "company": company.get("name") or _find_key(j.get("companyDetails") or {}, "companyName", 3) or "",
            "picture": inc.find_image(company.get("logo"), 200),
            "location": j.get("formattedLocation") or "",
            "status": j.get("formattedEmploymentStatus") or "",
            "level": j.get("formattedExperienceLevel") or "",
            "remote": bool(j.get("workRemoteAllowed")),
            "time": j.get("listedAt") or 0,
            "applies": j.get("applies") or 0,
            "closed": (j.get("jobState") or "LISTED") != "LISTED",
            "description": _plain_text(j.get("description")),
            "applyUrl": apply.get("companyApplyUrl") or apply.get("easyApplyUrl") or "",
            "url": BASE + "/jobs/view/" + job_id + "/",
        }

    # -- badges ---------------------------------------------------------

    def _state(self):
        try:
            with open(os.path.join(DATA_DIR, "state.json")) as f:
                return json.load(f)
        except (OSError, ValueError):
            return {}

    def _save_state(self, state):
        os.makedirs(DATA_DIR, mode=0o700, exist_ok=True)
        with open(os.path.join(DATA_DIR, "state.json"), "w") as f:
            json.dump(state, f)

    def games(self):
        """Today's games, read from LinkedIn's games page: that page is sent
        already laid out, there is no data API for it."""
        headers = self.headers("text/html,application/xhtml+xml")
        for name in ("csrf-token", "x-restli-protocol-version", "x-li-track",
                     "x-li-page-instance", "x-li-lang"):
            headers.pop(name, None)
        req = urllib.request.Request(BASE + "/games/", headers=headers)
        try:
            with self._opener.open(req, timeout=30) as resp:
                status, page = resp.status, resp.read().decode("utf-8", "replace")
        except urllib.error.HTTPError as e:
            status, page = e.code, ""
        if status != 200:
            raise ApiError(status, "games page not served")
        items = []
        for href, slug, body in re.findall(
                r'<a [^>]*href="((?:https://www\.linkedin\.com)?/games/([a-z0-9\-]+)/[^"]*)"[^>]*>(.*?)</a>',
                page, flags=re.S):
            texts = []
            for raw in re.findall(r"<(?:p|span)[^>]*>(.*?)</(?:p|span)>", body, flags=re.S):
                text = html.unescape(re.sub(r"<[^>]+>", "", raw)).replace("\xa0", " ").strip()
                if text and text not in texts:
                    texts.append(text)
            if not texts or any(i["path"] == slug for i in items):
                continue
            picture = re.search(r'<img[^>]*src="([^"]+)"', body)
            # Texts: name, description, a note (connections who played, or the
            # member's streak), and the label of the button.
            address = html.unescape(href)
            items.append({
                "path": slug, "name": texts[0], "hint": texts[1] if len(texts) > 2 else "",
                "note": " · ".join(texts[2:-1]),
                "picture": html.unescape(picture.group(1)) if picture else "",
                # LinkedIn links a finished game to its results.
                "done": "/results/" in href,
                "url": address if address.startswith("http") else BASE + address,
            })
        if not items:
            raise ApiError(502, "no game found in the games page")
        return {"items": items}

    def settings(self):
        return {"bar": self._state().get("bar") or []}

    def set_bar(self, keys):
        """Remembers which sections are in the bottom bar, in order."""
        state = self._state()
        state["bar"] = [str(k) for k in keys]
        self._save_state(state)

    def badges(self, with_messages=False):
        """What is new since the user last looked at each section.

        "Seen" is remembered on the phone: notifications newer than the
        last visit of the tab, invitations not yet shown, games not opened
        today.
        """
        state = self._state()
        out = {"notifications": False, "invitations": False, "messages": -1,
               "gamesPlayed": [g for g, day in (state.get("games") or {}).items()
                               if day == time.strftime("%Y-%m-%d")]}
        try:
            data = self.get("/voyagerIdentityDashNotificationCards", "decorationId=com.linkedin."
                            "voyager.dash.deco.identity.notifications.CardsCollectionWithInjectionsNoPills-24"
                            "&count=3&q=filterVanityName&start=0", name="badge-notifications")
            latest = (_find_key((data or {}).get("data") or {}, "metadata") or {}).get("latestPublishedAt") or 0
            out["notifications"] = latest > (state.get("notifications") or 0)
        except ApiError as e:
            if isinstance(e, AuthError):
                raise
        try:
            seen = set(state.get("invitations") or [])
            out["invitations"] = any(i["id"] not in seen for i in self.invitations(0, 10)["items"])
        except ApiError as e:
            if isinstance(e, AuthError):
                raise
        if with_messages:
            try:
                out["messages"] = sum(1 for c in self.conversations()["items"] if not c["read"])
            except ApiError as e:
                if isinstance(e, AuthError):
                    raise
        return out

    def mark_seen(self, kind, value=None):
        state = self._state()
        if kind == "notifications":
            state["notifications"] = int(time.time() * 1000)
        elif kind == "invitations":
            state["invitations"] = sorted(set(state.get("invitations") or []) | set(value or []))[-300:]
        elif kind == "game":
            state.setdefault("games", {})[value] = time.strftime("%Y-%m-%d")
        self._save_state(state)
        return True

    def raw(self, path):
        """Debugging aid: any GET, normalized answer."""
        return self.get(path, name="raw")


def _find_key(obj, key, depth=4):
    """First value of `key` found in nested dicts."""
    if depth < 0 or not isinstance(obj, dict):
        return None
    if key in obj:
        return obj[key]
    for value in obj.values():
        found = _find_key(value, key, depth - 1)
        if found is not None:
            return found
    return None


def _plain_text(value):
    """Text of an AttributedText, with the line breaks its attributes describe."""
    if not isinstance(value, dict):
        return value if isinstance(value, str) else ""
    text = value.get("text") or ""
    marks = {}
    for a in value.get("attributes") or []:
        kind = json.dumps(a.get("type") or a.get("attributeKindUnion") or {}).lower()
        start, length = a.get("start") or 0, a.get("length") or 0
        if "linebreak" in kind:
            marks[start] = "\n"
        elif "listitem" in kind:
            marks.setdefault(start, "\n• ")
        elif "paragraph" in kind:
            marks.setdefault(start + length, "\n")
    out, last = [], 0
    for position in sorted(marks):
        if 0 <= position <= len(text):
            out.append(text[last:position])
            out.append(marks[position])
            last = position + (1 if marks[position] == "\n" and text[position:position + 1] in ("\n", " ") else 0)
    out.append(text[last:])
    text = "".join(out)
    while "\n\n\n" in text:
        text = text.replace("\n\n\n", "\n\n")
    return text.strip()


def _profile_id(urn):
    """'ACoAA...' out of any URN that embeds urn:li:fsd_profile:ACoAA..."""
    marker = "fsd_profile:"
    if marker not in urn:
        return ""
    tail = urn.split(marker, 1)[1]
    for i, ch in enumerate(tail):
        if not (ch.isalnum() or ch in "_-"):
            return tail[:i]
    return tail


def _random_token(length):
    return "".join(random.choice(string.ascii_letters + string.digits) for _ in range(length))


if __name__ == "__main__":
    # Command line for development: python3 linkedin.py feed | me | raw /path ...
    import sys
    os.environ.setdefault("FISHEDIN_DEBUG", "1")
    client = Client.load()
    if client is None:
        sys.exit("no session: log in with the application first")
    client.debug = True
    command, args = sys.argv[1], sys.argv[2:]
    if command == "me":
        result = client.fetch_me()
    else:
        result = getattr(client, command)(*args)
    json.dump(result, sys.stdout, indent=1, ensure_ascii=False)
    print()
