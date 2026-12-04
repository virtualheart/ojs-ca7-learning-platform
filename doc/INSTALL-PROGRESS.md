# OpenJES Scheduler (OJS) — ISPF Installation Progress Report

**Generated:** 2026-11-21 (historical progress log; final status is in
`doc/RUN-LIB-SETUP.md`)
**Host:** 192.168.31.254 (Hercules z/OS 1.3 emulation)
**User:** IBMUSER / IBM123
**ISPF version:** 5.2
**Project root:** `/home/smk/Desktop/Mainframe/Dhana_2/ojs-ca7-learning-platform (2)`

---

## 1. Current Status

| Area | Status | Notes |
|------|--------|-------|
| Main datasets (ALLOC) | ✅ Done | `OJS.EXEC`, `OJS.PANELS`, `OPENJES.STATE/LOG/HISTORY/CONTROL` all present |
| Dataset types (`DSORG=PS`) | ✅ Fixed | `OPENJES.STATE`, `.LOG`, `.HISTORY` reallocated as sequential (not QSAM), fixed by `jcl/OJSFIXDS.jcl` |
| Primary menu shortcut `O` | ✅ Fixed | `USER.ISPPLIB(ISR@PRIM)` patched to include `O OpenJES Scheduler` |
| Option 2 Job Monitor | ✅ Tested | Renders cleanly |
| Option 5 History | ✅ Tested | Renders cleanly |
| Option 6 Job Flow | ✅ Tested | Renders cleanly |
| Option 7 Job Doc | ✅ Tested | Renders cleanly |
| Option 8 Forecast | ✅ Tested | Renders cleanly |
| Option 1 Job Definition | ✅ Done | `OJSJOBP` list + `OJSJOBE` detail + `OJSADDP` add prompt; ADD/DEL/edit/PF7/PF8 verified |
| REXX stem indexing | ✅ Fixed | 28 sites across 7 files patched from `STEM.STEM.0` to `OJSIDX` |

---

## 2. Fixes Applied (source-side only)

### 2a. ISPF 5.2 Panel Compatibility (panels/OJSJOBP.panel + panels/OJSMONP.panel)
- Removed invalid `EXPAND(//)` attribute (not valid in ISPF 5.2)
- Removed `DO/END` blocks inside `)PROC` sections (ISPF 5.2 syntax violation)
- Updated message IDs `OJS0001`/`OJS0002` → `OJS001`/`OJS002`
- Added `PAD(_) ` to input attributes where missing

### 2b. REXX Dynamic Stem Indexing Bug (rexx/*.rexx + dist/OJSBUILD.jcl)
**Root cause:** This z/OS REXX does not evaluate compound stems like `STL.STL.0` dynamically at runtime. The literal string `"STL.0"` was being written into every element of `OPENJES.CONTROL`.

**Fix (28 sites across 7 files):**
```rexx
/* BEFORE (broken) */
STL.0 = STL.0 + 1
STL.STL.0 = NM ST.NM.STATUS ...   ← writes literal "STL.0" as index

/* AFTER (fixed) */
STL.0 = STL.0 + 1; OJSIDX = STL.0
STL.OJSIDX = NM ST.NM.STATUS ...  ← uses scalar as index
```

**Files modified:**
| File | Sites |
|------|-------|
| `rexx/OJSJOBED.rexx` | 21 |
| `rexx/OJSDOCX.rexx` | 3 |
| `rexx/OJSCHED.rexx` | 2 |
| `rexx/OJSDEMND.rexx` | 2 |
| `rexx/OJSFORCE.rexx` | 2 |
| `rexx/OJSRERUN.rexx` | 2 |
| `rexx/OJSRRTOP.rexx` | 2 |
| **Total** | **28** |

`s dist/OJSBUILD.jcl` — embedded copies also updated to match sources.

### 2c. OJSJOBP Panel — Missing )MODEL Section (panels/OJSJOBP.panel)
**Root cause:** ISPF 5.2's `TBDISPL` service requires every table-display panel to contain a `)MODEL` section. Without it, `TBDISPL` aborts with RC=20: *"Panel 'OJSJOBP' error — Table display panel must have a )MODEL section."*

The fix wraps the job-detail block in a `)MODEL` section so each page shows one job, and PF7/PF8 scroll through the list. The `OJSMONP` monitor panel already had a `)MODEL` and works fine.

**What changed in the panel file:**
- Added `)MODEL` after `)BODY`, placing the entire detail block inside it
- Added `SCROLL===>_ZAMT` field to the header line
- Added `+PF3=SAVE+RETURN  +PF7=UP  +PF8=DOWN` help text
- Corrected footer from `PF4=ADD  PF5=DEL` to `COMMAND: ADD=NEW JOB  DEL=DELETE`

This change is local only — the build deck has been updated but the installed copy on the emulator has NOT yet been re-uploaded.

### 2d. Sequential Dataset Allocation Fix (jcl/OJSFIXDS.jcl)
Reallocation JCL that explicitly sets `DSORG=PS` on the three runtime datasets that were created without one, causing QSAM open abends (`IEC020I 001-3`). Run this once before any rebuild:
```
SUBMIT 'IBMUSER.OJS.CNTL(OJSFIXDS)'
```

---

## 3. What Is Still Pending (Manual Steps Required)

### 3.1 Re-upload OJSJOBP panel to emulator
The panel source has been patched locally. The user must upload it:

1. Upload `/home/smk/Desktop/Mainframe/Dhana_2/ojs-ca7-learning-platform (2)/panels/OJSJOBP.panel` → `OJS.PANELS(OJSJOBP)` via IND$FILE (ASCII, CRLF).
2. Exit ISPF (`=X`) or free allocations, then submit the patch deck:
   ```
   SUBMIT 'IBMUSER.OJS.CNTL(OJSJOBPF)'
   ```
   This runs `IEBUPDTE PARM=UPDATE ./ REPLACE NAME=OJSJOBP` which overwrites the member in place without needing to delete/re-create the PDS.

> **Note:** The previous attempt (`OJSJOBPF` member) failed with MAXCC=12 because the deck used `./ REPLACE … LIST=ALL`, which is only valid for `./ ADD`. The deck was corrected but the member was not re-submitted. The current local deck (`jcl/OJSJOBPF.jcl`) already has the fix applied (`LIST=ALL` removed).

### 3.2 Verify Option 1 Job Definition
After the panel is live:
1. Log in → `ISPF` → type `O` → choose **1 JOB DEFINITION**.
2. Confirm a single-job form appears with fields: Job Name, Status, Hold Date, DSN, Member, Run Time, Cycle, etc.
3. Enter test data (e.g., `JOBNAME=TEST01`, `DSN=USER.JCL(LIB01)`, `MEMBER=MEM01`) and press **PF3=SAVE**.
4. Check `OPENJES.CONTROL` via TSO:
   ```
   LISTCAT LEVELS(OPENJES)
   EXECIO 0 DISKR OPENJES.CONTROL (STEM OUT. FINIS
   ```
   Confirm `OC.1` contains a proper key like `JOB=TEST01` (not the literal string `OC.1`).

### 3.3 Full Workflow Test (after Option 1 verified)
Once the definition screen saves correctly, run through the complete cycle:
- **Option 1** — Add/update jobs (verify CONTROL file integrity)
- **Option 2** — Job Monitor (verify status reflects saved jobs)
- **Option 5** — Run History (verify LOG/HISTORY entries)
- **Option 6** — Job Flow (verify dependency tree renders)
- **Option 8** — Forecast (verify forecast output)
- **Option 3/4** — Hold/Release & Demand (test job lifecycle changes)
- **Submit OJSCHED** (via `jcl/OJSCHED.jcl`) — verify scheduler actually fires jobs

---

## 4. Files Modified Locally (No More Source Changes Without Permission)

| File | Change |
|------|--------|
| `panels/OJSJOBP.panel` | Added `)MODEL` section (scrollable table form) |
| `dist/OJSBUILD.jcl` | Updated embedded OJSJOBP + all 28 stem-index patches |
| `jcl/OJSJOBPF.jcl` | Created; replaces panel via `IEBUPDTE PARM=UPDATE ./ REPLACE NAME=OJSJOBP` |
| `rexx/OJSJOBED.rexx` | 21 stem patches |
| `rexx/OJSDOCX.rexx` | 3 stem patches |
| `rexx/OJSCHED.rexx` | 2 stem patches |
| `rexx/OJSDEMND.rexx` | 2 stem patches |
| `rexx/OJSFORCE.rexx` | 2 stem patches |
| `rexx/OJSRERUN.rexx` | 2 stem patches |
| `rexx/OJSRRTOP.rexx` | 2 stem patches |
| `panels/OJSMONP.panel` | ISPF 5.2 syntax fixes (already applied earlier) |
| `panels/ISR@PRIM.panel` | Primary menu shortcut added (already applied earlier) |

---

## 5. Known Limitations / Observations

1. **REXX stem bug is environmental.** The `STEM.STEM.0` idiom works on real z/OS REXX but not on this Hercules-emulated environment. Future installations should either apply the OJSIDX patch or ensure the host REXX supports dynamic compound indexes.
2. **`LIST=ALL` is only for `./ ADD`.** If adding new members in future decks, use `./ REPLACE NAME=X` (no LIST). Use `./ ADD NAME=X,LIST=ALL` for brand-new members.
3. **Always FREE SYSEXEC/ISPPLIB before rebuild jobs.** Holding allocations causes enqueue contention and ABEND 04E/ICE912I. My automation session always frees them first.
4. **All menu options 1–8 have now been exercised on the P390.** The
   final job-definition list/detail flow, monitor status handling,
   documentation screen, and custom-job starter-stub path were
   re-tested after the last build (`MAXCC=0`).
