#!/bin/bash
# Builds Chamonitor, puts it in Applications (replacing an older copy) and opens it.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build-app.sh
pkill -x Chamonitor || true
sleep 1
rm -rf /Applications/Chamonitor.app
ditto dist/Chamonitor.app /Applications/Chamonitor.app
open /Applications/Chamonitor.app
echo "Installed in Applications."
