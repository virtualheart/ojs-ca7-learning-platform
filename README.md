# OpenJES Scheduler

**A CA-7-style batch job scheduler and learning platform for
Hercules-emulated mainframes.**

OpenJES Scheduler (OJS) is an educational workload-automation system
built with **REXX, ISPF panels, and JCL**. It runs on MVS 3.8J
(TK4-/TK5) or a small z/OS ADCD system and teaches the concepts real
CA-7, Control-M, and IBM Workload Scheduler installations use:
schedule definitions, dependencies, calendars, operator actions,
queue states, run history, and job flow.

It is **not production software**, is not affiliated with CA-7 or
Broadcom, and does not use DB2 or CICS. See
[`doc/NOTICE.md`](doc/NOTICE.md) before installing.

## What you get

The ISPF main menu provides:

| Option | Function |
|---|---|
| 1 | Job Definition — add, update, delete, browse jobs |
| 2 | Job Monitor — status, JES ID, last run, return code |
| 3 | Hold / Release — suspend indefinitely or until a date |
| 4 | Demand — force a job to run now |
| 5 | Run History — structured audit trail with filters |
| 6 | Job Flow — predecessor/successor tree |
| 7 | Job Documentation — recovery notes and contacts |
| 8 | Forecast — what will run over the next N days |

Rerun, rerun-from-top, force-complete, `LQ`, and `RQMTS` are line
commands on the Job Monitor screen.

## Quick start

You need a working TSO/ISPF session and two files:

- `jcl/OJSINST.jcl` — allocates the OJS datasets
- `dist/OJSBUILD.jcl` — loads the REXX, panels, messages, sample JCL,
  control table, and lessons from inline source

Upload both to a carrier PDS, then:

```jcl
SUBMIT 'yourid.OJS.CNTL(OJSINST)'
SUBMIT 'yourid.OJS.CNTL(OJSBUILD)'
```

Full walkthrough, including the `userid.qualifier(member)` naming
convention: [`doc/INSTALL.md`](doc/INSTALL.md).

### Start the scheduler

At the TSO `READY` prompt:

```rexx
EX 'OJS.EXEC(OJSLIB)'
```

Then start `ISPF` and press **`O`** or **`M`**.

If `SYSEXEC` already includes `OJS.EXEC`, `OJSPANEL` also works.
After a mainframe restart, run `OJSLIB` again before starting ISPF.

## Learning platform

The [`doc/learning-platform/`](doc/learning-platform/) directory is a
15-part hands-on curriculum: 14 lessons plus orientation. It starts
with defining and running your first job, then covers dependencies,
calendar cycles, hold/release, rerun/force-complete, queue
maintenance, a five-stage capstone, run history, dataset triggers,
job flow, job types, custom jobs, job documentation, and OR/due-out
conditions.

Start here: [`doc/learning-platform/00-START-HERE.md`](doc/learning-platform/00-START-HERE.md).

## Branches

- **`main`** — clean scheduler and learning platform. No Assembler
  source or ASM build jobs. Use this branch to install and learn.
- **`asm-preview`** — the same scheduler plus the optional V1.1
  Assembler trigger layer (`asm/`, `OJSASMBUILD.jcl`, assemble/link
  JCL, started-task PROC).

The scheduler behaves the same on both branches. ASM only changes how
the scheduler is woken up, and it carries a higher risk. See
[`BRANCHES.md`](BRANCHES.md) for details.

## Documentation

| Document | Contents |
|---|---|
| [`doc/OVERVIEW.md`](doc/OVERVIEW.md) | Complete project overview — start here for the big picture |
| [`doc/README.md`](doc/README.md) | Full feature reference |
| [`doc/INSTALL.md`](doc/INSTALL.md) | Step-by-step installation |
| [`doc/RUN-LIB-SETUP.md`](doc/RUN-LIB-SETUP.md) | Library allocation, `O`/`M` shortcuts, test status |
| [`doc/CA7-FIDELITY.md`](doc/CA7-FIDELITY.md) | Real CA-7 vs. OpenJES, feature by feature |
| [`doc/ROADMAP.md`](doc/ROADMAP.md) | Candidate future work |
| [`doc/NOTICE.md`](doc/NOTICE.md) | Educational-use scope and disclaimers |

## Repository layout

```text
rexx/       scheduler engine and ISPF screen drivers
panels/     ISPF panels
msgs/       ISPF message member
jcl/        install JCL and sample jobs
control/    shipped starting schedule
dist/       self-unloading OJSBUILD.jcl and tape image
doc/        documentation and learning platform
```

## Status

The scheduler and all menu options have been exercised on an
emulated z/OS 1.3 / ISPF 5.2 system. The main build deck completes
with `MAXCC=0`, and the job-definition, monitor, documentation,
custom-job, and starter-stub paths have been tested.

## Known limitations

- Educational software, not production-grade. Use a disposable or
  snapshotted Hercules instance.
- `OPENJES.CONTROL` is shared by all users; per-user partitioning is
  not implemented.
- The optional Assembler preview on `asm-preview` is a separate,
  higher-risk experiment. Do not activate `OJSJTE` without reading
  `doc/v1-assembler-preview.md` in full.
