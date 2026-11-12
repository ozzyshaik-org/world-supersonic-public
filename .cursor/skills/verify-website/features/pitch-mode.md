# Pitch mode

Pitch mode is a nine-slide overlay. The deck is 240 seconds when autoplay runs. Opening it does not submit a payment or call a chain.

## Sub-features

- Open from `[data-open-pitch]` (header **4-minute pitch**, or footer **Enter pitch mode**).
- Move with `#pitch-next`, `#pitch-prev`, or `[data-slide]` in `#pitch-progress`.
- Open speaker notes (`#pitch-notes`) and the slide overview (`#pitch-overview`).
- Deep link with `?pitch=1&slide=N` (N is 1-based, from 1 to 9).
- Close with `#pitch-close` or Escape. On the last slide, `#pitch-next` reads `Finish` and closes the overlay.
- The last slide's `[data-pitch-workspace]` closes the overlay and moves to `#product`.
- Fullscreen (`#pitch-fullscreen`) is requested when the browser allows it.

## How to get to it (user POV)

The header button labelled `4-minute pitch` opens the dialog `#pitch-overlay`. The first slide's count is `01 / 09`, the section label is `01 / THESIS`, and the title contains `See what the` and `actually`. The address bar gains `pitch=1` and `slide=1`. Closing the overlay removes both parameters.

Slide 3 (count `03 / 09`) is the investigation chapter. Its meta line contains `SYNTHETIC TX A` and `NO LIVE CHAIN CALL`. Slide 7 is the roadmap and its status text is `PLANNED · NOT IMPLEMENTED`. Slide 9's count is `09 / 09`.

## Driving it with Chrome DevTools Protocol

Open `BASE_URL/` at 1280×900 with `openPage` from `../scripts/lib/cdp.mjs`. Click the header `[data-open-pitch]`.

Expect `#pitch-overlay` to be shown (`hidden` is false), `#pitch-count` to be `01 / 09`, and `#pitch-slide-title` text to contain `See what the`. `location.search` contains `pitch=1` and `slide=1`.

Click `#pitch-next` twice. `#pitch-count` is `03 / 09`, `location.search` contains `slide=3`, and `#pitch-slide` text contains `SYNTHETIC TX A`.

Click `#pitch-notes`. `#pitch-notes-panel` is shown, `#pitch-notes` has `aria-pressed="true"`, and `#pitch-note-text` is non-empty. For slide 3 that note contains `Everything in this walkthrough is labelled synthetic.`

Click `#pitch-close`. The overlay is hidden, and `pitch` and `slide` are gone from `location.search`.

A deep-link check is a separate navigation to `BASE_URL/?pitch=1&slide=9`. Expect `#pitch-count` `09 / 09` and `#pitch-next` text starting with `Finish`. Leave the overlay open if a later step still needs it; `Finish` closes it.

## Gotchas

- Headless Chrome refuses fullscreen. The page then disables `#pitch-fullscreen` and sets its title to `Fullscreen was refused by this browser` (or `Fullscreen is unavailable in this browser` when the API is missing). Slide navigation still works. Do not treat the disabled fullscreen button as a failed slide change.
- Escape closes notes or overview first, and closes the overlay only when both panels are hidden. `#pitch-close` always closes the overlay.
- ArrowRight, PageDown, ArrowLeft, PageUp, Home, and End move slides while the overlay is open. Do not send those keys unless the journey means to change slides.
- Space toggles autoplay only when focus is not on a button or link. Autoplay advances on the slide durations in `website/src/pitch-content.js` (20, 25, 35, 25, 30, 20, 30, 30, and 25 seconds). A journey that needs an exact slide should click Next or a `[data-slide]` button instead of waiting on autoplay.
- Slide 7 describes Arc/x402, IDKit, Agent Pass, and ENS as planned. The page does not perform them. A journey that expects a 402 or a World ID check from pitch mode fails, and that failure stands.
