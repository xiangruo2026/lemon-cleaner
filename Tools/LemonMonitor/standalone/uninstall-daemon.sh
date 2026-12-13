#!/bin/bash
# Remove only the root helper installed by install-daemon.sh.
# Leaves LemonMonitor.app and the rest of /Library/Application Support/Lemon in place.
set -euo pipefail

if [[ "$(id -u)" -ne 0 ]]; then
  echo "Re-run: sudo \"$0\""
  exit 1
fi

LABEL="com.tencent.LemonDaemon"
launchctl bootout "system/${LABEL}" 2>/dev/null || true
rm -f "/Library/LaunchDaemons/com.tencent.Lemon.plist"
rm -f "/Library/Application Support/Lemon/LemonDaemon"
rm -f "/Library/Application Support/Lemon/standalone-monitor"
echo "Removed ${LABEL}. The menu bar app can stay for memory, disk, and network."
