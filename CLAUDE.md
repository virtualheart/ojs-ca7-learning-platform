# CLAUDE.md — Context for AI Assistants Working on This Project

This file exists so a future AI session (Claude or otherwise) starts
with everything already learned the hard way, instead of
rediscovering it. It is not user-facing documentation — for that, see
`doc/OVERVIEW.md` (start there) and `doc/README.md` (full reference).

## What this is

OpenJES Scheduler — Mainframe Batch Job Automation Subsystem. An
educational, CA-7-style batch job scheduler for Hercules-emulated
MVS 3.8J (TK4-/TK5). REXX + JCL + ISPF panels, with an optional,
separate, higher-risk Assembler layer. Not production software, no
DB2/CICS dependency — see `doc/NOTICE.md`.

## Architecture / file map

- `rexx/` — the scheduler engine. `OJSCHED` is the driver; every
  other module is either a called-once helper (`OJSCAL`, `OJSCYC`,
  `OJSSUB`, `OJSLOG`) or an ISPF screen's driver exec (`OJSxxxX`
  naming convention).
- `jcl/` — install JCL (`OJSINST`), the assemble/link job
  (`OJSASM`), and every sample job (the control table's `DSN=`/
  `MEMBER=` defaults point here).
- `panels/` — ISPF panels, one per screen (`OJSxxxP` naming
  convention), plus `OJSPRM` (a generic single-value pop-up reused
  by `H`/`RR`/`CX`/`FC` and by any new screen needing one prompt
  rather than a dedicated new panel).
- `control/OPENJES.CONTROL.txt` — the shipped starting schedule.
  Field docs live in its own header comment block.
- `msgs/`, `asm/`, `proclib/` — ISPF messages; the V1.1 Assembler
  preview source (deliberately not in either main distribution
  artifact); the STC proc for it.
- `dist/` — two self-unloading JCL decks (`OJSBUILD.jcl` for the
  REXX/JCL/ISPF/learning-platform layer, `OJSASMBUILD.jcl` for the
  six Assembler source members only; none of them are used by the
  scheduler or the curriculum), one AWS-format virtual tape
  image (`OJS-DIST.aws`, 8 files, same REXX/JCL/ISPF layer, unloaded
  via IEBUPDTE/IEBGENER JCL rather than being JCL itself) plus the
  Python generators that produce all three (`build_iebupdte.py`,
  `build_awstape.py`, `build_asmbuild.py`).
- `doc/` — `OVERVIEW.md` (read first), `README.md` (full reference),
  `INSTALL.md`, `ROADMAP.md`, `CA7-FIDELITY.md`, `NOTICE.md`,
  `v1-assembler-preview.md`, `OJS-TAPE-INDEX.txt`, and
  `learning-platform/` (15-part curriculum).

## Hard constraints — violating these has caused real, shipped bugs

**1. Every PDS member name and every JCL job-card name must be <=8
characters.** This is a hard MVS limit, not a style preference. It
was silently violated by seven real members (`ARCHIVE01` and six
lesson members) for most of this project's history — undetected by
every column/encoding check that existed at the time — until a real
Hercules test run surfaced it as `MAXCC=4`. Both `build_iebupdte.py`
and `build_awstape.py` now have a `validate_member_names()`-style
check that runs automatically and raises immediately on any
violation — **do not remove or bypass this check**, and if you add a
new member anywhere, verify its name length before adding it, not
after.

A job's `JOB=` control-table key (the scheduler's own identifier,
used in `WAITFOR=`/`LQ,JOB=`/etc.) is a different thing from its
actual JCL member name — the key can be longer than 8 characters (see
`MONTHEND01`, `QTRCLOSE01`), but if it is, the job **must** carry an
explicit `MEMBER=` pointing at a real, <=8-character member name, or
`OJSSUB` will never find its JCL when `OJSCHED` tries to submit it.
This exact bug pattern recurred multiple times before the general
rule was documented directly in the control table's own field docs.

**2. Every line of REXX/JCL/panel/message/control-table source must
be <=80 columns.** Card-image format — this is not negotiable. Check
with `awk '{ if (length($0) > 80) print FNR }' file` after every
edit, across every file touched, not just the one you think you
changed.

**3. Everything embedded in `OJS-DIST.aws`'s FILE001 (documentation)
must be pure ASCII.** Both generators have an `_ASCII_SANITIZE`-style
dict mapping em-dashes, arrows, etc. to ASCII equivalents. If you add
new documentation containing a Unicode character not already in that
dict, either avoid the character or add it to the dict in **both**
generators — this has been missed before (arrows, specifically).
After regenerating, verify at the raw-byte level
(`sum(1 for b in data if b > 127)` should be 0), not just by
decode-and-eyeball.

**4. A data line that starts with the literal two characters `./`
inside an IEBUPDTE deck's inline data is misinterpreted as a control
statement.** `iebupdte_step()` in `build_iebupdte.py` already
escapes this (doubles the leading slash) — if you ever hand-write
IEBUPDTE-adjacent JCL outside that helper, check for this.

**5. Nothing delivered to the user is ever Python.** The three
generator scripts are development-side tooling that produce the
actual mainframe artifacts — they are never included in the outputs
folder or the zip, and the docs explain why rather than silently
omitting them. If you regenerate an artifact, the generator script
stays in the working directory; only its output goes to outputs.

## Established patterns

**Accepted duplication vs. safe extension — know which one applies.**
Classification logic (queue codes: `REQ`/`RDY`/`SCAN`/`LATE`/etc.,
multi-predecessor AND/OR checking) is independently reimplemented in
`OJSMONX` and `OJSFLOWX` rather than shared — this is a deliberate,
accepted pattern for this project (different screens, similar-but-
adapted needs), not an oversight. But when the need is the *exact
same* underlying computation with just a different input (Forecast
needing "would this match on some future date" instead of "does this
match today"), the right move is extending the shared function
(`OJSCYC`/`OJSCAL` gained an optional trailing date parameter) rather
than writing a fourth duplicate. Before extending a shared function,
find and check every existing call site first — the Forecast build
confirmed every caller passed a fixed argument count before adding an
optional one, making the change provably backward-compatible rather
than just probably fine.

**`OJSPRM` is the generic one-value pop-up.** Reused by `H`, `RR`,
`CX`, `FC`, and `OJSDOCX`'s job-name lookup. Default to reusing it for
any new single-prompt need rather than building a new panel.

**New screens follow `OJSxxxP`/`OJSxxxX` naming**, dispatched from
`OJSPANEL`'s `SELECT CMD(%OJSxxxX)` and `OJSMENU.panel`'s numbered
option list — both need updating together when adding a screen.

**Full-table rewrite vs. surgical update.** `OJSJOBED` rewrites the
entire control table from its in-memory ISPF table on every save —
which means it can only preserve fields it explicitly reads into that
table. When `OJSDOCX` (Job Documentation) was added, `OJSJOBED` had
to be given a side-stem (`DOCN.`/`DOCL.`) to carry `DOC=` lines
through its edit session unchanged, purely so its own unrelated save
wouldn't silently delete them. `OJSDOCX` itself updates one job's
`DOC=` lines surgically (find the block, splice, leave everything
else untouched) rather than doing its own full rewrite, specifically
because full-table rewrite and surgical update are two different
correctness strategies for two different jobs, and mixing them up in
either direction causes data loss. If you add a screen that edits a
subset of fields, decide explicitly which strategy it needs.

**Sample job names get checked against the 8-character limit at
creation time, not after.** `echo -n "NAME" | wc -c` before creating
any new sample JCL file — this is cheap and has caught real mistakes
(`LATERPT01` → `LATERPT1`) before they shipped.

## The validation process — run all of this before any delivery

1. Column check across every source file touched (and it's cheap
   enough to just re-run across everything, not just what you think
   changed): `rexx/*.rexx jcl/*.jcl control/*.txt panels/*.panel
   msgs/*.msg asm/*.asm asm/*.copy proclib/*.proc
   doc/OJS-TAPE-INDEX.txt`.
2. `python3 -m py_compile` on every generator script touched.
3. Run whichever generator(s) are affected by what changed — if you
   touched anything in `doc/` that's embedded in FILE001, that's
   `build_awstape.py` even if nothing else did.
4. Structural check on `OJS-DIST.aws` (8 files, well-formed 80-byte
   blocks, matching `prevlen` chain, correct trailing double
   tapemark) and on both JCL decks (zero non-ASCII bytes, max line
   length 80).
5. Member-name length check across every generated `./ ADD NAME=`
   card (the generators now do this automatically and will raise if
   violated — but verify the run actually succeeded, don't just
   assume).
6. Member-count sanity check — does the count match what you'd expect
   given what was actually added/removed this round? A mismatch
   either way is a signal something's wrong.
7. Scan every embedded `?` character in FILE001 by hand and confirm
   each is legitimate prose, not an encoding artifact — cheap, and
   has caught real issues before.
8. Only after all of the above: copy to `/mnt/user-data/outputs/`,
   refresh the zip, present files.

## Known-fixed bugs (do not reintroduce)

- `OJSINST.jcl` once had a vestigial `LOADCTL` step copying from a
  dataset (`OJS.SAMPLE.CONTROL`) that nothing ever created — removed.
  `OPENJES.CONTROL` is populated by `OJSBUILD.jcl`'s inline data, not
  by `OJSINST.jcl`.
- `MONTHEND01`/`ARCHIVE01`/six lesson members — the 8-character
  member-name bug described above. Now has an automated check.
- Four orphaned files (`CONSOL01`, `SRCJOB1-3`) from an abandoned
  earlier draft of what became the `GLCONSOL`/`CLOSEUS1-AP1` example
  — referenced nowhere, wired into neither generator, deleted. If you
  find files in `jcl/` not referenced by the control table or either
  generator, that's the same class of leftover — check before adding
  more content on top of stale drafts.

## Where to go for more detail

`doc/OVERVIEW.md` for the full architecture and feature inventory.
`doc/CA7-FIDELITY.md` before claiming anything is "how real CA-7
works" — it's already been researched and sourced; don't re-guess.
`doc/ROADMAP.md` for what's intentionally not built yet, organized by
effort. `doc/v1-assembler-preview.md` before touching anything in
`asm/` — meaningfully higher risk than everything else here, and that
document already explains exactly why.
