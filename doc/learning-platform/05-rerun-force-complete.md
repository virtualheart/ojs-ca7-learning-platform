# Lesson 5 — Rerun, Rerun From Top, Force Complete

**Objective:** The three CA-7 operator actions that override normal
scheduling — for the "something went wrong, I need to fix it right
now" situations that pure automation can't anticipate.

## Setup

Let `PAY001` → `REPORT01` → `ARCHIVE01` complete once (lesson 2), so
all three show `DONE`.

## Walkthrough — RERUN

1. Monitor screen, line command `RR` on `PAY001`. When prompted for a
   count, enter `3`.
2. Run `OJSCHED.jcl` repeatedly. Watch the **RUNS** column count down:
   `2`, then `1`, then `0`. Watch `OPENJES.LOG` show
   `RERUN COMPLETED ... REMAINING n` each time.
3. Confirm `REPORT01` does **not** re-fire until `RUNS` reaches `0` —
   `OJSCHED` only calls `FIRECHILDREN` on the final iteration of a
   rerun sequence.

## Walkthrough — RERUN FROM TOP

4. With the chain fully `DONE` again, line command `RT` on `PAY001`.
5. Confirm all three jobs reset to `PENDING`/`RUNNING` and cascade
   through to `DONE` again, exactly like the very first time — this
   is the difference between `RR` (rerun *this job*, N times) and
   `RT` (rerun *this job and everything downstream of it*, once).

## Walkthrough — FORCE COMPLETE

6. Pick a `PENDING` job that has a dependent (e.g. reset the chain
   again with `RT`, then immediately use `FC` on `REPORT01` before it
   would naturally fire).
7. Confirm a pop-up asks you to type `YES` to confirm — this is a
   deliberately destructive-feeling action (marking a job "done"
   without it ever having run), so it's one of the two line commands
   (along with `CX`) that ask before acting. Type `YES`.
8. Confirm `REPORT01` shows `DONE`/`RC=0000` with **no JES job ID** —
   nothing was actually submitted — and that `ARCHIVE01` still fires
   anyway, because as far as `OJSCHED` is concerned the requirement
   was satisfied.

## Expected outcome

You can explain, without looking anything up: when would you reach
for `RR` vs. `RT` vs. `FC`? (Rough real-world framing: `RR` = "run
this again, maybe several times, to work through a backlog"; `RT` =
"something upstream was wrong, redo the whole flow"; `FC` = "this
actually ran fine outside the scheduler, just let downstream work
proceed.")

## Check your understanding

- `OJSFORCE` fires dependents itself, independently of `OJSCHED`'s own
  `FIRECHILDREN`. Why does it need its own copy of that logic rather
  than calling into `OJSCHED`?
- All three of these actions are described in the README as
  "overriding" whatever state a job is in. What specific guard, that
  normally stops `OJSCHED` from re-submitting a `COMPLETE` job, do
  `OJSRERUN` and `OJSRRTOP` each have to bypass to make that happen?
- `FC` now asks for confirmation, but `RT` (rerun-from-top) doesn't —
  even though `RT` can reset an entire multi-job chain to `PENDING`,
  arguably a bigger blast radius than force-completing one job. Is
  that the right line to draw? Where would you put the boundary
  between "asks first" and "acts immediately" if you were designing
  this from scratch?
