# OpenJES Scheduler — Mainframe Batch Job Automation Subsystem

**Step-by-step install, start to finish.** This is the one file to
follow for going from "I have this project's files on my own
computer" to "OJSCHED.jcl runs and OJSPANEL displays a menu" on your
Hercules/MVS 3.8J (TK4-/TK5) instance. Every step below has been
checked against the actual JCL and REXX shipped in this project
rather than described from memory.

Throughout, this doc uses `HERC01` as an example TSO userid (TK4-'s
common default guest userid). **Substitute your own userid wherever
you see `HERC01`.**

## What you actually need to upload, by hand: two files

Just `jcl/OJSINST.jcl` and `dist/OJSBUILD.jcl`. Every REXX module,
every sample JCL member, every ISPF panel and message, the CA-7
Learning Platform's lessons, and the starting control table all travel
*inside* `OJSBUILD.jcl` as inline data. You are not uploading dozens of
separate files one at a time — one carrier dataset, two members, and
two `SUBMIT`s get everything onto the system.

(If you also want the optional V1.1 Assembler preview — Step 6 below
— that's three more files, `dist/OJSASMBUILD.jcl`, `jcl/OJSASM.jcl`,
and `jcl/OJSDIAG.jcl` (a read-only diagnostic probe worth running
first), uploaded the same way. Still not "dozens of files": all six
actual Assembler source members travel inside `OJSASMBUILD.jcl` the
same way everything else travels inside `OJSBUILD.jcl`.)

## A note on "compiling" — there is no COBOL here

This project has no COBOL anywhere, and nothing here works quite like
a typical COBOL/JCL shop install. Concretely:

- **REXX** (the scheduler engine, every ISPF screen's driver logic)
  runs interpreted — there is no compile step, ever. A REXX exec is
  ready to run the moment it's a member of a `SYSEXEC`/`SYSPROC`
  library.
- **JCL** is just submitted — no build step of any kind.
- **ISPF panels** are plain PDS members read by `ISPPLIB` at display
  time — not compiled either.
- The **one and only thing in this entire project that actually gets
  assembled** is the optional V1.1 preview (`OJSRES`/`OJSJTE`/
  `OJSSTOP`, written in Assembler, not COBOL) — covered separately as
  Step 6 below, entirely optional, and with its own considerably more
  serious risk framing you should read before touching it.

If "compile all" was on your checklist, the honest answer is: nothing
needs to for the scheduler itself to run — Steps 1–5 below are the
whole install. Step 6 exists, is optional, and is the only place
"assemble" applies.

## Step 0 — the `userid.qualifier(member)` naming convention

Every MVS dataset name is a period-separated list of "qualifiers." A
partitioned dataset (PDS) additionally holds named "members" inside
it, referenced as `dataset(member)`. Your TSO userid is your own
high-level qualifier — and depending on how your Hercules install's
security setup is configured, you may only be *allowed* to allocate
new datasets whose first qualifier matches your own userid.

This project's JCL and REXX use fixed, literal qualifiers throughout
(`OJS.`, `OPENJES.`, `USER.`) rather than your userid, because MVS
3.8J's JCL has no automatic `&SYSUID`-style substitution — that's a
much later z/OS feature, not present at this OS level. So you have two
paths:

- **Use the literal names as shipped** (`OJS.EXEC`, `USER.JCL`,
  `OPENJES.CONTROL`, etc.) if your Hercules setup allows any userid to
  allocate datasets under any high-level qualifier. Most single-user
  hobby/lab installs work this way. This is the default assumption
  throughout every step below.
- **Substitute your userid as the high-level qualifier everywhere**
  (`HERC01.OJS.EXEC` instead of `OJS.EXEC`) if your setup enforces
  userid-matching HLQs — a one-time find-and-replace across `jcl/`,
  `rexx/`, and `dist/OJSBUILD.jcl` before you upload anything.

**If you're not sure which applies to you:** try the literal names
first. If Step 3 (below) abends on an `ALLOC` step with a
security/authorization message, that's your answer — redo with the
substitution.

## Step 1 — create a carrier PDS to hold the two JCL files (80-byte records)

Both files you're uploading are plain fixed-length 80-byte-record text
— the same record format as a card deck, which is what every dataset
in this project uses. Allocate a small PDS to receive them as members.

**Via ISPF (Option 3.2 — Dataset Utility, or Option 3.4 then the `A`
line command on a non-existent name):**
- Dataset name: `HERC01.OJS.CNTL`
- Record format: `FB`
- Record length: `80`
- Block size: `8000` (or leave blank for the system default)
- Space: a few tracks is plenty — `5` primary, `5` secondary
- Directory blocks: `10` (needs at least 2 members)

**Or via TSO, typed directly on the command line:**
```
ALLOCATE DATASET('HERC01.OJS.CNTL') NEW CATALOG -
  SPACE(5 5) TRACKS DIR(10) -
  RECFM(F B) LRECL(80) BLKSIZE(8000) DSORG(PO)
```

Either way, you now have an empty PDS ready for two members.

## Step 2 — get `OJSINST.jcl` and `OJSBUILD.jcl` into that PDS

Which method makes sense depends on what kind of access you have.

**If you only have 3270/TSO access** (a shared or remote instance),
pick one:

1. **FTP**, if your instance runs an FTP server (many TK4-/TK5 images
   do by default):
   ```
   ftp <hercules-host> <ftp-port>
   (log in with your TSO userid/password)
   quote site recfm=fb lrecl=80
   put OJSINST.jcl 'HERC01.OJS.CNTL(OJSINST)'
   put OJSBUILD.jcl 'HERC01.OJS.CNTL(OJSBUILD)'
   ```
   The exact FTP port and any `SITE` parameters your instance expects
   vary by TK4-/TK5 version and configuration — this project doesn't
   have one confirmed answer that covers every setup, so check your
   own distribution's documentation for the specifics.
2. **3270 paste into ISPF Edit**, if your 3270 client (c3270, x3270,
   or similar) supports pasting multi-line text:
   - ISPF → Option 2 (Edit) → Dataset Name: `HERC01.OJS.CNTL(OJSINST)`
     → Enter.
   - Paste `OJSINST.jcl`'s content into the edit session, `SAVE`,
     `END`.
   - Repeat for `OJSBUILD.jcl` as member `OJSBUILD` in the same PDS —
     this one is over 3,600 lines, so expect it to take a while and
     use FTP instead if it's available to you at all.

**If you have shell/filesystem access to the Hercules host itself,**
skip Steps 1–2 entirely and use the AWS tape instead — this sidesteps
typing anything into TSO:

1. Copy `dist/OJS-DIST.aws` to wherever your Hercules configuration
   keeps tape images.
2. Point a tape device at it — either a `0480 3480 OJS-DIST.aws`-style
   line in your Hercules `.cnf` (requiring a restart), or the Hercules
   console's `devinit` command to attach it to an already-defined
   device without restarting.
3. Unload `FILE001`–`FILE008` with `IEBGENER`/`IEBUPDTE` JCL — see the
   main `README.md`'s installing section for which files carry
   `./ ADD NAME=` control cards for direct `IEBUPDTE` use. This path
   still ends at the same Step 3/4 below once the files are staged.

## Step 3 — submit `OJSINST.jcl`: allocates every permanent dataset

```
SUBMIT 'HERC01.OJS.CNTL(OJSINST)'
```

Check the job's `SYSTSPRT`/output for a clean return code on every
step. This one job allocates all ten permanent datasets the scheduler
needs, every one of them fixed-block 80-byte records except the load
library:

| Dataset | Purpose |
|---|---|
| `OPENJES.CONTROL` | Job definitions (the schedule itself) |
| `OPENJES.STATE` | Persisted run status, JES ID, last-run time |
| `OPENJES.LOG` | Flat, human-readable audit trail |
| `OPENJES.HISTORY` | Structured audit trail (the `LH` screen reads this) |
| `OJS.EXEC` | Every REXX module (PDS) |
| `USER.JCL` | Every sample/capstone JCL member (PDS) |
| `OJS.PANELS` | Every ISPF panel (PDS) |
| `OJS.MSGS` | ISPF message member (PDS) |
| `OJS.ASM` | V1.1 Assembler preview source (PDS, Step 6 only) |
| `OJS.LEARN` | CA-7 Learning Platform lessons (PDS) |
| `OJS.LOADLIB` | V1.1 Assembler preview load modules (PDS, Step 6 only) |

A security/authorization message on any `ALLOC` step is the Step 0
fork — redo with your userid substituted throughout, or ask whoever
administers your instance for authority to your chosen HLQ.

## Step 4 — submit `OJSBUILD.jcl`: populates everything

```
SUBMIT 'HERC01.OJS.CNTL(OJSBUILD)'
```

One job, six steps, all from its own inline data — nothing else needs
individual uploading:

1. `OJS.EXEC` ← every REXX module
2. `USER.JCL` ← every sample and capstone JCL member
3. `OPENJES.CONTROL` ← the starting control table (every sample job
   from lesson 1's `PAY001` through the dataset-trigger and job-flow
   examples)
4. `OJS.PANELS` ← every ISPF panel
5. `OJS.MSGS` ← the ISPF message member
6. `OJS.LEARN` ← every lesson in the CA-7 Learning Platform

(`OJS.ASM`/`OJS.LOADLIB`, the V1.1 Assembler preview, are deliberately
**not** part of this deck — see Step 6.)

## Step 5 — verify

```
SUBMIT 'USER.JCL(OJSCHED)'
```
(or `HERC01.USER.JCL(OJSCHED)` if you substituted your userid). Check
`OPENJES.LOG` for activity. Then, at the TSO `READY` prompt, run

```
EX 'OJS.EXEC(OJSLIB)'
```

start `ISPF`, press `O` or `M`, and confirm the main menu displays
with eight numbered options plus Exit — **you're installed.** (If
`SYSEXEC` already includes `OJS.EXEC`, `OJSPANEL` also works.)

From here, the main `README.md`'s testing section and the CA-7
Learning Platform (`doc/learning-platform/00-START-HERE.md`) are the
next stops.

## Step 6 (optional) — the one actual compile step: V1.1 Assembler preview

Skip this entirely unless you specifically want it — the scheduler is
completely functional without it, using timer-based re-drive instead
of event-driven wake-up. If you do want it:

1. **Read `doc/v1-assembler-preview.md` in full before doing anything
   else.** This is a meaningfully higher-risk category than every
   REXX/JCL/ISPF file covered in Steps 1–5 — one of its three modules
   runs inside the address space of every terminating job on your
   system.
2. Upload `dist/OJSASMBUILD.jcl`, `jcl/OJSASM.jcl`, and
   `jcl/OJSDIAG.jcl` into the same carrier PDS you used in Step 2
   (`HERC01.OJS.CNTL(OJSASMBD)`, `(OJSASM)`, and `(OJSDIAG)` — member
   names don't have to match file names, but keep them memorable).
   Same upload methods as Step 2 — FTP, 3270 paste, or the AWS tape's
   `FILE002`-adjacent content.
3. `SUBMIT 'HERC01.OJS.CNTL(OJSASMBD)'`. One job, one step — loads
   all six ASM source members (`OJSANCH`, `OJSMAC`, `OJSRES`,
   `OJSJTE`, `OJSSTOP`, `OJSDIAG`) into `OJS.ASM` from inline source,
   the same self-unloading pattern as `OJSBUILD.jcl` in Step 4, scoped
   to just these six members. This is what used to require five (now
   six) separate manual pastes — now it's one upload, one submit.
4. `SUBMIT 'HERC01.OJS.CNTL(OJSDIAG)'` — assembles, link-edits, and
   **runs** `OJSDIAG`, a read-only diagnostic probe, before touching
   anything riskier. Check the job's log (SDSF's `LOG` panel, or your
   system console log — this is where `WTO` messages go, not
   `SYSOUT`) for a sequence of `OJSDIAG -` messages. If they all
   print through to `OJSDIAG - ALL CHECKS COMPLETE - NO ABEND`, the
   CVT/CSA access `OJSFANCH` depends on and the CS instruction the
   circular queue depends on both work on your system. If something
   abends partway through, the *last* message actually printed tells
   you which mechanism failed — see `doc/v1-assembler-preview.md` for
   what each message means and what to do next. This step was added
   directly from real feedback: someone testing on a different,
   later-generation system hit an S0C1 with no way to tell which
   mechanism was responsible — this makes that diagnosis possible
   without needing a dump.
5. `SUBMIT 'HERC01.OJS.CNTL(OJSASM)'` — assembles and link-edits all
   three real modules into `OJS.LOADLIB`. Confirm a clean
   assemble/link with no unresolved references. This step, by itself,
   has zero effect on any running job.
6. Follow the staged, safety-first activation path in
   `doc/v1-assembler-preview.md` from there — do not skip straight to
   activating `OJSJTE` as a system exit.

## Troubleshooting

- **Security/authorization error on an `ALLOC` step (Step 3):** the
  Step 0 fork — your instance enforces userid-matching HLQs. Redo with
  your userid substituted throughout `jcl/`, `rexx/`, and
  `dist/OJSBUILD.jcl`.
- **FTP `SITE` parameters rejected or connection refused:** TK4-/TK5
  FTP server configuration varies by version — check your own
  distribution's documentation, or use 3270 paste instead.
- **`OJSBUILD.jcl` fails partway through Step 4:** check which of the
  six steps failed (see the step list above) — a single bad member
  upload in Step 2 would show up here, not in Step 3.
