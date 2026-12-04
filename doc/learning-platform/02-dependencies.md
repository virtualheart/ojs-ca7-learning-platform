# Lesson 2 — Dependencies and Chains

**Objective:** Understand `WAITFOR=` and watch a dependency chain
cascade automatically.

## Setup

The sample `PAY001` → `REPORT01` → `ARCHIVE01` chain: `REPORT01` has
`WAITFOR=PAY001`, and `ARCHIVE01` has `WAITFOR=REPORT01`. Neither has
a `TIME=` — they only run because something they depend on completed.

Also present: `FEEDA01`, `FEEDB01`, and `MERGE01` — used later in this
lesson to demonstrate a job with more than one predecessor. Also
`CLOSEUS1`, `CLOSEEU1`, `CLOSEAP1`, and `GLCONSOL` — used later still
to push that same idea to three predecessors, and to make a specific
point about time.

## Walkthrough

1. On the Job Monitor screen, type `LQ,JOB=REPORT01` (you'll learn
   `LQ` properly in lesson 6, but it's the fastest way to check one
   job right now). Confirm its queue is `REQ` if `PAY001` hasn't run
   yet today, or `RDY` if `PAY001` already completed.
2. If needed, demand `PAY001` directly: line command `D` on its row.
3. Submit `OJSCHED.jcl` repeatedly (a few seconds apart) and watch
   `OPENJES.LOG`. You should see, in order: `PAY001 SUBMITTED`,
   `PAY001 COMPLETED`, `REPORT01 SUBMITTED` (fired automatically),
   `REPORT01 COMPLETED`, `ARCHIVE01 SUBMITTED`, `ARCHIVE01 COMPLETED`.
4. Re-check `LQ,JOB=REPORT01` — it should now show `DONE`.

## Expected outcome

You never demanded or submitted `REPORT01` or `ARCHIVE01` yourself —
`OJSCHED`'s `FIRECHILDREN` routine did it, purely because their
predecessor completed successfully within the `COND=` limit.

## Multi-predecessor dependencies

`WAITFOR=` can name more than one job, comma-separated — the sample
`MERGE01` needs *both* `FEEDA01` and `FEEDB01` complete, not just one.
`WAITFOR=FEEDA01,FEEDB01` in `OPENJES.CONTROL` is all it takes; a
single name still works exactly as it always has.

1. `LQ,JOB=MERGE01` — confirm queue `REQ` (assuming neither feed has
   run yet today).
2. Demand `FEEDA01` only (`D`), let it complete, then `LQ,JOB=MERGE01`
   again — still `REQ`. One requirement satisfied isn't enough.
3. `RQMTS,JOB=MERGE01` (or line command `RQ`). Confirm it lists
   *both* `FEEDA01(COMPLETE)` and `FEEDB01(PENDING)` — or whatever
   `FEEDB01`'s actual status is — and separately calls out
   `FEEDB01` under "STILL OUTSTANDING."
4. Demand `FEEDB01`, let it complete, then check `MERGE01` again —
   now `RDY`, and `OJSCHED.jcl` will submit it on the next cycle.
5. Confirm `OPENJES.LOG` never shows `MERGE01 SUBMITTED` until *after*
   the second feed's completion line — the order the two feeds
   complete in doesn't matter, only that both eventually do.

## Three predecessors, and why GLCONSOL has no TIME= at all

`WAITFOR=` scales to any number of names, not just two — `GLCONSOL`
needs `CLOSEUS1`, `CLOSEEU1`, *and* `CLOSEAP1` all complete
(`WAITFOR=CLOSEUS1,CLOSEEU1,CLOSEAP1`). More importantly, look at
`GLCONSOL`'s control-table entry: **there's no `TIME=` field on it at
all.** That's deliberate, and it's the whole point of this example.

1. `LQ,JOB=GLCONSOL` — confirm `REQ`. `RQMTS,JOB=GLCONSOL` — confirm
   it lists all three regional jobs, not two.
2. Demand `CLOSEUS1` and `CLOSEEU1` (each `D`, let them complete),
   leave `CLOSEAP1` alone. `LQ,JOB=GLCONSOL` — still `REQ`. Two out
   of three isn't enough, exactly like `MERGE01` needed both feeds.
3. Demand `CLOSEAP1`, let it complete. Run `OJSCHED.jcl`. Confirm
   `GLCONSOL` fires **immediately on that cycle** — not on some
   later cycle, not waiting for any particular time of day.
4. Now think about what *would* happen if `GLCONSOL` had, say,
   `TIME=2359` in addition to its `WAITFOR=`. If all three regions
   happened to finish by 14:00, `GLCONSOL` would still sit in `REQ`
   until 23:59 arrived — the `TIME=` condition and the `WAITFOR=`
   condition would *both* have to hold at once, exactly like
   `WAITFORDS=` combining with `TIME=` in lesson 9. Omitting `TIME=`
   entirely is what makes `GLCONSOL` fire the instant it's actually
   ready, rather than the instant it's ready *and* a clock also
   agrees.

## Check your understanding

- What happens to `REPORT01` if `PAY001` fails (return code above its
  `COND=` limit) instead of completing? (Hint: look at `HANDLEFAIL`
  and where `FIRECHILDREN` is — and isn't — called from `OJSCHED`.)
- `FIRECHILDREN` is called every time *any* predecessor completes —
  including ones that turn out not to be enough on their own. Read
  `ALLREQDONE` in `OJSCHED.rexx`. Why is it safe to call
  `FIRECHILDREN` after `FEEDA01` completes even though `MERGE01` isn't
  ready yet — what stops it from firing early?
- `OJSRRTOP` (rerun-from-top) treats a job as a "descendant" if *any
  one* of its possibly-several predecessors is in the reset set —
  not all of them. Walk through why that's the correct behavior using
  `MERGE01`: if you `RT` on `FEEDA01` alone, should `MERGE01` reset
  too, even though `FEEDB01` isn't being rerun?
- `GLCONSOL` has no `TIME=` and no `CYCLE=` at all. Look back at how
  `OJSMONX` classifies a `PENDING` job's `TY` (job type) column — is
  `GLCONSOL` `AUTO` or `RUN`? Now reconcile that against the fact
  that it *does* fire completely unattended once its three
  predecessors complete. What does this tell you about what `AUTO`
  actually means in this project — is it "has a `TIME=`," or
  something broader?
