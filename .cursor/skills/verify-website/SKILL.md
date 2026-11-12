---
name: verify-website
description: >-
  Launch the Supersonic product website (website/, Vite, browser UI) on
  127.0.0.1, check that the rendered page is worth driving, and exercise a
  user-facing feature with Chrome DevTools Protocol. Use when a change touches
  the product site, its investigation workspace, story, pitch mode, architecture
  explorer, or technical blueprints, and evidence of the real page is required.
  Do not use for rpc-gateway, SGIP, ClickHouse, the edge WebSocket, or any
  payment, identity, or chain flow.
---

# Verify the Supersonic product website

The public user surface in this repository is the product website in `website/`. A visitor opens it in a browser. It is a frontend-only Vite app: synthetic investigation copy, no account, no database, and no call to a chain, a seller, Circle Gateway, or World ID. Driving it does not produce Arc, Circle, or live World Chain evidence.

Other surfaces (not this skill): `cmd/rpc-gateway` (`:8081`), `cmd/api` (`:8090`), `edge` (`:8091`), and `sgip` (`:8095`) need ClickHouse, and the gateway and API also need Valkey. `tank-engine` needs a live ExEx socket. Those processes are not started here. Treat a journey that needs them as **NOT_RUN** until that stack is actually up on loopback. Do not bind them on a public address, and do not substitute the website's synthetic JSON for their responses.

Two website instances can run side by side. Each `launch.sh` picks its own port and its own directory under `/tmp/supersonic-website-verify/`. The server stores nothing. Browser state is per Chrome profile, and each run has its own profile.

## Launch

From the repository root, with Node.js 22.12 or newer:

```bash
cd website && npm ci && cd ..
RUN_DIR="$(.cursor/skills/verify-website/scripts/launch.sh)"
export VERIFY_RUN_DIR="$RUN_DIR"
.cursor/skills/verify-website/scripts/browser.sh
```

`npm ci` installs the locked website dependencies. There is no data directory, migration, or seed. Every page load starts from the synthetic records compiled into `website/src/investigation.js`.

Unset `VERIFY_RUN_DIR` before `launch.sh` when the previous run should stay untouched. If that variable is already set, `launch.sh` uses it as the run directory and exits when the directory exists.

`launch.sh` runs `npm run dev -- --host 127.0.0.1 --port $PORT --strictPort` from `website/`, where `PORT` is a free port bound on `127.0.0.1` before Vite starts. Readiness is not "the port accepted a connection". The script waits until all of these are true:

- `GET /` returns the document that contains `id="investigation-workspace"` and the title `Supersonic — World Chain execution intelligence`
- `GET /src/main.js` returns the module that contains `initStory`
- `GET /src/investigation.js` returns the module that contains `SYNTHETIC TX A`
- the listen socket for that port is loopback only (`scripts/lib/assert-local-bind.mjs`)

Stdout is only the run directory. The Vite log is `$VERIFY_RUN_DIR/vite.log`. `$VERIFY_RUN_DIR/session.env` records `PORT` and `BASE_URL` as `http://127.0.0.1:` plus that port. `$VERIFY_RUN_DIR/evidence/launch.json` and `launch-index.html` record the HTTP readiness check.

`browser.sh` starts one headless Chrome and appends `CHROME_DEBUG_PORT` to `session.env`. It uses `/usr/bin/google-chrome-stable` when that binary exists, and otherwise `/opt/google/chrome/chrome`. Call that launcher rather than a shell wrapper that injects `--no-sandbox`, a shared profile, or its own debug port. The browser keeps its sandbox, uses a fresh `--user-data-dir` inside the run directory, and listens for DevTools on `127.0.0.1` only. `browser.sh` refuses a non-loopback debug port, a cmdline that contains `--no-sandbox`, and a debug-port flag other than `--remote-debugging-port=0`. The Chrome log is `$VERIFY_RUN_DIR/chrome.log`. The cmdline is `$VERIFY_RUN_DIR/chrome.cmdline`.

## Doctor

Doctor only loads `BASE_URL/` and reads the rendered DOM, console, and request list. It does not click.

```bash
node .cursor/skills/verify-website/scripts/doctor.mjs
```

Exit 0 means the instance is worth driving. The check fails unless every one of these is true at 1280×900:

- `document.title` is `Supersonic — World Chain execution intelligence`
- `#hero-title em` text is `actually`, and the heading text contains `See what the`, `block`, and `did.`
- `#investigation-workspace` is present and `#finding-list [data-finding="A"]` is rendered
- `#trace-title` is `Synthetic transaction A`, `#trace-kind` is `ARBITRAGE CANDIDATE`, and `#evidence-tx` is `SYNTHETIC TX A`
- `.preview-badge` contains `SYNTHETIC PRODUCT PREVIEW`
- `#pitch-overlay` is hidden
- the workspace footer contains `No payment, identity check, chain query or settlement is executed here.`
- every `http`, `https`, `ws`, and `wss` request from the page uses host `127.0.0.1` or `localhost`
- the page threw no uncaught exception

WebGL may fall back to the static poster. That fallback is caught in `website/src/main.js` and does not by itself fail the doctor. An uncaught exception does. The report is `$VERIFY_RUN_DIR/evidence/doctor.json` and the viewport capture is `doctor.png`.

## Drive

Drive the real controls in `website/index.html` and `website/src/main.js`. The shipped driver for the investigation workspace is:

```bash
node .cursor/skills/verify-website/scripts/drive-investigation.mjs
```

It opens `BASE_URL/#product` at 1280×1400 and performs this journey:

1. Read the initial lead. Expect filter `all`, findings `A B C D`, title `Synthetic transaction A`, transaction `SYNTHETIC TX A`, step `1 / 6`.
2. Click `[data-filter="sandwich"]`. Expect findings `B` and `D`, and the lead to move to `Synthetic transaction B` / `SYNTHETIC TX B` / `SAMPLE BLOCK 002` / `SANDWICH CANDIDATE`. The page selects the first remaining row when the current row is filtered out.
3. Click `[data-finding="D"]`. Expect title `Synthetic transaction D`, transaction `SYNTHETIC TX D`, block `SAMPLE BLOCK 004`, step `1 / 6`, and the explanation `The synthetic lead begins with an entry call.`
4. Click `#trace-scrubber`, press Home, then press ArrowRight three times. Those are real key events. Expect step `4 / 6` and the explanation `A pool interaction supplies the next execution context.`
5. Click `#trace-tab-response`. Expect `#trace-response` visible, `#trace-graph` hidden, and the rendered JSON to be the one-item derived array and the SGIP meta below. Those strings are the oracle; the script does not import `website/src/investigation.js`.

Derived array for D:

```json
[{
  "block_number": 4,
  "tx_hash": "SYNTHETIC TX D",
  "tx_index": 19,
  "mev_type": "sandwich_candidate",
  "extracted_value_wei": "SYNTHETIC ESTIMATE — NOT REALIZED PROFIT",
  "sandwich_victim_tx": "SYNTHETIC VICTIM CONTEXT",
  "ingested_at": "SYNTHETIC TIMESTAMP"
}]
```

SGIP meta for D:

```json
{
  "tx_hash": "SYNTHETIC TX D",
  "total_traces": 6,
  "unique_addresses": 6
}
```

The preview badge must still contain `SYNTHETIC PRODUCT PREVIEW`, and the evidence panel must still contain `Not issued in preview`. Page requests must stay on loopback. There is no server write: Vite only serves files that were already on disk.

The other mapped journeys (story, pitch, architecture, blueprints) use the same Chrome session and `scripts/lib/cdp.mjs` (`openPage`, `click`, `evaluate`). Selectors and the visible strings to expect are in `features/`. Do not drive them through `window.__STORY_STATS__`, `window.__PITCH_STATS__`, or any other page debug hook.

## Evidence

Keep evidence in the run directory, which is outside the repository:

```text
$VERIFY_RUN_DIR/evidence/launch.json
$VERIFY_RUN_DIR/evidence/launch-index.html
$VERIFY_RUN_DIR/evidence/doctor.json
$VERIFY_RUN_DIR/evidence/doctor.png
$VERIFY_RUN_DIR/evidence/investigation.json
$VERIFY_RUN_DIR/evidence/investigation.png
```

`investigation.json` records each action, the DOM before the journey, the DOM after it, the assertion results, and the request URLs. Screenshots are the viewport after the journey (the response panel, scrolled into view). Do not commit this directory. Do not describe it as a live chain, Arc, or Circle Gateway run.

A planted bug confirms the driver fails when the page is wrong. The check used a throwaway copy of `website/src/investigation.js`: finding B's visible kind was changed from `SANDWICH CANDIDATE` to `SANDWICH CANDIDATE BROKEN`, the file was swapped into place only for that run, and the original bytes were restored afterward. Nothing from that copy was committed. With the site launched from that broken file:

```bash
node .cursor/skills/verify-website/scripts/drive-investigation.mjs
```

Exit code: `1`. Failing assertion: `sandwich filter keeps B and D and moves the lead to B`. The filter still listed B and D and the title was still Synthetic transaction B; the kind text no longer matched. The records on that run stayed synthetic preview copy, not a live chain, Arc, or Circle Gateway result.

## Cleanup

```bash
.cursor/skills/verify-website/scripts/cleanup.sh
test -s "$VERIFY_RUN_DIR/evidence/investigation.json"
test -s "$VERIFY_RUN_DIR/evidence/investigation.png"
test -s "$VERIFY_RUN_DIR/evidence/doctor.json"
```

`cleanup.sh` reads the session leaders from `vite.pid` and `chrome.pid` (started by `scripts/lib/spawn-session.py`), signals those sessions, and deletes the pid files. It does not search by process name. It also deletes `$VERIFY_RUN_DIR/chrome-profile` and leaves `$VERIFY_RUN_DIR/evidence/` in place. Run it after every failed attempt as well, so the next launch is not sharing a port or a profile. `launch.sh` refuses a run directory that already exists; start a new one.

Copy the pid numbers out of those files before cleanup. After cleanup the pid files are gone, `kill -0` on the copied pids must fail, and the evidence files above must still be non-empty.

## Helpers

All paths are from the repository root. The shell scripts are executable.

| Script | Invocation | What it does |
|---|---|---|
| `scripts/launch.sh` | `RUN_DIR="$(.cursor/skills/verify-website/scripts/launch.sh)"` | Starts Vite on loopback and waits until the document and module graph are usable |
| `scripts/browser.sh` | `.cursor/skills/verify-website/scripts/browser.sh` | Starts this run's headless Chrome and checks the debug port is loopback |
| `scripts/doctor.mjs` | `node .cursor/skills/verify-website/scripts/doctor.mjs` | Read-only rendered check |
| `scripts/drive-investigation.mjs` | `node .cursor/skills/verify-website/scripts/drive-investigation.mjs` | Drives the investigation workspace journey |
| `scripts/cleanup.sh` | `.cursor/skills/verify-website/scripts/cleanup.sh` | Stops the recorded sessions and keeps evidence |
| `scripts/lib/assert-local-bind.mjs` | `node .cursor/skills/verify-website/scripts/lib/assert-local-bind.mjs PORT` | Exits 1 unless every listen socket on `PORT` is loopback |
| `scripts/lib/spawn-session.py` | used by `launch.sh` and `browser.sh` | Starts a command in a new session and prints the leader pid |
| `scripts/lib/cdp.mjs` | imported by the Node drivers | Page session, click, evaluate, screenshot, loopback request check |
| `scripts/lib/session.mjs` | imported by the Node drivers | Reads `$VERIFY_RUN_DIR/session.env` |

`doctor.mjs` and `drive-investigation.mjs` require `VERIFY_RUN_DIR` under `/tmp/supersonic-website-verify/` and a `CHROME_DEBUG_PORT` written by `browser.sh`.

## Upkeep

When the website's controls or copy drift from this map, run `/maintain-verification-skill`. Update the selectors, the visible strings, and `drive-investigation.mjs` together. A feature file that names a control the page no longer renders is stale; do not weaken a journey so a missing precondition looks like a pass.
