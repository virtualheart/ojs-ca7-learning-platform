# Lesson 4 — Hold, Release, Cancel

**Objective:** Suspend and resume scheduled work the way an operator
actually would — including CA-7's two distinct flavors of hold.

## Setup

`MAINT01` in the sample control table ships `STATUS=HELD` with
`HOLDDATE=20260901` — already set up for this lesson.

## Walkthrough

1. Job Monitor screen, `LQ,JOB=MAINT01` — confirm queue `HLD`.
2. Job Definition screen, page to `MAINT01`, confirm you can see both
   `STATUS=HELD` and the `HELD UNTIL DATE` field showing `20260901`.
3. Pick a *different* sample job (not `MAINT01`) and try the monitor
   screen's `H` line command on it. When prompted, leave the date
   blank and confirm — this is an **indefinite** hold.
4. Run `OJSCHED.jcl` a few times and confirm that job never fires no
   matter what its `TIME=`/`CYCLE=` says. An indefinite hold only
   clears manually.
5. Use line command `R` on it. Confirm queue flips back to `RDY` (or
   `REQ` if it has an unmet dependency) and it becomes eligible again.
6. Try `H` again on the same job, this time entering a date a few
   minutes from now (system-testing shortcut — `HOLDDATE=` only
   checks the date part, not time, so for a *real* multi-day test
   you'd use tomorrow's date; for this lesson, today's date already
   satisfies "on or after," so it releases on the very next
   `OJSCHED.jcl` cycle — confirm that in `OPENJES.LOG` as
   `HOLD EXPIRED - AUTO-RELEASED`).
7. Try line command `CX` (cancel) on another job. Confirm a pop-up
   appears asking you to type `YES` to confirm — leave it blank and
   press PF3, and confirm the job's queue *doesn't* change (nothing
   happened, as it shouldn't for an aborted action). Now do it again
   and actually type `YES` — confirm queue `CNCL` this time, and that
   it's a genuinely different state from `HLD` — re-read `RQMTS`'s
   explanation for a cancelled job (lesson 6 covers `RQMTS` itself,
   but you can try `RQ` here early).

## Expected outcome

You can articulate the difference between HELD (with or without a
date) and CANCELLED, and which operator action clears each.

## Check your understanding

- Why does `OJSHOLDR` remove any existing `HOLDDATE=` line whenever
  the new status isn't `HELD`? What would go wrong if it didn't?
- `CLEANUP1`/`NOTIFY01` in the capstone chain (lesson 7) are
  dependency-triggered. What would `CX` (cancel) on `LOAD01` do to
  that whole downstream chain, and why?
