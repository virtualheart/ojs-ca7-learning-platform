# Lesson 12 — Build Your Own Job From Scratch

**Objective:** Define, generate JCL for, and successfully run a job
you name yourself — not `PAY001`, not any other sample, a job that
only exists because you typed it in.

## Setup

Nothing pre-built for this one. Pick your own job name — up to 8
characters, whatever you like (this walkthrough uses `MYJOB01`, but
substitute your own choice throughout).

## Walkthrough

1. Main menu, option **1 — Job Definition**. Type `ADD` on the command
   line, enter your chosen job name (e.g. `MYJOB01`) at the NEW JOB
   prompt, and press ENTER.
2. The detail panel opens. Fill in:
   - **Time**: a few minutes from now (`HHMM`, 24-hour)
   - Leave DSN/Member blank — this is exactly the case the next step
     is designed for.
3. Press ENTER to save the row, then PF3 on the list. **Confirm a
   pop-up appears**: `JCL NOT FOUND - YES=CREATE STUB, BLANK=SAVE`.
   This is `OJSJOBED` checking whether the JCL your job points at
   (defaulting to `USER.JCL(jobname)` when DSN/Member are left blank,
   the same default `OJSDEMND`/`OJSCHED` themselves use) actually
   exists yet.
4. Type `YES`. Confirm the save completes normally.
5. Browse `USER.JCL` (ISPF Option 2, or 3.4 to list members) —
   confirm a new member matching your job name exists, containing a
   minimal `IEFBR14` stub with a comment telling you to replace it.
6. Run `OJSCHED.jcl` at or after your chosen time. Check `LQ,JOB=` —
   confirm it fires, runs, and completes, exactly like any sample job
   — nothing about it being hand-built makes it second-class.
7. **Now make it actually do something.** Edit the generated stub
   (ISPF Option 2) and replace `STEP1`'s `PGM=IEFBR14` with a step
   that creates a small dataset of your choosing — anything with a
   `DD` statement and `DISP=(NEW,CATLG,DELETE)` will do. Save, run
   `OJSCHED.jcl` again (after resetting the job, e.g. `RR` for one
   more run), and confirm your own step actually executes.

## Expected outcome

You've gone from an empty control table row to a running, completing,
independently-verified custom job — using the same screen, the same
JCL location conventions, and the same scheduler engine as every
sample job in this project, with no hand-editing of `OPENJES.CONTROL`
required at any point.

## Check your understanding

- The JCL existence check runs during `REWRITECONTROL` — when you
  press PF3 on the *whole* Job Definition screen, not per-keystroke
  while you're still typing. What would go wrong (or would it?) if it
  ran instead the moment you typed a job name into a blank row, before
  you'd had a chance to fill in the rest of the fields?
- `MAKESTUB` writes a brand-new *member* into an *existing* PDS
  (`USER.JCL`) using plain `EXECIO DISKW`, not `IEBUPDTE` — the tool
  every other member-creation step in this project's install process
  uses. Both work for creating a new PDS member. Why does `IEBUPDTE`
  make sense for the install deck specifically (dozens of members,
  built once) but plain `EXECIO` makes more sense here (one member, an
  operator action taken live)?
- If you'd left the confirmation blank instead of typing `YES` in
  step 4, the job would have saved anyway, still pointing at
  `USER.JCL(MYJOB01)` — a member that still wouldn't exist. Trace
  through what would actually happen the first time `OJSCHED.jcl` ran
  and tried to submit that job. Does it fail loudly, quietly, or
  somewhere in between? (Hint: re-read `OJSSUB` and `DOSUBMIT`'s own
  failure-handling path.)
