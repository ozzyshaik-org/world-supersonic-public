#!/usr/bin/env bash
# Stop the vite and chrome processes this run started. Evidence files are left in place.
set -euo pipefail

RUN_ROOT="/tmp/supersonic-website-verify"
RUN_DIR="${VERIFY_RUN_DIR:-}"

if [[ -z "$RUN_DIR" || "$RUN_DIR" != "$RUN_ROOT"/* || ! -d "$RUN_DIR" ]]; then
  echo "Set VERIFY_RUN_DIR to a run directory under $RUN_ROOT" >&2
  exit 1
fi

stop_group() {
  local file="$1"
  local pid members
  [[ -f "$file" ]] || return 0
  pid="$(cat "$file")"
  [[ -n "$pid" ]] || return 0
  # Session id equals the leader pid from spawn-session.py. This kills that
  # session only, not every process with a similar name.
  members="$(ps -o pid= -s "$pid" 2>/dev/null || true)"
  if [[ -n "$members" ]] || kill -0 "$pid" 2>/dev/null; then
    kill -- "-$pid" 2>/dev/null || true
    if [[ -n "$members" ]]; then
      # shellcheck disable=SC2086
      kill $members 2>/dev/null || true
    fi
    local _i
    for _i in 1 2 3 4 5 6 7 8 9 10; do
      members="$(ps -o pid= -s "$pid" 2>/dev/null || true)"
      if [[ -z "$members" ]] && ! kill -0 "$pid" 2>/dev/null; then
        break
      fi
      sleep 0.2
    done
    members="$(ps -o pid= -s "$pid" 2>/dev/null || true)"
    if [[ -n "$members" ]]; then
      # shellcheck disable=SC2086
      kill -9 $members 2>/dev/null || true
    fi
    kill -9 -- "-$pid" 2>/dev/null || true
  fi
  rm -f "$file"
}

stop_group "$RUN_DIR/chrome.pid"
stop_group "$RUN_DIR/vite.pid"
rm -rf "$RUN_DIR/chrome-profile"

echo "stopped processes for $RUN_DIR" >&2
echo "evidence directory kept: $RUN_DIR/evidence" >&2
find "$RUN_DIR/evidence" -maxdepth 1 -type f -printf '%f %s\n' >&2
