# Investigation story

Four chapters walk one synthetic transaction from a derived lead to a labelled response. The chapters are Detect, Trace, Verify, and Respond.

## Sub-features

- Chapter 01 Detect (`[data-story-go="0"]`): stage label `01 / DERIVED LEAD`. The visual names `SYNTHETIC TX A` as the selected lead.
- Chapter 02 Trace (`[data-story-go="1"]`): stage label `02 / EXECUTION GRAPH`. The visual keeps the same `SYNTHETIC TX A` and shows `/api/tx/{tx_hash}`.
- Chapter 03 Verify (`[data-story-go="2"]`): stage label `03 / EVIDENCE LINEAGE`. The visual names `world_traces`, `world_logs`, and `world_mev_activity`, and the boundary `Candidate ≠ intent ≠ realized profit`.
- Chapter 04 Respond (`[data-story-go="3"]`): stage label `04 / INSPECTABLE RESPONSE`. The visual includes `"tx_hash": "SYNTHETIC TX A"` and `payment_receipt` / `not issued in preview`.

## How to get to it (user POV)

Use **Story** in the header, **Follow the investigation** on the hero, or open `#story`. The section heading is `A hash tells you where to look.` The progress buttons under the stage read `01 Detect`, `02 Trace`, `03 Verify`, and `04 Respond`.

On a wide layout the sticky stage (`#story-stage`) shows the active chapter. Below 900px that column is hidden and each chapter shows its own `[data-story-mobile]` visual instead.

## Driving it with Chrome DevTools Protocol

Open `BASE_URL/#story` with `openPage` from `../scripts/lib/cdp.mjs` at 1280×900 so `#story-stage` is displayed. Wait until `#story-stage-label` text is `01 / DERIVED LEAD`.

Click `[data-story-go="3"]`. Then read the page:

- `#story-stage-label` text is `04 / INSPECTABLE RESPONSE`
- `[data-story-go="3"]` has `aria-pressed="true"`, and the other three story buttons have `aria-pressed="false"`
- `[data-story-step="3"]` has class `is-active`, and the earlier articles do not
- `#story-visual` `aria-label` is `Synthetic response preserving transaction context and evidence boundaries`
- `#story-visual` text contains `SYNTHETIC TX A`, `payment_receipt`, and `not issued in preview`

Those strings come from `website/src/story.js` (`chapters[3]` and `respondScene`). A pass is the visible stage, not `window.__STORY_STATS__`.

## Gotchas

- The click handler updates the stage immediately and then scrolls the chapter into view. A later scroll that carries another `[data-story-step]` across the viewport's 58% line changes the active chapter again. Assert the label before scrolling away.
- Below 900px `#story-stage` is `display: none` (`website/src/story.css`). The user-facing surface is then `[data-story-mobile="3"]`, which is filled with the same Respond markup. A desktop-only assertion on a narrow viewport fails for that reason; widen the viewport instead of skipping the chapter.
- The story does not request `/v1/mev/analytics` or `/api/tx/{tx_hash}`. The route names are copy. A journey that expects those HTTP calls from this section fails, and the failure stands.
