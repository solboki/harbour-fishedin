%{!?_userunitdir: %global _userunitdir /usr/lib/systemd/user}
Name:       fishedin-service
Summary:    Background notifications for FishedIn
Version:    0.1.1
Release:    %{?release_override}%{!?release_override:1}
License:    AGPLv3+
URL:        https://github.com/solboki/harbour-fishedin
Requires:   harbour-fishedin
AutoReqProv: no

# The binary is built beforehand (cross-compiled by the workflow): nothing to compile,
# strip or post-process here. make-service-rpm.sh passes its path and the
# source folder.
%global __os_install_post %{nil}
%global debug_package %{nil}

%description
Keeps LinkedIn's realtime stream open with the session of the FishedIn
application and shows a system notification for each message received
while the application is closed. Separate from harbour-fishedin because
the Jolla store does not accept background services.

%prep

%build

%install
install -D -m 755 %{service_binary} %{buildroot}%{_bindir}/fishedin-service
install -D -m 644 %{service_source}/data/fishedin-service.service %{buildroot}%{_userunitdir}/fishedin-service.service
install -d %{buildroot}%{_userunitdir}/user-session.target.wants
ln -s ../fishedin-service.service %{buildroot}%{_userunitdir}/user-session.target.wants/fishedin-service.service
install -D -m 644 %{service_source}/data/fr.solodki.harbour-fishedin.service %{buildroot}%{_datadir}/dbus-1/services/fr.solodki.harbour-fishedin.service

%post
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
%{_bindir}/fishedin-service
%{_userunitdir}/fishedin-service.service
%{_userunitdir}/user-session.target.wants/fishedin-service.service
%{_datadir}/dbus-1/services/fr.solodki.harbour-fishedin.service

%changelog
* Fri Dec 18 2026 Boris Solodki <solboki@solodki.fr> - 0.1.0-1
- First version: notifications of LinkedIn messages while FishedIn is closed.
