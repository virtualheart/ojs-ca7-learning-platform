# OpenJES Scheduler — Mainframe Batch Job Automation Subsystem

**Complete project overview.** One document, start to finish: what
this is, how it's built, every feature it has, how it compares to the
real thing, and what's still open. Every other document in this
project goes deeper on one topic; this one is the map of all of them.

## What this is

OpenJES Scheduler is an educational mainframe batch job automation
subsystem — a CA-7-style scheduler for a Hercules-emulated IBM
mainframe running MVS 3.8J (TK4-/TK5). It teaches the concepts real
mainframe workload-automation tools use — schedule definitions, job
dependencies, operator actions, queue states, run history — by
actually implementing them, in REXX and ISPF, against a real (if
emulated) MVS system.

**It is not CA-7, and it doesn't pretend to be.** It is not
production software, has no dependency on DB2 or CICS, and every
place it diverges from how the real product works is documented
rather than glossed over — see "How faithful is this?" below.

## Architecture at a glance

Five layers, each independently understandable:

1. **REXX core** (`rexx/`) — the actual scheduler engine. `OJSCHED`
   is the driver, run repeatedly (by cron-equivalent, or by hand) to
   evaluate every job against its trigger conditions and submit the
   eligible ones. Sixteen other modules handle submission (`OJSSUB`),
   logging (`OJSLOG`), calendar math (`OJSCAL`/`OJSCYC`), and every
   ISPF screen's own logic.
2. **Control table** (`control/OPENJES.CONTROL.txt`) — the schedule
   itself, one `KEY=value` block per job. This is what an operator
   actually edits (via the Job Definition screen) to bring a new job
   under the scheduler's control.
3. **State and history** (`OPENJES.STATE`, `OPENJES.LOG`,
   `OPENJES.HISTORY`) — persisted run status, a flat human-readable
   log, and a structured, queryable audit trail.
4. **ISPF screens** (`panels/` + their driver execs) — the CA-7-style
   operator interface: Job Definition, Job Monitor, Hold/Release,
   Demand, Run History, Job Flow, and Job Documentation.
5. **V1.1 Assembler preview** (`asm/`) — an optional, separate,
   higher-risk layer replacing timer-based polling with event-driven
   wake-up. Off by default; see its own document before touching it.

Two ways to get all of this onto an actual system: a self-unloading
JCL deck (`dist/OJSBUILD.jcl`) or an AWS virtual tape image
(`dist/OJS-DIST.aws`) — see "Getting it running" below.

## Complete feature inventory

**Scheduling**
- Calendar cycles: `DAILY`, `WEEKLY`, `MONTHLY`, `QUARTERLY`,
  `SEMIANNUAL`, `YEARLY`, `CUSTOM` (`CYCLE=`, `DAYS=`, `DOM=`,
  `MONTHS=`, `DATES=`)
- A daily rollover pass so terminal-state jobs actually re-fire the
  next day rather than staying `COMPLETE` forever

**Dependencies**
- `WAITFOR=` — AND logic: every named predecessor must complete.
  Scales to any number, demonstrated at two (`MERGE01`) and three
  (`GLCONSOL`) predecessors, the latter deliberately carrying no
  `TIME=` at all to show pure event-driven firing
- `WAITFORANY=` — OR logic: any one named predecessor completing is
  enough. Composable with `WAITFOR=` on the same job
- `WAITFORDS=` — dataset triggers: eligible once every named dataset
  exists in the catalog, checked every cycle, combinable with `TIME=`
  and/or job dependencies

**Job types and queue states**
- `AUTO` (has some automatic trigger) vs. `RUN` (demand/rerun/force
  only) vs. `DEMAND` (how the *last* run actually happened)
- Queue codes: `REQ`, `RDY`, `SCAN` (scheduled-scan lookahead — an
  `AUTO` job whose trigger is coming up soon), `ACT`, `DONE`, `FAIL`,
  `HLD`, `CNCL`, and `LATE` (overdue against a `DUEOUT=` deadline)

**Operator actions** (Job Monitor line commands)
- `D` (demand), `H`/`R` (hold, optionally until a date, /release),
  `CX` (cancel, asks for confirmation), `RR`/`RT` (rerun N times /
  rerun-from-top, cascading reset), `FC` (force-complete, asks for
  confirmation), `RQ` (requirements explanation)

**Job Definition and custom jobs**
- Full CRUD on the schedule via the Job Definition screen
- JCL-existence checking on save, with an offer to generate a
  starter stub on the spot for a brand-new job
- Any job name you type is real and independent — nothing about the
  shipped samples is special-cased

**Job Documentation**
- Real CA-7's own "DB.3" concept: up to 8 lines of free-text
  recovery notes/contacts per job, maintained on its own screen,
  surgically updated so editing a job elsewhere never silently
  deletes its notes

**Run history and job flow**
- `OPENJES.HISTORY` — structured, queryable audit trail (`LH`,
  `LH,JOB=`, `LH,EVENT=`, `LH,DATE=`)
- Job Flow — a rendered predecessor/successor tree, both directions,
  with `FLOW,JOB=` filtering to just what's relevant to one job

**V1.1 Assembler preview**
- A resident trigger task, a CS-protected circular queue, a
  termination exit, and a STOP utility — event-driven wake-up instead
  of timer polling. Two of its CVT fields (`CVTPTR`, `CVTSHRVM`) are
  sourced directly from the real MVS 3.8J mapping macro rather than
  guessed; several other details still need confirmation against an
  actual running system — see `doc/v1-assembler-preview.md`.

**Distribution and installation**
- Two self-unloading JCL decks and an AWS virtual tape — all
  mainframe-native output, independently validated (structural
  checks, byte-level ASCII sweeps, member-count verification) every
  time any of them changes. The tooling that generates them runs on
  the development side only; nothing you receive requires anything
  beyond a 3270 session.

## Getting it running

Full walkthrough: `doc/INSTALL.md`. In short: create an 80-byte-record
carrier PDS, upload just `OJSINST.jcl` and `OJSBUILD.jcl` (everything
else travels inside `OJSBUILD.jcl` as inline data), submit
`OJSINST.jcl` to allocate ten datasets, then `OJSBUILD.jcl` to
populate all of them. Five to ten minutes on a running Hercules
instance.

## How faithful is this to real CA-7?

Full breakdown, feature by feature, sourced from Broadcom's own
documentation rather than recalled from memory: `doc/CA7-FIDELITY.md`.
In short — genuinely faithful: calendar cycles, `WAITFOR=`/
`WAITFORANY=`/`WAITFORDS=`, job types, queue codes, `RR`/`FC`, Job
Documentation. Deliberately simplified: the `SCAN`/`LATE` mechanics,
`WAITFORDS=`'s existence-only check. Entirely OpenJES's own
invention: the specific module naming, Job Flow's tree rendering, the
entire Assembler implementation. Real CA-7 features not built here at
all: named/shared calendars, processing-date vs. calendar-date,
virtual resource pools, forecasting, Workstation Networks.

## The CA-7 Learning Platform

A 15-part, hands-on curriculum (`doc/learning-platform/`), one
concept per lesson, each with a walkthrough and check-your-
understanding questions that send you back into the actual REXX
source rather than just the screens:

| # | Topic |
|---|---|
| 00 | Orientation, prerequisites |
| 1 | Defining and running your first job |
| 2 | Dependencies — `WAITFOR=` chains, multi-predecessor (two-way and three-way, the no-`TIME=` distinction) |
| 3 | Calendar scheduling — every `CYCLE=` type |
| 4 | Hold/release/cancel, including hold-until-date and the `CX` confirmation |
| 5 | Rerun/rerun-from-top/force-complete, including the `FC` confirmation |
| 6 | Queue maintenance — `LQ`/`RQMTS` |
| 7 | Capstone — a five-stage pipeline, with a break-and-diagnose exercise |
| 8 | Run history — `LH` and its filters |
| 9 | Dataset triggers — `WAITFORDS=` |
| 10 | Job Flow — the predecessor/successor tree |
| 11 | Job types — `AUTO`/`RUN`/`DEMAND`/`SSCN` |
| 12 | Building a fully custom job from scratch |
| 13 | Job Documentation |
| 14 | OR-condition triggers (`WAITFORANY=`) and due-out/late-job tracking (`DUEOUT=`) |

## Known limitations (the honest version)

The full list, with reasoning, is in `doc/README.md`'s "Honest
caveats" section. The headline ones:

- Several classification behaviors (`SCAN`, `LATE`, multi-predecessor
  logic) are independently reimplemented in both `OJSMONX` and
  `OJSFLOWX` rather than shared — an accepted duplication pattern,
  but it means tuning one without the other creates disagreement
  between screens.
- `OJSDOCX`'s surgical single-job update and every other writer's
  last-write-wins behavior mean concurrent edits from two screens at
  once can silently lose one side's change.
- The V1.1 Assembler preview still has field-level details (exact
  `IEFACTRT` parameter layout, the chosen CSA scan bound's
  reasonableness, CS instruction availability) that only confirmation
  against a real running system can resolve — the one category of
  open item this project can't close by itself.

## What's next

Full roadmap, organized by area with effort estimates:
`doc/ROADMAP.md`. Candidate areas: a control-table lint/dangling-
reference check (flagged there as the single highest-value fix —
right now a typo in `WAITFOR=` fails silently, forever), operator
alerting on failure/lateness, named/shared calendars, virtual
resources, forecasting, an uninstall path, control-table backup, and
operator authorization.

## Document map

| Document | Covers |
|---|---|
| `doc/README.md` | The full feature reference — every screen, field, and command, in detail |
| `doc/INSTALL.md` | Step-by-step install, start to finish |
| `doc/CA7-FIDELITY.md` | Real CA-7 vs. OpenJES, feature by feature |
| `doc/ROADMAP.md` | Candidate future work, by area |
| `doc/NOTICE.md` | Educational-use scope and disclaimers |
| `doc/v1-assembler-preview.md` | The Assembler layer's design and open risk items |
| `doc/OJS-TAPE-INDEX.txt` | What's in each file of the AWS tape image |
| `doc/learning-platform/` | The 15-part curriculum itself |
| This document | The map of all of the above |
