# Running OpenJES — library setup

Short version: OpenJES is a TSO/ISPF dialog plus TSO REXX execs. It needs four
libraries allocated every time a user starts a TSO session, plus the `O` line
on the ISPF primary menu.

## 1. Datasets that must exist

| Dataset | Contents |
|---|---|
| `OJS.EXEC` | REXX execs (`OJSPANEL`, `OJSJOBED`, `OJSMONX`, ...) |
| `OJS.PANELS` | ISPF panels |
| `OJS.MSGS` | ISPF messages |
| `USER.JCL` (or another PDS per job) | job JCL members |
| `OPENJES.CONTROL` | job definitions (flat file, shared by all users) |
| `OPENJES.STATE` | run-state cache (rewritten by `OJSCHED`) |
| `OPENJES.LOG`, `OPENJES.HISTORY` | audit trail |

All users need `READ` access to `OJS.*`; `OJSCHED`/the dialog need `UPDATE` on
`OPENJES.*` and `USER.JCL`.

## 2. Allocations (per TSO session, or put in the logon proc)

```
ALLOC FI(SYSEXEC) DA('OJS.EXEC' 'ISP.SISPEXEC' 'EUV.SEUVEXEC' +
      'SYS1.SBPXEXEC' 'CSQ520.SCSQEXEC' 'IOE.SIOEEXEC' +
      'ASU.SASUEXEC') SHR REUSE
ALLOC FI(ISPPLIB) DA('OJS.PANELS' 'USER.ISPPLIB' 'ISP.SISPPENU') +
      SHR REUSE
ALLOC FI(ISPMLIB) DA('OJS.MSGS' 'ISP.SISPMENU') SHR REUSE
ALLOC FI(ISPTLIB) DA('ISP.SISPTENU') SHR REUSE
ALLOC FI(ISPSLIB) DA('ISP.SISPSENU') SHR REUSE
```

`OJS.EXEC` **must be first** in `SYSEXEC`.

### One-command reset (recommended)

Instead of typing the ALLOCs, run this at the TSO READY prompt, **before**
starting ISPF:

```
EX 'OJS.EXEC(OJSLIB)'
```

`OJSLIB` frees `SYSEXEC/ISPPLIB/ISPMLIB/ISPSLIB/ISPTLIB` and re-allocates
them with `OJS.EXEC`, `OJS.PANELS`, `OJS.MSGS` first. This fixes the common
"member not found / library not allocated" error after a library has been
freed, and it is safe to rerun.

`jcl/OJSLIB.jcl` is the same sequence as a batch job. It verifies the
concatenations with `LISTA ST` and `LISTDS 'OJS.EXEC' MEMBERS`. A batch
job's allocations belong to that job only, so use the exec above to fix
an interactive TSO session.

## 3. The `O` and `M` shortcuts on the ISPF primary menu

`O  OpenJES      OpenJES Scheduler` (and a second copy under `M`) lives in
`USER.ISPPLIB(ISR@PRIM)` and only works because `USER.ISPPLIB` is first in
`ISPPLIB` (step 2).

Two edits are needed in `ISR@PRIM`:

1. In the option list, immediately after the existing `O` line, add
   `M  OpenJES      OpenJES Scheduler`.
2. In the `)PROC`/action list, immediately after `O,'CMD(%OJSPANEL)'`, add
   `M,'CMD(%OJSPANEL)'`.

Do **not** type the new option line from scratch. The primary menu selection
letters carry non-display attribute characters. In ISPF Edit, put the line
command `R` on the existing `O` line (this inserts a byte-identical copy,
attributes included), then overtype only the `O` with `M`. The action line is
plain text and can be typed normally.

To give this to **all** users without touching `ISP.SISPPENU`:

1. Copy `USER.ISPPLIB(ISR@PRIM)` to a site library every user has, e.g.
   `OJS.ISPPLIB(ISR@PRIM)`.
2. Put that library first in the site `ISPPLIB` concatenation (logon proc or
   `SYS1.PARMLIB(ISPPROF)`-style defaults).

Until then, each user repeats the `ALLOC FI(ISPPLIB) ...` above in their own
session.

## 4. Run

1. `ISPF`
2. `O` or `M` (or type `OJSPANEL` if `SYSEXEC` is set)
3. Option `2` Job Monitor, `1` Job Definition, etc.

Job Definition (option 1) is now a CA-7-style list, one line per job:

- `E` or `S` in `CMD` opens the full `OJSJOBE` detail panel.
- `D` in `CMD` deletes the row.
- `ADD` prompts for a unique job name, then opens the detail panel.
- PF3 on the list saves the whole control table; PF3 in the detail panel
  cancels that job's changes.

Without `OJS.PANELS` in `ISPPLIB` the panels are still found because
`OJSPANEL`/`OJSJOBED` issue `LIBDEF ISPPLIB DATASET ID('OJS.PANELS')`.

## 5. Before rebuilding (important)

The build job deletes and recreates `OJS.EXEC`, `OJS.PANELS`, `OJS.MSGS`,
`USER.JCL`, `OPENJES.CONTROL`, `OJS.LEARN`. Any TSO session holding one of
them will block the build:

```
FREE F(SYSEXEC)
FREE F(ISPPLIB)
```
(or simply log off) before `SUBMIT 'IBMUSER.OJS.CNTL(OJSBUILD)'`.

To restore them after a build/rebuild, run `EX 'OJS.EXEC(OJSLIB)'` (or
`OJSLIB` when `SYSEXEC` is already set).

## 6. Per-user job definitions (current limitation)

There is **one** shared `OPENJES.CONTROL`; `OJSJOBED` loads it, lets you
`ADD`/`DEL` jobs, and rewrites the whole file on PF3. So any user who presses
PF3 on the Job Definition screen owns the table — there is no per-user
partitioning yet.

What a user *can* do today:

- Point a job at their own JCL library: `JCL DATASET` / `JCL MEMBER` (e.g.
  `IBMUSER.JCL(MYJOB)`), leaving `OPENJES.CONTROL` shared.
- Add their job in option 1; it is visible to everyone.

If per-user isolation is needed, the usual approaches are:

- a `CONTROL=` dataset name derived from `&SYSUID` (e.g.
  `OPENJES.CONTROL.&SYSUID`) selected in `OJSPANEL`, with the shared file as
  fallback, or
- a read-only shared table plus a per-user "local" table merged at runtime.

Both are code changes in `OJSPANEL`/`OJSJOBED`/`OJSCHED`, not configuration.

## 7. Quick verification

```
LISTC LVL(OPENJES)
LISTDS 'OJS.EXEC' MEMBERS      -> OJSPANEL, OJSJOBED, OJSMONX, ...
```
Then in ISPF: `O` (or `M`) → option `2` shows the job list, option `1`
shows/adds a job.

## 8. Tested environment and status

Tested on the P390 system at 192.168.31.254:

- z/OS **V1R3 (ADCD)**, ISPF **5.2**, TSO `NOPREFIX`.
- Build: `dist/OJSBUILD.jcl` submitted as `IBMUSER.OJSBLD`, `MAXCC=0`.
- Library reset: `EX 'OJS.EXEC(OJSLIB)'` reallocates the OJS/ISPF
  concatenations; `jcl/OJSLIB.jcl` runs the same setup as a batch job.
- ISPF primary-menu shortcuts: `O` and `M` both open `OJSMENU`; the
  footer date is `TODAY: YYYY/MM/DD` (four-digit year, not truncated).
- Menu options 1-8 exercised:
  - 1 Job Definition: list shows full job names (`ARCHIVE01`,
    `MONTHEND01`, `QTRCLOSE01`), `E` opens the detail panel, edits save
    with ENTER, ADD opens the new job (not the previous row), DEL removes
    it, PF7/PF8 page, PF3 saves the control table. Adding a job with no
    JCL prompts `JCL NOT FOUND - YES=CREATE STUB, BLANK=SAVE`.
  - 2 Job Monitor: list shows full names and the JCL data set only
    (`USER.JCL`), no `RUNNING` when SDSF/JES has no active job; purged
    jobs show `FAILED`/`DONE` with `----` return code.
  - 3 Hold/Release: panel prompt, validation, `HELD` with optional hold
    date, `ACTIVE` release; `STATUS=`/`HOLDDATE=` verified in
    `OPENJES.CONTROL`.
  - 4 Demand: submits the member immediately and shows the JES ID.
  - 5 Run History: newest-first, `LH,JOB=`/`LH,EVENT=`/`LH,DATE=`.
  - 6 Job Flow: full forest and `FLOW,JOB=` chain.
  - 7 Job Documentation: prompt, 8-line edit, PF3 save.
  - 8 Forecast: 7-day and `FRC,DAYS=n` windows.

Notes specific to this ADCD REXX: compound indexing such as
`STEM.(IX+1)` is not accepted; assign `NI = IX + 1` first. Panels must keep
model lines <= 71 columns, and an input field starts one column after the
`_name` attribute cell (its width includes the variable-name length).
