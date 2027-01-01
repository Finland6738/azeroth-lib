# Project decisions (ADRs)

The decisions that shape AzerothLib, one per file: **context**, **decision**, **consequences**. A decision that changes is not
rewritten: a new one replaces it, and the old one says so.

| No. | Decision | Status |
|---|---|---|
| [0001](0001-independent-modules-next-to-ace3.md) | Independent modules next to Ace3, in the wire format of AceComm-3.0 | accepted (point 3 amended by 0004) |
| [0002](0002-github-wiki-generated-from-docs-wiki.md) | The GitHub wiki is generated from `docs/wiki` | accepted |
| [0003](0003-one-library-for-everybody-one-kit-for-the-owners-addons.md) | One library for everybody, one kit for the owner's addons | accepted (the kit's `v1.0.0` came out on 2027-01-01) |
| [0004](0004-small-modules-for-the-behaviour-of-the-client.md) | Small modules for the behaviour of the client (amends point 3 of 0001) | accepted (first module: 0005) |
| [0005](0005-timers-with-a-handle-of-the-library.md) | Timers with a handle of the library | accepted (checked on WoW Forever with one client; `maxFailures` added by 0009) |
| [0006](0006-safe-calls-with-a-state.md) | Safe calls with a state | accepted (checked on WoW Forever with one client; point 10 amended by 0009) |
| [0007](0007-who-the-player-is-and-what-is-restricted.md) | Who the player is and what is restricted | accepted (checked on WoW Forever with one client; points 1, 4, 8, 9, 10 and 12 amended by 0009, a name by the review M6.1, points 3 and 5 by 0017) |
| [0008](0008-a-report-that-can-be-posted-in-public.md) | A report that can be posted in public | accepted (checked on WoW Forever with one client; "Names" and "The functions" amended by 0009, names by the review M6.1) |
| [0009](0009-what-the-addons-need-before-the-names-are-kept.md) | What the addons need, before the names are kept (amends parts of 0006, 0007 and 0008, adds to 0005) | accepted (checked on WoW Forever with one client; two names amended by the review M6.1) |
| [0010](0010-saved-data-that-survives-the-versions-of-its-addon.md) | Saved data that survives the versions of its addon | accepted (*Store*; checked on WoW Forever with one client; a field amended by the review M6.1) |
| [0011](0011-long-work-in-slices-with-one-limit-for-all-the-addons.md) | Long work in slices, with one limit for all the addons | accepted (*Jobs*; checked on WoW Forever with one client; `New` amended by the review M6.1; added to by 0015 and 0016) |
| [0012](0012-no-outbox-and-few-pieces-at-a-time.md) | No *Outbox*: a page of the manual, and *Comm* gives ChatThrottleLib a few pieces at a time | accepted (checked on WoW Forever with one client) |
| [0013](0013-no-codec-and-a-page-on-texts-of-other-players.md) | No *Codec*: a page of the manual on the texts of other players | accepted (tried on WoW Forever; a reason to ask again about the look at the lengths) |
| [0014](0014-no-module-for-languages-letters-and-hashes.md) | No module for languages, letters and hashes: two pages of the manual | accepted (tried on WoW Forever) |
| [0015](0015-a-limit-for-one-addon-and-frames-without-work.md) | *Jobs*: a limit for one addon, and no work in the frames in which nothing may run (adds to 0011) | accepted (checked on WoW Forever with one client; added to by 0016) |
| [0016](0016-groups-of-jobs-that-stop-and-go-on.md) | *Jobs*: groups that an addon stops and lets go on (adds to 0011 and 0015) | accepted (tried in the game in part) |
| [0017](0017-one-rule-for-the-names-of-players.md) | One rule for the names of players: `Name Surname` on the screen, `Name-Surname-Forever` in the files (amends 0007) | accepted (not tried in the game yet) |

The review M6.1 compared the names and answers of all the modules. What it changed and what it left, with the reasons, is in [How the modules are built](../STRUCTURE.md#side-by-side).
