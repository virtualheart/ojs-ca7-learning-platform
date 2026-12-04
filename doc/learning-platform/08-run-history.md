# Lesson 8 — Run History (LRLOG)

**Objective:** Use the structured, filterable audit trail instead of
reading `OPENJES.LOG` as free text — CA-7's LRLOG concept.

## Setup

By this point in the curriculum you've triggered a wide variety of
events already: submissions, completions, a retry, a demand, a hold,
a release, a rerun. Every one of them is in `OPENJES.HISTORY` now,
not just `OPENJES.LOG`.

## Walkthrough

1. Main menu, option **5 — Run History**.
2. Bare `LH` — confirm every event you've triggered in earlier lessons
   is listed, **newest first**. Compare this to scrolling through
   `OPENJES.LOG` from lesson 1 onward — same information, but ordered
   for "what just happened" instead of "what happened first."
3. `LH,JOB=PAY001` — confirm you see only that job's events, still
   newest first, across every action you've ever taken on it (submit,
   complete, maybe a rerun or hold from earlier lessons).
4. `LH,EVENT=RETRY` — if you triggered a retry in an earlier lesson,
   confirm it shows up here even though it's mixed in with dozens of
   other unrelated events in the unfiltered view.
5. `LH,DATE=` plus today's date (`YYYYMMDD`) — confirm it matches
   everything from step 2, since you likely haven't run this across
   multiple days yet. This filter becomes useful once you have.
6. Bare `LH` again to clear the filter.

## Expected outcome

You can answer "what happened to this job, ever" or "how many retries
have occurred across the whole schedule today" by filtering a
structured screen, rather than reading through prose.

## Check your understanding

- `OJSLOG`'s calling convention changed from a single free-text blob
  to five structured fields (`jobname, event, jesid, rc, detail`).
  Pick any one call site in `OJSCHED.rexx` (e.g. the one in
  `HANDLEFAIL` for `RETRY`) and work out: which of the five fields is
  genuinely empty for that event, and why does that make sense for a
  retry specifically (as opposed to, say, a `SUBMIT` event, which
  always has a JES ID)?
- The Run History screen has no line commands — unlike the Job
  Monitor screen's `D`/`H`/`R`/`CX`/etc. Why does a pure audit trail
  not need any row-level actions, when the monitor screen's whole
  point is offering several?
- `OJSHOLDR` didn't call `OJSLOG` at all before this feature existed —
  hold/release/cancel actions were invisible to any audit trail. Find
  where that call was added, and confirm for yourself (via `LH`) that
  holding and releasing a job now actually shows up.
