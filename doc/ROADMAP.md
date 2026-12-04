# OpenJES Scheduler — Mainframe Batch Job Automation Subsystem

**Roadmap.** A menu of where this project could go next, organized by
area. Items marked **(quick)** are small, self-contained changes;
**(bigger)** means a genuine multi-file build like the last several
rounds; **(needs your system)** means it isn't something more code
from here can resolve — it needs an actual Hercules run.

## Already delivered

Schedule cycles (daily through custom), multi-predecessor
dependencies (AND logic, `WAITFOR=`) and OR-condition triggers
(`WAITFORANY=`), dataset-triggered jobs (`WAITFORDS=`), a daily
rollover fix so terminal-state jobs actually run again on subsequent
days, hold/release/cancel with hold-until-date (cancel and
force-complete now ask for confirmation first),
rerun/rerun-from-top/force-complete, `LQ`/`RQMTS` queue maintenance
with real time/cycle/dataset-eligibility checking, job type
classification (`AUTO`/`RUN`/`DEMAND`), a scheduled-scan lookahead
tier (`SSCN`/`SCAN`) and its flip side, late-job/due-out tracking
(`DUEOUT=`/`LATE`), a Forecast screen projecting calendar eligibility
days ahead, JCL-existence checking with on-the-spot starter-stub
generation for brand-new custom jobs, job documentation (CA-7's own
"DB.3" concept), a structured run-history/audit trail
(`OPENJES.HISTORY` + LRLOG-style browse), a Job Flow structure view
(predecessor/successor tree, both directions), a 15-part learning
platform, two distribution methods (self-unloading JCL deck + AWS
tape) plus a third, separate deck for the V1.1 preview's source
files, a V1.1 Assembler preview (resident trigger task, CS-protected
circular queue, termination exit, STOP utility), and a fidelity guide
(`doc/CA7-FIDELITY.md`) classifying every feature as real CA-7 or
OpenJES's own.

## Scheduler core / control table

- **Control-table lint / dangling-reference check (quick–bigger)**:
  nothing today validates that a `WAITFOR=`/`WAITFORDS=` entry
  actually points at a real job or dataset. Typo a predecessor's
  name and the job doesn't error — it just sits in `REQ` forever,
  since `ALLREQDONE` is checking a name that will never show
  `COMPLETE` because it was never a real job. No message anywhere
  explains why. Given how much of this project depends on hand-typed
  or manually-edited control-table entries, this is the single
  biggest "silently wrong, not loudly broken" risk in the whole
  system — worth fixing before most of what follows on this list.
  Could live in `OJSJOBED`'s save path (catch it as you type) or as
  a standalone report (catch it across the whole table at once).
- **JCL override at demand/rerun time (bigger)**: temporarily
  substitute a parameter or two without editing the base JCL member —
  real CA-7 supports this for one-off runs. Would need either JCL
  symbolic substitution support or a "patch this one DD before
  submitting" mechanism in `OJSSUB`/`OJSDEMND`/`OJSRERUN`.
- **Virtual resources (bigger)**: real CA-7 lets you define arbitrary
  named resource pools (not necessarily tied to job class — could be
  anything, e.g. "only 2 jobs may hold the TAPE resource at once") to
  throttle concurrent submission. `OJSCHED` currently submits every
  eligible job every cycle with no concurrency cap of any kind — this
  supersedes the narrower "job-class throttling" framing from an
  earlier round of this roadmap, since real CA-7's actual mechanism is
  more general than that.
- **Named/shared calendars (bigger)**: real CA-7 lets many jobs
  reference one centrally-maintained calendar (e.g. a company holiday
  list) instead of each job defining its own `DAYS=`/`DATES=`
  independently. Every job in this project's control table is fully
  self-contained today — genuine duplication if, say, ten jobs all
  need to skip the same holidays.
- **Processing-date vs. calendar-date (bigger)**: jobs that logically
  belong to "yesterday's" cycle even though they physically run after
  midnight — a real CA-7 nuance this project doesn't model at all.

## CA-7 style screens / operator UX

- **Queue-depth visibility for the circular queue (quick)**: `OJSAQN`
  (20 slots) is a guess at a reasonable depth; nothing currently
  surfaces how close to full it's gotten in practice.
- **Dry-run demand (quick–bigger)**: since this project is explicitly
  educational, a demand mode that shows what *would* happen — which
  requirements are already satisfied, what the actual `OJSSUB` call
  would look like — without actually submitting anything, would let
  someone learning the system experiment without consequence. A new
  line command (e.g. `DR`) or a flag on `D` itself.

## Operations / reliability

- **Operator alerting on failure (quick)**: every failure gets logged
  beautifully (`OPENJES.LOG`, `OPENJES.HISTORY`, the `LH` screen) —
  but logging is passive. Nothing pushes that information anywhere;
  someone has to think to check `LQ`. A real 24/7 shop needs to know
  a job failed *now*. A `WTO` or `TSO SEND` to a configured operator
  on `FAILED` status, added to `HANDLEFAIL`'s retries-exhausted path,
  would close the biggest gap between "looks like a real scheduler"
  and "operates like one." Now that `LATE` (due-out overdue) exists
  as its own queue code, this pairs naturally with it — alerting on
  `LATE` as well as `FAILED` would cover both "broke" and "never
  happened when it should have."
- **An uninstall path (quick)**: `OJSINST.jcl` allocates ten
  datasets; nothing deallocates them. Anyone wanting a clean slate,
  or to reclaim the space, has no symmetric tool — a straightforward
  companion JCL job doing the deletes would close this.
- **Backup/undo for `OPENJES.CONTROL` (quick–bigger)**: `OJSJOBED`
  rewrites the *entire* control table on every save. One mistake —
  a bad edit, an accidental `DEL` — and the previous version is
  simply gone, with no history and no way back. Even a single
  most-recent-version backup copy, written just before each rewrite,
  would turn "gone" into "one restore away."

## Reporting / analytics

Now genuinely well-scoped, since `OPENJES.HISTORY` exists to query:

- **Run-time statistics (quick–bigger)**: average/longest run time per
  job, computed from consecutive `SUBMIT`/`COMPLETE` pairs in the
  history — a natural `LH`-adjacent report.

## Learning platform

- **A lesson on the V1.1 Assembler preview's architecture (quick)**:
  the preview has its own document but no learning-platform lesson
  walking through *why* it's shaped the way it is (ECB posting,
  circular queue, single-consumer assumption) at the same
  teaching-first level as the other 12 lessons.
- **A "reading OPENJES.HISTORY by hand" lesson (quick)**: a short
  exercise in manually filtering the structured history without the
  `LH` screen, for understanding the raw format.

## V1.1 Assembler / operational hardening

- **Confirmation of the remaining flagged field-level details against
  a real system (needs your system)** — `CVTPTR`/`CVTSHRVM` are now
  real, sourced CVT fields rather than guesses, but `IEFACTRT`'s
  actual parameter layout, the chosen CSA scan bound's reasonableness,
  and CS availability on your Hercules build all still need it. This
  is the one item on this whole list that genuinely can't be resolved
  by more code from here.
- **A self-contained SVC 99 call inside `OJSRES`** instead of relying
  on JCL-level DD allocation for the internal reader — would remove
  one of the two remaining "not verified" caveats, at the cost of
  adding new, currently-avoided complexity.

## Security / multi-user

- **Basic operator authorization (bigger)**: today, anyone with ISPF
  access can hold/release/demand/cancel/force-complete anything — no
  authorization model at all. A simple userid allowlist check (against
  `&ZUSER`) before destructive actions would add real-world realism
  CA-7 itself has extensively (via its own security or RACF
  integration).

## Probably out of scope, flagged for completeness anyway

- **Workstation Networks**: a real, confirmed CA-7 feature — manual,
  non-mainframe steps ("call operations," "verify report delivered")
  interleaved with real jobs in the same network. This project is
  fundamentally about actual JES batch jobs; stretching it to also
  model manual human steps would be a genuinely different project,
  not an extension of this one. Listed here so it's not silently
  missing from the record, not because it's likely to get built.

## How to pick

Same as the last several rounds — tell me an area or a specific item
and I'll scope and build it. If several appeal, I'd rather take them
one at a time than guess at combining them, given how much each of
the recent single items turned out to involve.
