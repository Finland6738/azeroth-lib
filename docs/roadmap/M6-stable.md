# M6 — Stable

**Goal:** `v1.0.0`: a library a stranger can choose, embed and trust without asking anybody.

**Exit criterion:** every module was checked in the game on every client the manual names as supported, and used by at
least one released addon.

*State (2026-12-26): proposed. Nothing built. It does not wait for the kit: the two have their own versions.*

### M6.1 — Review of the public functions
- Branch: `step/m6-1-review`
- Scope: names, arguments and results of all modules side by side; what is unused or unclear. What was already released stays
  working.
- Done when:
  - [ ] The same thing has the same name in every module, and the manual says what is promised.

### M6.2 — A complete example
- Branch: `step/m6-2-example`
- Scope: a small addon that uses every module, kept working by the tests.
- Done when:
  - [ ] It loads in the game and is linked from the manual.

### M6.3 — Distribution
- Branch: `step/m6-3-distribution`
- Scope: the pages on the sites where addon developers look for libraries. Publishing there is done by the owner.
- Done when:
  - [ ] The text of the page and the package are ready.

### M6.4 — The supported clients
- Branch: `step/m6-4-clients`
- Scope: the checklists of every module on each client; the table in *Versions and Compatibility*.
- Done when:
  - [ ] Every client in the table has a date and a result.

### M6.R — Release `v1.0.0`
