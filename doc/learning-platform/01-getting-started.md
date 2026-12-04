# Lesson 1 — Getting Started

**Objective:** Define a job through the CA-7-style Job Definition
screen, understand what each field means, and watch it actually run.

## Setup

None — you're starting from the sample `OPENJES.CONTROL`.

## Walkthrough

1. At the TSO `READY` prompt, allocate the OJS libraries:
   `EX 'OJS.EXEC(OJSLIB)'`. Start ISPF, press `O` or `M`, and choose
   option **1 — Job Definition**.
2. Page through the sample jobs with PF7/PF8. Stop on `PAY001` and
   read every field: `DSN`/`MEMBER` (where its JCL lives), `TIME`
   (when it fires), `CYCLE`/`DAYS` (which days that time applies),
   `COND` (the highest return code still counted as success),
   `MAXRETRY` (how many automatic retries on failure), `WAITFOR`
   (blank here — `PAY001` is time-triggered, not dependency-triggered).
3. Type `ADD` on the command line, enter `LESSON1` at the NEW JOB
   prompt, and press ENTER. The detail panel opens. Fill in
   `DSN=USER.JCL`, `MEMBER=PAY001` (reusing the sample JCL — you're
   testing the *scheduler*, not writing new COBOL), `CYCLE=DAILY`,
   and a `TIME=` a few minutes ahead of your system clock. Leave
   everything else blank. Press ENTER to save the row, then PF3 on
   the list to save the whole control table. (PF3 in the detail panel
   cancels that row's edits.)
4. Submit `OJSCHED.jcl` once before that time arrives — confirm
   nothing happens yet (check `OPENJES.LOG`).
5. Wait for the time to arrive, submit `OJSCHED.jcl` again.

## Expected outcome

`OPENJES.LOG` shows `LESSON1 SUBMITTED <jobid>`, and you can find that
job in the JES2 queue (via `$D` or SDSF if you have it). Go back to
the Job Monitor screen (option 2) and confirm `LESSON1` shows queue
`ACT` while it's running, then `DONE` once it completes.

## Check your understanding

- What would have happened if you'd left `TIME=` blank on `LESSON1`?
  (Hint: re-read how `WAITFOR=`-less, `TIME=`-less jobs are treated in
  `OJSCHED`'s pass 2 — they're never picked up by the time-trigger
  check at all. A job needs *either* a `TIME=` or a `WAITFOR=` to ever
  run; one with neither just sits `PENDING` forever.)
- Why did the first `OJSCHED.jcl` run do nothing for `LESSON1`?
