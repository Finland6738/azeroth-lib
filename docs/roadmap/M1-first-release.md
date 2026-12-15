# M1 — First release

**Goal:** what the offline tests show is checked in the real client, and other developers can embed a fixed version.

**Exit criterion:** in the game, two long messages of different priorities sent together arrive whole on another client;
an addon embeds the library from a tag; `v0.1.0` is out.

*State (2026-12-15): next. Nothing built.*

### M1.1 — The test addon
- Branch: `step/m1-1-test-addon`
- Scope: `Tests/ingame/AzerothLibTest/`, an addon that is never distributed: a command that runs the checks of Bus alone,
  and one that sends long messages of every priority to a chosen player or to the guild and compares length and checksum
  on the other side. The result is text to copy, without names of characters or realms.
- Done when:
  - [ ] The test addon loads the modules as any addon would, and its logic passes in the offline tests.
- In the game: nothing yet.

### M1.2 — The check with two clients
- Branch: `step/m1-2-ingame-check`
- Depends on: M1.1
- Scope: a checklist in `docs/checklists/M1.md`, run by a person with two clients: whisper, party and guild; messages of
  1, 5 and 20 KB; the same with AceComm on one side; a `/reload` in the middle of a message; a logout in the middle of one.
  What the client really does is written down: the limit of 255 bytes with or without the prefix, the form of the
  sender's name, the result codes.
- Done when:
  - [ ] Every line of the checklist has a result, and each difference from the mock client is fixed in the mock too.

### M1.3 — The package
- Branch: `step/m1-3-package`
- Scope: check with the BigWigs packager that an addon naming this repository under `externals` gets the modules and the
  licence, and not the tests and the documents; a release workflow that makes a zip from a tag.
- Done when:
  - [ ] The zip of a sample addon holds only what `.pkgmeta` promises.

### M1.4 — The first addon
- Branch: `step/m1-4-first-addon`
- Depends on: M1.2
- Scope: one real addon replaces its own sending code with Comm. What was hard or unclear goes into the manual, or changes
  the module while that is still free.
- Done when:
  - [ ] The addon's own tests pass, and its users notice nothing.

### M1.R — Release `v0.1.0`
- Depends on: M1.1 to M1.4
- Scope: changelog, the status notes of README and manual, the tag.
- Done when:
  - [ ] The release is on GitHub and the install instructions work as written.

After this release the names and functions of Bus and Comm are kept.
