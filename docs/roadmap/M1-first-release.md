# M1 — First release

**Goal:** *Bus*, *Comm* and *Timers* can replace the code real addons have today, what the offline tests show is checked in
the real client, and other developers can embed a fixed version.

**Exit criterion:** in the game, two long messages of different priorities sent together arrive whole on another client;
an addon embeds the library from a tag; `v0.1.0` is out.

*State (2026-12-26): M1.1 to M1.6 are done and pass the offline tests. Left are the owner's check in the game (M1.7) and the
release (M1.R), after which the first addon moves from the tag `v0.1.0-beta.1` to `v0.1.0`. Nothing has run in the game yet.*

**Why three modules:** after the first release names and functions are kept, so what *Bus* and *Comm* miss goes in now. *Timers*
joins them because every addon needs it and the client's own handle is not safe to rely on
([ADR 0004](../adr/0004-small-modules-for-the-behaviour-of-the-client.md)).

### M1.1 — Bus for the addons that exist
- Branch: `step/m1-1-bus`
- Scope: what the event buses of real addons do and *Bus* does not:
  - an option that keeps listener errors away from the game's error handler (they stay in `bus.errors` and `onError`);
  - delivering one event in slices, with a function that gives way between listeners;
  - which event is being delivered now;
  - a hook that measures each listener; an optional list of the known events, checked by `On` and by `Emit`.
- Done when:
  - [x] Each option has tests, and a bus without options behaves and costs as today.
  - [x] The manual says that a listener removed during a delivery no longer runs: in some of the buses it replaces, it does.

### M1.2 — Comm: messages that wait
- Branch: `step/m1-2-comm`
- Scope: cancel a message that waits in its lane, or replace it with a newer one. What has already left is not taken back.
- Done when:
  - [x] A replaced or cancelled message calls `done` once, with its own result, and the order of the others does not change.

### M1.3 — Timers: specification and module
- Branch: `step/m1-3-timers`
- Scope: `AzerothLib-Timers-1.0`: after a delay, every so often, the same key replaces the waiting call, and work kept until combat
  ends. The handle is a table of the library: it can always be cancelled, whatever the client returns.
- Done when:
  - [x] An ADR says what the module promises, with the source of each fact about the client ([ADR 0005](../adr/0005-timers-with-a-handle-of-the-library.md)).
  - [x] Tests run on a mock client whose handle is not a table, and on one with no timers at all.
  - [x] A callback that raises stops neither its own repetition nor the other timers.

### M1.4 — The test addon
- Branch: `step/m1-4-test-addon`
- Depends on: M1.1 to M1.3
- Scope: `Tests/ingame/AzerothLibTest/`, an addon that is never distributed: a command that runs the checks of *Bus* and *Timers*
  alone, and one that sends long messages of every priority to a chosen player or to the guild and compares length and checksum
  on the other side. The result is text to copy, without names of characters or realms.
- Done when:
  - [x] The test addon loads the modules as any addon would, and its logic passes in the offline tests.

### M1.5 — The package
- Branch: `step/m1-5-package`
- Scope: check with the BigWigs packager that an addon naming this repository under `externals` gets the modules and the
  licence, and not the tests and the documents; a release workflow that makes a zip from a tag; the version of Ace3 used by the
  tests written in one place, its download tried again when it fails. A tag `v0.1.0-beta.1` for M1.6.
- Done when:
  - [x] The zip of a sample addon holds only what `.pkgmeta` promises.

### M1.6 — The first addon
- Branch: in the addon's repository
- Depends on: M1.5
- Scope: Finland Dragon Credit Points replaces its bus, its timers and the lower part of its sending code
  ([adoption](adoption.md)). What was hard or unclear goes into the manual, or changes the module while that is still free.
- Done when:
  - [x] The addon's own tests pass, and its old version and the new one still understand each other. Commit `edf145f` of the
    addon ([pull request 238](https://github.com/Finland6738/finland-dragon-credit-points/pull/238)): 1801 tests, and the two
    versions understand each other with the real transport of 1.0.5. Not in a release of the addon yet, and not seen in the game.
    What it found in the library went into *Comm* and *Timers* (`MINOR` 2) and into the manual.

### M1.7 — The check with two clients
- Branch: `step/m1-7-ingame-check`
- Depends on: M1.4
- Scope: [a checklist](../checklists/M1.md), **run by the owner** with two clients: whisper, party and guild; messages of
  1, 5 and 20 KB; the same with AceComm on one side; a `/reload` in the middle of a message; a logout in the middle of one.
  What the client really does is written down: the limit of 255 bytes with or without the prefix, the form of the
  sender's name, the result codes, what a timer returns.
- Done when:
  - [ ] Every line of the checklist has a result, and each difference from the mock client is fixed in the mock too.

### M1.R — Release `v0.1.0`
- Depends on: M1.1 to M1.7
- Scope: changelog, the status notes of README and manual, the tag.
- Done when:
  - [ ] The release is on GitHub and the install instructions work as written.

After this release the names and functions of *Bus*, *Comm* and *Timers* are kept. The other milestones do not wait for M1.7:
their work goes on, and only the releases do.
