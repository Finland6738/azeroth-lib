# M3 — Store

**Goal:** `AzerothLib-Store-1.0`: saved variables that survive the updates of the addon, in both directions.

**Exit criterion:** data written by a newer version of the addon is never changed by an older one; an interrupted or
failed migration leaves the old data as it was.

*State (2026-12-27): the module (M3.2), its manual and its checks for the game (M3.3) are written, with their offline tests. [ADR 0010](../adr/0010-saved-data-that-survives-the-versions-of-its-addon.md)
says why it is a module, and what it does: three functions. The check in the game (M3.4) was part of the one at the end, [M6.3](M6-stable.md), and passed on 2026-12-27.*

**Why:** AceDB-3.0 gives profiles and defaults, and stays the right choice for them. It has no schema number and no
migrations: addons add them by hand, and an older version started by mistake can damage newer data. All six addons compared have
their own loader; in two of them a migration that fails leaves the live data half changed. AceDB itself changes newer data at the logout.

The model and the effort of each step are a proposal for who starts it.

### M3.1 — Specification
- Branch: `step/m3-1-spec`
- Scope: what the loaders of the addons do, read only, and what the module keeps of it. Accord, Threatwarden and Unspoken come first,
  because they are released and in use.
- Done when:
  - [x] An ADR says why this is a module and not a page of advice about AceDB ([ADR 0010](../adr/0010-saved-data-that-survives-the-versions-of-its-addon.md#decision)).
  - [x] The saved files of today's released versions can be opened without conversion and without loss
    ([addon by addon](../adr/0010-saved-data-that-survives-the-versions-of-its-addon.md#each-file-of-today-opened-without-conversion), tried with a
    prototype on the first file of every tagged version).
- Left out, and why: reading and writing by path, a change event, several changes in one, the estimate of the size
  ([what stays with the addon](../adr/0010-saved-data-that-survives-the-versions-of-its-addon.md#what-stays-with-the-addon)).

### M3.2 — The module
- Branch: `step/m3-2-store`
- Depends on: M3.1
- Suggested: Opus, high effort. The code is short, but an error here loses the data of players.
- Scope: `Open`, `Fill` and `SetAside`, as the ADR says. Loading and defaults were two steps; they are one small file, and the promise about
  newer data holds only when both are there.
- Files: `AzerothLib-Store-1.0/` (`.lua` and `.xml`), `Tests/test_store.lua`, `Tests/test_adoption.lua`, `Tests/test_upgrade.lua` if the tag
  before it needs it, `Tests/run_tests.py` (the real AceDB-3.0 of the pinned tag, for the tests only: it does not go in the test addon until
  M3.3 asks for it), `README.md`, `CHANGELOG.md`, and a first `docs/wiki/Store.md` with one line for each function (rule 4).
- Done when:
  - [x] The thirteen groups of [the tests of the ADR](../adr/0010-saved-data-that-survives-the-versions-of-its-addon.md#tests-of-step-m32) are written and pass.
  - [x] Data of a newer schema, and data whose migration fails in every way listed, has the same content after a session of changes and a
    logout; also with the real AceDB.
  - [x] The comparison of M3.1 with the addons' own loaders is run again with the real module, and its result is in the pull request. It
    uses the addons' code, so it is not committed.
  - [x] A point where the ADR proves wrong is corrected in the ADR, with the reason
    ([settled while building](../adr/0010-saved-data-that-survives-the-versions-of-its-addon.md#settled-while-building-m32)).

### M3.3 — The manual and the test addon
- Branch: `step/m3-3-manual`
- Depends on: M3.2
- Suggested: Opus, medium effort. The text follows the ADR, but the check goes over several `/reload`, and the owner's session is
  expensive to repeat.
- Files: `docs/wiki/Store.md` and the pages that list the modules, `Tests/ingame/AzerothLibTest/` (a file for *Store*, two saved variables
  of the account and one of the character, apart from the reports), `Tests/test_ingame.lua`, `docs/checklists/M3.md`.
- Done when:
  - [x] The manual starts with when to open, and its first example has the line that tells the player why nothing is saved.
  - [x] It has a section for who uses AceDB, one on when to raise the number, and one on what a step may do.
  - [x] `/aztest session` plays the older and the newer version by itself, and says what to do next after each `/reload`; `/aztest store` does it
    for *Store* alone. A later module adds its checks to the same starts
    ([README of the test addon](../../Tests/ingame/AzerothLibTest/README.md#a-new-part-of-the-session)).
  - [x] The checklist has [the ten questions of the ADR](../adr/0010-saved-data-that-survives-the-versions-of-its-addon.md#to-check-in-the-game), for one client and one character. The two that need a hand
    outside the game (a broken file, a client closed by force) touch only the test addon's data and come last.

### M3.4 — The check in the game
- Branch: `step/m3-4-check`
- Depends on: M3.3, and the session of [M6.3](M6-stable.md)
- Suggested: Sonnet, medium effort. The work is to copy results in the right places; a check that fails goes back to Opus, high.
- Files: `docs/checklists/M3.md`, the table of facts of ADR 0010, `docs/wiki/Store.md`, `ROADMAP.md`.
- Done when:
  - [x] Questions 1 to 5 passed: a saved file goes up one schema, and the older version opens it without changing it, after a `/reload` and
    after a full logout. *Proof: every `module:` and `client:` line of Store passed, for the account and the character (2026-12-27).*
  - [x] Questions 6 to 10 have an answer, or the reason why not, and the manual says what follows from them. *Proof: 6, 7 and 10 are in the report; 8 and 9 need a hand
    outside the game and are optional ([what the game said](../adr/0010-saved-data-that-survives-the-versions-of-its-addon.md#in-the-game-2026-12-27), [Store](../wiki/Store.md#what-is-not-known)).*
  - [x] What one client cannot show is listed. *In [the checklist](../checklists/M3.md#what-this-cannot-show) and in [the manual](../wiki/Store.md#what-is-not-known); not a line of the report.*

The addons move to it later, one at a time, because the data of the players is at stake ([adoption](adoption.md)).

### M3.R — Release
- Done with the other milestones, after the check of [M6.3](M6-stable.md): [`v0.5.0`](https://github.com/Finland6738/azeroth-lib/releases/tag/v0.5.0).
- Suggested: Sonnet, low effort: the same steps as the releases before.
- From this release the names of *Store* and the form of its list `setAside` are kept.
