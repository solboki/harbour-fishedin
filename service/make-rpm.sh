#!/bin/sh
# Packages an already built service binary:  make-rpm.sh <rpm arch> <binary>
# e.g.  make-rpm.sh aarch64 target/aarch64-unknown-linux-musl/release/fishedin-service
# The RPM lands in dist/ at the top of the repository.
set -e
ARCH=$1
BIN=$(readlink -f "$2")
cd "$(dirname "$0")/.."
TOP=$(pwd)
V=$(awk '/^Version:/ {print $2}' rpm/fishedin-service.spec)
R=${RELEASE:-1}
grep -q "^version = \"$V\"" service/Cargo.toml || {
    echo "service/Cargo.toml does not say version $V" >&2; exit 1; }
mkdir -p dist
rm -rf rpmbuild-service
rpmbuild --define "_topdir $TOP/rpmbuild-service" --define "release_override $R" \
    --define "service_binary $BIN" --define "service_source $TOP/service" \
    --define "_binary_payload w9.gzdio" --target "$ARCH" --nodeps -bb rpm/fishedin-service.spec
cp rpmbuild-service/RPMS/"$ARCH"/fishedin-service-"$V"-"$R"."$ARCH".rpm dist/
rm -rf rpmbuild-service
ls -l dist
