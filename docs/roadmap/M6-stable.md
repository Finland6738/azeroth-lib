# M6 — Stable

**Goal:** `v1.0.0`: a library a stranger can choose, embed and trust without asking anybody.

**Exit criterion:** every module was checked in the game on every client the manual names as supported, and used by at
least one released addon.

*State (2026-12-27): M6.1 is done and M6.2 is built, not tried in the game; the next step is M6.3. They do not wait for the kit: the two have their own versions.*

### M6.1 — Review of the public functions
- Branch: `step/m6-1-review`
- Scope: names, arguments and results of all modules side by side; what is unused or unclear. What was already released stays
  working. The structure too: each module against [How the modules are built](../STRUCTURE.md).
- Done when:
  - [x] The same thing has the same name in every module, and the manual says what is promised.
  - [x] The list *What does not follow this yet* is empty, or says why a point stays; a test gives the same
    values to every copy of the check for secret values. It became [Side by side](../STRUCTURE.md#side-by-side): what was made the same, what stays and why.

### M6.2 — A complete example
- Branch: `step/m6-2-example`
- Scope: a small addon that uses every module, kept working by the tests.
- Built: `Examples/AzerothLibExample`, a diary of the character that tells the guild its version, with the page
  [Example addon](../wiki/Example-Addon.md). `tools/build_test_addon.py` builds it next to the test addon; `Tests/test_example.lua` plays days of it on the
  mock client. It is not in the package.
- Done when:
  - [ ] It loads in the game and is linked from the manual. *Linked; loading in the game is checked with M6.3.*

### M6.3 — The gate: is the library ready for the addons?
- Branch: `step/m6-3-gate`
- Depends on: the steps of M2 to M5 but `R`, M6.1, M6.2
- Scope: the owner's condition for touching the addons: the library is complete, and it works. Everything that can be proved with one
  client and one character is proved; the rest is a list the owner reads.
- **The only session in the game** since `v0.1.0`: one checklist, `docs/checklists/M6.md`, takes the lines of all the modules, in the order that
  asks for the fewest `/reload` and the least time. What fails is corrected, and only that is run again.
- Done when:
  - [ ] Every module planned is built, or a written decision says it is not needed.
  - [ ] All the tests pass, with each older released copy of a module loaded before the new one.
  - [ ] Every check of the test addon passed in the game on WoW Forever with the version to be used, all modules in one session.
  - [ ] The example addon (M6.2) stayed on during normal play, a dungeon included if one happens, with no error in its report.
  - [ ] No known defect of a module is open, or it is written with what it can cause.
  - [ ] What is **not** proved is listed in plain words: another player receiving messages, group and raid, clients with realms, retail and
    Classic, unless they were checked by then.
  - [ ] The version is released, with the owner's yes to the tag.

**If every check passes, the addons begin** ([adoption](adoption.md)): that is the owner's decision of 2026-12-27.

### M6.4 — Distribution
- Branch: `step/m6-4-distribution`
- Scope: the pages on the sites where addon developers look for libraries. Publishing there is done by the owner.
- Done when:
  - [ ] The text of the page and the package are ready.

### M6.5 — The supported clients
- Branch: `step/m6-5-clients`
- Scope: the checklists of every module on each client; the table in *Versions and Compatibility*.
- Done when:
  - [ ] Every client in the table has a date and a result.

### M6.R — Release `v1.0.0`
