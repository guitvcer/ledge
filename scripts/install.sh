#!/bin/bash
# Replaces /Applications/Ledge.app with the fresh build and restarts it.
# Pass --no-launch to install without opening it.
set -euo pipefail
cd "$(dirname "$0")/.."

pkill -x Ledge 2>/dev/null || true
rm -rf /Applications/Ledge.app
cp -R build/Ledge.app /Applications/Ledge.app
if [[ "${1:-}" == "--no-launch" ]]; then
    echo "Installed /Applications/Ledge.app"
else
    open /Applications/Ledge.app
    echo "Installed and launched /Applications/Ledge.app"
fi
