# FishedIn

A native LinkedIn client for Sailfish OS: Silica pages, not a wrapped web
site.

- **Messaging**: conversations, sending, read state, live delivery and
  system notifications.
- **News feed**: publications with pictures, shared publications,
  reactions and comments.
- **Notifications**, opened in the application's own pages.
- **Network**: invitations and connections; **profiles** and a search for
  people by name; **who viewed your profile**.
- **Jobs**: suggestions, search and offers.
- **Games**: LinkedIn's daily games (Zip, Tango, Queens...), played in
  LinkedIn's own page inside the application.

## Packages

- `harbour-fishedin` (noarch): the application.
- `fishedin-service` (aarch64, armv7hl), optional: a small background
  service, written in Rust, that shows a notification for each message
  received while the application is closed.

## Installation

[![Add to Harpoon](add-to-harpoon.png)](https://github.com/JuhaniLehtimaeki/Harpoon)

With [Harpoon](https://github.com/JuhaniLehtimaeki/Harpoon), scan this code
(or add `https://github.com/solboki/harbour-fishedin`): Harpoon installs the
package and follows its updates.

Or download the RPMs from the [releases page](https://github.com/solboki/harbour-fishedin/releases)
and install them:

```bash
devel-su pkcon install-local harbour-fishedin-*.noarch.rpm
```

## Languages

FishedIn follows the language of the phone. British English is the source
language and the fallback; 46 translations ship with it: ar, bg, bn, ca, cs,
da, de, el, es, et, eu, fa, fi, fr, gl, he, hi, hr, hu, id, it, ja, ko, lt,
lv, ms, nb, nl, pl, pt (European), ro, ru, sk, sl, sr, sv, sw, th, tr, uk,
ur, vi, yue, zh_HK, zh_Hans, zh_Hant. LinkedIn's own content (posts,
notifications, job offers) is asked for in the same language.

Apart from French, the translations were written by an AI and have not been
reviewed by native speakers: corrections are welcome. The files to edit are
`translations/harbour-fishedin-<code>.ts` (Qt Linguist format); run
`python3 tools/translations.py` afterwards, it checks them and refreshes the
launcher and the background service.

## Unofficial, at your own risk

LinkedIn offers no public API for any of this. FishedIn talks to the private
API of LinkedIn's web site ("Voyager") with the session of your own login.
This is against LinkedIn's terms of use and LinkedIn may restrict an
account that uses it. FishedIn is not affiliated with LinkedIn.

You log in on LinkedIn's own page, shown in a web view: the application
never sees your password. It keeps the session cookies in
`~/.local/share/fr.solodki/harbour-fishedin/session.json`, readable by you only.

## How it is built

- `qml/`: the interface (Sailfish Silica).
- `python/linkedin.py`: the client, standard library only.
- `python/backend.py`: the bridge between the two (PyOtherSide).
- `service/`: the background service (Rust).

`./make-dist.sh` builds the application package on a Debian or Ubuntu
computer; GitHub Actions builds both packages on every push.

During development the client has a command line, once logged in:

    python3 python/linkedin.py feed
    python3 python/linkedin.py conversations

## Credits and licence

The messaging and realtime protocol follows the work of the
[mautrix-linkedin](https://github.com/mautrix/linkedin) bridge, from which
the two realtime topic maps are taken. AGPL-3.0-or-later, see `LICENSE`.
