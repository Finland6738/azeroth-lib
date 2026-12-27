# M1 — First release

**Goal:** *Bus*, *Comm* and *Timers* can replace the code real addons have today, what the offline tests show is checked in
the real client, and other developers can embed a fixed version.

**Exit criterion:** in the game, two long messages of different priorities sent together arrive whole, read back by the
client that sent them to its guild; an addon embeds the library from a tag; `v0.1.0` is out. That **another** client receives
them stays unproved until a second player helps: it does not hold the release back.

*State (2026-12-27): done. The check in the game ran on WoW Forever with one client, and every check of a module passed. `v0.1.0`
is on GitHub, and the first addon embeds it. That another client receives the messages is still not proved.*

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
  - [x] It embeds `v0.1.0` instead of the beta: commit `f0f5e93`
    ([pull request 239](https://github.com/Finland6738/finland-dragon-credit-points/pull/239)), 1802 tests. Not in a release of
    the addon yet, and not seen in the game.

### M1.7 — The check in the game, with one client
- Branch: `step/m1-7-ingame-check`, then `step/m1-7-one-client`
- Depends on: M1.4
- Why one client: the owner can run one client at a time, has one character of a guild online at a time, and nobody to help.
- Scope: [a checklist](../checklists/M1.md), **run by the owner**, in one session with the check of M2: `/aztest all` runs the
  checks of the client, one fight, and messages sent to the guild and read back by the same client (1, 5 and 20 KB with *Comm*
  and with AceComm-3.0, each read by both; two at once; one replaced and one cancelled; the pieces around 255 bytes; a whisper
  to oneself; a message that never ends), then a `/reload` while a message leaves. What the client really does is written down:
  the limit of 255 bytes with or without the prefix, the form of the sender's name, the result codes, what a timer returns.
- Not checked, and why: with one client nothing shows that **another** client receives a message, that a whisper reaches
  another character, that the party and raid channels work, that *Comm* and AceComm on two different clients understand each
  other, or what a receiver sees when a sender really reloads or logs out (here the first pieces of a message are sent and the
  rest never). These are [optional lines](../checklists/M1.md#only-with-a-second-player) and hold no release back.
- Done when:
  - [x] Every line of the checklist, the optional ones apart, has a result, and each difference from the mock client is fixed
    in the mock too. Run on 2026-12-27 with the test addon of commit `4943f8a`, WoW Forever 1.60.1, build 71619: the checks of the
    modules all passed; the lines that failed were about the client (a negative delay raises; what a secret answers when compared),
    and the mock now does as the client does. Line 2.1: the reports do not show whether a message was still leaving at the `/reload`.

### M1.R — Release `v0.1.0`
- Depends on: M1.1 to M1.7
- Scope: changelog, the status notes of README and manual, the tag.
- Done when:
  - [x] The release is on GitHub and the install instructions work as written.
    [`v0.1.0`](https://github.com/Finland6738/azeroth-lib/releases/tag/v0.1.0), tag on commit `bfcb66c`: its zip holds the 13
    files of the tag, unchanged. The BigWigs packager, in a trial build of the first addon, embedded the same 13
    files from the tag in `.pkgmeta`.

After this release the names and functions of *Bus*, *Comm* and *Timers* are kept. The other milestones do not wait for M1.7:
their work goes on, and only the releases do.
