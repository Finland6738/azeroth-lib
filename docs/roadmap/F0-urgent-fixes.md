# F0 — Urgent corrections in the owner's addons

**Goal:** the defects found by comparing the copies, already corrected in one addon and still present in another, do not wait for the
library.

**Exit criterion:** Finland Dragon Credit Points has a release with F0.1 to F0.3, and no error report carries an account name.

*State (2026-12-26): F0.1 to F0.5 are merged in the addons; F0.6 is open. The first half of the exit criterion is met: Finland
Dragon Credit Points `v1.0.5` has F0.1 to F0.3. The second is not: the correction of F0.5 is in no release of Accord or
Threatwarden yet. Everything was found by reading the code and checked offline: neither a defect nor a correction was seen in the
game.*

Each step is a pull request in the addon's repository, with a test that fails before the correction.

### F0.1 — Finland Dragon Credit Points: timers that cannot be stopped
- Scope: on WoW Forever the handle of a timer is not a Lua table. `Compat.NewTimer` and `Compat.NewTicker` then return nothing while the
  timer runs, so nobody stops it and the callers start another one. Accord, Prestige and Threatwarden already have a handle of their own.
- Done when:
  - [x] The mock client returns a handle that is not a table, as the real one does, and the tests pass with it.
  - [x] The send queue and the session have at most one running timer each, however many times they start.
- Evidence: [pull request 232](https://github.com/Finland6738/finland-dragon-credit-points/pull/232) (`dea1b87`).

### F0.2 — Finland Dragon Credit Points: a guild without a realm
- Scope: the key of the guild when the client gives no realm, the player's own name with a surname, the name of the guild when the
  first call gives none. Related: [issue 149](https://github.com/Finland6738/finland-dragon-credit-points/issues/149).
- Done when:
  - [x] Data saved under a key of today is still found.
  - [x] The player's own messages are recognised with and without a surname.
- Evidence: pull requests [233](https://github.com/Finland6738/finland-dragon-credit-points/pull/233) (`9877a57`) and
  [235](https://github.com/Finland6738/finland-dragon-credit-points/pull/235) (`c3a1180`).
- Known limit: on a client without a realm the addon finds the guild but does not write or sync until the owner decides how
  names are written in the ledger.

### F0.3 — Finland Dragon Credit Points: long messages that cross
- Scope: one long message at a time to each destination, as in Accord
  ([issue 145](https://github.com/Finland6738/finland-dragon-credit-points/issues/145)), and values lost when a function of the client
  returns `nil` in the middle. In M1 *Comm* takes the place of the first part.
- Done when:
  - [x] Two long messages of different priorities to one player both arrive in the tests.
- Evidence: [pull request 236](https://github.com/Finland6738/finland-dragon-credit-points/pull/236) (`0905b10`).

### F0.4 — Finland Dragon Credit Points: release
- Depends on: F0.1 to F0.3
- Scope: a correction release. The owner uploads it where the addon is distributed.
- Evidence: [pull request 237](https://github.com/Finland6738/finland-dragon-credit-points/pull/237), release
  [`v1.0.5`](https://github.com/Finland6738/finland-dragon-credit-points/releases/tag/v1.0.5) on GitHub on 2026-12-26. The upload to
  CurseForge is the owner's and is still to do.

### F0.5 — Accord and Threatwarden: no account name in the error report
- Scope: a path with `WTF\Account\<name>` loses the name, as in Prestige.
- Done when:
  - [x] A test with that path, absolute and relative, finds no name in the report.
- Evidence: Accord [pull request 903](https://github.com/Finland6738/azeroth-accord/pull/903) (`d36d9a24`, not in a release yet);
  Threatwarden commit `fa18c86`, which prepares `v1.1.0` (not tagged yet).

### F0.6 — A panel that opens lower each time
- Scope: a dialog opened again during its animation stays lower than its place. Corrected in Unspoken; Accord, Threatwarden, Finland
  Dragon Credit Points and Prestige have the older code. Low priority: it may go with another change of the same addon.
