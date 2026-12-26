# Changelog

## Unreleased

- AzerothLib-Bus-1.0: events inside one addon.
- AzerothLib-Bus-1.0: `EmitPaced` delivers an event in slices, `Emitting` says whether an event is being delivered; options `quietErrors` (nothing to the game's error handler), `onMeasure` (the time of each listener) and `events` (the known names).
- AzerothLib-Comm-1.0: long addon messages in the wire format of AceComm-3.0, one at a time for each destination, with limits on size, time and number of the messages arriving.
- AzerothLib-Comm-1.0 (`MINOR` 2): a message of one piece that is never answered also ends as `"stalled"`, so `done` runs for every message. The manual promises `Comm.Frame` and says how to put Comm below a send queue of your own.
- AzerothLib-Timers-1.0 (`MINOR` 2): a `GetTime` that raises or answers a secret value counts as no clock, and an `issecretvalue` that raises counts as no answer, instead of an error.
- AzerothLib-Safe-1.0: calls to functions of the client with a state (`"ok"`, `"secret"`, `"missing"`, `"error"`, `"blocked"`), and `Find`, `IsSecret`, `Value`, `Field`, `Copy` for secret values. Its names are fixed from `v0.2.0`; not run in the game yet.
- AzerothLib-Client-1.0: who the player is (`Name`, `Surname`, `Realm`, `Guild`, `IsPlayer`), keys of the player and of the guild that also work on a client without realms, with `Find` for the keys an addon has already saved, and what is restricted (`Restricted`), with `Listen` for every change. Its names and the form of its keys are fixed from `v0.2.0`; not run in the game yet.
- AzerothLib-Report-1.0: the last errors of an addon with their count (`Error`), a short log (`Log`), sections (`Add`) and a report in plain text that can be posted in public (`Text`, and `Clean` for one text): no path outside the addons' folder, no BattleTag, none of the names the addon gives. A name it was not given stays in a free text. Its names are fixed from `v0.2.0`; not run in the game yet.
- AzerothLib-Bus-1.0 (`MINOR` 2) and AzerothLib-Timers-1.0 (`MINOR` 2): a secret error text of a listener or a callback is kept as `<secret>`. It raised in their own handling, which then recorded that error instead.
- AzerothLib-Comm-1.0: a message that waits can be cancelled (`Cancel`, with the handle `Send` returns) or replaced by a newer one with the same `key`; results `"cancelled"` and `"replaced"`, with their counters.
- AzerothLib-Timers-1.0: calls after a delay (`After`, `Within`) and repeated (`Every`), and work kept until combat ends (`AfterCombat`), with keys and a handle that can always be cancelled.
- A test addon for the game (`Tests/ingame/AzerothLibTest`, built by `tools/build_test_addon.py`): the checks of one client, with a report to copy, run by one command (`/aztest all`), and, for a second player, the checks with two. With one client the messages go to the guild and are read back by the sender (`docs/checklists/M1.md`): that another client receives them is not proved that way. Never distributed; not run in the game yet.
- The test addon checks *Safe*, *Client* and *Report* too (`/aztest m2`), in a report of its own that holds no names; the lines to run in the game are in `docs/checklists/M2.md`. To run it on retail or Classic, `tools/build_test_addon.py --interface <number>` adds that client's interface to the built copy. Not run in the game yet.
- Manual: *Getting started* shows the modules working together; the names example of *Report* also hides a realm written with its spaces.
- Releases: a pushed tag `v*` makes a GitHub release with a zip of the modules and the licence; a tag with `-alpha`, `-beta` or `-rc` makes a pre-release. An addon that embeds the repository with the BigWigs packager gets the same files; `tools/release.py` checks it on every pull request.
- Documentation: the manual in `docs/wiki`, published to the GitHub wiki, and the roadmap with one file for each milestone.
