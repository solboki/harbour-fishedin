#!/bin/sh
# Builds the Sailfish OS packages (one RPM per architecture) and the source
# archive in dist/.
# Run it on a Debian or Ubuntu computer:
#   sudo apt install rpm qttools5-dev-tools
# GitHub Actions runs it too (.github/workflows/build-rpm.yml). RELEASE, when
# set, replaces the package Release (test builds: 0.ci<run number>).
set -e
cd "$(dirname "$0")"
V=$(awk '/^Version:/ {print $2}' rpm/harbour-fishedin.spec)
R=${RELEASE:-$(awk '/^Release:/ {print $2}' rpm/harbour-fishedin.spec | sed 's/.*:\([0-9]*\)}$/\1/')}
TOP=$(pwd)

# The version shown in the application must be the one of the package.
grep -q "readonly property string version: \"$V\"" qml/harbour-fishedin.qml || {
    echo "qml/harbour-fishedin.qml does not say version $V" >&2; exit 1; }

# The translations are compiled here (Qt's lrelease) and the package takes
# the result. Chinese and Hong Kong files are also given the other names
# Qt may look for, depending on how the phone names its locale.
LRELEASE=$(command -v lrelease || command -v lrelease-qt5 || echo /usr/lib/qt5/bin/lrelease)
rm -rf build-qm
mkdir build-qm
for ts in translations/*.ts; do
    "$LRELEASE" -silent "$ts" -qm "build-qm/$(basename "${ts%.ts}").qm"
done
for pair in zh_Hans:zh zh_Hans:zh_CN zh_Hans:zh_SG zh_Hant:zh_TW zh_Hant:zh_MO zh_HK:zh_Hant_HK; do
    cp "build-qm/harbour-fishedin-${pair%%:*}.qm" "build-qm/harbour-fishedin-${pair##*:}.qm"
done

rm -rf dist rpmbuild
mkdir -p dist rpmbuild/SOURCES
tar --transform "s,^\.,harbour-fishedin-$V," \
    --exclude=./dist --exclude=./rpmbuild --exclude=./.git \
    --exclude=./.github --exclude='__pycache__' --exclude=./service/target \
    -czf "rpmbuild/SOURCES/harbour-fishedin-$V.tar.gz" .
cp "rpmbuild/SOURCES/harbour-fishedin-$V.tar.gz" dist/
# One package per architecture: the application itself is the same on all,
# the background service is a compiled program. Its binaries are built
# beforehand (see the workflow) and given as  <rpm arch>=<binary>  arguments:
#   ./make-dist.sh aarch64=service/target/aarch64-unknown-linux-gnu/release/fishedin-service
# gzip payload: readable by the rpm of every Sailfish OS release.
# --nodeps: the dependencies are those of Sailfish OS, not of this computer.
[ $# -gt 0 ] || { echo "usage: $0 <rpm arch>=<service binary> ..." >&2; exit 1; }
for pair in "$@"; do
    ARCH=${pair%%=*}
    BIN=$(readlink -f "${pair#*=}")
    [ -f "$BIN" ] || { echo "no service binary for $ARCH" >&2; exit 1; }
    rpmbuild --define "_topdir $TOP/rpmbuild" --define "release_override $R" \
        --define "service_binary $BIN" \
        --define "_binary_payload w9.gzdio" --target "$ARCH" --nodeps -bb rpm/harbour-fishedin.spec
    cp "rpmbuild/RPMS/$ARCH/harbour-fishedin-$V-$R.$ARCH.rpm" dist/
done
rm -rf rpmbuild build-qm
ls -l dist
