# M6 — Stable

**Goal:** `v1.0.0`: a library a stranger can choose, embed and trust without asking anybody.

**Exit criterion** (the owner's decision, 2027-01-01): every module was checked in the game on WoW Forever, the only version of the game the
library is made for, in the version to be released. **No addon holds it:** the library is finished first, then `v1.0.0` goes into all the addons, then their code is looked at again.

*Before, it also asked for a public release of Accord and one of Finland Dragon Credit Points with the library in them (2026-12-31). What the change means:* when `v1.0.0` comes out, only *Jobs* is in a released addon,
Threatwarden. The other seven modules have the tests, the checks in the game and the example addon behind them, and are on the main branch of at least one addon. If an addon later needs one of them to change in a way that breaks what is promised, that is a `v2.0.0`.

*State (2026-12-27): M6.1 and M6.2 are done, and the session of M6.3 passed: 51 of 51, with one defect found, corrected and seen
correct in the game ([one page](../checklists/M6.md)). The gate is passed, with [`v0.5.0`](https://github.com/Finland6738/azeroth-lib/releases/tag/v0.5.0). The addons do not wait for the kit: the two have their own versions.*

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
  - [x] It loads in the game and is linked from the manual. *Proof: its reports of five exits on 2026-12-27, each with `Errors: none`.*

### M6.3 — The gate: is the library ready for the addons?
- Branch: `step/m6-3-gate`
- Depends on: the steps of M2 to M5 but `R`, M6.1, M6.2
- Scope: the owner's condition for touching the addons: the library is complete, and it works. Everything that can be proved with one
  client and one character is proved; the rest is a list the owner reads.
- **The only session in the game** since `v0.1.0`: one checklist, `docs/checklists/M6.md`, takes the lines of all the modules, in the order that
  asks for the fewest `/reload` and the least time. What fails is corrected, and only that is run again.
- Done when:
  - [x] The last small gaps are closed ([ADR 0009](../adr/0009-what-the-addons-need-before-the-names-are-kept.md#added-at-the-gate-m63)), and the checklist and its one command are written and played offline.
  - [x] Every module planned is built, or a written decision says it is not needed: eight modules; no *Outbox*, no *Codec*, no languages and letters ([ADR 0012](../adr/0012-no-outbox-and-few-pieces-at-a-time.md),
    [0013](../adr/0013-no-codec-and-a-page-on-texts-of-other-players.md), [0014](../adr/0014-no-module-for-languages-letters-and-hashes.md)).
  - [x] All the tests pass, with each older released copy of a module loaded before the new one, and after it.
  - [x] Every check of the test addon passed in the game on WoW Forever with the version to be used, all modules in one session. *Proof: `51 passed, 0 failed, 0 not run`,
    on 2026-12-27. The correction of *Client* came after; it has its box below.*
  - [x] The example addon (M6.2) stayed on during normal play, a dungeon included if one happens, with no error in its report. *Proof: 42 minutes, dungeons included, seven reports with `Errors: none`; and
    [the frames measured](../checklists/M6.md#the-frames-measured).*
  - [x] No known defect of a module is open, or it is written with what it can cause. *One was found, the guild at a loading screen: corrected, and the correction was seen in the game at two loading screens.*
  - [x] What is **not** proved is [listed in plain words](../checklists/M6.md#what-stays-not-proved): another player receiving messages, group and raid, bosses, PvP and closed chat.
  - [x] The version is released, with the owner's yes to the tag. *[`v0.5.0`](https://github.com/Finland6738/azeroth-lib/releases/tag/v0.5.0), 2026-12-27.*

**If every check passes, the addons begin** ([adoption](adoption.md)): that is the owner's decision of 2026-12-27.

### M6.4 — Distribution, after `v1.0.0`
- Branch: `step/m6-4-distribution`
- Scope: the pages on the sites where addon developers look for libraries. Publishing there is done by the owner.
- **It does not hold `v1.0.0`** (2027-01-01): an addon takes the library from its tag on GitHub, so nothing waits for those pages. They may also want a package with a TOC file of its own, which ours has not.
- Done when:
  - [ ] The text of the page and the package are ready.

### M6.5 — The supported clients
**Not needed** (the owner's decision, 2026-12-27): the library is made for WoW Forever only. Other versions of the game are not planned for now, and the manual says so. What the modules already do on a client
with realms stays, tested offline only; it would be checked if another version is ever wanted.
- Done when:
  - [x] The one client in the table of *Versions and Compatibility*, WoW Forever, has a date and a result.

### M6.6 — *Jobs*: a limit for one addon, and frames without work
- Branch: `step/m6-6-jobs`
- Scope: the two additions Accord needs before it can use *Jobs* ([adoption](adoption.md#accord-the-second)), wanted by the owner on 2026-12-28. Decision: [ADR 0015](../adr/0015-a-limit-for-one-addon-and-frames-without-work.md).
- Done when:
  - [x] An addon can set a limit in ms under the common one and change it while playing; the rest of the frame is for the others, and none waits for ever.
  - [x] A frame of a fight with 200 jobs waiting costs less than 100 instructions: 97, against 5,077. Work starts again in the first frame in which it may.
  - [x] Objects and jobs made by `MINOR` 1, from the file of `v0.5.0`, go on under the new copy; the old copy loaded after it does nothing.
  - [x] It passed in the game: `/aztest limit`, [one command and one fight](../checklists/M6-jobs.md#results-of-2026-12-29), 2026-12-29.
  - [x] It is in a released tag, which Accord pins. *[`v0.6.0`](https://github.com/Finland6738/azeroth-lib/releases/tag/v0.6.0), 2026-12-29, with the owner's yes.*

### M6.7 — *Jobs*: groups that stop and go on
- Branch: `step/m6-7-jobs-groups`
- Depends on: M6.6
- Scope: what Accord found when it measured M6.6 with its own work: jobs that wait for the end of an instance weigh on each frame in which another of its jobs works ([adoption](adoption.md#accord-the-second)). The owner said yes on
  2026-12-29. Decision: [ADR 0016](../adr/0016-groups-of-jobs-that-stop-and-go-on.md).
- Done when:
  - [x] An addon stops the jobs of a group and lets them go on, and 200 of them cost a frame nothing meanwhile.
  - [x] They come back to their place, and none is lost or runs twice: a hundred scenes of chance against a model of the rules, and sixty in which `hold` and `onMeasure` stop and let go.
  - [x] An addon without groups works as before, unit by unit and frame by frame; objects and jobs of `v0.5.0` go on.
  - [x] It passed in the game, in the same command and fight as M6.6: `/aztest limit`. *Stopping passed on 2026-12-29, going on [on 2027-01-01](../checklists/v1.md#results-of-2027-01-01).*
  - [x] It is in a released tag, which Accord pins. *[`v0.6.0`](https://github.com/Finland6738/azeroth-lib/releases/tag/v0.6.0), 2026-12-29, with M6.6.*

### M6.8 — *Client*: one rule for the names of players
- Branch: `step/m6-8-names`
- Scope: the owner's rule of 2026-12-31 for every addon, set in the library: `Name Surname` on the screen, `Name-Surname-Realm` in the files, with `Forever` where there is no realm.
  Decision: [ADR 0017](../adr/0017-one-rule-for-the-names-of-players.md). The addons follow it in their own steps.
- Done when:
  - [x] `SavedName` and `ShownName` give the two forms of the player and of others, from every form the client and the addons write; what is not sure is `nil`, with why.
  - [x] `PlayerKey` and the other keys answer as in `v0.6.0`: compared with the released file over 96 states of the client.
  - [x] The manual has the rule, its limits, and an example that moves saved names, run by a test.
  - [x] It passed in the game: its line in `/aztest m2`, [2027-01-01](../checklists/v1.md#results-of-2027-01-01).
  - [x] It is in a released tag, with the owner's yes. *[`v0.7.0`](https://github.com/Finland6738/azeroth-lib/releases/tag/v0.7.0), 2027-01-01.*

### M6.R — Release `v1.0.0`
- Depends on: M6.7, M6.8, and [one last look in the game](../checklists/v1.md)
- Done when:
  - [x] Every module was checked in the game in the version to be released. *Proof: [9 of 9 and 51 of 51](../checklists/v1.md#results-of-2027-01-01), 2027-01-01, with `v0.7.1`; no module changes after it.*
  - [x] The version is released, with the owner's yes to the tag. *[`v1.0.0`](https://github.com/Finland6738/azeroth-lib/releases/tag/v1.0.0), 2027-01-01.*
  - [x] Every addon that embeds the library is asked to take it ([rule 7](adoption.md#rules)). *All five have it on their main branch, 2027-01-01.*
