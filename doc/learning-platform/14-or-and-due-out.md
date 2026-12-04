# Lesson 14 — OR-Condition Triggers and Due-Out Tracking

**Objective:** Trigger a job off *any one* of several predecessors
instead of requiring all of them, and see how a deadline turns an
ordinary queue code into `LATE` — two real CA-7 concepts this project
didn't have until now.

## Setup

`ALERT01` has `WAITFORANY=MONITORA,MONITORB` — contrast this with
lesson 2's `MERGE01`, which has `WAITFOR=FEEDA01,FEEDB01` (AND logic).
`LATERPT1` has `DUEOUT=0615` alongside its normal `TIME=0600`.

## Walkthrough — OR-condition triggers

1. Monitor screen, `LQ,JOB=ALERT01` — confirm queue `REQ` (assuming
   neither `MONITORA` nor `MONITORB` has run yet today).
2. `RQMTS,JOB=ALERT01` (or `RQ`) — confirm it reports
   `JOB(ANY):MONITORA,MONITORB` and lists both with their current
   status, distinctly labeled from how `MERGE01`'s `JOB(ALL):`
   requirement would read.
3. Demand `MONITORA` only, let it complete. `LQ,JOB=ALERT01` again —
   confirm it's now `RDY` (or already fired, depending on your
   `OJSCHED.jcl` cadence) — **unlike `MERGE01`, which would still be
   `REQ`** waiting on its second AND-list member.
4. Run `OJSCHED.jcl` and confirm `ALERT01` fires having needed only
   the one completion.
5. On a fresh day (or by manually resetting both `MONITORA` and
   `MONITORB` back to `PENDING` if you want to test this same-day),
   demand `MONITORB` *instead* of `MONITORA` — confirm `ALERT01`
   fires just the same. The OR-condition doesn't care which one
   completes, only that at least one does.

## Walkthrough — due-out / late-job tracking

6. Check `LQ,JOB=LATERPT1` before 06:15 — confirm it shows `REQ` (or
   `RDY`/`SCAN` depending on the current time), same as any other
   time-triggered job.
7. Edit `LATERPT1`'s `DUEOUT=` (Job Definition screen) to a few
   minutes in the past — don't wait for real time to pass 06:15.
8. `LQ,JOB=LATERPT1` again — confirm it now shows `LATE` instead of
   whatever it showed before. `RQMTS`/`RQ` on it — confirm the
   explanation names the due-out time and says it should have
   started or finished by now.
9. Demand `LATERPT1` and let it complete. Confirm it shows `DONE`,
   *not* `LATE` — once a job reaches a terminal state, `DUEOUT=`
   stops applying. `LATE` is about ongoing risk, not a permanent mark
   against a job that eventually did finish.
10. Try `LQ,Q=LATE` — confirm it filters to just overdue jobs, the
    same generic filtering `LQ,Q=` already gave you for every other
    queue code.

## Expected outcome

You can express "any one of these is enough" instead of just "all of
these are required," and you can tell "not due yet" apart from
"overdue" at a glance — both without needing to remember which of
several similar-looking queue displays you're looking at.

## Check your understanding

- `FIRECHILDREN` (in `OJSCHED.rexx`) now checks whether a completing
  parent is named in *either* a child's `WAITFOR=` list or its
  `WAITFORANY=` list before even considering firing it. Why does
  finding the parent in one of the lists only make the child a
  *candidate* — what still has to happen before it actually fires?
- A job could combine `WAITFOR=A,B` and `WAITFORANY=C,D` at once —
  requiring both `A` and `B` complete, *and* at least one of `C` or
  `D`. Sketch a realistic scenario where you'd actually want both
  conditions on the same job, not just one or the other.
- The `LATE` overlay never applies on top of `HLD`, `CNCL`, `DONE`,
  or `FAIL`. Walk through each of those four and explain in your own
  words why "late" wouldn't add anything meaningful to any of them.
- `OJSFLOWX`'s `FINDRELEVANTROOTS` had to be updated to trace
  backward through `WAITFORANY=` links, not just `WAITFOR=`, for
  `FLOW,JOB=` filtering to work correctly on a job like `ALERT01`.
  What would you have seen instead if that fix had been skipped —
  try `FLOW,JOB=ALERT01` and reason about what the *old* code would
  have found (or failed to find).
