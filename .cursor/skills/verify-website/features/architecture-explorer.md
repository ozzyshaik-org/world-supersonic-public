# Architecture explorer

The explorer is a five-step pipeline. Choosing a step replaces the detail panel's kicker, title, copy, output, and boundary. It does not query ClickHouse or a node.

## Sub-features

- `exex` (`#stage-exex`): kicker `INSIDE THE NODE`, title `Tap execution where it commits.`, output `nodestream.proto`.
- `tank` (`#stage-tank`): kicker `INGEST + HEAL + DERIVE`, title `Preserve the raw. Derive the useful.`, output `world_* raw tables + api_* views`.
- `store` (`#stage-store`): kicker `OPERATOR-CONTROLLED DATA`, title `Keep the evidence queryable.`, output `ClickHouse + Valkey`.
- `api` (`#stage-api`): kicker `PROGRAMMABLE ACCESS`, title `Serve findings where agents can use them.`, output `REST /v1/* + WebSocket /ws`.
- `sgip` (`#stage-sgip`): kicker `INVESTIGATION SURFACE`, title `Move from a row to its execution graph.`, output `/api/tx/{tx_hash}`.

The boundary under SGIP includes `the decompiler that produces them is not part of the public repository`.

## How to get to it (user POV)

Use **Architecture** in the header or open `#architecture`. The heading's textContent is `One path from committedblock to evidence.` The markup breaks the line with `<br>` and has no space after `committed`. The first step, Reth ExEx, is selected on load. The detail panel is `#stage-detail`.

Under the pipeline, the page shows dated figures (about 17.6B call traces, 720M transactions, 30B rows) introduced as `DATED OPERATOR MEASUREMENT` and `Self-reported, read-only production measurements from 24 October 2026`. They are not live counters.

## Driving it with Chrome DevTools Protocol

Open `BASE_URL/#architecture` at 1280×900 with `openPage` from `../scripts/lib/cdp.mjs`. Wait until `#stage-title` is `Tap execution where it commits.` and `[data-stage="exex"]` has `aria-selected="true"`.

Click `[data-stage="sgip"]`. Then:

- `#stage-kicker` is `INVESTIGATION SURFACE`
- `#stage-title` is `Move from a row to its execution graph.`
- `#stage-output` is `/api/tx/{tx_hash}`
- `#stage-boundary` contains `decompiler that produces them is not part of the public repository`
- `[data-stage="sgip"]` has `aria-selected="true"` and `[data-stage="exex"]` has `aria-selected="false"`
- `#stage-detail` `aria-labelledby` is `stage-sgip`

The strings are the `stages.sgip` object in `website/src/main.js`.

## Gotchas

- The measurement numbers are static copy. A journey that waits for them to tick fails because nothing on this page updates them.
- Selecting API or SGIP does not open a socket to `:8081`, `:8090`, `:8091`, or `:8095`. The outputs are labels. A journey that expects those services to answer fails until those processes are actually running, and this page is not a substitute for that run.
- Arrow keys move the selected stage while focus is in `.pipeline`. Click the stage button when the journey needs a specific layer.
