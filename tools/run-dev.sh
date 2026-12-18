#!/bin/sh
# Runs the application from this source tree, without installing the RPM.
# Used by the "FishedIn (essai)" launcher; the log of the last run is kept
# in ~/.cache/fr.solodki/fishedin/run.log.
cd "$(dirname "$0")/.." || exit 1
mkdir -p "$HOME/.cache/fr.solodki/fishedin"
export QT_LOGGING_TO_CONSOLE=1 FISHEDIN_DEBUG=1
exec qmlscene qml/fishedin.qml > "$HOME/.cache/fr.solodki/fishedin/run.log" 2>&1
