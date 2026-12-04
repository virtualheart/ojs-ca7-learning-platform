# Branches

- **`main`** — clean scheduler: REXX engine, ISPF panels, JCL, control
  table, and the 15-part learning curriculum. No Assembler source and
  no ASM build jobs. This is the branch to install and learn from.
- **`asm-preview`** — everything in `main`, plus the optional V1.1
  Assembler layer: `asm/`, `dist/OJSASMBUILD.jcl`,
  `jcl/OJSASM.jcl`, `jcl/OJSDIAG.jcl`, `jcl/OJSSTOP.jcl`, and
  `proclib/OJSRES.proc`.

The scheduler behaves the same on both branches. ASM only changes how
the scheduler is woken up (event-driven instead of polling), and it
carries a much higher risk because `OJSJTE` runs inside terminating
job address spaces. Keep it off the learning branch.

The prebuilt `dist/OJS-DIST.aws` tape is a historical snapshot; rebuild
it from a branch if you need a fresh tape for that branch.
