# CA-7 Learning Platform — Start Here

This is a hands-on curriculum for learning enterprise workload
automation concepts (the kind CA-7, Control-M, and IBM Workload
Scheduler are built around) using OpenJES Scheduler on your own
Hercules/TK4-/TK5 lab. **Read `doc/NOTICE.md` first if you haven't.**

## Prerequisites

- A working Hercules instance running MVS 3.8J (TK4- or TK5), with
  ISPF available.
- OJS installed per the main `README.md` (run `OJSINST.jcl`, then
  load source via `OJSBUILD.jcl` or the AWS tape — see that README).
- Before starting ISPF in a fresh TSO session, allocate the OJS
  libraries at the `READY` prompt:

  ```
  EX 'OJS.EXEC(OJSLIB)'
  ```

  Then start `ISPF` and press `O` or `M` (not `OJSPANEL` directly).
- The sample `OPENJES.CONTROL` loaded as shipped — every lesson below
  assumes the sample jobs (`PAY001`, `REPORT01`, `ARCHIVE01`,
  `MONTHEND01`, `QTRCLOSE01`, `MIDYEAR01`, `ANNUAL01`, `SPECIAL01`,
  `MAINT01`, `FEEDA01`, `FEEDB01`, `MERGE01`, `CLOSEUS1`, `CLOSEEU1`,
  `CLOSEAP1`, `GLCONSOL`, `PROCESS1`, `MONITORA`, `MONITORB`,
  `ALERT01`, `LATERPT1`, `EXTRACT1`, `VALIDAT1`, `LOAD01`,
  `NOTIFY01`, `CLEANUP1`) are present, plus the
  utility job `jcl/MAKEFEED.jcl` used in lesson 9.
- Comfort with basic TSO/ISPF navigation. This platform does not
  re-teach ISPF itself.

The `asm/` V1.1 Assembler preview is **not** used by the REXX/ISPF
scheduler or by this curriculum. Skip it unless you are specifically
studying the optional, higher-risk event-driven wake-up layer.

## Is this intermediate level?

Yes, if you already know basic TSO/ISPF navigation and what a batch
job/JCL member is. It does **not** re-teach ISPF, JCL syntax, or REXX.
It **does** take you from "edit a job in a list" to dependency chains,
calendar cycles, operator overrides, dataset triggers, audit history,
job flow, and a full pipeline capstone.

A good core path is lessons 1-8 (about a full day of relaxed work),
then 9-14 for the advanced trigger and documentation features. Read
the matching source as you go: `rexx/OJSCHED.rexx` for the engine,
`rexx/OJSJOBED.rexx`/`OJSMONX.rexx` for the screens, `panels/*.panel`
for the layouts, and `OPENJES.CONTROL` for the schedule data.

## How the lessons are organized

Each lesson follows the same shape: an **objective** (the CA-7 concept
being taught), a **setup** step if anything needs to be true first, a
**walkthrough** of exact actions to take, an **expected outcome** you
should actually observe, and a **check your understanding** prompt.
They build on each other in order — do them in sequence the first
time through.

| # | Lesson | Concept |
|---|---|---|
| 1 | `01-getting-started.md` | Defining and running your first job |
| 2 | `02-dependencies.md` | `WAITFOR=` chains, cascade firing, and multi-predecessor requirements |
| 3 | `03-calendar-scheduling.md` | `CYCLE=` types — daily through custom |
| 4 | `04-hold-release-cancel.md` | Suspending and resuming scheduled work |
| 5 | `05-rerun-force-complete.md` | The operator's override toolkit |
| 6 | `06-queue-maintenance.md` | `LQ` and `RQMTS` — seeing *why*, not just *what* |
| 7 | `07-capstone.md` | A full generic multi-stage pipeline, start to finish |
| 8 | `08-run-history.md` | The structured audit trail (LRLOG) — reviewing everything you just did |
| 9 | `09-dataset-triggers.md` | `WAITFORDS=` — triggering off a file's arrival instead of time or a job |
| 10 | `10-job-flow.md` | The full predecessor/successor tree at a glance |
| 11 | `11-job-types.md` | `AUTO`/`RUN`/`DEMAND` job types and the `SSCN` scheduled-scan lookahead |
| 12 | `12-custom-jobs.md` | Build and run a job you name yourself, not from the sample set |
| 13 | `13-job-documentation.md` | CA-7's own "DB.3" concept, and why this screen updates the control table differently |
| 14 | `14-or-and-due-out.md` | `WAITFORANY=` OR-condition triggers and `DUEOUT=` late-job tracking |

## A note on realism vs. simplification

A few places in this curriculum simplify something real CA-7 does
more elaborately, and each lesson says so explicitly rather than
letting you assume more precision than exists:

- The capstone's final cleanup stage uses `WAITFOR=` for teaching
  clarity where a real multi-branch pipeline might trigger cleanup
  off a time window instead — see lesson 7.

None of these change the *concepts* being taught; they're documented
so you leave with an accurate picture of where this project's model
ends and full CA-7 begins.
