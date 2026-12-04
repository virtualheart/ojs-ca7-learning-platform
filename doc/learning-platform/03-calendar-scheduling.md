# Lesson 3 — Calendar Scheduling

**Objective:** Understand every `CYCLE=` type and how to verify each
one without literally waiting a year for `YEARLY` to fire — including
the Forecast screen, which does exactly that projection for you.

## Setup

The sample control table has one job per cycle type: `PAY001`
(`WEEKLY`), `MONTHEND01` (`MONTHLY`, `DOM=LAST`), `QTRCLOSE01`
(`QUARTERLY`), `MIDYEAR01` (`SEMIANNUAL`), `ANNUAL01` (`YEARLY`),
`SPECIAL01` (`CUSTOM`).

## Walkthrough

1. Open each of those six jobs on the Job Definition screen and read
   their `CYCLE=`/`DAYS=`/`DOM=`/`MONTHS=`/`DATES=` fields alongside
   the field-reference comments at the top of `OPENJES.CONTROL.txt`.
2. You can't wait for `QUARTERLY`/`SEMIANNUAL`/`YEARLY` to actually
   arrive in a lesson. Instead, **read `OJSCYC.rexx`** end to end — it's
   short — and trace through each cycle type by hand against today's
   actual date. For `QTRCLOSE01` (`MONTHS=MAR,JUN,SEP,DEC`,
   `DOM=LAST`), work out: is today one of those months? Is today the
   last day of the month? Would `OJSCYC` return 1 or 0 today?
3. For a cycle type you *can* test same-day: temporarily edit
   `SPECIAL01`'s `DATES=` to include today's date (`YYYYMMDD`), and
   its `TIME=` to a few minutes ahead. Run `OJSCHED.jcl` and confirm
   it fires. Change `DATES=` back afterward.
4. Step 2 asked you to hand-trace `QTRCLOSE01`, `MIDYEAR01`, and
   `ANNUAL01` against today's date since you can't wait months or
   years for them to actually arrive. **Main menu, option 8 —
   Forecast** — does exactly that hand-tracing for you, projected
   forward. Bare `FRC` shows the next 7 days; try `FRC,DAYS=31` to
   cover a full month. Find `MONTHEND01` in the output — confirm the
   date shown is genuinely the last calendar day of whichever month
   it lands in, not just "some day in that month." If none of
   `QTRCLOSE01`/`MIDYEAR01`/`ANNUAL01` show up within your window,
   that's correct, not a bug — widen `DAYS=` until one of their
   actual occurrences comes into view, and compare that date against
   what you worked out by hand in step 2.

## Expected outcome

You can explain, for any given `CYCLE=` value and today's date,
exactly what `OJSCYC` would return — by reading the code, not by
waiting for real time to pass.

## Check your understanding

- `MONTHEND01` uses `DOM=LAST`. What REXX call inside `OJSCYC`
  actually resolves "last day of the month," and where does *that*
  logic live? (It's not in `OJSCYC` itself.)
- The monitor screen now checks real time eligibility, not just
  cycle eligibility. Pick a job with a `TIME=` a few hours from now
  (edit one temporarily if nothing fits), and confirm `LQ,JOB=` shows
  `REQ` — then edit the `TIME=` to a few minutes in the past, refresh
  the screen, and confirm it flips to `RDY` without you touching
  anything else. `RQMTS` on the same job should explain which
  specific condition (time or cycle) is still unmet at each stage.
- `OJSCYC` and `OJSCAL` were both originally hard-wired to evaluate
  only *today* — every internal call used `DATE('S')`/`DATE('W')`/
  etc. with no date argument. Forecast needed to ask "would this
  match on some future date" instead, and got that by adding one
  *optional* trailing parameter to each, defaulting to today when
  omitted. Look at `OJSCHED`'s own call to `OJSCYC` (unchanged,
  still five arguments) versus `OJSFRCX`'s (six). Why does adding an
  optional parameter at the *end* of an argument list guarantee every
  existing caller keeps working without being touched at all?
