# M3 — Jobs

**Goal:** `AzerothLib-Jobs-1.0`: long work that does not freeze the game, because it runs in slices under a time limit for
each frame.

**Exit criterion:** a job of one second of work never holds a frame longer than its limit plus one unit of work, and the
module costs nothing while no job waits.

*State (2026-12-15): proposed. Nothing built.*

**Why:** sorting a guild of 1000 members or reading a large saved table in one go is a visible stutter.

### M3.1 — Specification
- Branch: `step/m3-1-spec`
- Scope: how a job gives way (`yield()` between units of work), one queue for each addon, the limit per frame and in combat, a
  key that replaces a waiting job with a newer one, cancelling, errors. How several addons with the module share a frame.
  The limit of Lua 5.1: a job cannot give way from inside a `pcall`.
- Done when:
  - [ ] An ADR chooses between one limit for each addon and one for all of them, with the reasons.

### M3.2 — The module
- Branch: `step/m3-2-module`
- Depends on: M3.1
- Done when:
  - [ ] Tests with a clock under control show the limit kept, the order of the jobs, the replacement by key and the cancelling.
  - [ ] A job that raises does not stop the others, and the frame that drives them hides when nothing waits.

### M3.3 — Manual and check in the game
- Branch: `step/m3-3-manual`
- Depends on: M3.2
- Done when:
  - [ ] The longest frame with and without the module is measured in the game and written in the manual.

### M3.R — Release `v0.3.0`
