#!/bin/bash
# Install the root helper LemonMonitor needs for CPU temperature and fan speed.
# The menu bar app does not open AppleSMC itself. See Tools/LemonMonitor/STANDALONE.md.
set -euo pipefail

if [[ "$(id -u)" -ne 0 ]]; then
  echo "CPU temperature and fan speed need the root helper. Re-run: sudo \"$0\""
  exit 1
fi

ROOT="$(cd "$(dirname "$0")" && pwd)"
SUPPORT="/Library/Application Support/Lemon"
DAEMON_DST="${SUPPORT}/LemonDaemon"
PLIST_DST="/Library/LaunchDaemons/com.tencent.Lemon.plist"
MARKER="${SUPPORT}/standalone-monitor"
LABEL="com.tencent.LemonDaemon"

if [[ ! -x "${ROOT}/LemonDaemon" ]]; then
  echo "LemonDaemon is missing next to this script: ${ROOT}/LemonDaemon"
  exit 1
fi
if [[ ! -f "${ROOT}/com.tencent.Lemon.plist" ]]; then
  echo "Launch daemon plist is missing: ${ROOT}/com.tencent.Lemon.plist"
  exit 1
fi

install -d -m 755 "${SUPPORT}"
install -m 755 "${ROOT}/LemonDaemon" "${DAEMON_DST}"
install -m 644 "${ROOT}/com.tencent.Lemon.plist" "${PLIST_DST}"
printf 'LemonMonitor standalone\n' > "${MARKER}"
chown root:wheel "${DAEMON_DST}" "${PLIST_DST}" "${MARKER}"
chmod 644 "${MARKER}"
xattr -d com.apple.quarantine "${DAEMON_DST}" 2>/dev/null || true
xattr -d com.apple.quarantine "${PLIST_DST}" 2>/dev/null || true

launchctl bootout "system/${LABEL}" 2>/dev/null || true
launchctl bootstrap system "${PLIST_DST}"
echo "Installed ${LABEL}. CPU temperature on Mac mini M6 uses the SMC keys in this daemon."
