# Lesson 6 — Queue Maintenance: LQ and RQMTS

**Objective:** Use CA-7's own queue vocabulary to see the state of
your whole schedule at a glance, and drill into *why* any one job is
where it is.

## Setup

Reset the capstone chain (lesson 7 covers it fully, but you can peek
now): `EXTRACT1` → `VALIDAT1` → `LOAD01` → `NOTIFY01` → `CLEANUP1`,
all currently `PENDING` if you haven't run it yet.

## Walkthrough

1. Monitor screen, type bare `LQ`. Confirm the header shows
   `SHOWING: ALL JOBS` and every job is listed.
2. Type `LQ,REQ`. Confirm only jobs waiting on an unmet dependency
   show — `VALIDAT1`, `LOAD01`, `NOTIFY01`, `CLEANUP1` should all be
   here if `EXTRACT1` hasn't run yet (each is one unmet `WAITFOR=`
   away from ready).
3. Type `LQ,RDY`. Confirm `EXTRACT1` shows here instead (it's
   time/cycle-triggered, no dependency) — assuming it hasn't already
   fired today.
4. Demand `EXTRACT1` (`D`), let it complete, then `LQ,REQ` again.
   Confirm `VALIDAT1` moved out of `REQ` (its one dependency is now
   satisfied) while `LOAD01`/`NOTIFY01`/`CLEANUP1` are still there.
5. Type `RQMTS,JOB=CLEANUP1` (or scroll to it and use line command
   `RQ`). Read the explanation: it names `NOTIFY01` as the
   requirement and shows `NOTIFY01`'s current queue/status.
6. Type `LQ,JOB=EXTRACT1` to jump straight to one job regardless of
   queue.
7. Type bare `LQ` again to clear the filter before moving on.

## Expected outcome

You can go from "is anything stuck?" (`LQ,REQ` — anything sitting
there for a long time might indicate a broken predecessor) to "why,
specifically?" (`RQMTS`) without reading a single log file.

## Check your understanding

- `LQ,RDY` now checks real time eligibility. For a job with
  `TIME=2300`, what would `LQ,RDY` show it as at 9 AM, and why? What
  changes at 11:01 PM, and which specific piece of code (not just
  "the monitor screen") is responsible for that change?
- `RQMTS` on a job with `WAITFOR=` blank explains it's "time/cycle
  triggered." What CONTROL-table fields does `SHOWRQMTS` read to
  build that explanation, and where does it get them from (it's not
  the `OPENJES.STATE` file)?
