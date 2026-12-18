# FishedIn

A native LinkedIn client for Sailfish OS: Silica pages, not a wrapped web
site.

- **Messaging**: conversations, sending, read state, live delivery and
  system notifications while the application runs.
- **News feed**: publications with pictures, shared publications,
  reactions and comments.
- **Notifications**, **search** for people and companies, **profiles**.
- **Games**: LinkedIn's daily games (Zip, Tango, Queens...), played in
  LinkedIn's own page inside the application.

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

The package is a `noarch` RPM; `./make-dist.sh` builds it on a Debian or
Ubuntu computer, and GitHub Actions on every push.

During development the client has a command line, once logged in:

    python3 python/linkedin.py feed
    python3 python/linkedin.py conversations

## Credits and licence

The messaging and realtime protocol follows the work of the
[mautrix-linkedin](https://github.com/mautrix/linkedin) bridge, from which
the two realtime topic maps are taken. AGPL-3.0-or-later, see `LICENSE`.
