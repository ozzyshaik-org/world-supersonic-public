#!/usr/bin/env bash
# Start one headless Chrome for this run. Debugging listens on 127.0.0.1 only.
# Requires VERIFY_RUN_DIR from launch.sh. Prints nothing on success except a stderr line.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN_ROOT="/tmp/supersonic-website-verify"
RUN_DIR="${VERIFY_RUN_DIR:-}"

if [[ -z "$RUN_DIR" || "$RUN_DIR" != "$RUN_ROOT"/* ]]; then
  echo "Set VERIFY_RUN_DIR to the directory launch.sh printed." >&2
  exit 1
fi
if [[ ! -f "$RUN_DIR/session.env" ]]; then
  echo "missing $RUN_DIR/session.env" >&2
  exit 1
fi
if [[ -f "$RUN_DIR/chrome.pid" ]] && kill -0 "$(cat "$RUN_DIR/chrome.pid")" 2>/dev/null; then
  echo "chrome is already recorded for this run" >&2
  exit 1
fi

# Use the distro Chrome launcher, which execs the ELF browser. Do not use
# /usr/local/bin/google-chrome when that path is a VM wrapper: it injects
# --no-sandbox, a shared profile, and --remote-debugging-port=9399.
if [[ -x /usr/bin/google-chrome-stable ]]; then
  CHROME=/usr/bin/google-chrome-stable
elif [[ -x /opt/google/chrome/chrome ]]; then
  CHROME=/opt/google/chrome/chrome
else
  echo "google-chrome-stable is not installed" >&2
  exit 1
fi

PROFILE="$RUN_DIR/chrome-profile"
rm -rf "$PROFILE"
mkdir -p "$PROFILE"

# Chrome keeps its sandbox. Background update checks are disabled so doctor
# sees the page's own requests.
chrome_pid="$(python3 "$SCRIPT_DIR/lib/spawn-session.py" \
  "$RUN_DIR/chrome.log" \
  "$RUN_DIR" \
  "$CHROME" \
  --headless=new \
  --disable-gpu \
  --no-first-run \
  --no-default-browser-check \
  --disable-background-networking \
  --disable-component-update \
  --disable-sync \
  --disable-default-apps \
  --user-data-dir="$PROFILE" \
  --remote-debugging-address=127.0.0.1 \
  --remote-debugging-port=0 \
  --remote-allow-origins=* \
  about:blank)"
echo "$chrome_pid" >"$RUN_DIR/chrome.pid"

debug_port=""
for _ in $(seq 1 40); do
  if ! kill -0 "$chrome_pid" 2>/dev/null; then
    echo "chrome exited before DevTools came up. Log:" >&2
    tail -n 40 "$RUN_DIR/chrome.log" >&2 || true
    exit 1
  fi
  if [[ -f "$PROFILE/DevToolsActivePort" ]]; then
    debug_port="$(head -n 1 "$PROFILE/DevToolsActivePort")"
    break
  fi
  sleep 0.25
done

if [[ -z "$debug_port" ]]; then
  echo "chrome did not write DevToolsActivePort. Log:" >&2
  tail -n 40 "$RUN_DIR/chrome.log" >&2 || true
  exit 1
fi

node "$SCRIPT_DIR/lib/assert-local-bind.mjs" "$debug_port" >"$RUN_DIR/chrome-bind.json"
# The stable launcher is a short shell script that execs the browser. Wait until
# that exec has replaced the recorded pid, then reject a sandboxed-off wrapper.
for _ in $(seq 1 20); do
  tr '\0' '\n' <"/proc/${chrome_pid}/cmdline" >"$RUN_DIR/chrome.cmdline" || true
  if grep -q 'chrome' "$RUN_DIR/chrome.cmdline" && ! grep -q 'bash' "$RUN_DIR/chrome.cmdline"; then
    break
  fi
  sleep 0.1
done
if grep -qx -- '--no-sandbox' "$RUN_DIR/chrome.cmdline" || grep -qx -- '--remote-debugging-port=9399' "$RUN_DIR/chrome.cmdline"; then
  echo "chrome cmdline is the VM wrapper, not the sandboxed browser. See $RUN_DIR/chrome.cmdline" >&2
  kill -- "-$chrome_pid" 2>/dev/null || kill "$chrome_pid" 2>/dev/null || true
  exit 1
fi
printf "CHROME_DEBUG_PORT='%s'\nCHROME_PID='%s'\n" "$debug_port" "$chrome_pid" >>"$RUN_DIR/session.env"
echo "chrome ready pid ${chrome_pid} devtools 127.0.0.1:${debug_port}" >&2
