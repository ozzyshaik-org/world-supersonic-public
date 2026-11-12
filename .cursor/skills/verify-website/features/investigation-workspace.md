# Investigation workspace

The workspace is the product moment on the page: a visitor picks a synthetic derived lead and reads a six-step call graph plus two labelled response examples.

## Sub-features

- Filter the finding list with All, Arbitrage, or Sandwich (`[data-filter]`).
- Select one finding (`[data-finding]`). The lead title, kind, transaction, and block update together.
- Move through the six call-graph steps with the scrubber (`#trace-scrubber`) or Play (`#trace-play`).
- Switch between the call graph and the response panel (`[data-trace-view="graph"]`, `[data-trace-view="response"]`).
- The response panel shows a one-item `/v1/mev/analytics`-shaped array (`#derived-response-json`) and SGIP meta (`#sgip-response-json`). Copy (`#copy-response`) is optional.

## How to get to it (user POV)

From the top of the site, follow **Workspace** in the header, or **Try the investigation workspace** under the story, or open the page at `#product`. The panel is labelled `SUPERSONIC / INVESTIGATION WORKSPACE` and carries the badge `SYNTHETIC PRODUCT PREVIEW`.

On a fresh load the selected lead is Synthetic transaction A (`SYNTHETIC TX A`, `SAMPLE BLOCK 001`, `ARBITRAGE CANDIDATE`), the filter is All, and the graph is on step `1 / 6` with the explanation `Entry call opens the synthetic execution path.`

## Driving it with Chrome DevTools Protocol

After launch and `browser.sh` from `../SKILL.md`:

```bash
node .cursor/skills/verify-website/scripts/drive-investigation.mjs
```

The script opens `BASE_URL/#product` at 1280×1400, which is wide enough for the desktop workspace. It then:

1. Reads the initial lead and expects findings `A`, `B`, `C`, and `D`.
2. Clicks `[data-filter="sandwich"]`. The list becomes `B` and `D`. Because A is not a sandwich row, the page selects B: title `Synthetic transaction B`, transaction `SYNTHETIC TX B`, block `SAMPLE BLOCK 002`, kind `SANDWICH CANDIDATE`.
3. Clicks `[data-finding="D"]`. Title `Synthetic transaction D`, transaction `SYNTHETIC TX D`, block `SAMPLE BLOCK 004`, step resets to `1 / 6`, explanation `The synthetic lead begins with an entry call.`
4. Clicks `#trace-scrubber`, presses Home, then presses ArrowRight three times. Step `4 / 6`, explanation `A pool interaction supplies the next execution context.`
5. Clicks `#trace-tab-response`. The graph panel is hidden and `#derived-response-json` parses as:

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

`#sgip-response-json` parses as `{"tx_hash":"SYNTHETIC TX D","total_traces":6,"unique_addresses":6}`.

The badge still contains `SYNTHETIC PRODUCT PREVIEW`, and the evidence list still contains `Not issued in preview`. The script writes `$VERIFY_RUN_DIR/evidence/investigation.json` and `investigation.png`. Exit 0 means every visible string matched. Exit 1 means the journey failed; the JSON names the failed check.

## Gotchas

- The four findings are compiled into the page. All, Arbitrage, and Sandwich each match at least one row. A journey that expects the empty copy `No synthetic records match this filter.` fails on this seed. Do not remove a finding to force that state.
- Changing the filter while the current lead is hidden selects the first remaining row. That is why Sandwich leaves B selected before D is clicked.
- `#copy-response` asks the clipboard for permission. Headless Chrome often leaves the label on `Select JSON to copy`. The oracle is the JSON text in the two `<code>` elements, not the button label.
- Below 600px the graph uses the compact coordinates. Drive at 1280×1400 so the assertion is about the lead, not the SVG layout.
- Play (`#trace-play`) advances on a timer (700ms, or 1100ms when `prefers-reduced-motion` is set) and stops on the last step. The shipped journey uses the scrubber so the step is exact.
- The payment line reads `Not issued in preview`. A journey that expects a transaction hash from World Chain, an HTTP 402, or a Gateway transfer fails because this page never sends one. Record that failure. Do not replace the panel with a fixture that pretends a payment ran.
