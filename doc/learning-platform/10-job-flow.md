# Lesson 10 — Job Flow (Structure)

**Objective:** See a whole dependency chain at once — every ancestor
and every descendant — instead of piecing it together one `RQMTS`
call at a time.

## Setup

By now your control table has several distinct chains: `PAY001` →
`REPORT01` → `ARCHIVE01`; `FEEDA01`+`FEEDB01` → `MERGE01`; the generic
capstone pipeline; and `PROCESS1` (dataset-triggered, no job
ancestors at all). Job Flow shows all of them.

## Walkthrough

1. Main menu, option **6 — Job Flow**.
2. Bare `FLOW` — confirm you see every chain as a separate indented
   tree: `PAY001` with `REPORT01` and `ARCHIVE01` nested under it;
   `FEEDA01` and `FEEDB01` each showing `MERGE01` beneath them
   (rendered **twice**, once under each parent — read on for why);
   `PROCESS1` on its own with a `(DATASET: OJS.SAMPLE.FEEDFILE)`
   annotation instead of a `(TIME=...)` one, since it has no time
   trigger at all.
3. `FLOW,JOB=MERGE01` — confirm the header shows the filtered
   description, `MERGE01` is marked `>>>`, and you see it appear
   under **both** `FEEDA01` and `FEEDB01` — this is the multi-
   predecessor case rendered from both angles rather than once.
4. Look at either occurrence of `MERGE01` in the tree — confirm it
   carries a `(REQUIRES ALL: FEEDA01,FEEDB01)` annotation so the
   relationship is unambiguous no matter which branch you're reading.
5. `FLOW,JOB=CLEANUP1` — confirm you see the *entire* five-stage
   capstone pipeline, not just `CLEANUP1` and its immediate
   predecessor, since Job Flow walks all the way back to the true
   root (`EXTRACT1`) and back down through every descendant.
6. Bare `FLOW` again to clear the filter.

## Expected outcome

You can answer "if I hold this job, what's the full blast radius —
everything upstream that leads here, and everything downstream that
depends on it" from one screen, without chaining several `RQMTS`
lookups together by hand.

## Check your understanding

- Job Flow renders a job with multiple predecessors **once under each
  parent** rather than building a graph with a single shared node.
  What would you need to add to `RENDERNODE` (in `OJSFLOWX.rexx`) to
  avoid the duplication — and what new problem would that introduce
  for a job like `MERGE01` that genuinely needs to be reachable from
  *both* `FEEDA01`'s and `FEEDB01`'s branches?
- `FINDRELEVANTROOTS` does a **backward** breadth-first search (from
  a job, following `WAITFOR=` back to predecessors) before
  `RENDERNODE` does a **forward** depth-first walk (from a root,
  following successors down). Why does the screen need both
  directions, when the run-history screen (`LH`) or the monitor
  screen (`LQ`) only ever needed one?
- `RENDERNODE` caps recursion at depth 20 as a guard against a
  control-table cycle (job A waiting on B waiting on A). Nothing else
  in this project detects or prevents such a cycle from being defined
  in the first place — what would actually happen in `OJSCHED` itself
  if someone created one? (Hint: re-read `FIRECHILDREN` and
  `ALLREQDONE` — would a real cycle cause a crash, a hang, or just
  something quietly never running?)
