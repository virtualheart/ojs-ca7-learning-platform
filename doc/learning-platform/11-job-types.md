# Lesson 11 — Job Types and Scheduled Scan (SSCN)

**Objective:** Understand the four ways a job enters the queue in
CA-7 terms — `AUTO`, `RUN`, `DEMAND`, and `SSCN` — and see the new
`SCAN` queue tier that previews what's coming up soon.

## Setup

By now you've triggered jobs by time, by cycle, by dependency, by
dataset, and by hand (`D`/`RR`/`RT`/`FC`). This lesson names those
patterns formally and adds one new piece: a look-ahead preview.

## Walkthrough

1. Monitor screen, `LQ`. Look at the new **TY** column. `PAY001`
   (has `TIME=`) shows `AUTO`. `MAINT01` (no `WAITFOR=`, no
   `WAITFORDS=`, only ever moved by hand) shows `RUN`.
2. Pick any sample job with a `TIME=` a few hours from now. Edit its
   `TIME=` (Job Definition screen) to 30–45 minutes from the current
   time, save, then `LQ,JOB=` it — confirm it now shows queue `SCAN`,
   not `REQ`.
3. `RQMTS` on that same job (or line command `RQ`) — confirm the
   explanation says something like "coming up soon - within the 60
   minute scan window," not the generic "remains in REQ" message.
4. `LQ,Q=SCAN` — confirm it filters to just jobs in that tier. If you
   have more than one job edited into the lookahead window, they all
   show here together — this is the "preview what's coming" screen a
   real CA-7 schedule scan gives an operator.
5. Edit the same job's `TIME=` back to something *hours* away —
   confirm it drops back to plain `REQ` (out of the lookahead
   window).
6. Demand any job (`D`), let it complete, then check `OPENJES.STATE`
   directly (via ISPF browse, or `TSO LISTDS`/edit) — confirm the 9th
   field on that job's row now reads `DEMAND`. Run the scheduler
   cycle and let some `AUTO` job fire on its own — confirm *its* 9th
   field reads `AUTO`. This field isn't shown as its own column on
   the monitor screen (see the README's honest caveats for why), but
   it's genuinely there.

## Expected outcome

You can tell, for any job, both what *kind* of trigger it has
(`AUTO` vs `RUN`) and how its *last* execution actually happened
(`AUTO` vs `DEMAND`) — plus get advance warning of what's about to
become eligible, not just what's due right now.

## Check your understanding

- `SCAN` is deliberately a *display-only* refinement — `OJSCHED`'s
  actual firing logic never changed, still the same exact `TIME=`
  match every cycle. Why does it matter that a wrong-day-of-week job
  (cycle-ineligible today) never shows `SCAN`, only `REQ`, even if
  its `TIME=` value would otherwise be "close" to now?
- `LASTTYPE` is set to `DEMAND` by `OJSDEMND`, `OJSRERUN`,
  `OJSRRTOP`, and `OJSFORCE` — four different modules, each setting
  the same literal value independently. What would happen to a job's
  `LASTTYPE` if you rerun-from-top (`RT`) a chain — does the *reset*
  step (marking descendants `PENDING`) touch `LASTTYPE` at all, and
  should it?
- The `LOOKAHEAD` constant (60 minutes) is defined separately in both
  `OJSMONX.rexx` and `OJSFLOWX.rexx`. Find both definitions. What
  would you observe on screen if you changed one but forgot the
  other?
