# NOTICE — Educational / Testing Use Only

**OpenJES Scheduler (OJS) is for learning how enterprise batch
schedulers work, on emulated hardware, and nothing else.**

- **Target environment**: Hercules emulating MVS 3.8J under TK4-
  or TK5. That's it. Not z/OS, not a real mainframe, not any system
  that runs actual business workloads.
- **Not production software, and not "production-grade."** Nothing in
  this project has been tested against a live system by its author (see
  every module's own header comments and the "Honest caveats" sections
  throughout the README for exactly what's verified vs. reasoned
  through). Treat every file as a strong, well-commented starting
  point for learning and experimentation — not as code you'd trust
  with real data, real jobs, or real money.
- **The V1.1 Assembler preview is a further step down in trust, not a
  further step up.** `OJSJTE` runs inside the address space of every
  terminating job on whatever system it's activated on. Read
  `doc/v1-assembler-preview.md` in full before assembling or
  activating it, and only ever try it on a disposable or snapshotted
  Hercules instance you can roll back without consequence.
- **This project does not include, simulate, or depend on DB2 or CICS
  in any way.** OpenJES Scheduler is a general-purpose batch
  scheduler; it doesn't touch either product, and the CA-7 Learning
  Platform's capstone scenario (`doc/learning-platform/`) uses a
  fully generic, product-agnostic multi-stage pipeline instead.

If you're looking for this project because you want to learn how
CA-7-style workload automation actually works — the concepts, the
screens, the operator actions, the dependency logic — that's exactly
what this is for. If you're looking for something to run a real
computing environment, this isn't it, and nothing in this repository
should be represented as such.
