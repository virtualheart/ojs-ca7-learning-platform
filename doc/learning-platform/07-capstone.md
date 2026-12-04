# Lesson 7 — Capstone: A Full Multi-Stage Pipeline

**Objective:** Put everything together — cycles, dependencies, queue
maintenance, and operator overrides — against a realistic multi-stage
processing pipeline, entirely generic and not tied to any specific
product.

## The scenario

```
EXTRACT1  (05:00 daily)
   \--> VALIDAT1
          \--> LOAD01
                 \--> NOTIFY01
                        \--> CLEANUP1
```

Every job after `EXTRACT1` is purely dependency-triggered — no `TIME=`
at all. The whole pipeline plays out as one cascade once `EXTRACT1`
fires at 05:00 (or whenever you demand it for testing).

## Walkthrough

1. Confirm all five jobs are `PENDING` (use `RT` on `EXTRACT1` if
   you've run this chain before, to reset the whole thing — see
   lesson 5).
2. Demand `EXTRACT1` rather than waiting for 05:00.
3. Run `OJSCHED.jcl` repeatedly and narrate out loud (or write down)
   what each completion represents in real operational terms:
   - `EXTRACT1` complete → "raw data has been pulled"
   - `VALIDAT1` complete → "the extract passed validation"
   - `LOAD01` complete → "validated data is loaded into its target"
   - `NOTIFY01` complete → "someone was told the load finished"
   - `CLEANUP1` complete → "work files from the run were cleaned up"
4. Use `LQ` (bare) at each stage to see the whole pipeline's state in
   one screen rather than piecing it together from the log.
5. **Now break it on purpose.** Reset the chain (`RT` on `EXTRACT1`),
   let it run through `LOAD01`, then **hold** `NOTIFY01` indefinitely
   (`H`, blank date) before it fires. Confirm `CLEANUP1` sits in `REQ`
   forever — a genuinely realistic "why hasn't the pipeline finished"
   incident, and confirm you can diagnose it with `RQMTS` without
   knowing anything in advance except "check `CLEANUP1`."
6. Resolve it: `R` (release) on `NOTIFY01`, run `OJSCHED.jcl`, confirm
   the rest of the pipeline completes.

## Expected outcome

You can look at a stuck job anywhere in a multi-stage chain, use `LQ`
and `RQMTS` to find exactly where the block is, and choose the right
operator action (`R`, `RR`, `RT`, or `FC`) to resolve it — the core
day-to-day skill this whole curriculum has been building toward.

## Check your understanding — and a real limitation to notice

This capstone's final stage uses `WAITFOR=` (each job waits for the
previous one), which is a teaching simplification: a real multi-branch
pipeline might trigger a final cleanup stage off a fixed time window
rather than off one specific upstream job finishing, especially if
"loading" isn't really one job but several running in parallel.

- Sketch (on paper — no need to actually build it) how you'd change
  `CLEANUP1`'s control-table entry to be time-triggered at, say,
  22:00 instead of `WAITFOR=NOTIFY01`.
- Now the concrete version: if the load stage actually had five
  parallel jobs instead of one, what single line would you add to
  `CLEANUP1`'s control-table entry so it waits for *all five*? (This
  is no longer hypothetical — lesson 2's `MERGE01` example is exactly
  this pattern with two predecessors instead of five. Go change
  `CLEANUP1`'s `WAITFOR=` to list several jobs, comma-separated, and
  confirm with `RQMTS,JOB=CLEANUP1` that it correctly reports every
  one of them until all are complete.)
