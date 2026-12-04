# Lesson 9 — Dataset Triggers

**Objective:** Trigger a job off a dataset's arrival instead of a
time or a job completing — a real CA-7 capability this project didn't
have until now.

## Setup

`PROCESS1` in the sample control table has `WAITFORDS=
OJS.SAMPLE.FEEDFILE` and **no `TIME=` at all**. It's purely
dataset-driven.

## Walkthrough

1. Monitor screen, `LQ,JOB=PROCESS1` — confirm queue `REQ` (assuming
   `OJS.SAMPLE.FEEDFILE` doesn't already exist).
2. `RQMTS,JOB=PROCESS1` (or line command `RQ`). Confirm it reports the
   dataset by name and that it's missing.
3. Submit `jcl/MAKEFEED.jcl` — this is a utility job, not part of the
   scheduler itself; it just creates `OJS.SAMPLE.FEEDFILE`, simulating
   a feed arriving from wherever such files really come from (FTP,
   another system, a batch extract).
4. Run `OJSCHED.jcl`. Confirm `PROCESS1` fires — check `OPENJES.LOG`
   or `LH,JOB=PROCESS1` for the `SUBMIT` event. It fired with no
   `TIME=` at all, purely because the dataset now exists.
5. Confirm `OJS.SAMPLE.FEEDFILE` is gone after `PROCESS1` completes —
   its second step deletes it. This matters: without that cleanup
   step, the file would still exist tomorrow, and combined with the
   daily rollover (lesson-independent, but see the main README),
   `PROCESS1` would immediately refire on stale data instead of
   waiting for a genuinely new feed.
6. `LQ,JOB=PROCESS1` again — confirm it's back to `REQ`, correctly
   reflecting that the trigger condition is no longer met.

## Expected outcome

You can define a job that depends purely on a file's existence, watch
it sit in `REQ` indefinitely until that file shows up, and understand
why "consume the trigger" is part of the pattern, not an optional
extra step.

## Check your understanding

- `WAITFORDS=` checks *existence only* — not "has this file been
  updated since I last checked." What would go wrong if `PROCESS1`
  didn't delete `OJS.SAMPLE.FEEDFILE` in step 5, and you ran
  `OJSCHED.jcl` again the same day? What would go wrong the *next*
  day, specifically because of the daily rollover?
- A job can combine `TIME=`, `WAITFORDS=`, and `WAITFOR=` all at
  once — every condition specified must hold simultaneously. Sketch
  a control-table entry for a job that should only run at 06:00,
  only once `OJS.SAMPLE.FEEDFILE` exists, *and* only after `PAY001`
  has completed. (No need to actually build it — this is about
  reading the field reference in `OPENJES.CONTROL.txt` and combining
  three lines correctly.)
- `ALLDSNOK` (in `OJSCHED.rexx`) and the dataset-check block in
  `OJSMONX.rexx`'s classification logic are two separate pieces of
  code doing the same fundamental check. Why doesn't the project
  share one function between them, the way `ALLREQDONE` duplication
  was already accepted for multi-predecessor checking?
