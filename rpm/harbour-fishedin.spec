%{!?_userunitdir: %global _userunitdir /usr/lib/systemd/user}
Name:       harbour-fishedin
Summary:    Native LinkedIn client for Sailfish OS
Version:    0.6.0
Release:    %{?release_override}%{!?release_override:1}
License:    AGPLv3+
URL:        https://github.com/solboki/harbour-fishedin
Source0:    %{name}-%{version}.tar.gz
Requires:   sailfishsilica-qt5
Requires:   libsailfishapp-launcher
Requires:   pyotherside-qml-plugin-python3-qt5
Requires:   python3-sqlite
Requires:   sailfish-components-webview-qt5
Requires:   nemo-qml-plugin-notifications-qt5
Requires:   nemo-qml-plugin-dbus-qt5
# The background service was a package of its own up to 0.3.2.
Obsoletes:  fishedin-service <= 0.1.1
Provides:   fishedin-service = %{version}-%{release}
AutoReqProv: no

# No compiled code: no post-processing, and the phone's own Python writes
# its .pyc files.
%global __os_install_post %{nil}
%global __brp_python_bytecompile %{nil}
%global debug_package %{nil}

# The service binary is built beforehand (cross-compiled, see the workflow):
# make-dist.sh gives its path as service_binary.
%description
Messaging with live notifications, news feed, notifications, search and
profiles of LinkedIn in native Sailfish pages, plus LinkedIn's daily games.
Unofficial: it talks to the private API of LinkedIn's web site with the
session of a login made in LinkedIn's own page.

Comes with a small background service (fishedin-service, a Rust program)
that keeps LinkedIn's realtime stream open with the session of the
application and shows a notification for each message received while the
application is closed.

%prep
%setup -q

%build

%install
install -d %{buildroot}%{_datadir}/%{name}/qml/pages
install -d %{buildroot}%{_datadir}/%{name}/qml/components
install -d %{buildroot}%{_datadir}/%{name}/qml/cover
install -d %{buildroot}%{_datadir}/%{name}/translations
install -m 644 build-qm/*.qm %{buildroot}%{_datadir}/%{name}/translations/
install -d %{buildroot}%{_datadir}/%{name}/qml/icons
install -d %{buildroot}%{_datadir}/%{name}/qml/js
install -m 644 qml/js/*.js %{buildroot}%{_datadir}/%{name}/qml/js/
install -m 644 qml/icons/*.svg qml/icons/*.png %{buildroot}%{_datadir}/%{name}/qml/icons/
install -d %{buildroot}%{_datadir}/%{name}/python
install -m 644 qml/harbour-fishedin.qml %{buildroot}%{_datadir}/%{name}/qml/
install -m 644 qml/pages/*.qml %{buildroot}%{_datadir}/%{name}/qml/pages/
# The web pages once more, for the newer web engine where it is installed
# (see newEngine in qml/harbour-fishedin.qml).
for page in WebPage LoginPage; do
    sed -e 's/^import Sailfish\.WebView /import SailfishNext153.WebView /' \
        -e 's/^import Sailfish\.WebEngine /import SailfishNext153.WebEngine /' \
        qml/pages/$page.qml > %{buildroot}%{_datadir}/%{name}/qml/pages/${page}153.qml
    chmod 644 %{buildroot}%{_datadir}/%{name}/qml/pages/${page}153.qml
done
install -m 644 qml/components/*.qml %{buildroot}%{_datadir}/%{name}/qml/components/
install -m 644 qml/cover/*.qml %{buildroot}%{_datadir}/%{name}/qml/cover/
install -m 644 python/*.py python/*.json %{buildroot}%{_datadir}/%{name}/python/
install -D -m 644 harbour-fishedin.desktop %{buildroot}%{_datadir}/applications/%{name}.desktop
for s in 86 108 128 172; do
    install -D -m 644 icons/$s.png %{buildroot}%{_datadir}/icons/hicolor/${s}x${s}/apps/%{name}.png
done

# The background service.
install -D -m 755 %{service_binary} %{buildroot}%{_bindir}/fishedin-service
install -D -m 644 service/data/fishedin-service.service %{buildroot}%{_userunitdir}/fishedin-service.service
install -d %{buildroot}%{_userunitdir}/user-session.target.wants
ln -s ../fishedin-service.service %{buildroot}%{_userunitdir}/user-session.target.wants/fishedin-service.service
install -D -m 644 service/data/fr.solodki.harbour-fishedin.service %{buildroot}%{_datadir}/dbus-1/services/fr.solodki.harbour-fishedin.service

# In %posttrans, not %post: when this package replaces the former
# fishedin-service package, that one's removal script stops the service
# after %post has run.
%posttrans
if command -v systemctl-user >/dev/null 2>&1; then
    systemctl-user daemon-reload >/dev/null 2>&1 || :
    systemctl-user restart fishedin-service.service >/dev/null 2>&1 || :
fi
exit 0

%preun
if [ "$1" -eq 0 ] && command -v systemctl-user >/dev/null 2>&1; then
    systemctl-user stop fishedin-service.service >/dev/null 2>&1 || :
fi
exit 0

%files
%license LICENSE
%{_datadir}/%{name}
%{_datadir}/applications/%{name}.desktop
%{_datadir}/icons/hicolor/*/apps/%{name}.png
%{_bindir}/fishedin-service
%{_userunitdir}/fishedin-service.service
%{_userunitdir}/user-session.target.wants/fishedin-service.service
%{_datadir}/dbus-1/services/fr.solodki.harbour-fishedin.service

%changelog
* Tue Dec 22 2026 Boris Solodki <solboki@solodki.fr> - 0.6.0-1
- Company pages: follow, job offers, people, posts. Fixes the error page behind a company in the feed.
- Profiles: the logo of a position or a diploma opens the company or the school.
- Search appearances on a page of the application.

* Tue Dec 22 2026 Boris Solodki <solboki@solodki.fr> - 0.5.1-1
- Links to LinkedIn tapped in other applications open in FishedIn.

* Mon Dec 21 2026 Boris Solodki <solboki@solodki.fr> - 0.5.0-1
- New post, repost (as it is or with your thoughts), deleting your own posts and reposts.
- Posts sent to contacts in a private message, with a preview in the conversation.
- FishedIn in the sharing menu of Sailfish OS: links, pictures and documents to contacts.
- "My profile" in the menu; cover picture on profiles; portrait fixes.
- A message is notified once.

* Sun Dec 20 2026 Boris Solodki <solboki@solodki.fr> - 0.4.0-1
- Posts: LinkedIn's six reactions, and a reaction can be removed.
- Profiles: logos of companies and schools, the member's activity, shortened About text.
- A tap on a picture opens the profile.

* Sat Dec 19 2026 Boris Solodki <solboki@solodki.fr> - 0.3.4-1
- The background service starts again after the update from two packages.
- Notifications carry the icon of FishedIn.

* Sat Dec 19 2026 Boris Solodki <solboki@solodki.fr> - 0.3.3-1
- One package: the background service is part of harbour-fishedin.
- Settings: switch for the notifications while the application is closed.

* Sat Dec 19 2026 Boris Solodki <solboki@solodki.fr> - 0.3.2-1
- New application icon.

* Sat Dec 19 2026 Boris Solodki <solboki@solodki.fr> - 0.3.1-1
- No empty band above the bar of the older game pages.

* Sat Dec 19 2026 Boris Solodki <solboki@solodki.fr> - 0.3.0-1
- 46 languages, newer web engine where installed, games fixes.

* Fri Dec 18 2026 Boris Solodki <solboki@solodki.fr> - 0.2.0-1
- All sections in the pull-down menu, configurable bottom bar.

* Fri Dec 18 2026 Boris Solodki <solboki@solodki.fr> - 0.1.0-1
- First version: messaging, feed, notifications, search, profiles, games.
