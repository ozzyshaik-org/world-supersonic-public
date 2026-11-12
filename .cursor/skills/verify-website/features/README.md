# Product website feature map

Surface: the Supersonic product website (`website/`), a local Vite page. These are the user-facing journeys a visitor can complete in the browser without a backend. None of them calls a chain, a seller, or SGIP.

Run `../SKILL.md` (launch, browser, doctor) before driving a feature. Evidence goes to `$VERIFY_RUN_DIR/evidence/` and is kept by cleanup.

| Feature | What the visitor does | File |
|---|---|---|
| Investigation workspace | Filter a synthetic lead, open its call graph, and read the derived JSON and SGIP-shaped meta | [investigation-workspace.md](investigation-workspace.md) |
| Investigation story | Move through Detect, Trace, Verify, and Respond for one synthetic transaction | [investigation-story.md](investigation-story.md) |
| Pitch mode | Open the nine-slide deck, move between slides, and show speaker notes | [pitch-mode.md](pitch-mode.md) |
| Architecture explorer | Select a layer in the public pipeline and read its output and boundary | [architecture-explorer.md](architecture-explorer.md) |
| Technical blueprints | Inspect data lineage, the planned paid sequence, and the planned payment-state rules | [technical-blueprints.md](technical-blueprints.md) |

The shipped end-to-end driver is `../scripts/drive-investigation.mjs` (investigation workspace). The other files name the selectors and the visible text a Chrome DevTools Protocol session should observe.

Journeys that need `rpc-gateway`, `cmd/api`, `edge`, `sgip`, ClickHouse, Valkey, or a World Chain node are **NOT_RUN** for this map. The website does not stand in for them.
