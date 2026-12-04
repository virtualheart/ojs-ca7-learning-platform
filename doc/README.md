# OpenJES Scheduler — Mainframe Batch Job Automation Subsystem

**REXX scheduler core, CA-7 style ISPF screens, and an optional V1.1
Assembler preview.**

The REXX + JCL + ISPF layers are the complete, working scheduler and
the entire learning curriculum. Nothing under `asm/` is used by them;
that layer is a separate, higher-risk experiment you can ignore.

**Read `doc/NOTICE.md` first.** This is educational software for a
Hercules/TK4-/TK5 emulated mainframe lab — not production, not
production-grade, and not affiliated with or dependent on DB2, CICS,
or any other IBM product. OpenJES Scheduler is a general-purpose batch
scheduler; nothing in it touches DB2 or CICS in any way.

**Want the whole project in one read instead of this detailed
reference?** `doc/OVERVIEW.md` is the single all-in-one summary —
architecture, every feature, CA-7 fidelity, the learning platform,
known limitations, and a map to every other document, all in one
place. This file goes deep on each topic; that one is the map of all
of them.

**New to installing this?** `doc/INSTALL.md` is a single, concrete
walkthrough covering the `userid.qualifier(member)` dataset-naming
convention and exactly how to get files onto your Hercules instance —
start there if the "Installing" section below ever feels like it's
skipping a step.

**Wondering what's next?** `doc/ROADMAP.md` lists candidate future
features by area, distinguishing quick wins from bigger builds from
the one thing (real-system field confirmation) that only you can do.

**Wondering which parts are real CA-7 and which are OpenJES's own
invention?** `doc/CA7-FIDELITY.md` classifies every feature in this
project — faithful replication, deliberate simplification, or
something OpenJES made up for teaching purposes — so you never have
to guess what's genuinely transferable to a real CA-7 shop.

This release folds the v0.1/v0.2/v0.3 roadmap items into one
distributable REXX build for MVS 3.8J under Hercules (TK4-/TK5), adds
a set of ISPF panels modeled on enterprise schedulers such as CA-7,
adds the advanced queue-control actions those schedulers are known
for (hold-until-a-date vs. hold-indefinitely, override/rerun including
"rerun from the top," force-complete), adds CA-7's own queue-
maintenance vocabulary (`LQ`, `RQMTS`), includes a 15-part **CA-7
Learning Platform** curriculum (`doc/learning-platform/`), and
includes a **preview** of the V1.1 Assembler-resident trigger task
described in `doc/v1-assembler-preview.md` — read that document's risk
section before touching anything under `asm/`.

## Scheduler core (batch side)

- **Control table** (`OPENJES.CONTROL`): job definitions carry `DSN=`/
  `MEMBER=` (which JCL library and member to submit), `TIME=`, a
  CA-7-style **schedule cycle** (`CYCLE=DAILY|WEEKLY|MONTHLY|
  QUARTERLY|SEMIANNUAL|YEARLY|CUSTOM` with matching `DAYS=`/`DOM=`/
  `MONTHS=`/`DATES=`), `NEXT=`, `COND=`, `MAXRETRY=`,
  **`WAITFOR=`** (comma-separated — a job with multiple predecessors
  only becomes eligible once *every one* of them completes),
  **`WAITFORDS=`** (new — comma-separated dataset names; a job
  becomes eligible once *every one* exists in the catalog, checked
  every cycle, no `TIME=` required — see "Dataset-triggered jobs"
  below), `STATUS=ACTIVE|HELD|CANCELLED`, and `HOLDDATE=`. The older
  `DAYS=`/`FREQ=` fields still work — `OJSCHED` normalizes them onto
  `CYCLE=` automatically. A job may combine `TIME=`, `WAITFORDS=`,
  and `WAITFOR=` simultaneously — every specified condition must hold.
- **State table** (`OPENJES.STATE`): nine fields per job — status,
  retry count, last return code, JES job ID, last run date/time, a
  queued-run counter (`REQCNT`) that drives the rerun-N-times
  feature, and (new) **`LASTTYPE`**: `AUTO` if the last submission
  came from `OJSCHED` firing on its own, `DEMAND` if an operator
  action (demand, rerun, rerun-from-top, or force-complete) put it
  there instead — see "Job types" below.
- **Scheduler engine** (`OJSCHED`): each pass auto-releases any `HELD`
  job whose `HOLDDATE=` has arrived, **resets any `COMPLETE`/`FAILED`
  job to `PENDING` the first cycle on a new day** (a real bug fix —
  without this, a `DAILY` job or a dataset trigger would only ever
  fire once, ever, since nothing else clears a terminal state), checks
  cycle/dataset eligibility and time triggers, monitors running jobs,
  parses completion codes, fires dependents, and retries failures.
  Successful completions check `REQCNT`: if a rerun sequence is in
  progress, it resubmits automatically and only fires dependents once
  the count reaches zero.
- **Submission** (`OJSSUB`): TSO `SUBMIT` from a job-specific
  `DSN(MEMBER)`, capturing the JES-assigned job ID.
- **JES monitor / RC parser** (`OJSMON`): TSO `STATUS` +
  `OUTPUT ... PRINT(ddname)`, scanned for `COND CODE`/`ABEND`.
- **Cycle resolver** (`OJSCYC`): daily/weekly/monthly/quarterly/
  semiannual/yearly/custom.
- **Dependency resolver**: folded into `OJSCHED` (`FIRECHILDREN`).
- **Calendar helper** (`OJSCAL`): day-of-week, day-of-month, month
  abbreviation, and month-end primitives.
- **Logger** (`OJSLOG`): appends timestamped lines to `OPENJES.LOG`.

### Action modules (the CA-7 "advanced" features)

- **`OJSHOLDR(jobname, status [,holddate])`** — sets `STATUS=` in the
  control table. `HELD` with a date auto-releases the first scheduler
  cycle on or after that date; `HELD` with no date is an indefinite
  hold that only a manual `RELEASE` clears.
- **`OJSRERUN(jobname [,count])`** — CA-7's "rerun"/requeue: overrides
  whatever the job's current state is (COMPLETE, FAILED, CANCELLED —
  doesn't matter) and submits it right now, queued to run `count`
  times in a row (default 1) before dependents are allowed to fire.
- **`OJSRRTOP(jobname)`** — "rerun from top": walks the `WAITFOR=`
  chain to find every job that depends on this one, directly or
  transitively, resets all of them (and this one) back to `PENDING`,
  and resubmits just this job immediately.
- **`OJSFORCE(jobname)`** — CA-7's "force complete": marks the job
  `COMPLETE` with `RC=0000` **without submitting any JCL**, and fires
  any job waiting on it.

A correctness note from building these: reset/override rows are
intentionally shorter than a normal state row. REXX treats a blank
field used in arithmetic as an error, not zero, so `OJSCHED`'s state
reader defaults blank numeric fields to `0` before doing any math, and
every module that writes a JES ID substitutes a `-` placeholder rather
than leaving it blank — otherwise a blank in the *middle* of a
space-delimited row would shift every field after it.

## Queue maintenance — `LQ` and `RQMTS`

CA-7 doesn't just show a status word per job — it classifies every job
into a **queue**, and gives operators commands to browse and act on
those queues directly. `OJSMONX` now does the same:

- Every job is classified into `REQ` (pending, waiting on one or more
  unmet `WAITFOR=` predecessors — a job with several only leaves `REQ`
  once *all* of them complete), `SCAN` (an `AUTO` job whose
  `TIME=` will arrive within the lookahead window; see "Job types"
  below), `RDY` (pending, no unmet dependency — time/cycle-only, or
  every predecessor already completed), `ACT`
  (running), `DONE` (complete), `FAIL` (failed), `HLD` (control-table
  `STATUS=HELD`), `CNCL` (control-table `STATUS=CANCELLED`), or
  **`LATE`** (new — overdue against a `DUEOUT=` deadline; overlays on
  top of `ACT`/`REQ`/`RDY`/`SCAN`, see "Job types" below).
  `HLD`/`CNCL` are checked first and override the run-state
  classification.
- **`LQ`** (primary command, typed on `COMMAND ===>`) — `LQ` alone
  clears any filter and shows everything; `LQ,Q=RDY` (or the shorthand
  `LQ,RDY`) shows only that queue; `LQ,JOB=jobname` shows just one
  job. The screen's header line echoes the active filter.
- **`RQMTS,JOB=jobname`** (primary command) or **`RQ`** (line command,
  for the current row) — opens a small read-only screen (`OJSRQD`)
  explaining *why* a job is where it is. Handles any combination a job
  actually has: predecessor jobs and their statuses, dataset names and
  which are missing, and/or the time/cycle trigger and which part of
  it isn't met yet — not just one type at a time.

Filtering rebuilds the ISPF table from an in-memory master list rather
than trying to hide rows in place — simpler and more robust than
partial-table tricks, at the cost of a full table rebuild per filter
change (irrelevant at this scale).

## CA-7 style screens (ISPF)

- **Main menu** (`OJSMENU`/`OJSPANEL`) — options 1-8: Job Definition,
  Job Monitor, Hold/Release (optional hold-until date), Demand, Run
  History, Job Flow, Job Documentation, Forecast, plus Exit. Rerun,
  Rerun-from-Top, Force Complete, `LQ`, and `RQMTS` live on the
  monitor screen rather than the menu, matching where CA-7 itself puts
  queue actions. Reach it with `O` or `M` after running
  `EX 'OJS.EXEC(OJSLIB)'`, or with `OJSPANEL` when `SYSEXEC` already
  includes `OJS.EXEC`.
- **Job Definition screen** (`OJSJOBP`/`OJSJOBED`) — a one-line
  scrollable job list plus a full detail panel. The detail panel has a
  **HELD UNTIL DATE** field, a **WAIT FOR DATA SET(S)** field for
  `WAITFORDS=`, a **WAIT FOR ANY OF** field for `WAITFORANY=`, and a
  **DUE-OUT TIME** field for `DUEOUT=`. PF7/PF8 scroll the list;
  `E`/`S` opens a job, `D`/`DEL` deletes it. `ADD` prompts for a
  unique name, then opens the detail panel — any job name you type is
  a real, independent job, not a variant of the shipped samples.
  ENTER saves the current detail row and returns to the list; PF3 in
  the detail panel cancels that row's edits; PF3 on the list saves the
  whole control table. On save, if the JCL a job points at
  (`DSN(MEMBER)`, defaulting to `USER.JCL(jobname)`) doesn't exist yet,
  a pop-up offers to generate a minimal starter stub on the spot — see
  "Building your own custom jobs" below.
- **Job Monitor screen** (`OJSMONP`/`OJSMONX`) — scrollable queue
  display: job name, **Q** (queue code), **TY** (job type, `AUTO` or
  `RUN`), JES job ID, status, JCL data set, last run date/time, return
  code, and a **RUNS** column for outstanding queued reruns. A job no
  longer present in JES is reported as `FAILED`/`DONE` with `----`
  instead of staying `RUNNING`. Line commands:
  - `D`  — **DEMAND**: run it now
  - `H`  — **HOLD**: prompts for an optional hold-until date
  - `R`  — **RELEASE**
  - `CX` — **CANCEL**: asks for `YES` confirmation first
  - `RR` — **RERUN**: prompts for how many times to run
  - `RT` — **RERUN FROM TOP**: resets the whole downstream chain
  - `FC` — **FORCE COMPLETE**: marks it done without running it, asks
    for `YES` confirmation first
  - `RQ` — **REQMTS**: requirements display for this row
- **Parameter prompt** (`OJSPRM`) — small pop-up used by `H`/`RR` to
  collect their one optional value, and (new) by `CX`/`FC` to collect
  a `YES` confirmation before acting — the same mechanism, reused for
  a different purpose rather than a second pop-up panel.
- **Requirements display** (`OJSRQD`, new) — read-only pop-up used by
  `RQ`/`RQMTS`.
- **Run History screen** (`OJSLRLP`/`OJSLRLX`, new) — CA-7's LRLOG
  concept: a read-only, newest-first audit trail with `LH` filtering.
  See "Run history / audit trail" below.

Each module stays a small, independent external REXX function or
exec, resolved through `SYSEXEC`/`SYSPROC` (batch) or `ISPPLIB`
(panels), per the project's coding rules.

## Dataset-triggered jobs

Real CA-7 can trigger a job off a dataset's arrival, not just time or
job completion — this was the first item on the project roadmap, now
built. `WAITFORDS=dsn1,dsn2,...` makes a job eligible once *every*
named dataset exists in the catalog, checked every scheduler cycle via
`SYSDSN()` — no `TIME=` is required, though one can be combined if the
job should only fire at/after a specific time *and* once the file has
arrived. A job may combine `TIME=`, `WAITFORDS=`, and `WAITFOR=` all
at once; every specified condition must hold simultaneously.

The sample `PROCESS1` job demonstrates this: it has no `TIME=` at
all, only `WAITFORDS=OJS.SAMPLE.FEEDFILE`. Submit `jcl/MAKEFEED.jcl`
to simulate the feed arriving (it just creates that dataset), and
`PROCESS1` fires on the very next `OJSCHED.jcl` cycle. `PROCESS1`
itself deletes the feed file after "processing" it — a real
dataset-triggered job must consume its trigger (delete, rename, or
move it) or, combined with the daily rollover above, it would see the
same file still present and immediately refire the next day.

**A note on `SYSDSN()`**: this is a classic TSO/E REXX external
function, the same general family as `OUTTRAP` (already used
elsewhere in this project without special caveat). Like every other
dataset reference in this project, `ALLDSNOK` passes bare (unquoted)
dataset names — if your installation's TSO profile enforces a
dataset-name prefix, the same consideration already noted in
`doc/INSTALL.md` for installing this project applies here too.

## OR-condition triggers — WAITFORANY=

Every dependency in this project used to be AND logic —
`WAITFOR=A,B` means *both* must complete. Real CA-7 setups also need
"fire once *any one* of several predecessors completes" (three
regional extract jobs and a consolidation step that should start the
moment the first lands, not wait for all three). **`WAITFORANY=`**
is that OR-condition, composable with `WAITFOR=` on the same job —
if both are set, the AND-list must be fully complete *and* at least
one of the OR-list must be complete.

The sample `ALERT01` (`WAITFORANY=MONITORA,MONITORB`) demonstrates
this directly against lesson 2's `MERGE01` (`WAITFOR=FEEDA01,FEEDB01`,
AND logic) — same shape, opposite logic. Touches the same three
places multi-predecessor AND logic already touches: `OJSCHED` (a new
`ANYREQDONE` helper, alongside `ALLREQDONE`), `OJSMONX`, and
`OJSFLOWX` (whose tree rendering now shows `(REQUIRES ANY: ...)`
alongside `(REQUIRES ALL: ...)`, and whose root/backward-trace logic
was updated to treat a `WAITFORANY=`-only job as *not* a root, and to
trace backward through OR-links for `FLOW,JOB=` filtering).

## Due-out / late-job tracking — DUEOUT=

Real CA-7's own "late job" concept, confirmed directly against
Broadcom's documentation (see `doc/CA7-FIDELITY.md`) — the flip side
of `SSCN`/`SCAN`: instead of "coming up soon," it's "this should have
started or finished by now and hasn't." **`DUEOUT=hhmm`** sets that
deadline; a job that hasn't reached `COMPLETE` by then shows queue
code `LATE` instead of whatever it would otherwise show — see "Job
types" below for exactly how `LATE` interacts with every other queue
code.

The sample `LATERPT1` (`TIME=0600`, `DUEOUT=0615`) demonstrates this.
`OJSMONX` and `OJSFLOWX` both implement the `LATE` overlay
independently (their third area of intentionally-duplicated
classification logic, after multi-predecessor and `SSCN`).

## Run history / audit trail — real LRLOG, not just a flat log

Every prior release logged everything as free text to `OPENJES.LOG` —
readable, but not queryable. `OJSLOG`'s calling convention changed
from a single blob of pre-formatted text to structured fields:
`CALL OJSLOG jobname, event, jesid, rc, detail`. It now dual-writes:

- **`OPENJES.LOG`** — the same flat, human-readable trail as before,
  reconstructed from the structured fields so it reads almost
  identically to prior releases.
- **`OPENJES.HISTORY`** (new) — one structured line per event:
  date, time, job name, event code (`SUBMIT`, `COMPLETE`, `FAIL`,
  `ABEND`, `RETRY`, `EXHAUST`, `DEMAND`, `HOLD`, `RELEASE`, `CANCEL`,
  `RERUN`, `RRTOP`, `FORCE`, `EXPIRE`, `ERROR`), JES job ID, return
  code, and free-text detail — queryable rather than grep-only.

**Every call site was converted** — over 20 of them across `OJSCHED`,
`OJSDEMND`, `OJSRERUN`, `OJSRRTOP`, and `OJSFORCE`. This also closed a
real gap: `OJSHOLDR` (hold/release/cancel) previously logged nothing
at all; it now writes `HOLD`/`RELEASE`/`CANCEL` events like everything
else.

**Run History screen** (`OJSLRLP`/`OJSLRLX`) browses `OPENJES.HISTORY`
newest-event-first — deliberately read-only, since there's nothing to
*do* to a history line, only look at it. Primary commands:
- `LH` — show everything
- `LH,JOB=jobname` — one job's full history
- `LH,EVENT=code` — one event type across every job
- `LH,DATE=yyyymmdd` — one day's activity

Reachable from the main menu (option 5) alongside Job Definition, Job
Monitor, Hold/Release, and Demand.

## Building your own custom jobs — not just the sample stack

Every sample shipped with this project (`PAY001`, `REPORT01`,
`ARCHIVE01`, `FEEDA01`/`FEEDB01`/`MERGE01`, `PROCESS1`, the capstone
pipeline) exists purely to teach a concept — nothing about the
scheduler treats them specially. `ADD` on the Job Definition screen
creates a genuinely blank row; any job name you type in becomes a
real, independent job the moment you save it, exactly like CA-7's own
schedule-definition screen (DB.1) lets an operator bring any job under
the scheduler's control.

The one thing that used to require leaving `OJSJOBED` entirely — first
writing the JCL in ISPF Edit, *then* coming back to define the
schedule — is now handled in one place: on save, if the JCL your job
points at doesn't exist yet, a pop-up (reusing the same `OJSPRM`
mechanism as `H`/`RR`/`CX`/`FC`) offers to generate a minimal starter
stub (`JOB` card + one `IEFBR14` step, ready to replace with real
work) right where you're already sitting. Saying no just saves the
job anyway — the check never blocks you, it only offers help.

`doc/learning-platform/12-custom-jobs.md` walks through the whole
loop: pick your own job name, define it, get the generated stub, watch
it run, then edit the stub into something that actually does work.

## Job Documentation — CA-7's own "DB.3" concept

Real CA-7 keeps a documentation database attached to every job —
recovery instructions, contacts, special handling notes — separate
from the schedule definition itself. This project's version:
**Job Documentation** (`OJSDOCP`/`OJSDOCX`, menu option 7) prompts for
a job name, shows up to 8 lines of existing free-text notes (blank if
none), and lets you edit them.

Deliberately **not** a full-table rewrite like `OJSJOBED`'s own save —
`OJSDOCX` surgically splices just the target job's `DOC=` lines back
into `OPENJES.CONTROL`, leaving every other field and every other job
completely untouched. `OJSJOBED` itself was updated to carry a job's
existing `DOC=` lines through its own edit session unchanged, even
though it provides no UI to view or edit them — without that, saving
a job via the Job Definition screen would have silently deleted its
documentation the moment someone touched it there, since a full-table
rewrite can only re-emit fields it knows about.

The sample `PAY001` ships with real example documentation — check it
via option 7 to see the format. See `doc/CA7-FIDELITY.md` for exactly
how this compares to CA-7's own documentation database (the concept
is faithful; the "8 fixed lines stored as repeated control-table
entries" mechanic is OpenJES's own simplification).

## Job types — AUTO, RUN, DEMAND, SSCN, and LATE

Five ways CA-7 (and now this project) distinguishes *how* a job gets
into the queue, shown across the monitor screen, `RQMTS`, and Job
Flow:

- **`AUTO`** — the job has some automatic trigger of its own
  (`TIME=`, `CYCLE=`, `WAITFOR=`, and/or `WAITFORDS=`) and fires on
  `OJSCHED`'s own schedule, unattended.
- **`RUN`** — the job has *none* of those fields set. It never fires
  on its own; only `D` (demand), `RR`/`RT` (rerun/rerun-from-top), or
  `FC` (force-complete) can move it. Both are shown as a new **TY**
  column on the monitor screen (`LQ`) — computed from the control
  table, not something you set directly.
- **`DEMAND`** (tracked as `LASTTYPE` in `OPENJES.STATE`) — whether
  the job's *most recent* submission was `OJSCHED` firing
  automatically (`AUTO`) or an operator action (`DEMAND` — this
  covers demand, rerun, rerun-from-top, and force-complete alike,
  all operator-initiated). This is a genuinely new, previously
  unpersisted piece of state — the run-history screen already logged
  *which* action happened as an event, but nothing before this
  tracked it as a queryable per-job field.
- **`SSCN`** (scheduled scan) — a new queue tier, **`SCAN`**, sitting
  between `REQ` and `RDY`: an `AUTO` job whose `TIME=` hasn't arrived
  yet, but *will* within a 60-minute lookahead window (tunable —
  `LOOKAHEAD` near the top of `OJSMONX`'s and `OJSFLOWX`'s
  classification logic), shows `SCAN` instead of plain `REQ`. A job
  on the wrong day of the week for its `CYCLE=` never shows `SCAN`,
  only `REQ` — the distinction is specifically "due soon," not just
  "not due right now for any reason." This is **display-only**:
  `OJSCHED`'s actual firing logic is completely unchanged, still the
  same exact `TIME=` match every cycle. `LQ,Q=SCAN` filters to just
  these.
- **`LATE`** (due-out, real CA-7's own "late job" concept) — a job
  carrying `DUEOUT=hhmm` that hasn't reached `COMPLETE` by that time
  shows `LATE` instead of whatever it would otherwise show
  (`ACT`/`REQ`/`RDY`/`SCAN`). Never overrides `HLD`/`CNCL` (explicit
  operator holds) or `DONE`/`FAIL` (already resolved) — `LATE` is
  about ongoing risk, not a permanent mark against a job that
  eventually finished. `LQ,Q=LATE` filters to just these.

## Forecast — what will run over the next N days

A real, confirmed CA-7 feature (see `doc/CA7-FIDELITY.md`), distinct
from `SSCN`/`SCAN`'s short lookahead: `SCAN` answers "what's coming up
in the next hour," Forecast answers "what will run this week/month,"
for capacity planning. **Forecast** (`OJSFRCP`/`OJSFRCX`, menu option
8) projects every calendar-eligible job forward across a date range —
`FRC` for the default 7 days, `FRC,DAYS=n` for up to 31.

Only jobs carrying a `CYCLE=` and/or `TIME=` are forecastable at all —
a job triggered purely by `WAITFOR=`/`WAITFORANY=`/`WAITFORDS=`, with
neither, has no calendar basis to project forward from. A forecastable
job that *also* carries one of those conditions still shows up (the
calendar portion is real information) with an annotation making clear
the calendar match alone doesn't guarantee it fires that day.

Built by extending `OJSCYC`/`OJSCAL` themselves with an optional
explicit date parameter (defaulting to today, so every existing
five-argument `OJSCYC` call across `OJSCHED`/`OJSMONX`/`OJSFLOWX`
keeps working exactly as before) rather than adding a fourth
independent reimplementation of cycle-matching logic — the one place
in this project's classification code where extending a shared
function was the right call instead of the usual accepted-duplication
pattern.

## Job Flow — the hierarchical structure of predecessor/successor chains

Two roadmap items in one screen: a "reverse `RQMTS`" (who depends on
*me*, not just what am I waiting on) and an on-demand job-flow
diagram. **Job Flow** (`OJSFLOWP`/`OJSFLOWX`, menu option 6) walks the
whole `WAITFOR=` graph — both directions — and renders it as an
indented tree:

- Bare `FLOW` — every root's full tree (every job with no job
  predecessor, and everything that cascades from it).
- `FLOW,JOB=jobname` — just the connected chain containing that job:
  every ancestor root it traces back to, down through every
  descendant, with that job marked `>>>`.

Root jobs are annotated with what actually triggers them —
`(TIME=0800)`, `(DATASET:OJS.SAMPLE.FEEDFILE)`, or
`(TYPE=RUN - DEMAND/RERUN/FORCE ONLY)` if a job has neither. Any
job with more than one predecessor (like lesson 2's `MERGE01`) shows
a `(REQUIRES ALL: ...)` annotation and is rendered once under *each*
parent — deliberately simpler than building a shared-node graph
layout, and legible at the job counts this project ships with.

Same read-only design as the Run History screen — nothing to *do* to
a flow line, only look at it — and the same classification logic as
`LQ` (`REQ`/`RDY`/`ACT`/`DONE`/`FAIL`/`HLD`/`CNCL`), reimplemented
independently in `OJSFLOWX` rather than shared with `OJSMONX`,
consistent with this project's established pattern of accepting some
duplication across small, independent modules.

## CA-7 Learning Platform

`doc/learning-platform/` is a 15-part, hands-on curriculum for
learning enterprise workload-automation concepts against your own
Hercules lab — start at `00-START-HERE.md`. It builds from basic job
definition through dependencies, calendar cycles, hold/release/cancel,
rerun/force-complete, and `LQ`/`RQMTS`, ending in a capstone
(`07-capstone.md`) that chains all of it together against a **fully
generic, product-agnostic** five-stage pipeline: `EXTRACT1` →
`VALIDAT1` → `LOAD01` → `NOTIFY01` → `CLEANUP1`. Each lesson states an
objective, gives exact steps, an expected observable outcome, and a
"check your understanding" prompt — including places where this
project's model is a deliberate simplification of full CA-7, called
out explicitly rather than glossed over.

The lessons are also installable directly onto the mainframe as
`OJS.LEARN` PDS members (via `OJSBUILD.jcl` or the AWS tape's
FILE008), so you can browse them in ISPF while working through the
exercises instead of needing a second device.

## V1.1 Assembler preview

`asm/OJSRES.asm` (a resident trigger task) and `asm/OJSJTE.asm` (a
job/step termination exit) are a **preview** of moving `OJSCHED`'s
wake-up mechanism from timer-based re-drive to event-driven ECB
posting. `OJSRES` waits on a common-storage ECB instead of polling;
`OJSJTE` posts it when a job completes; `OJSRES` then resubmits the
existing `OJSCHED.jcl` — no scheduling logic was moved to Assembler,
only the trigger. Since the prior release, this now includes a real
**circular queue** (`OJSJTE`'s multiple concurrent instances
CS-protected-claim slots; `OJSRES` drains them all before one
re-drive) instead of a single handoff slot, and a companion
**`OJSSTOP`** utility for shutting `OJSRES` down cleanly.

**Read `doc/v1-assembler-preview.md` before assembling or activating
anything here.** `OJSJTE` specifically runs inside the address space
of every terminating job, in supervisor state — a different, higher
risk category than every REXX/JCL/ISPF file in this project, where a
mistake fails only that batch job or that screen. The preview document
is explicit about which field-level details are sourced from the real
MVS 3.8J CVT macro (`CVTPTR`, `CVTSHRVM` — confirmed, not guessed) and
which remain illustrative technique rather than confirmed values (the
exit parameter-list layout, the exact activation mechanism, and the
CSA scan bound, since no single field for "CSA length" exists), and
gives a staged, safety-first path for anyone who wants to actually try
it.

## Known, intentional limitation (batch scheduler)

TSO REXX has no native "sleep." `OJSCHED` uses a coarse `TIME('E')`
spin-wait only for a long-lived foreground/STC test session
(`MAXCYCLE=0`); normal batch use keeps `MAXCYCLE=1` and relies on
external re-drive. The V1.1 preview above is the proper fix for this,
once it's past preview stage.

## Files in this release

| File | Purpose |
|---|---|
| `rexx/OJSCHED.rexx` | Main scheduler driver |
| `rexx/OJSSUB.rexx` | Submit module |
| `rexx/OJSMON.rexx` | JES monitor / RC parser |
| `rexx/OJSLOG.rexx` | Dual-write logger — flat `OPENJES.LOG` + structured `OPENJES.HISTORY` |
| `rexx/OJSCAL.rexx` | Calendar primitives |
| `rexx/OJSCYC.rexx` | Cycle-type resolver |
| `rexx/OJSHOLDR.rexx` | Hold (± expiry date)/Release/Cancel |
| `rexx/OJSDEMND.rexx` | Demand — force-submit now |
| `rexx/OJSRERUN.rexx` | Override + queue N reruns |
| `rexx/OJSRRTOP.rexx` | Rerun this job's whole downstream chain |
| `rexx/OJSFORCE.rexx` | Force-complete without running |
| `rexx/OJSPANEL.rexx` | ISPF main menu dispatcher |
| `rexx/OJSJOBED.rexx` | ISPF job-definition maintenance |
| `rexx/OJSMONX.rexx` | ISPF job-monitor/queue screen — queue classification, `LQ`, `RQMTS`, all line commands |
| `panels/OJSMENU.panel` | Main menu panel |
| `panels/OJSJOBP.panel` | Job definition entry panel |
| `panels/OJSMONP.panel` | Job monitor table panel — Q/RUNS columns, filter header |
| `panels/OJSPRM.panel` | Small parameter prompt pop-up |
| `panels/OJSRQD.panel` | **New** — read-only requirements display |
| `rexx/OJSLRLX.rexx` | Run History browse driver (LRLOG-style) |
| `panels/OJSLRLP.panel` | Run History browse panel |
| `rexx/OJSFLOWX.rexx` | Job Flow structure view driver |
| `panels/OJSFLOWP.panel` | Job Flow structure view panel |
| `rexx/OJSDOCX.rexx` | Job Documentation screen driver |
| `panels/OJSDOCP.panel` | Job Documentation screen panel |
| `rexx/OJSFRCX.rexx` | **New** — Forecast screen driver |
| `panels/OJSFRCP.panel` | **New** — Forecast screen panel |
| `doc/CA7-FIDELITY.md` | **New** — real CA-7 vs. OpenJES, feature by feature |
| `msgs/OJSMSGS.msg` | ISPF message member |
| `jcl/OJSINST.jcl` | One-time install — allocates all datasets/libraries |
| `jcl/OJSCHED.jcl` | Runs one scheduler cycle |
| `jcl/OJSASM.jcl` | **New** — assemble + link-edit the V1.1 preview |
| `jcl/PAY001.jcl` etc. | Sample dependency chain + calendar-triggered jobs |
| `jcl/FEEDA01.jcl`, `FEEDB01.jcl`, `MERGE01.jcl` | Multi-predecessor dependency example |
| `jcl/CLOSEUS1.jcl`, `CLOSEEU1.jcl`, `CLOSEAP1.jcl`, `GLCONSOL.jcl` | **New** — three-way multi-predecessor, deliberately no `TIME=` |
| `jcl/PROCESS1.jcl`, `MAKEFEED.jcl` | Dataset-trigger example (`WAITFORDS=`) |
| `jcl/MONITORA.jcl`, `MONITORB.jcl`, `ALERT01.jcl` | **New** — OR-condition example (`WAITFORANY=`) |
| `jcl/LATERPT1.jcl` | **New** — due-out/late-job example (`DUEOUT=`) |
| `jcl/EXTRACT1.jcl`, `VALIDAT1.jcl`, `LOAD01.jcl`, `NOTIFY01.jcl`, `CLEANUP1.jcl` | Generic 5-stage capstone pipeline |
| `control/OPENJES.CONTROL.txt` | Sample control table — every cycle type, a hold-with-expiry example, and the capstone pipeline |
| `asm/OJSANCH.copy` | **New** — CSA anchor block DSECT |
| `asm/OJSMAC.copy` | **New** — shared Assembler macros |
| `asm/OJSRES.asm` | **New** — resident trigger task |
| `asm/OJSJTE.asm` | Job/step termination exit — circular-queue producer |
| `asm/OJSSTOP.asm` | **New** — companion STOP utility for `OJSRES` |
| `jcl/OJSSTOP.jcl` | **New** — runs the STOP utility |
| `proclib/OJSRES.proc` | Started-task PROC |
| `doc/NOTICE.md` | Educational-use-only statement, read first |
| `doc/ROADMAP.md` | **New** — candidate future features, by area |
| `doc/INSTALL.md` | **New** — single concrete install walkthrough |
| `doc/OJS-TAPE-INDEX.txt` | CBT-tape-style index for the distribution tape |
| `doc/learning-platform/*.md` | **New** — the 15-part CA-7 Learning Platform curriculum (orientation + 14 lessons) |
| `doc/v1-assembler-preview.md` | Required reading before touching `asm/` |
| `dist/OJSBUILD.jcl` | Self-unloading IEBUPDTE/IEBGENER deck (REXX/JCL/ISPF/learning-platform layer only — see below) |
| `dist/OJS-DIST.aws` | AWS-format virtual tape image, 8 files (FILE001–FILE008, same layer only) |
| `dist/OJSASMBUILD.jcl` | Self-unloading deck for the V1.1 preview's six source members only, deliberately separate from the two above |

**Note on this table:** the two artifacts above are generated by Python
scripts on the development side (`build_iebupdte.py`, `build_awstape.py`,
`build_asmbuild.py`). Those scripts never run on, or belong on, the
mainframe — they're the equivalent of a build tool that produces a
finished file, not something you upload or execute. They aren't part
of this release package, and everything in it is mainframe-native
(REXX, JCL, Assembler, ISPF panels, and plain-text documentation) —
nothing you receive requires anything other than a 3270 session.

**Note on distribution scope:** `OJSBUILD.jcl` and `OJS-DIST.aws`
package the REXX/JCL/ISPF layer, which is safe to load and run without
any further decision-making. The `asm/`, `proclib/`, and
`jcl/OJSASM.jcl`/`jcl/OJSDIAG.jcl` files are deliberately **not**
bundled into either distribution artifact — given the risk profile
described above, this project would rather you fetch and read those
files individually, having already read
`doc/v1-assembler-preview.md`, than have them arrive automatically as
part of a routine "unpack everything" step.
`dist/OJSASMBUILD.jcl` makes fetching them easier without changing
that separation — it's its own explicit, separate upload-and-submit
(one file instead of six manual pastes for the six source members),
never part of the main install path, never something you'd get by
accident while installing the scheduler itself.

## Installing — three ways (REXX/JCL/ISPF layer)

**For the full step-by-step walkthrough — creating the carrier
dataset, uploading, exactly what each job does — see
`doc/INSTALL.md`.** What follows here is the short summary.

**1. Paste-and-run.** Run `OJSINST.jcl` once (this now also allocates
`OJS.ASM`/`OJS.LOADLIB` for the V1.1 preview, whether or not you use
them), then submit `OJSBUILD.jcl` to populate the REXX/JCL/ISPF
libraries from inline `SYSIN` data.

**2. AWS virtual tape.** Attach `dist/OJS-DIST.aws` to a Hercules tape
device and unload FILE001–FILE008.

**3. Real `.xmit`.** Still has to come from TSO's own `TRANSMIT`
command — see prior release notes; unchanged.

The V1.1 preview files are not in either main artifact —
`dist/OJSASMBUILD.jcl` is a separate, self-unloading deck for just
those six source members (including `OJSDIAG`, a read-only
diagnostic probe worth running first); see `doc/INSTALL.md`'s Step 6
or `doc/v1-assembler-preview.md` before submitting it.

## Testing on Hercules / TK4-/TK5

**Batch scheduler**: run `OJSINST.jcl`, load source, edit
`OPENJES.CONTROL`, submit `OJSCHED.jcl`, watch `SYSTSPRT`/`OPENJES.LOG`.

**CA-7 screens** — hold/rerun/force-complete:
1. **Hold until date**: type `H` next to a job, enter a near-future
   date, run `OJSCHED.jcl` on or after that date, confirm
   `OPENJES.LOG` shows `HOLD EXPIRED - AUTO-RELEASED`. Try `H` with a
   blank date too, and confirm only a manual `R` brings it back.
2. **Rerun N times**: after a job shows `COMPLETE`, type `RR`, enter
   `3`, confirm the **RUNS** column counts down as you re-run
   `OJSCHED.jcl`, and that dependents only fire at zero.
3. **Rerun from top**: let a chain (e.g. `PAY001`→`REPORT01`→
   `ARCHIVE01`) complete, then `RT` on `PAY001`; confirm all three
   flip back through `PENDING`/`RUNNING` as if run fresh.
4. **Force complete**: pick a `PENDING` job with a dependent, `FC`,
   leave the confirmation pop-up blank and PF3 — confirm nothing
   changed. `FC` again, type `YES` this time — confirm
   `COMPLETE`/`RC=0000` with no JES job ID, and the dependent still
   gets submitted.
5. **Cancel confirmation**: `CX` on any job, PF3 without typing
   anything — confirm its queue is unchanged. `CX` again, type `YES`
   — confirm `CNCL`.

**Dependencies**:
5. **Multi-predecessor**: demand `FEEDA01` only, confirm `LQ,JOB=MERGE01`
   still shows `REQ` and `RQMTS,JOB=MERGE01` lists `FEEDA01(COMPLETE)`
   alongside `FEEDB01` under "STILL OUTSTANDING." Then demand
   `FEEDB01`, re-run `OJSCHED.jcl`, and confirm `MERGE01` fires only
   now — never on `FEEDA01`'s completion alone.

**Queue maintenance**:
6. **`LQ`**: type `LQ,RDY` and confirm only ready-to-run jobs show;
   `LQ,ACT` while something is running; bare `LQ` to clear the filter.
7. **`LQ,JOB=`**: type `LQ,JOB=REPORT01` before `PAY001` has ever run,
   and confirm it shows queue `REQ`.
8. **`RQMTS`**: on that same `REPORT01` row, type `RQ` and confirm the
   explanation names `PAY001` and its current queue/status.

**CA-7 Learning Platform capstone**:
9. Demand `EXTRACT1`, run `OJSCHED.jcl` repeatedly, and confirm the
   generic pipeline cascades: `EXTRACT1` → `VALIDAT1` → `LOAD01` →
   `NOTIFY01` → `CLEANUP1`, each firing only once its predecessor
   completes. Use `LQ` at each stage to see the whole pipeline's state
   in one screen. Full walkthrough, including a "break it on purpose
   and diagnose it" exercise: `doc/learning-platform/07-capstone.md`.

**Dataset triggers**:
10. Confirm `LQ,JOB=PROCESS1` shows `REQ`. Submit `jcl/MAKEFEED.jcl`,
    then `OJSCHED.jcl` — confirm `PROCESS1` fires with no `TIME=` at
    all, and that `OJS.SAMPLE.FEEDFILE` is gone afterward (`PROCESS1`
    deletes it). Full walkthrough:
    `doc/learning-platform/09-dataset-triggers.md`.

**Run history**:
11. Menu option 5, bare `LH` — confirm every submit/complete/demand/
    etc. you triggered above shows up, newest first. `LH,JOB=PAY001`
    to see just one job's history; `LH,EVENT=RETRY` after triggering
    a retry to confirm event-type filtering works; bare `LH` to clear.

**Job Flow**:
12. Menu option 6, bare `FLOW` — confirm every chain renders as its
    own tree, and that `PROCESS1` shows a `(DATASET:...)` annotation
    instead of `(TIME=...)`. `FLOW,JOB=MERGE01` — confirm it's marked
    `>>>` and appears under *both* `FEEDA01` and `FEEDB01` with a
    `(REQUIRES ALL: ...)` annotation on each occurrence.

**Job types / SSCN**:
13. Confirm the **TY** column shows `RUN` for `MAINT01` (held, no
    other trigger) and `AUTO` for anything with a `TIME=`/`CYCLE=`/
    `WAITFOR=`/`WAITFORDS=`. Edit a sample job's `TIME=` to a few
    minutes from now, `LQ,JOB=` it — confirm it shows `SCAN`, not
    `REQ`. `RQMTS` on the same job — confirm it explains "coming up
    soon" rather than the generic REQ message. `LQ,Q=SCAN` to filter
    to just these. Demand a job, then check `LQ,JOB=` — the `RUNS`/
    status area doesn't show `LASTTYPE` directly, but you can confirm
    it landed correctly by checking `OPENJES.STATE`'s 9th field.

**Building your own custom jobs**:
14. Job Definition, `ADD`, enter any job name that isn't one of the
    samples, press ENTER, give it a near-future `TIME=`, leave
    DSN/Member blank, press ENTER to save the row, then PF3 on the
    list. Confirm the "JCL NOT FOUND" pop-up appears, type `YES`,
    confirm `USER.JCL(yourname)` now exists with a starter stub.
    Run `OJSCHED.jcl` at/after that time and confirm it fires and
    completes like any other job.

**Job Documentation**:
15. Menu option 7, enter `PAY001` — confirm its three sample
    documentation lines show up. Edit one, add a fourth, PF3.
    Re-enter option 7 for `PAY001` again — confirm your edit and new
    line both persisted. Then open Job Definition, browse to
    `PAY001` (don't change anything, just PF3 to save), then check
    option 7 for `PAY001` again — confirm the documentation is
    *still there*, proving `OJSJOBED`'s save didn't silently drop it.

**OR-condition triggers / due-out tracking**:
16. `LQ,JOB=ALERT01` — confirm `REQ`. Demand `MONITORA` only, let it
    complete, then `LQ,JOB=ALERT01` again — confirm it's now `RDY`
    (or already fired), having needed only the one completion, unlike
    `MERGE01`'s AND logic. Edit `LATERPT1`'s `DUEOUT=` to a few
    minutes in the past, `LQ,JOB=LATERPT1` — confirm `LATE`. Demand
    and complete it — confirm it shows `DONE`, not `LATE`.

**Forecast**:
17. Menu option 8, bare `FRC` — confirm `PAY001` (weekly) and
    `MONTHEND01` (monthly) both appear on their correct upcoming
    dates. `FRC,DAYS=31` — confirm at least one of `QTRCLOSE01`/
    `MIDYEAR01`/`ANNUAL01` appears if their real occurrence falls
    within the window, on the exact date you'd compute by hand from
    their `CYCLE=`/`MONTHS=`/`DOM=` fields. Confirm a job triggered
    purely by `WAITFOR=`/`WAITFORDS=`/`WAITFORANY=` (no `CYCLE=`, no
    `TIME=`) never appears at all — it has no calendar basis to
    forecast from.

**V1.1 Assembler preview**: see the staged path in
`doc/v1-assembler-preview.md` — do not skip to activation.

## Honest caveats

- The REXX/JCL scheduler core carries the same caveat as prior
  releases: internally consistent against documented MVS 3.8J/TSO
  facilities, but not run against a live Hercules instance while
  producing this release.
- **ISPF panels remain unverified against a real 3270/ISPF session** —
  now including `OJSRQD` and the widened `OJSMONP` model line with its
  new Q/RUNS columns. Expect to debug panel compiles before these run
  cleanly.
- **Queue classification now checks real time/cycle eligibility, and
  now unifies all three condition types.** A job combining `TIME=`,
  `WAITFORDS=`, and/or `WAITFOR=` is classified by ANDing whichever
  are actually present — this replaces an earlier version of this
  project where a job with both `WAITFOR=` and `TIME=` set was
  classified by dependency status alone, ignoring `TIME=`. That
  edge case is now handled correctly rather than just documented as
  a known gap.
- **`WAITFORDS=` (dataset triggering) is new and checks existence
  only, not "updated since last checked."** A job fires once every
  named dataset exists in the catalog — there's no tracking of
  whether an already-existing dataset changed. The sample `PROCESS1`
  works around this by deleting its trigger file after processing,
  which is the realistic pattern for this kind of trigger, but a
  dataset that's created once and never touched again (rather than
  deleted/recreated) would only fire `PROCESS1`-style jobs once.
- **The daily rollover fix changes long-standing behavior.** Every
  previous release had jobs go `PENDING` → `RUNNING` → `COMPLETE`
  and stay `COMPLETE` forever unless manually reset (`RR`/`RT`/`FC`)
  — meaning a `DAILY` job would only ever run once, ever, a gap that
  went unflagged through several rounds of this project until
  building dataset triggers surfaced it. Now resolved uniformly for
  every trigger type, but worth knowing this was a real, previously
  unflagged bug, not a deliberate simplification like most items on
  this list.
- **The `REQCNT` rerun-sequencing logic** depends on each `OJSCHED`
  cycle fully processing one state before the next submission — true
  in this single-threaded design, worth re-checking if ever
  parallelized.
- **Job Flow's recursive tree rendering is new and untested against a
  large or malformed control table.** `RENDERNODE` caps recursion at
  depth 20 as a guard against a control-table cycle (job A waiting on
  B waiting on A) — nothing else in this project detects or prevents
  such a cycle from being *defined*, so this is a safety net for a
  rendering screen, not a fix to the underlying scheduler behavior
  such a cycle would cause. Its classification logic is also a third
  independent reimplementation of the same REQ/RDY/etc. rules already
  in `OJSCHED` and `OJSMONX` — same accepted-duplication pattern as
  multi-predecessor checking, now three deep instead of two.
- **`LASTTYPE` (AUTO/DEMAND) is tracked and persisted but not shown as
  its own column on the monitor screen** — `OJSMONP`'s row was already
  at the practical width limit once `TY` (job type) was added, so
  `LASTTYPE` is a state-file field you can inspect directly (9th
  field in `OPENJES.STATE`) rather than a displayed column. A future
  round could trade off a different column, or a second screen, to
  surface it.
- **The `SCAN` lookahead window (`LOOKAHEAD`, 60 minutes) is defined
  independently in both `OJSMONX` and `OJSFLOWX`** rather than in one
  shared place — consistent with this project's accepted-duplication
  pattern, but it means changing one without the other would make the
  two screens disagree about which jobs count as "coming up soon."
  If you tune it, tune both.
- **`OJSDOCX`'s surgical splice (rewriting one job's `DOC=` lines
  without touching the rest of `OPENJES.CONTROL`) is new and reasoned
  through, not tested against a control table someone else is
  simultaneously editing.** If you save via `OJSJOBED` and someone
  else saves a documentation change via `OJSDOCX` at nearly the same
  moment, whichever writes last wins and the other's change is lost —
  the same last-write-wins exposure every other writer of this file
  already has, not a new one, but worth naming explicitly here since
  this is the first writer that touches the file surgically instead
  of doing a full-table rewrite.
- **`WAITFORANY=` and `DUEOUT=` are new and reasoned through, not run
  against a real system.** Combining `WAITFOR=` (AND) and
  `WAITFORANY=` (OR) on the same job is supported and was traced
  through carefully, but hasn't been exercised by any shipped sample
  — every example here uses one or the other, not both at once. The
  `LATE` overlay is `OJSMONX`/`OJSFLOWX`'s *third* independent
  reimplementation of overlapping classification logic (after
  multi-predecessor and `SSCN`) — same accepted-duplication pattern
  as before, now three deep on top of the original two.
- **Forecast's per-day insertion sort (ordering same-day jobs by
  `TIME=`) is new REXX, traced by hand through the first-insert,
  insert-before, and append-at-end cases, but not executed against a
  real interpreter.** `OJSCYC`/`OJSCAL`'s extension to accept an
  optional explicit date is lower-risk — every existing call site was
  found and confirmed to pass exactly five (`OJSCYC`) or one
  (`OJSCAL`) argument before the sixth/second optional parameter was
  added, so existing behavior is unaffected by construction, not just
  by intent.
- **The JCL-existence check relies on `SYSDSN()` correctly validating
  a specific PDS member, not just the dataset it lives in** — passing
  it a `dataset(member)` string is documented TSO/E behavior this
  project believes is correct, consistent with the same function
  already used for `WAITFORDS=`, but the member-level case specifically
  hasn't been separately confirmed against a real system. `MAKESTUB`
  writes the new member via plain `EXECIO DISKW` rather than
  `IEBUPDTE` — standard, well-established PDS behavior for adding one
  member at a time, but genuinely new ground for this project, whose
  only other PDS-writing code is the install deck's `IEBUPDTE` steps.
- **Multi-predecessor `WAITFOR=` is new and reasoned through, not run
  against live JES2 timing.** The core logic (fire only once every
  named predecessor shows `COMPLETE`) is straightforward, but three
  different modules (`OJSCHED`, `OJSRRTOP`, `OJSFORCE`) each implement
  their own version of "check all predecessors" against their own
  data source (in-memory state vs. a fresh file read) rather than one
  shared function — consistent with this project's existing pattern
  of accepting some duplication across independent modules, but worth
  knowing if you're auditing this specific feature for correctness.
- **`OJSLOG`'s calling convention changed** (free-text blob to
  structured comma-separated fields) and every one of its 20+ call
  sites across five modules was converted by hand rather than via a
  mechanical find-and-replace, since each site needed its own
  free-text message broken apart into the right fields. Verified with
  a full grep sweep confirming no site was missed and no site retained
  the old signature, but this is exactly the kind of change where a
  single subtle transcription error is easy to introduce — worth a
  careful read of `OPENJES.LOG`'s output specifically (not just
  `OPENJES.HISTORY`) the first time you run this release, since a
  malformed call would show up there as garbled text rather than a
  hard failure.
- `dist/OJS-DIST.aws` is a byte-correct AWSTAPE container (block-header
  chain and double-tapemark EOT re-verified after adding the new
  panels/modules); its *contents* carry the caveats above.
- Real `.xmit` still cannot be faked outside TSO's `TRANSMIT`.
- **The V1.1 Assembler preview has its own, more serious set of
  caveats** — see `doc/v1-assembler-preview.md` rather than treating
  this bullet list as covering it.

## Next steps

Everything specifically named in the prior release's "Next steps" is
now built:

- **V1.1's circular queue and STOP utility are in** (`OJSJTE`'s
  CS-protected multi-slot claim, `OJSRES`'s single-consumer drain,
  `OJSSTOP` for clean shutdown), and `CVTPTR`/`CVTSHRVM` are now real,
  sourced CVT fields rather than guesses. What's *not* resolved, and
  can't be by anyone but you: **confirmation of the remaining
  field-level details flagged in `doc/v1-assembler-preview.md`** —
  `IEFACTRT`'s real parameter layout, whether the chosen CSA scan
  bound is reasonable for your system, and CS availability on your
  specific Hercules build — against an actual running system.
- **Multi-predecessor dependencies, real run-history, and the real
  calendar model for `RDY` are all in** — see their respective
  sections above and `doc/learning-platform/`.

Genuinely new candidates for what comes after this:

- **Queue-depth visibility for the circular queue** — `OJSAQN` (20)
  slots is a guess at a reasonable depth for a lab environment;
  nothing currently surfaces how close to full it's actually gotten
  in practice, which would need a run to observe.
- **A real production-grade activation path for `OJSJTE`** — this
  preview deliberately stops at "here's the technique and the risk
  framing"; actually confirming it against a system and hardening the
  field offsets is the natural next real milestone, not something
  further code from here can substitute for.
