# F0 — Urgent corrections in the owner's addons

**Goal:** the defects found by comparing the copies, already corrected in one addon and still present in another, do not wait for the
library.

**Exit criterion:** Finland Dragon Credit Points has a release with F0.1 to F0.3, and no error report carries an account name.

*State (2026-12-26): next. Nothing done. Found by reading the code; the effect of F0.1 and F0.2 in Finland Dragon Credit Points was not
seen in the game.*

Each step is a pull request in the addon's repository, with a test that fails before the correction.

### F0.1 — Finland Dragon Credit Points: timers that cannot be stopped
- Scope: on WoW Forever the handle of a timer is not a Lua table. `Compat.NewTimer` and `Compat.NewTicker` then return nothing while the
  timer runs, so nobody stops it and the callers start another one. Accord, Prestige and Threatwarden already have a handle of their own.
- Done when:
  - [ ] The mock client returns a handle that is not a table, as the real one does, and the tests pass with it.
  - [ ] The send queue and the session have at most one running timer each, however many times they start.

### F0.2 — Finland Dragon Credit Points: a guild without a realm
- Scope: the key of the guild when the client gives no realm, the player's own name with a surname, the name of the guild when the
  first call gives none. Related: [issue 149](https://github.com/Finland6738/finland-dragon-credit-points/issues/149).
- Done when:
  - [ ] Data saved under a key of today is still found.
  - [ ] The player's own messages are recognised with and without a surname.

### F0.3 — Finland Dragon Credit Points: long messages that cross
- Scope: one long message at a time to each destination, as in Accord
  ([issue 145](https://github.com/Finland6738/finland-dragon-credit-points/issues/145)), and values lost when a function of the client
  returns `nil` in the middle. In M1 *Comm* takes the place of the first part.
- Done when:
  - [ ] Two long messages of different priorities to one player both arrive in the tests.

### F0.4 — Finland Dragon Credit Points: release
- Depends on: F0.1 to F0.3
- Scope: a correction release. The owner uploads it where the addon is distributed.

### F0.5 — Accord and Threatwarden: no account name in the error report
- Scope: a path with `WTF\Account\<name>` loses the name, as in Prestige.
- Done when:
  - [ ] A test with that path, absolute and relative, finds no name in the report.

### F0.6 — A panel that opens lower each time
- Scope: a dialog opened again during its animation stays lower than its place. Corrected in Unspoken; Accord, Threatwarden, Finland
  Dragon Credit Points and Prestige have the older code. Low priority: it may go with another change of the same addon.
