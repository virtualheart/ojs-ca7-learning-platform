# OpenJES Scheduler — Mainframe Batch Job Automation Subsystem

> **Branch note:** this `main` branch does not include the Assembler
> implementation. The source and build JCL described below live on the
> `asm-preview` branch; this document is kept here as design and risk
> reference only.

**V1.1 Assembler Preview.** ("Subsystem" in the project's own name
above is a descriptive product name, the same loose sense CA-7 or any
other workload-automation product uses it in — **not** a claim about
being a registered MVS subsystem via `IEFSSNxx`/SSCT. That distinction
matters a lot in this specific document: everything below is about
whether `OJSJTE`/`OJSRES` are safe to run as an ordinary exit and
started task, which is an entirely different, much smaller claim than
registering as an actual subsystem would be.)

This is a preview of the "move the hot loop into Assembler" step from
the project roadmap. It is **not** a drop-in production subsystem, in
the strict sense — read this whole document, especially the risk
section, before assembling or activating anything here.

## What this is, in one paragraph

`OJSRES` is a resident started task that sits in a `WAIT` on a
common-storage ECB instead of the batch scheduler's `TIME('E')`
spin-wait or a fixed-interval re-drive. `OJSJTE` is a job/step
termination exit that runs inside *every terminating job's own
address space* and, if it finds `OJSRES`'s anchor block, hands off
"a job just ended" by claiming a slot in a shared circular queue and
posting that ECB. `OJSRES` wakes immediately, drains everything
queued, and resubmits the existing, already-working `OJSCHED.jcl` —
it does not reimplement any scheduling logic itself. The REXX/JCL
layer stays the engine; Assembler only changes how it gets woken up.

## Why this is a different risk category than everything else here

Every other file in this project — the REXX modules, the JCL, the
ISPF panels — fails safely if something is wrong: a bad REXX line
aborts that batch job or that screen, and nothing else is affected.

`OJSJTE` is different. It runs **inside the address space of the job
that is terminating**, in supervisor state, as part of that job's own
completion path. A bug there — a wrong field offset that causes an
addressing exception, a loop that doesn't bound itself, anything that
doesn't return control cleanly — affects *that job's* completion, not
just this project. That is a categorically higher stake than anything
else in this repository, and it is why this file gets its own document
instead of a paragraph in the main README.

## What is genuinely NOT verified

Being direct about exactly where the uncertainty is, rather than
burying it in a blanket disclaimer:

1. **CVT field names/offsets for locating CSA** (`OJSFANCH` in
   `OJSMAC.copy`, used by `OJSRES`, `OJSJTE`, and `OJSSTOP`). `CVTPTR`
   (absolute location 16) and `CVTSHRVM` ("lowest address of shared
   virtual storage area... beginning of the Common Service Area (CSA)")
   are real, sourced field names from the actual MVS 3.8J CVT mapping
   macro, confirmed by fetching and reading it directly — not guessed
   placeholders. Each module now invokes the real `CVT DSECT=YES,
   LIST=NO` macro (a standard, expected call, available in any MVS
   system's macro library) to generate these symbols correctly for
   whatever system actually assembles this, rather than this project
   maintaining its own hand-copied offsets. Genuinely still open: no
   single documented CVT field exists for "CSA length" — CSA's size is
   dynamically managed by the Virtual Storage Manager, not exposed as
   one fixed field. `OJSFANCH` uses an honestly-labeled chosen scan
   bound (`OJSASCAN`, 65536 bytes) instead of a nonexistent length
   field — confirm this is a reasonable bound for how CSA is actually
   suballocated on your system before relying on it.
2. **The exact `IEFACTRT` (job/step termination exit) parameter-list
   layout** used in `OJSJTE` to extract job name, job ID, completion
   code, and abend indicator. The offsets in `OJSJOFF1`–`OJSJOFF4` are
   placeholders showing intent, not confirmed values.
3. **Whether `IEFACTRT`-by-name (linked into a library the system
   searches, e.g. LPALIB) is the right activation mechanism for your
   specific MVS 3.8J sub-release**, versus a newer SMFPRMxx-style exit
   list. This project's confidence here is moderate, not high — check
   IBM's *MVS Installation Exits* reference (or equivalent) for your
   level rather than trusting this document's phrasing.
4. **Register/save-area conventions `IEFACTRT` actually uses on
   entry.** Standard OS linkage is assumed (the common case for MVS
   exits), not confirmed for this specific exit.
5. **CS (Compare and Swap) availability, and the circular queue's
   concurrency correctness generally.** `OJSJTE`'s producer side uses
   CS to let multiple concurrent instances (one per terminating job)
   safely claim queue slots against each other; `OJSRES` drains as
   the single consumer with no CS needed on that side. This project
   has reasoned through the producer/producer and producer/consumer
   race conditions carefully (see `OJSJTE`'s and `OJSANCH.copy`'s own
   header comments for that reasoning) and believes the design is
   correct — but "reasoned through" is not "tested under real
   concurrent load," and this is meaningfully higher-stakes than
   items 1–4 above: a mistake here is queue corruption, not just a
   missed notification. Confirm CS is available on your specific
   Hercules build before relying on this.
6. **This project's primary, tested-against target is MVS 3.8J
   (TK4-/TK5) specifically — not later-generation systems.** Real
   feedback from someone running this against a Hercules-hosted
   OS/390 V2R10 ADCD image (a substantially newer, HLASM-based
   system) surfaced a concrete, confirmed difference: `OJSASM.jcl`
   defaulted to `PGM=IFOX00` (the assembler program name on original
   MVS 3.8J), which OS/390 doesn't have — it needs `PGM=ASMA90`
   instead, now documented explicitly in that JCL's own header rather
   than left as a vague "substitute if needed" note. The same report
   also described an S0C1 (operation exception) abend when actually
   *running* code from this preview on that system. That is
   genuinely not something this document can resolve — an S0C1 needs
   a real dump and a real instruction trace to diagnose, and this
   project has no way to obtain either without direct access to that
   system. If you're testing on anything other than MVS 3.8J, treat
   every item above as *more* uncertain, not less — a
   later-generation system changes assumptions this preview's design
   didn't anticipate, beyond just the one assembler-name difference
   already found and fixed.

None of this means the architecture is wrong — the overall shape
(resident WAIT/POST task, common-storage anchor with an eyecatcher,
internal-reader job submission, a termination exit as the event
source) is a standard, widely-documented MVS technique, and real
products including CA-7 itself used variations of it historically.
It means the *field-level details* need to come from your system's
own mapping macros, not from this document.

## What IS deliberately correct by design (not placeholders)

- **Bounded retry, never blocks.** If the queue is full (every slot
  between `OJSATAIL` and `OJSAHEAD` still unread) or `OJSJTE` loses a
  claim race to another concurrent instance, it retries a small,
  fixed number of times (`OJSJRETY`) and then simply gives up — it
  never spins indefinitely and never fails the job over a backed-up
  notification.
- **Safe on a missing anchor.** If `OJSRES` hasn't started (or the
  system was IPL'd since it last ran, clearing CSA), `OJSJTE` does
  nothing and returns immediately. A stopped or never-started resident
  task never affects any job.
- **A real circular queue, not a single slot.** The original preview
  used one handoff slot and accepted that a second completion arriving
  before `OJSRES` drained the first would force a bounded retry. This
  release replaces that with `OJSAQN` (20) slots: `OJSJTE`
  CS-protected-claims the next `OJSATAIL` slot and writes into it;
  `OJSRES` drains from `OJSAHEAD` forward, advancing it with no CS
  since it's the only consumer, then re-drives `OJSCHED.jcl` once for
  everything it drained. The **single-consumer assumption is
  load-bearing** — running two `OJSRES` instances against the same
  anchor would race on `OJSAHEAD` with no protection at all. Treat
  "run at most one `OJSRES`" as an operational rule the code doesn't
  enforce, not a safe-by-construction guarantee.
- **24-bit-correct.** MVS 3.8J predates MVS/XA — there is no storage
  above the 16M line on this system. Earlier drafts of this preview
  mistakenly referenced ECSA/subpool 241 (an MVS/XA-era concept); the
  delivered code uses plain, below-the-line CSA (subpool 231 —
  itself worth confirming against your storage administration guide,
  but at least the right *category* of storage for this OS level).

## Files

| File | Purpose |
|---|---|
| `asm/OJSANCH.copy` | DSECT for the shared CSA anchor block |
| `asm/OJSMAC.copy` | Shared macros: standard prologue/epilogue, anchor lookup |
| `asm/OJSRES.asm` | Resident trigger task |
| `asm/OJSJTE.asm` | Job/step termination exit (**highest-risk file — see above**) |
| `asm/OJSSTOP.asm` | Companion STOP utility for `OJSRES` |
| `asm/OJSDIAG.asm` | Read-only diagnostic probe — run this first |
| `jcl/OJSASM.jcl` | Assemble + link-edit all three real modules into `OJS.LOADLIB` |
| `jcl/OJSDIAG.jcl` | Assemble + link-edit + run `OJSDIAG` in one job |
| `jcl/OJSSTOP.jcl` | Runs the STOP utility |
| `proclib/OJSRES.proc` | Started-task PROC to run `OJSRES` |

## OJSDIAG — run this first, before anything else here

Added directly from real feedback: someone testing this preview on a
Hercules-hosted OS/390 V2R10 system hit an S0C1 (operation exception)
abend with no way to tell which underlying mechanism was responsible.
`OJSDIAG` isolates the two candidates — CVT/CSA access (the same
`OJSFANCH` macro every other module here uses) and the CS instruction
the circular queue depends on — behind their own `WTO` messages, so
whichever message printed *last* tells you exactly where things
stopped, even without a dump. It never modifies shared storage; the
CS check operates on its own local working storage, never CSA.

Run via `jcl/OJSDIAG.jcl` (assembles, link-edits, and runs it in one
job). Check the job's output in SDSF's `LOG` panel or your system
console log — `WTO` messages go there, not `SYSOUT`. The messages, in
order, and what each one means if it's the last one you see:

| Message | Meaning if this is the last one printed |
|---|---|
| `OJSDIAG - READ-ONLY DIAGNOSTIC, NEVER MODIFIES STORAGE` | Abended immediately — likely an assembly/link problem, not a runtime one. Check `SYSPRINT` from the `ASMDIAG`/`LKEDDIAG` steps for errors first. |
| `OJSDIAG - TESTING CVT/CSA ACCESS VIA OJSFANCH` | Abended loading the CVT itself from absolute location 16 — this would be a very fundamental problem, worth double-checking this is really running on an MVS-family system. |
| `OJSDIAG - ANCHOR NOT FOUND...` or `OJSDIAG - ANCHOR FOUND...` | `OJSFANCH` completed without abending — CVT/CSA access works on your system. (Which of the two you see just reflects whether `OJSRES` has ever run before; neither is an error.) |
| `OJSDIAG - CVT/CSA ACCESS SUCCEEDED, NO ABEND` | Confirms the above explicitly. If your abend happens *after* this message, the CVT/CSA mechanism is cleared — look at the CS instruction instead. |
| `OJSDIAG - TESTING CS INSTRUCTION ON LOCAL STORAGE NEXT` | About to execute `CS` for the first time. |
| `OJSDIAG - IF NO MORE MESSAGES FOLLOW, CS ABENDED HERE` | **This is the message to watch for.** If this is genuinely the last thing printed, the `CS` (Compare and Swap) instruction itself is what abended — meaning it's likely not supported (or not enabled) on your specific system/emulation, and the entire circular-queue design in `OJSJTE`/`OJSRES` depends on an instruction your system won't execute. This would need a different concurrency mechanism entirely, not a small fix. |
| `OJSDIAG - CS INSTRUCTION SUCCEEDED - SUPPORTED HERE` | `CS` works. If you still see abends elsewhere in this preview, they're not explained by anything `OJSDIAG` tests — back to a real dump. |
| `OJSDIAG - ALL CHECKS COMPLETE - NO ABEND` | Both mechanisms this preview depends on work on your system. Proceed to `OJSASM.jcl` with real confidence in this specific risk, though every other item in "What is genuinely NOT verified" above still applies. |

## A staged, safety-first path if you want to try this anyway

1. **Assemble and link only.** Run `OJSASM.jcl`. Confirm a clean
   assemble and link with no unresolved references. This step, by
   itself, has zero effect on any running job — it only produces load
   modules sitting in a library. Stop here if anything doesn't clean
   -assemble; do not proceed on a module you had to force through.
2. **Start `OJSRES` and confirm it just... sits there.** Catalog
   `OJSRES.proc`, `S OJSRES`, confirm the "RESIDENT SCHEDULER TRIGGER
   TASK ACTIVE" message, and confirm it consumes no CPU while idle
   (this is the whole point — no polling). Submit `OJSSTOP.jcl` and
   confirm you see "STOP REQUEST POSTED" followed by `OJSRES` logging
   "STOP REQUEST RECEIVED, TERMINATING" and going away cleanly —
   this exercises the STOP utility with zero exposure to `OJSJTE`.
3. **Test the anchor handoff without touching `IEFACTRT` at all.**
   Write a small standalone test program that locates the anchor,
   fills in fake job details, and POSTs — confirm `OJSRES` wakes and
   actually submits `OJSCHED.jcl`. This exercises everything except
   the risky part (the exit itself) with zero exposure.
4. **Only then consider activating `OJSJTE`**, and only on a
   disposable or snapshotted Hercules instance you can roll back
   without consequence. Have a rollback plan ready (removing the
   module from wherever you linked it, or an IPL back to a prior
   snapshot) before you activate it, not after something goes wrong.
5. **Watch one real job terminate** before trusting it with anything
   that matters, and check that job's own output/return code was
   unaffected by the exit having run.

## Stopping OJSRES cleanly

The original preview shipped with no companion "stop" utility -
stopping `OJSRES` meant canceling the started task directly, which
skips its (minimal) cleanup path. `OJSSTOP` closes that gap: it's a
small batch utility that locates the same CSA anchor, sets
`OJSASTOP`, and posts `OJSAECB` - `OJSRES` wakes up, sees the stop
flag (it already checks this first thing after every wake), and
terminates on its own.

```
SUBMIT 'HERC01.OJS.CNTL(OJSSTOP)'
```

Same safety philosophy as `OJSJTE`: if the anchor can't be found -
`OJSRES` was never started, or CSA was cleared by an IPL since -
`OJSSTOP` says so via `WTO` and exits normally. It never assumes
`OJSRES` must be running, and it runs as an ordinary batch job in its
own address space, not inside anyone else's - it doesn't carry
`OJSJTE`'s "runs inside a terminating job" risk category.

## Relationship to the rest of the project

This does not replace anything in the REXX/JCL/ISPF layers. `OJSCHED`,
the CA-7 style screens, LQ/RQMTS, hold/rerun/force-complete — all of
that keeps working exactly as documented in the main README, whether
or not you ever assemble a single file in this preview. This is
purely a different, event-driven way to *trigger* `OJSCHED.jcl`
instead of a timer-based re-drive.
