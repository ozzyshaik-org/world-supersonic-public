# Technical blueprints

Three diagrams sit under `#blueprints`: where a finding comes from, how a planned paid request is specified, and which payment transitions the specification allows. The sequence and the state map are labelled planned. Inspecting them does not settle a payment.

## Sub-features

- Data lineage (`[data-blueprint="lineage"]`). Nodes are `[data-lineage]` values `blocks`, `transactions`, `traces`, `logs`, `mev`, `rest`, and `sgip`. The status text is `BASELINE DATA MODEL · CONCEPTUAL MAP`.
- Paid sequence (`[data-blueprint="sequence"]`). Eight steps are `[data-sequence="0"]` through `[data-sequence="7"]`. The status text is `PLANNED PRODUCT FLOW · NOT A LIVE RUN`. `[data-sequence-play]` advances the selection on a 1050ms timer.
- Payment states (`[data-blueprint="states"]`). Buttons are `[data-state]` values such as `submission_pending`, `submission_uncertain`, `accepted`, `void`, `completed`, and `fulfilled`. The status text is `PLANNED PAYMENT RULES · SPECIFICATION`. The map includes the prohibition `submission_uncertain` does not transition to `void`.

The inspector is the `h3` inside `#diagram-inspector-mount`. Lineage opens with `mev` selected, so the first inspector title is `A candidate—not a conclusion`.

## How to get to it (user POV)

Scroll to the section headed `Follow the data.` or open `#blueprints`. The tabs are **Data lineage**, **Paid sequence**, and **Payment states**. The footer tells the visitor to select a node or step. The status line next to it says whether the current diagram is the baseline map or a planned flow.

## Driving it with Chrome DevTools Protocol

Open `BASE_URL/#blueprints` at 1280×900 with `openPage` from `../scripts/lib/cdp.mjs`. Wait until `#blueprint-content [data-lineage="mev"]` exists and `#blueprint-status` text contains `BASELINE DATA MODEL · CONCEPTUAL MAP`.

The inspector `h3` is `A candidate—not a conclusion`, and `[data-lineage="mev"]` has `aria-pressed="true"`.

Click `[data-lineage="sgip"]`. The inspector `h3` becomes `Same transaction, full execution context`, and that button's `aria-pressed` is `true`.

Click `[data-blueprint="sequence"]`. `#blueprint-status` contains `PLANNED PRODUCT FLOW · NOT A LIVE RUN`. `[data-sequence="0"]` is shown and its `aria-pressed` is `true`. The inspector `h3` is `The seller issues a complete payment challenge.` That sentence is the diagram's description of a specified step, not a response the page received.

Click `[data-blueprint="states"]`. `#blueprint-status` contains `PLANNED PAYMENT RULES · SPECIFICATION`. The prohibition text `submission_uncertain` and `void` is in `#blueprint-content`. Click `[data-state="void"]`. The inspector `h3` is `void`, and the inspector text contains `submission_uncertain → void is prohibited.`

## Gotchas

- The sequence status says the diagram is not a live run. A journey that expects HTTP 402, a `settle()` call, or a Gateway transfer id from this section fails because the page never makes one. Leave the failure in the result. Do not add a mock seller response to make the diagram look live.
- The default lineage selection is `mev`, not `blocks`. A check that assumes the first column is selected will fail on a fresh load.
- `[data-sequence-play]` starts a timer. Clicking a `[data-sequence]` button calls the page's stop handler first, so the step stays where it was clicked. Use the step button when the journey needs a specific step.
- State `void` is a specified terminal label. Selecting it does not void a ledger row; there is no ledger on this page.
