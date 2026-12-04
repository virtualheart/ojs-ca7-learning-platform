# CA-7 Fidelity Guide — What's Real CA-7, What's OpenJES

This project teaches CA-7 concepts, but it is not CA-7, and it doesn't
pretend to be. Every feature below is classified into one of three
categories, so you never have to wonder "is this actually how CA-7
works, or did OpenJES make this up for teaching purposes?"

- **Faithful replication** — matches real CA-7's own concept and
  terminology closely. Learning this teaches you something genuinely
  transferable to a real CA-7 shop.
- **OpenJES simplification** — the same underlying CA-7 concept,
  deliberately narrowed. The *idea* is real CA-7; the specific rules
  or scope are simpler than the real product's.
- **OpenJES invention** — not a CA-7 concept at all. Built for this
  project's own teaching purposes, or as a stand-in for something
  real CA-7 does very differently (usually via a whole separate
  subsystem this project doesn't have).

Sourced from Broadcom's own CA 7 Workload Automation documentation and
CA-7's Wikipedia entry, checked directly rather than recalled from
memory — see the citations at the bottom.

## Scheduling and dependencies

| Feature | Category | Notes |
|---|---|---|
| `CYCLE=DAILY/WEEKLY/MONTHLY/...` | Faithful | Real CA-7 schedule-type vocabulary. |
| `WAITFOR=` (job dependency, AND logic) | Faithful | Real CA-7 predecessor/successor concept. |
| Multi-predecessor (`WAITFOR=A,B`) | Faithful | Real CA-7 supports multiple predecessors natively. |
| OR-condition triggers (`WAITFORANY=`) | Faithful | Real CA-7 supports "any one of" predecessor logic; OpenJES's `WAITFORANY=` is the same concept, composable with `WAITFOR=`'s AND logic on the same job. |
| `WAITFORDS=` (dataset trigger) | Faithful concept, simplified mechanics | Real CA-7 has dataset triggering; OpenJES checks existence only, not "updated since last checked" — see the README's own caveat on this. |
| Named/shared calendars | Missing entirely | Real CA-7 lets many jobs share one maintained calendar (e.g. company holidays); every OpenJES job defines its own `DAYS=`/`DATES=` independently. |
| Processing-date vs. calendar-date | Missing entirely | Real CA-7 nuance (a job that logically belongs to "yesterday" even though it runs after midnight); not modeled here. |

## Job types and queue states

| Feature | Category | Notes |
|---|---|---|
| `AUTO`/`RUN`/`DEMAND` job types | Faithful | Real CA-7 distinguishes scheduled vs. on-request vs. operator-forced entry. |
| `REQ`/`RDY`/`ACT` queue codes | Faithful | Real CA-7's own request/ready/active queue vocabulary. |
| `SSCN`/`SCAN` lookahead tier | Faithful concept, simplified window | Real CA-7's schedule-scan lookahead is a genuine concept; OpenJES's fixed 60-minute window (hand-tuned, defined independently in two files) is a simplification of how the real scan actually works. |
| Late-job / due-out tracking (`DUEOUT=`) | Faithful concept, simplified mechanics | Real, confirmed CA-7 feature (jobs can be flagged when they're late). OpenJES's version is a single deadline time that overlays a `LATE` queue code on top of `ACT`/`REQ`/`RDY`/`SCAN` — real CA-7's own late-notification mechanics (e.g. its "prompting messages" concept) are almost certainly more elaborate than this. |
| Forecasting (multi-day lookahead report) | Faithful concept | Real, confirmed CA-7 feature, distinct from `SCAN`'s short window. OpenJES's version projects `OJSCYC`/`OJSCAL` forward day by day; real CA-7's own forecast implementation is almost certainly more elaborate internally, but the concept — and the "capacity planning, not imminent-trigger" distinction from `SCAN` — is faithful. |

## Operator actions

| Feature | Category | Notes |
|---|---|---|
| `D` (demand) | Faithful | |
| `H`/`R` (hold/release), hold-until-date | Faithful concept | Real CA-7 supports holding a job; the specific "auto-release on a future date" mechanic is OpenJES's own convenience, not a claim about exactly how CA-7's own hold dates work internally. |
| `CX` (cancel) | Faithful | |
| `RR` (rerun N times), `RT` (rerun from top) | OpenJES framing | Real CA-7 supports rerun and has cascading-reset concepts; the specific "queue N runs, count down" (`RR`) and "reset every descendant to PENDING" (`RT`) mechanics are OpenJES's own implementation choices, not a direct copy of CA-7's own internal rerun logic. |
| `FC` (force-complete) | Faithful | Real CA-7 concept — mark a job complete without running it. |
| Confirmation prompts before `CX`/`FC` | OpenJES invention | Not a specific claim about CA-7's own UI; added here because it's good operational practice for a destructive action. |
| Virtual resources (throttling pools) | Missing entirely | Real, confirmed CA-7 feature (arbitrary named resource pools limiting concurrent job submission) — `ROADMAP.md`'s "job-class throttling" item is a narrower stand-in for this, not the real thing. |
| Job "sets" (bulk demand/hold/release) | Unconfirmed | Plausible real CA-7 concept; not independently confirmed by this project's own research, so neither claimed nor built. |

## Screens

| Screen | Category | Notes |
|---|---|---|
| Job Definition (`OJSJOBP`/`OJSJOBED`) | Faithful concept | Stands in for CA-7's own job-definition database screen (CA-7 calls it "DB.1"; OpenJES doesn't use that numbering). |
| Job Monitor / `LQ` (`OJSMONP`/`OJSMONX`) | Faithful concept | Stands in for CA-7's queue-browse screens. |
| `RQMTS`/`RQ` | Faithful | Real CA-7 requirements-explanation concept. |
| Run History / `LH` (`OJSLRLP`/`OJSLRLX`) | Faithful concept | Stands in for CA-7's LRLOG (list run log). |
| Job Flow / `FLOW` (`OJSFLOWP`/`OJSFLOWX`) | OpenJES invention, real underlying concept | CA-7 does have job-flow/network displays; the specific tree-rendering, the `(REQUIRES ALL: ...)` annotations, and rendering a multi-predecessor job once under each parent are all OpenJES's own design, not a copy of a specific CA-7 screen layout. |
| Job Documentation / `OJSDOCX` | Faithful concept, simplified mechanics | Real CA-7 has its own job-documentation database (CA-7 calls it "DB.3"). OpenJES's version — up to 8 fixed-length lines, stored as repeated `DOC=` entries in the same control table rather than a separate documentation database — is a deliberate simplification, not a claim that CA-7's own DB.3 works this way internally. |
| Forecast / `FRC` (`OJSFRCP`/`OJSFRCX`) | Faithful concept, OpenJES mechanics | Real CA-7 forecast concept (see the Job types and queue states table above); the specific projection mechanism — extending `OJSCYC`/`OJSCAL` with an explicit-date parameter and iterating day by day — is OpenJES's own implementation choice, not a claim about how CA-7's own forecast is built internally. |
| Workstation Networks | Missing entirely | Real, confirmed CA-7 feature (manual/non-mainframe steps interleaved with real jobs) — out of scope for a project fundamentally about JES batch jobs. |

## Naming and terminology

| Item | Category | Notes |
|---|---|---|
| `OJSxxxxx` module names | OpenJES invention | Real CA-7's own internal module names are different (and mostly irrelevant to a user of the product anyway) — OpenJES's naming is just this project's own convention, not an attempt to mimic CA-7's actual internals. |
| Queue codes shown as literal text (`REQ`, `RDY`, etc.) | Faithful | These are the terms CA-7 operators actually see and use. |
| `SSCN` as a term | OpenJES abbreviation | "Scheduled scan" is real CA-7 terminology; `SSCN` as a specific short label is OpenJES's own abbreviation for it, not a CA-7 term you'd see verbatim. |

## The Assembler layer (separate branch)

The entire V1.1 preview (`OJSRES`/`OJSJTE`/`OJSSTOP`, the CSA anchor,
the circular queue) is **OpenJES invention** at the implementation
level, even though the *goal* — event-driven wake-up instead of
timer-based polling — reflects a real architectural pattern IBM
shops use for exactly this reason. Real CA-7 has its own actual
implementation of job-completion detection, entirely different in
its specifics from anything in `asm/`. Don't take any field name,
offset, or design choice in the Assembler preview as a claim about
how real CA-7 is actually built internally — see
`doc/v1-assembler-preview.md` for what's separately sourced/confirmed
there (a real MVS CVT field name is not the same claim as "this
mirrors CA-7's own code").

## Sources

- Wikipedia: CA-7 (software)
- Broadcom: CA 7 Workload Automation product pages and the CA
  Workload Automation CA 7 Edition Primer/Command Reference — job
  documentation, late-job prompting, virtual resources, and
  forecasting are each confirmed directly against Broadcom's own
  material rather than recalled from general familiarity with the
  product.

If you find a place in this project where a claim above turns out to
be wrong, that's a documentation bug — say so and it'll get fixed
the same way every other mistake in this project has been: found,
fixed, and flagged rather than quietly patched over.
