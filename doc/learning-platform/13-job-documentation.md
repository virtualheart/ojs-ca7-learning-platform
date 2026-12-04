# Lesson 13 — Job Documentation

**Objective:** Attach recovery notes to a job the way real CA-7 does
(its own "DB.3" documentation database), and see why this screen
updates the control table differently than every other screen in
this project.

## Setup

`PAY001` already ships with three lines of real example documentation
— you've probably walked past it without looking. This lesson has you
actually open it, then prove it survives being edited from a
completely different screen.

## Walkthrough

1. Main menu, option **7 — Job Documentation**. Enter `PAY001`.
2. Confirm you see three existing lines about recovery steps and a
   contact extension. This came from `OPENJES.CONTROL` itself —
   `DOC=` lines, one per line of text, read by `OJSDOCX`.
3. Edit line 3, add a fourth line, PF3 to save.
4. Re-enter option 7 for `PAY001` — confirm your edit and the new
   line both persisted.
5. Now go to **option 1 — Job Definition**, scroll to `PAY001`,
   change nothing, PF3 to save anyway (a real full-table rewrite,
   like every save from this screen).
6. Check option 7 for `PAY001` again. **Confirm the documentation is
   still there.** This is the point of the lesson: `OJSJOBED`'s save
   doesn't know `DOC=` lines exist as something to display or edit —
   without a specific fix, that save would have silently deleted
   them, since a full-table rewrite can only re-emit fields it knows
   about.
7. Try a job with no documentation at all (any sample without
   `DOC=` lines) — confirm option 7 shows eight blank lines, and that
   saving with everything left blank doesn't add anything to the
   control table (no empty `DOC=` lines cluttering it).

## Expected outcome

You can attach and retrieve free-text notes per job, and you
understand *why* this project's newest screen deliberately updates
the control table differently (a surgical splice of one job's lines)
than `OJSJOBED` does (a full rebuild of the whole table) — two
different correctness strategies for two different jobs.

## Check your understanding

- `OJSJOBED` was changed to carry a job's `DOC=` lines through its
  edit session in a side-stem (`DOCN.`/`DOCL.`) it never displays.
  Walk through what would happen in step 6 above if that side-stem
  didn't exist at all — trace it through `REWRITECONTROL`'s own
  field-by-field reconstruction to see exactly where the notes would
  vanish.
- That side-stem needed a stem-wide default (`DOCN. = 0`) added after
  the fact — a brand-new job added via `ADD` in the same session
  would otherwise reference an uninitialized value. Why does a
  *pre-existing* job never hit this problem, only a brand-new one?
- `OJSDOCX` finds a job's block boundaries by scanning for the next
  `JOB=` line rather than counting a fixed number of lines. What
  would break if two jobs in `OPENJES.CONTROL` somehow ended up with
  the exact same name?
- Read `doc/CA7-FIDELITY.md`'s entry for this feature. What
  specifically does it say is faithful to real CA-7, and what does
  it say is OpenJES's own simplification? Why does that distinction
  matter if you were actually going to work at a CA-7 shop someday?
