#!/usr/bin/env bash
# Start the Supersonic product website on 127.0.0.1. Prints the run directory on stdout.
# Logs and readiness details go to stderr and into the run directory.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../../../.." && pwd)"
WEBSITE="$ROOT/website"
RUN_ROOT="/tmp/supersonic-website-verify"
RUN_DIR="${VERIFY_RUN_DIR:-$RUN_ROOT/run-$(date -u +%Y%m%dT%H%M%SZ)}"

if [[ "$RUN_DIR" != "$RUN_ROOT"/* ]]; then
  echo "VERIFY_RUN_DIR must be under $RUN_ROOT" >&2
  exit 1
fi
if [[ -e "$RUN_DIR" ]]; then
  echo "run directory already exists: $RUN_DIR" >&2
  exit 1
fi
if [[ ! -x "$WEBSITE/node_modules/.bin/vite" ]]; then
  echo "Vite is not installed. From $WEBSITE run: npm ci" >&2
  exit 1
fi

mkdir -p "$RUN_DIR/evidence"
echo "run directory: $RUN_DIR" >&2
# The probe socket is closed before Vite binds. --strictPort makes a port taken
# in that gap fail the launch instead of moving Vite to another port.
PORT="$(node -e 'const net=require("net"); const s=net.createServer(); s.listen(0,"127.0.0.1",()=>{console.log(s.address().port); s.close();});')"

vite_pid=""
launch_ok=0
stop_vite() {
  if [[ -z "${vite_pid:-}" ]]; then
    return 0
  fi
  local members
  members="$(ps -o pid= -s "$vite_pid" 2>/dev/null || true)"
  kill -- "-$vite_pid" 2>/dev/null || true
  if [[ -n "$members" ]]; then
    # shellcheck disable=SC2086
    kill $members 2>/dev/null || true
  fi
  local _i
  for _i in 1 2 3 4 5; do
    if ! kill -0 "$vite_pid" 2>/dev/null && [[ -z "$(ps -o pid= -s "$vite_pid" 2>/dev/null || true)" ]]; then
      return 0
    fi
    sleep 0.2
  done
  kill -9 -- "-$vite_pid" 2>/dev/null || true
  members="$(ps -o pid= -s "$vite_pid" 2>/dev/null || true)"
  if [[ -n "$members" ]]; then
    # shellcheck disable=SC2086
    kill -9 $members 2>/dev/null || true
  fi
}
on_exit() {
  local status=$?
  if [[ "$launch_ok" != 1 ]]; then
    stop_vite || true
  fi
  exit "$status"
}
trap on_exit EXIT

vite_pid="$(python3 "$SCRIPT_DIR/lib/spawn-session.py" \
  "$RUN_DIR/vite.log" \
  "$WEBSITE" \
  npm run dev -- --host 127.0.0.1 --port "$PORT" --strictPort)"
echo "$vite_pid" >"$RUN_DIR/vite.pid"

ready=0
for _ in $(seq 1 60); do
  if ! kill -0 "$vite_pid" 2>/dev/null; then
    echo "vite exited before it became usable. Log:" >&2
    tail -n 60 "$RUN_DIR/vite.log" >&2 || true
    exit 1
  fi
  # curl's connection-refused line is expected until Vite listens. Readiness is the greps below.
  if curl -fsS --max-time 2 "http://127.0.0.1:${PORT}/" -o "$RUN_DIR/evidence/launch-index.html" 2>/dev/null \
    && grep -F 'id="investigation-workspace"' "$RUN_DIR/evidence/launch-index.html" >/dev/null \
    && grep -F 'Supersonic — World Chain execution intelligence' "$RUN_DIR/evidence/launch-index.html" >/dev/null \
    && curl -fsS --max-time 2 "http://127.0.0.1:${PORT}/src/main.js" -o "$RUN_DIR/launch-main.js" 2>/dev/null \
    && grep -F 'initStory' "$RUN_DIR/launch-main.js" >/dev/null \
    && curl -fsS --max-time 2 "http://127.0.0.1:${PORT}/src/investigation.js" -o "$RUN_DIR/launch-investigation.js" 2>/dev/null \
    && grep -F 'SYNTHETIC TX A' "$RUN_DIR/launch-investigation.js" >/dev/null; then
    ready=1
    break
  fi
  sleep 0.5
done

if [[ "$ready" != "1" ]]; then
  echo "website did not become usable on 127.0.0.1:${PORT}. Log:" >&2
  tail -n 60 "$RUN_DIR/vite.log" >&2 || true
  exit 1
fi

node "$SCRIPT_DIR/lib/assert-local-bind.mjs" "$PORT" >"$RUN_DIR/vite-bind.json"

cat >"$RUN_DIR/session.env" <<EOF
RUN_DIR='$RUN_DIR'
PORT='$PORT'
BASE_URL='http://127.0.0.1:$PORT'
EOF

BASE_URL="http://127.0.0.1:${PORT}" \
PORT="$PORT" \
VITE_PID="$vite_pid" \
EVIDENCE="$RUN_DIR/evidence/launch.json" \
node --input-type=module -e '
import { writeFileSync } from "node:fs";
const report = {
  ready: true,
  baseUrl: process.env.BASE_URL,
  port: Number(process.env.PORT),
  pid: Number(process.env.VITE_PID),
  markers: [
    "id=investigation-workspace",
    "title Supersonic — World Chain execution intelligence",
    "src/main.js contains initStory",
    "src/investigation.js contains SYNTHETIC TX A"
  ],
  note: "HTTP document and module graph responded. Rendered DOM is checked by doctor.mjs. This is the product website, not a chain or payment service."
};
writeFileSync(process.env.EVIDENCE, JSON.stringify(report, null, 2) + "\n");
'

launch_ok=1
echo "website ready at http://127.0.0.1:${PORT} pid ${vite_pid}" >&2
echo "$RUN_DIR"
