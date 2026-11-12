---
name: verify-ingest-gap-coverage
description: >-
  Use when a change touches the tank-engine live-stream cursor, gap claims,
  or gap chunking (handle_block, persist_gap_claim, ingest_new_block,
  process_gap_claims, claim_gap, release_claim, gap_chunks) and a chain
  height might be left unwritten and unclaimed after a crash or a reorder.
---

# Verify ingest gap coverage

## Property

Every chain height the live-stream cursor has moved past is recorded for that cursor, still in a durable gap claim, or already accepted into the heal queue, including after a crash between those steps.

If that fails, the height is not subscribed again (the ExEx subscribe is broadcast-only from the cursor), so that block's transactions, logs, traces and derived rows stay missing for API users.

The check is TLC on `formal/ingest-gap-coverage/IngestGapCoverage.tla`. The invariant is `NoLostHeight`. `TypeOK` is only a well-formedness check on the model.

## When to use

Use this when a diff touches any covered function below, or the same control flow under a new name.

Do not use it for dedup fencing, block locks, reorgs, the cutover file, or whether the raw healer eventually writes the rows it was queued.

## Coverage record

Sync commit: `cb39dbb3d2dbf217949ef279c7e526c543c0b7ea`

Confirmed against that commit's text of:

| File | Functions |
| --- | --- |
| `tank-engine/src/streamer.rs` | `handle_block`, `persist_gap_claim`, `ingest_new_block` (missing-traces claim and the journal create only), `process_gap_claims`, `stream_once` (restart cursor only) |
| `tank-engine/src/ingest_journal.rs` | `gap_chunks`, `GapClaim::chunks`, `GapClaim::pending_chunks`, `Journal::claim_gap`, `Journal::save_claim`, `Journal::release_claim` |

Advance the sync commit only after the model actions match the new source and `bash formal/ingest-gap-coverage/check.sh` has passed. A commit that does not change these functions does not move it.

Drift check:

```bash
git diff cb39dbb3d2dbf217949ef279c7e526c543c0b7ea -- tank-engine/src/streamer.rs tank-engine/src/ingest_journal.rs
```

If that diff does not touch the functions in the table, run the check as it stands. If it does, update the model first. Do not report a stale model run as a result about the new code.

## Rerun

From the repo root:

```bash
bash formal/ingest-gap-coverage/check.sh
```

Pinned tool: TLA+ **1.7.4** (stable; TLC reports version 2.19 of 08 August 2024), jar sha256 `936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88`. The script checks the hash and refuses Java older than 11. One worker. The bound `MaxHeight = 4`, `Chunk = 2` finishes in about half a minute. CI runs the same script on Temurin 21.

Passing means the last line of the TLC summary is that no error was found, and the process exits 0. Anything else is a failed check.

When a run fails, the script leaves `formal/ingest-gap-coverage/IngestGapCoverage_TTrace_1.tla` and its config in place. Read that trace with the pstack `/statechart` skill. A passing run deletes the trace. When the intended behavior changes, follow `/maintain-formal-verification-skill`.

## Model actions, in source order

A crash may occur after each row. `Crash` only sets `expected` to one past the highest height in `written` and clears the in-flight delivery. It does not change `written`, `claims`, `saved`, or `queued`.

Block above the cursor (`handle_block`, `number > pos.expected`):

| Action | Source | Durable update |
| --- | --- | --- |
| `SkipClaim(n)` | `persist_gap_claim` of `[expected, number - 1]` | add that range to `claims`. Do not journal `n` |
| `SkipJournal` or `SkipTrace` | `ingest_new_block` | journal `n` into `written`, or claim `[n, n]` when traces are missing |
| `Advance` | `pos.expected = number + 1` | memory only |

Block at the cursor: `StartExact` or `TraceExact`, then `Advance`. No gap file.

Healer, concurrent with the streamer (`process_gap_claims`):

| Action | Source | Durable update |
| --- | --- | --- |
| `EnqueueChunk` | `enqueue_gap` Ok, then `save_claim` | one `gap_chunks` pair appended to that file's `saved` list, and its heights added to `queued` |
| `Release` | `release_claim` | delete the file, and its `saved` pairs, only when every `GapSet` chunk of it is in `saved`. `queued` stays |

`GapSet` is the `gap_chunks` loop: `b = min(hi, lo + Chunk - 1)`, then the next start is `b + 1`. `Chunk` stands in for `MAX_GAP_CHUNK` (10000).

## Update the model when those functions change

Keep `NoLostHeight` and `TypeOK` unchanged. Edit an action only to follow the source.

For `number > pos.expected`, keep three actions and leave `Crash` enabled between them. Whichever call the source awaits first is enabled from `flightStage = "none"` and performs only that call's update. The second call is enabled only from the stage the first one sets. `Advance` is enabled only after the second call. Reuse the stage names `none`, `gap_claimed`, `journaled`, and `traced`.

If `ingest_new_block` is now first, the first action adds `n` to `written` (traces present) or adds the claim `[n, n]` (traces missing) and does not add `[expected, n - 1]`. The claim of `[expected, n - 1]` is the second action. `Advance` stays disabled until that claim action has run. Delete the old skip actions so both orders are not enabled together.

If `release_claim` no longer refuses a non-empty `pending_chunks`, delete the "every chunk is in `saved`" guard on `Release` and delete nothing else. A new `claim_gap` file starts with `enqueued` empty: do not copy an older file's pairs into `saved`. Heights already in `queued` stay there.

Do not add skipped heights to `written` to hide a trace. Do not drop `Crash`. Do not shrink `MaxHeight` or `Chunk`. A larger bound is allowed; a smaller one is a weaker check.

## Real bug or modeling error

| What you see | What it is |
| --- | --- |
| `TypeOK` fails | Modeling error. A variable left the set the actions are supposed to keep. |
| TLC reports a deadlock | Modeling error, unless the source can actually stop while a height below the cursor is uncovered. Fix the action that no longer has a successor. Do not turn deadlock checking off. |
| `NoLostHeight` fails, and every step's update matches the table above for the current source | Product bug. The trace's height is below `expected` or below one past the max of `written`, and it is in none of `written`, `claims`, or `queued`. |
| A step journals a block the source only claims, or `Crash` changes `claims` or `written` | Modeling error. Fix the action, then rerun. |
| `GapSet` is not the `gap_chunks` loop | Modeling error. The trace does not say anything about the Rust function until it matches. |

Map the trace back to the code before calling it a bug: `expected` is `StreamPos.expected`. `written` is a height that counts toward the restart cursor: an unfinished stream journal entry, or a block `Journal::finish` has removed from the journal after its rows were inserted into `world_transactions`. `claims` is a `gap-<lo>-<hi>.json` file. `saved` is that file's `enqueued` list and is empty when `claim_gap` creates the file, including when the same range is claimed again after `release_claim`. `queued` is the heal-queue heights that outlive the file. `Crash` is the process dying and `stream_once` computing `start_block`.

A real counterexample is short. Journaling block `n` before `persist_gap_claim` leaves a height in `[old expected, n - 1]` below one past the max of `written`, and in none of `written`, `claims`, or `queued`. TLC reports that at the journal step. `expected` can still be the old cursor in that state. A later `Crash` is the same hole, not a second bug.

## Bounds and assumptions

Checked: every interleaving of the actions above for heights `1..4` and chunks of size `2`, one streamer, healer enqueue and release included, crash after each durable step.

Assumed, not re-checked here:

- One writer process holds the journal flock. Two streamers are out of scope.
- `claim_gap` on an existing file keeps that file, including its `enqueued` list. A missing file is created with `enqueued` empty, so a range claimed again after `release_claim` starts with no `saved` pairs. Heights already accepted into `world_sequence_gaps` stay in `queued`, and the new file is not released until its own chunks are saved.
- `enqueue_gap` returning Ok means the queue row is durable. A crash before Ok is "enqueue did not happen". A crash after Ok but before `save_claim` still has the row queued and the file pending, so the height stays covered; that instant is not a separate state.
- The restart cursor is `max(world_transactions tip, unfinished Stream journal max) + 1` (`stream_once`, `start_block = tip.max(journal_max) + 1`). `journal_max` comes from `resume_stream_entries`, which loads Stream entries only. `Journal::finish` deletes a finished entry once every table is done and every send is fenced, and by then the block's transactions are in ClickHouse, so `tip` still includes the height. `written` is that set for blocks this streamer journals: the height is added when the journal entry is created and is not removed when `finish` deletes the file. `max(written)+1` therefore matches the real cursor for those blocks. The abstraction is sound because the cursor contribution moves from the journal file to the transaction tip and does not disappear. A `world_transactions` row written with no stream journal entry (the raw healer) is still not in the model.
- An unfinished journaled height is covered because `resume_stream_entries` reloads it. A finished height is covered because its rows keep `tip` up. This check does not show that every derived table of that block landed.

## Not covered

Cutover (`Cutover`, `persist_cutover`, `start_position`). Reorgs and hash mismatches. The `AlreadyExists` / `EntryKind::Heal` branch of `ingest_new_block`. Block locks. Dedup tokens, send fencing, generation advance. The raw healer writing the queued blocks. `u64` near `u64::MAX` in `saturating_add`. Chunk size 10000 except as the same loop with `Chunk = 2`. Any height outside `1..4`.
