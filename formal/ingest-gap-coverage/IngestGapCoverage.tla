------------------------------ MODULE IngestGapCoverage ------------------------------
\* Property: once the live stream's cursor is past a height, that height is
\* journaled, still held by a durable gap claim, or already accepted into the
\* heal queue. A crash may happen after every durable step.
\*
\* Harm if broken: subscribe is broadcast-only from the cursor (streamer.rs
\* header), so a passed height is not requested again. Its transactions, logs,
\* traces and derived rows stay missing.
\*
\* Code, as of sync commit cb39dbb3d2dbf217949ef279c7e526c543c0b7ea:
\*   tank-engine/src/streamer.rs
\*     handle_block            — gap claim, then ingest_new_block, then expected = number + 1
\*     persist_gap_claim       — claim_gap retried until the file is durable
\*     ingest_new_block        — missing-traces claim, or the stream journal entry
\*     process_gap_claims      — enqueue one chunk, save the claim, release when none pending
\*     stream_once             — restart cursor is max(world_transactions tip, unfinished stream journal) + 1
\*   tank-engine/src/ingest_journal.rs
\*     gap_chunks              — GapSet
\*     GapClaim::pending_chunks / chunks
\*     Journal::claim_gap      — same range again keeps the first file (set union)
\*     Journal::save_claim
\*     Journal::release_claim  — refused while any chunk is not enqueued
\*
\* Bounds: heights 1..MaxHeight, chunks of Chunk. The Rust constant is
\* MAX_GAP_CHUNK = 10000; Chunk stands in for it. The loop shape matches
\* gap_chunks. u64::saturating_add near u64::MAX is outside this bound.

EXTENDS Integers, Sequences, FiniteSets, TLC

CONSTANTS MaxHeight, Chunk

ASSUME MaxHeight \in Nat /\ MaxHeight >= 2
ASSUME Chunk \in Nat /\ Chunk >= 1

Heights == 1..MaxHeight

VARIABLES
  expected,    \* StreamPos.expected (memory; dies on crash)
  written,     \* heights that raise the restart cursor: journaled, or finished into ClickHouse
  claims,      \* durable gap-<lo>-<hi>.json files, as <<lo, hi>>
  saved,       \* chunks durable in some claim's enqueued list: <<lo, hi, clo, chi>>
  flightN,     \* block number of the in-flight delivery, else 0
  flightLo,    \* expected at the moment a skip claim was saved, else 0
  flightStage  \* "none" | "gap_claimed" | "journaled" | "traced"

vars == <<expected, written, claims, saved, flightN, flightLo, flightStage>>

\* stream_once sets start_block = tip.max(journal_max) + 1 (streamer.rs).
\* tip is max(world_transactions.block_number). journal_max is the newest
\* unfinished Stream entry; Journal::finish deletes that entry only once its
\* rows are stored. `written` keeps the height across that handoff, so
\* max(written)+1 matches the restart cursor for blocks this streamer journals.
\* A transaction tip raised by another writer, with no stream journal entry,
\* is not in `written`.
Tip == IF written = {} THEN 0 ELSE CHOOSE h \in written : \A o \in written : o <= h

RestartCursor == Tip + 1

\* gap_chunks: a = lo; b = min(hi, a + (Chunk - 1)); then a = b + 1.
RECURSIVE GapSet(_, _)
GapSet(lo, hi) ==
  IF lo > hi THEN {}
  ELSE
    LET span == (hi - lo) + 1
        b == IF span <= Chunk THEN hi ELSE (lo + Chunk) - 1
    IN {<<lo, b>>} \union IF b >= hi THEN {} ELSE GapSet(b + 1, hi)

ClaimedHeights ==
  {h \in Heights : \E c \in claims : c[1] <= h /\ h <= c[2]}

QueuedHeights ==
  {h \in Heights : \E s \in saved : s[3] <= h /\ h <= s[4]}

Covered(h) ==
  h \in written \/ h \in ClaimedHeights \/ h \in QueuedHeights

\* Checked property. expected can sit ahead of the durable cursor (a missing
\* traces claim advances memory only). Both must be covered: the memory cursor
\* is what this process will pass, and RestartCursor is what a crash resumes.
NoLostHeight ==
  \A h \in Heights :
    (h < expected \/ h < RestartCursor) => Covered(h)

TypeOK ==
  /\ expected \in 1..(MaxHeight + 1)
  /\ written \subseteq Heights
  /\ flightStage \in {"none", "gap_claimed", "journaled", "traced"}
  /\ flightN \in 0..MaxHeight
  /\ flightLo \in 0..MaxHeight
  /\ (flightStage = "none") => (flightN = 0 /\ flightLo = 0)
  /\ \A c \in claims : c \in (Heights \X Heights) /\ c[1] <= c[2]
  /\ \A s \in saved :
       /\ Len(s) = 4
       /\ s[1] \in Heights /\ s[2] \in Heights /\ s[3] \in Heights /\ s[4] \in Heights
       /\ s[1] <= s[3] /\ s[4] <= s[2] /\ s[3] <= s[4]

Init ==
  /\ expected = 1
  /\ written = {}
  /\ claims = {}
  /\ saved = {}
  /\ flightN = 0
  /\ flightLo = 0
  /\ flightStage = "none"

\* ---- streamer: one delivered block, crash points between awaits ----

\* number == expected, traces present. ingest_new_block journals the block.
\* expected is not moved yet (handle_block assigns it after the await).
StartExact ==
  /\ flightStage = "none"
  /\ expected \in Heights
  /\ written' = written \union {expected}
  /\ flightN' = expected
  /\ flightLo' = expected
  /\ flightStage' = "journaled"
  /\ UNCHANGED <<expected, claims, saved>>

\* number == expected, traces missing. Claim [n, n]; do not journal n.
TraceExact ==
  /\ flightStage = "none"
  /\ expected \in Heights
  /\ claims' = claims \union {<<expected, expected>>}
  /\ flightN' = expected
  /\ flightLo' = expected
  /\ flightStage' = "traced"
  /\ UNCHANGED <<expected, written, saved>>

\* number > expected. First durable step is persist_gap_claim [expected, number-1].
\* The higher block is not journaled in this step.
SkipClaim(n) ==
  /\ flightStage = "none"
  /\ n \in Heights
  /\ n > expected
  /\ claims' = claims \union {<<expected, n - 1>>}
  /\ flightN' = n
  /\ flightLo' = expected
  /\ flightStage' = "gap_claimed"
  /\ UNCHANGED <<expected, written, saved>>

\* ingest_new_block journals the higher block after the gap file is durable.
SkipJournal ==
  /\ flightStage = "gap_claimed"
  /\ written' = written \union {flightN}
  /\ flightStage' = "journaled"
  /\ UNCHANGED <<expected, claims, saved, flightN, flightLo>>

\* ingest_new_block on a missing-traces higher block claims [n, n] and does not journal it.
SkipTrace ==
  /\ flightStage = "gap_claimed"
  /\ claims' = claims \union {<<flightN, flightN>>}
  /\ flightStage' = "traced"
  /\ UNCHANGED <<expected, written, saved, flightN, flightLo>>

\* pos.expected = number + 1. Memory only.
Advance ==
  /\ flightStage \in {"journaled", "traced"}
  /\ expected' = flightN + 1
  /\ flightN' = 0
  /\ flightLo' = 0
  /\ flightStage' = "none"
  /\ UNCHANGED <<written, claims, saved>>

\* Process death. stream_once recomputes the cursor as max(written)+1, the
\* abstraction of max(transaction tip, unfinished journal)+1. Gap files,
\* enqueued chunks and cursor heights stay. In-flight memory does not.
Crash ==
  /\ flightStage /= "none" \/ expected /= RestartCursor
  /\ expected' = RestartCursor
  /\ flightN' = 0
  /\ flightLo' = 0
  /\ flightStage' = "none"
  /\ UNCHANGED <<written, claims, saved>>

\* ---- healer: process_gap_claims, concurrent with the streamer ----

\* enqueue_gap returned Ok and save_claim fsynced that chunk. Any pending chunk
\* may be saved (the code saves the lowest and stops on error; all orders are
\* checked). A crash before Ok is this action not taken.
EnqueueChunk ==
  \E c \in claims :
    \E ch \in GapSet(c[1], c[2]) :
      /\ <<c[1], c[2], ch[1], ch[2]>> \notin saved
      /\ saved' = saved \union {<<c[1], c[2], ch[1], ch[2]>>}
      /\ UNCHANGED <<expected, written, claims, flightN, flightLo, flightStage>>

\* release_claim deletes the file only when pending_chunks is empty.
\* Queued heights stay in `saved` (they live in world_sequence_gaps, not in the file).
Release ==
  \E c \in claims :
    /\ \A ch \in GapSet(c[1], c[2]) :
         <<c[1], c[2], ch[1], ch[2]>> \in saved
    /\ claims' = claims \ {c}
    /\ UNCHANGED <<expected, written, saved, flightN, flightLo, flightStage>>

PendingChunk ==
  \E c \in claims :
    \E ch \in GapSet(c[1], c[2]) :
      <<c[1], c[2], ch[1], ch[2]>> \notin saved

FullySaved ==
  \E c \in claims :
    \A ch \in GapSet(c[1], c[2]) :
      <<c[1], c[2], ch[1], ch[2]>> \in saved

\* Caught up, nothing left to enqueue or release. Keeps the end state from looking stuck.
Done ==
  /\ flightStage = "none"
  /\ expected = MaxHeight + 1
  /\ expected = RestartCursor
  /\ ~PendingChunk
  /\ ~FullySaved
  /\ UNCHANGED vars

Next ==
  \/ StartExact
  \/ TraceExact
  \/ \E n \in Heights : SkipClaim(n)
  \/ SkipJournal
  \/ SkipTrace
  \/ Advance
  \/ Crash
  \/ EnqueueChunk
  \/ Release
  \/ Done

Spec == Init /\ [][Next]_vars

=============================================================================
