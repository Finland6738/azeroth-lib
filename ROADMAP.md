# Roadmap

This page is the short version and the rules every step follows. **The development steps of each milestone are in
[docs/roadmap/](docs/roadmap/README.md)**, one file per milestone.

## Where things stand (2026-12-27)

- **Built:** M0, the modules *Bus*, *Comm* and *Timers*, the test addon for the game, with their offline tests, and the first
  addon on the three modules (M1.6, at `v0.1.0`; not in a release of the addon yet). Of M2, the modules *Safe* (M2.2), *Client* (M2.3) and *Report* (M2.4).
- **Version `v0.1.0`** (2026-12-27): *Bus*, *Comm* and *Timers* complete; *Safe*, *Client* and *Report* included, with names fixed
  only from `v0.2.0`.
- **Checked in the game** on 2026-12-27 (M1.7 and M2.5, WoW Forever, one client and one character): every check of the modules
  passed. The results are in the checklists of [M1](docs/checklists/M1.md) and [M2](docs/checklists/M2.md). Not checked then: another
  client receiving the messages, group and raid, instances, encounters, PvP, chat lockdown, clients with realms, retail and Classic.
- **Built after it** (M2.6): what the released addons and Prestige will need of *Safe*, *Client* and *Report*, with a correction to `Client.Realm`,
  and one addition each to *Bus* and *Timers* ([ADR 0009](docs/adr/0009-what-the-addons-need-before-the-names-are-kept.md)).
- **Built** (M3.2): the module *Store*, three functions for saved data with a schema number
  ([ADR 0010](docs/adr/0010-saved-data-that-survives-the-versions-of-its-addon.md)). Its manual and
  its checks for the game are written (M3.3): one command goes on by itself over each `/reload`, and later modules add their part to it.
- **Built** (M4.1 and M4.2): the module *Jobs*, long work in slices with one limit for all the addons
  ([ADR 0011](docs/adr/0011-long-work-in-slices-with-one-limit-for-all-the-addons.md)). Its checks are in the same command.
- **Decided** (M4.3 and M4.4): no module *Outbox*, a page of the manual instead; *Comm* gives ChatThrottleLib a few pieces at a time, so an urgent message no longer
  waits for minutes ([ADR 0012](docs/adr/0012-no-outbox-and-few-pieces-at-a-time.md)). Its checks are in the same command.
- **Decided** (M4.5 to M4.7): no module *Codec*, a page of the manual instead, with code that refuses a damaged text and one made to do harm. The client and the libraries in common use have
  the parts, and one released addon needs it ([ADR 0013](docs/adr/0013-no-codec-and-a-page-on-texts-of-other-players.md)). Its checks are in the same command. **M4 is built.**
- **Decided** (M5.1): no module for languages, letters and hashes. Two pages of the manual, *Languages* and *Letters and accents*, with code to copy: the client and the libraries in
  common use do most of it. Hashes are not needed: one released addon uses them, and has them ([ADR 0014](docs/adr/0014-no-module-for-languages-letters-and-hashes.md)). Its checks are in the same command. **M5 is closed.**
- **Reviewed** (M6.1): the eight modules side by side. Some names of *Client*, *Report* and *Store* changed before they are promised, nothing an addon can notice in *Bus*, *Comm* and *Timers*; every page
  of the manual says in the same form what is promised ([side by side](docs/STRUCTURE.md#side-by-side)). The checks are in the same commands.
- **Built** (M6.2): a small addon that uses every module, [AzerothLib Example](docs/wiki/Example-Addon.md), in `Examples/`, with its tests and a
  page of the manual.
- **Everything planned before the gate is built.** The last small gaps are closed: `Client.Names`, and `onError` in *Comm* ([ADR 0009](docs/adr/0009-what-the-addons-need-before-the-names-are-kept.md#added-at-the-gate-m63)).
- **The owner's session in the game** (M6.3, 2026-12-27, WoW Forever, one client and one character): 51 checks passed, 0 failed; one dungeon entered; no error of the library. It showed one
  defect of *Client* at a loading screen, corrected, and the correction was seen in the game the same day. The modules above were checked in it.
- **Version `v0.5.0`** (2026-12-27): the milestones M2 to M5 in one release, all eight modules. The names and functions of every module are kept from it.
- **The addons have begun**: Threatwarden takes *Jobs* only, released with its `v1.2.0`; Accord has *Comm* and *Jobs* on its main branch, not released and not tried in the game yet; the ports of Finland Dragon Credit Points, Unspoken and Prestige started on 2026-12-31 ([adoption](docs/roadmap/adoption.md)). What stays unproved is
  [on that page](docs/checklists/M6.md#what-stays-not-proved).
- **Version `v0.6.0`** (2026-12-29), whose additions passed 8 of 9 checks in the game the same day, and the ninth, a group that goes on again, on 2027-01-01. M6.6: what Accord asked of *Jobs*, a limit for one addon and no work in the frames in which no job may run
  ([ADR 0015](docs/adr/0015-a-limit-for-one-addon-and-frames-without-work.md)). With M6.7, the same day: groups of jobs that an addon stops and lets go on, at no cost while they wait
  ([ADR 0016](docs/adr/0016-groups-of-jobs-that-stop-and-go-on.md)).
- **Version `v0.7.0`** (2027-01-01). M6.8: `SavedName` and `ShownName` of *Client*, the owner's one rule for the names of players
  ([ADR 0017](docs/adr/0017-one-rule-for-the-names-of-players.md)).
- **Version `v0.7.1`** (2027-01-01). A fix in *Comm*, found by Prestige: `Register` says when the client refused the prefix.
- **The last look in the game** (2027-01-01) passed with `v0.7.1`: 51 checks of all eight modules and 9 of *Jobs*, none failed ([results](docs/checklists/v1.md#results-of-2027-01-01)).
- **Version `v1.0.0`** (2027-01-01): the library is complete. Its modules are the files of `v0.7.1`.
- **One check in the game, at the end** (the owner's decision, 2026-12-27): what is built after `v0.1.0` is checked in one session, when the
  whole library is written ([M6.3](docs/roadmap/M6-stable.md)). There was no release before it.
- **WoW Forever only** (the owner's decision, 2026-12-27): the library is made for WoW Forever; other versions of the game are not planned for now, so no step waits for them.
- **The library first, the addons after** (the owner's decision, 2026-12-27): no other addon moves to the library before the library is
  complete and proved in the game. What that means, and the order after it, is in [adoption](docs/roadmap/adoption.md).
- **`v1.0.0` first, then the addons** (the owner's decision, 2027-01-01, in place of the one of 2026-12-31): the library is finished and released, then it goes into all the addons, then their code is looked at again where
  it is needed. [M6](docs/roadmap/M6-stable.md) says what it holds.
- **The kit of the owner's addons** has its own repository and [its own roadmap](https://github.com/Finland6738/azeroth-kit/blob/main/docs/roadmap/README.md); its `v1.0.0` came out on 2027-01-01.

## Milestones

| Milestone | Branch prefix | Content | Exit criterion | Release |
|---|---|---|---|---|
| **[M0 – Foundations](docs/roadmap/M0-foundations.md)** | `step/m0-…` | Repository, offline tests with the real ChatThrottleLib and AceComm-3.0, *Bus*, *Comm*, documentation | both modules pass their tests, the manual covers every function | — |
| **[M1 – First release](docs/roadmap/M1-first-release.md)** | `step/m1-…` | What *Bus* and *Comm* miss, *Timers*, a test addon, the package, the first addon that embeds the library, the check in the game with one client | two long messages of different priorities arrive whole in the game | `v0.1.0` |
| **[M2 – The client](docs/roadmap/M2-client.md)** | `step/m2-…` | *Safe*: calls that may be missing, raise or return secret values; *Client*: who the player is and what is restricted; *Report*: errors without personal data | an addon reads the client without an error on every client checked | in `v0.5.0` |
| **[M3 – Store](docs/roadmap/M3-store.md)** | `step/m3-…` | Saved variables with a schema number, migrations and defaults | data of a newer version is never damaged by an older one | in `v0.5.0` |
| **[M4 – Long work and messages](docs/roadmap/M4-jobs-and-messages.md)** | `step/m4-…` | *Jobs*: work cut into slices; messages that wait for the right moment (*Comm*, and a page of the manual); damaged messages (a page of the manual) | a job of one second never holds a frame longer than its limit; a damaged message is refused | in `v0.5.0` |
| **[M5 – Texts and languages](docs/roadmap/M5-texts.md)** | `step/m5-…` | Language chosen by the player and texts with accents (two pages of the manual), hashes (not needed) | a module in use, or a documented *not needed* | `v0.5.0`; no module was built |
| **[M6 – Stable](docs/roadmap/M6-stable.md)** | `step/m6-…` | Review of every public function, a complete example addon, **then the owner's addons**, distribution | every module checked in the game on WoW Forever, in the version to be released | `v1.0.0` |

The kit and the work in the owner's addons are in [docs/roadmap/](docs/roadmap/README.md#the-kit-and-the-owners-addons).

**Versions:** the milestone N is `v0.N.0`; fixes raise only the last number. M2 to M5 were checked together at the end and came out as one release,
`v0.5.0`; `v0.6.0` has the additions to *Jobs* that Accord needed before the end of M6 (`v1.0.0`), and `v0.7.0` the names of players for all the addons. What older documents promise "from `v0.2.0`", "from `v0.3.0`" or "from `v0.4.0`" is promised from `v0.5.0`. The tag of the repository and
the `MINOR` of a module are separate numbers ([Versions](docs/wiki/Versions-and-Compatibility.md)).

## Rules for every step

1. One step is one branch and one pull request, merged when the checks and the tests of what it changes pass on the computer of who
   works: no workflow runs the tests. The whole suite (`Tests/run_tests.py` with no word after it) is the owner's choice, each time: who works
   asks once and goes on without waiting (no answer means no), and the pull request says whether it ran.
2. A module enters only when it is useful to addons of different kinds, works alone, and keeps no data of the addon that
   uses it ([ADR 0001](docs/adr/0001-independent-modules-next-to-ace3.md)).
3. If a library in common use already does the job well, the result of the step is to say so, not to write another one.
4. Every public function has a test and a line in the manual. Every module has a test that loads a newer `MINOR` over a
   running older one.
5. What was released stays: a change that would break an addon needs a new name, not a new `MINOR`.
6. A change of code updates `CHANGELOG.md`, and `docs/wiki/` when a developer can see it.
7. What was not checked in the game is said, in the pull request and in the manual.
8. A pull request of documents only needs the documentation checks and not the tests.
9. Code that comes from an addon is moved only after its history was checked for other authors
   ([ADR 0003](docs/adr/0003-one-library-for-everybody-one-kit-for-the-owners-addons.md)).
10. A module is built as [How the modules are built](docs/STRUCTURE.md) says: which pattern, how a class and a shared service are made, how
    errors are told. An exception is written in its decision.
11. A released version goes into every addon of the owner that embeds the library, right after its tag
    ([how](docs/roadmap/adoption.md#rules)).
