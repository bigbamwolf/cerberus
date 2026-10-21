#!/bin/bash
# Launch a SECOND Chrome instance carrying your logged in session, with a CDP
# remote debugging port that Playwright, agent-browser and browser-use attach to.
#
# WHY a clone: Chrome 136+ silently ignores --remote-debugging-port when the
# --user-data-dir is the live default profile, and that profile is locked while
# your main Chrome is open. So the profile is cloned into an isolated dir and the
# debug port opens on THE COPY. Your running Chrome is never touched.
#
# Config (all optional):
#   CERBERUS_CHROME        path to the Chrome binary
#   CERBERUS_SRC_PROFILE   Chrome user data dir to clone from
#   CERBERUS_PROFILE_NAME  profile directory inside it (default "Default")
#   CERBERUS_CLONE_DIR     where the throwaway clone lives
set -euo pipefail

PORT="${1:-${CERBERUS_PORT:-9222}}"
PROFILE_NAME="${CERBERUS_PROFILE_NAME:-Default}"
DST="${CERBERUS_CLONE_DIR:-${TMPDIR:-/tmp}/cerberus-cdp-profile}"

case "$(uname -s)" in
  Darwin)
    SRC_DEFAULT="$HOME/Library/Application Support/Google/Chrome"
    CHROME_DEFAULT="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" ;;
  *)
    SRC_DEFAULT="$HOME/.config/google-chrome"
    CHROME_DEFAULT="$(command -v google-chrome || command -v google-chrome-stable || echo google-chrome)" ;;
esac
SRC="${CERBERUS_SRC_PROFILE:-$SRC_DEFAULT}"
CHROME="${CERBERUS_CHROME:-$CHROME_DEFAULT}"

[ -d "$SRC/$PROFILE_NAME" ] || { echo "[launch] source profile not found: $SRC/$PROFILE_NAME" >&2; exit 1; }
case "$DST" in
  ""|"/"|"$HOME"|"$SRC") echo "[launch] refusing unsafe clone dir: $DST" >&2; exit 1 ;;
esac

echo "[launch] cloning $PROFILE_NAME profile -> $DST (isolated debug profile)"
rm -rf "$DST"
mkdir -p "$DST/$PROFILE_NAME"
rsync -a "$SRC/Local State" "$DST/Local State"
rsync -a \
  --exclude 'Cache' --exclude 'Code Cache' --exclude 'GPUCache' \
  --exclude 'Service Worker' --exclude 'Application Cache' \
  --exclude 'IndexedDB' --exclude 'Extensions' \
  "$SRC/$PROFILE_NAME/" "$DST/$PROFILE_NAME/"
rm -f "$DST/SingletonLock" "$DST/SingletonCookie" "$DST/SingletonSocket" 2>/dev/null || true

echo "[launch] starting debug Chrome on port $PORT"
"$CHROME" \
  --remote-debugging-port="$PORT" \
  --user-data-dir="$DST" \
  --profile-directory="$PROFILE_NAME" \
  --no-first-run --no-default-browser-check \
  --disable-popup-blocking \
  --restore-last-session=false \
  "about:blank" >/dev/null 2>&1 &

echo "[launch] pid $! ; waiting for CDP endpoint..."
for _ in $(seq 1 30); do
  if curl -s "http://127.0.0.1:$PORT/json/version" >/dev/null 2>&1; then
    echo "[launch] CDP up on http://127.0.0.1:$PORT"
    curl -s "http://127.0.0.1:$PORT/json/version" | python3 -c "import sys,json;print('  ',json.load(sys.stdin).get('Browser'))"
    exit 0
  fi
  sleep 0.5
done
echo "[launch] ERROR: CDP endpoint did not come up" >&2
exit 1
