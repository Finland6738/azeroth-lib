# Changelog

## Unreleased

## 1.0.0 — 2027-01-01

**The library is complete.** The eight modules are the same files as in `v0.7.1`, byte for byte: this version says that all of them passed their checks in the game.

**Coming from `v0.7.1`:** nothing to do. **Coming from `v0.5.0` or `v0.6.0`:** no name changed; `Register` of *Comm* can answer `false, "refused"`, and `IsPlayer` of *Client* says `true` for the player's own saved name.

Checked in the game on 2027-01-01 on WoW Forever, with one client and one character in a guild ([results](docs/checklists/v1.md#results-of-2027-01-01)). Not checked there: that another client receives the messages, group and raid, encounters, PvP,
chat lockdown, and a prefix that the client refuses. The whole test suite passed on this version: 814 tests.

- The roadmap says that `v1.0.0` comes before the addons' releases, and the last look in the game is on one page. No module changed.
- What `v0.6.0`, `v0.7.0` and `v0.7.1` brought was tried in the game on 2027-01-01, and every check passed ([results](docs/checklists/v1.md#results-of-2027-01-01)). No module changed.
- Tests: the one that counts the fixed words of the manual knows `"refused"`; it failed since `v0.7.1`, unseen because it was not run. No module changed.

## 0.7.1 — 2027-01-01

One fix in *Comm*: `Register` says when the client refused the prefix. The other seven modules are the same files as in `v0.7.0`.

**What is new here was not tried in the game yet**, only with the offline tests of what changed; the whole test suite did not run on this version.
**Coming from `v0.7.0`:** no name changed. Look at one thing: `Register` can answer `false, "refused"`, where it said `true` before although no message could arrive.

- AzerothLib-Comm-1.0 (`MINOR` 4, 3 in `v0.7.0`), **not tried in the game yet**: `Register` reads what the client answers to the prefix.
  - Fixed: when the client refused it, for example because too many prefixes were registered, `Register` returned `true` and no message ever arrived.
  - New: it now returns `false`, `"refused"` and the answer of the client (`2`, `3` or `false`), and keeps nothing, so a later call asks again. `Send` raises for such a prefix, as for every prefix that is not registered.
  - Every other answer, also "already registered", is taken as before.
- The documents that list addons name only the public ones. No module changed.
- Rules of the work: every release of the library goes into the owner's addons that embed it. No module changed.

## 0.7.0 — 2027-01-01

One rule for the names of players, in *Client*: `Anna-Bell-Forever` in an addon's files, `Anna Bell` on the screen. The other seven modules are the same files as in `v0.6.0`.

**What is new here was not tried in the game yet**, only with the offline tests of what changed; the whole test suite did not run on this version. Take `v0.6.0` if you need none of it.
**Coming from `v0.6.0`:** no name changed, every key is the same, and there is nothing to do. Look at one thing: `IsPlayer` says `true` for the player's own saved name, and not `nil`.

- Rules of the work: the whole test suite runs only when the owner says yes, asked each time. No module changed.
- The page on adoption says that Accord uses *Comm* and *Jobs* on its main branch. No module changed.
- What `v0.6.0` added to *Jobs* was tried in the game on 2026-12-29: 8 of 9 checks passed ([results](docs/checklists/M6-jobs.md#results-of-2026-12-29)). That a paused group goes on again is not shown yet.
- `/aztest limit`: a fight that begins before it is asked for no longer spoils a check. What it touched runs again.
- The roadmap says when `v1.0.0` comes: after the releases of two addons that have the library in them. No module changed.
- The page on adoption says that three more addons have started to move to the library. No module changed.
- The page on adoption says that Unspoken uses *Jobs* and *Store* on its main branch, and what it had to keep on its side. No module changed.
- AzerothLib-Client-1.0 (`MINOR` 3, 2 in `v0.6.0`), **not tried in the game yet**: one rule for the names of players ([ADR 0017](docs/adr/0017-one-rule-for-the-names-of-players.md)). No name changed, and every key is the same as before.
  - New: `Client.SavedName`, the name for an addon's files, `Anna-Bell-Forever`, and `Client.ShownName`, the name for the screen, `Anna Bell`. Without arguments they give the player; with them another player, from any form the client and the addons write.
    What is not sure is `nil`, with why: `"wait"`, `"name only"`, or the new word `"unclear"`.
  - `PlayerKey` stays as it is, and is now called the older form.
  - Changed: `IsPlayer` answers `true` for the player's own name as it is saved, `Anna-Bell-Forever`, `Anna Bell-Forever` or `Anna Bell-`. It was `nil`.
  - The manual says how an addon moves the names it has saved, with an example.
- The example addon saves a new character as `Anna-Bell-Forever`, and goes on with a diary saved under the older key.
- `/aztest m2` checks the two new functions: 23 module lines instead of 22.

## 0.6.0 — 2026-12-29

Three additions to *Jobs*, asked for by an addon that is about to use it: a limit for one addon, no work in the frames in which no job may run, and groups of jobs that an addon stops and lets go on. The other
seven modules are the same files as in `v0.5.0`.

**What is new here was not tried in the game yet**, only with the offline tests. Take `v0.5.0` if you need none of it. **Coming from `v0.5.0`:** no name changed, and there is nothing to do.
*Jobs* holds about 10 KB more memory.

- The documents say that the library is made for WoW Forever only: other versions of the game are not planned for now. No module changed.
- The page of *Client* says what the game showed at a loading screen.
- The page on adoption says that Threatwarden is the first addon, in which release it uses the library, which module it takes, what it measured with it, and what that taught about the library.
- The page on adoption says that Accord takes *Comm* and later *Jobs*, and what it asks of the library.
- AzerothLib-Jobs-1.0 (`MINOR` 2, 1 in `v0.5.0`), **not tried in the game yet** ([ADR 0015](docs/adr/0015-a-limit-for-one-addon-and-frames-without-work.md)). No name and no function of `v0.5.0` changed, and an addon that does nothing keeps the same limits.
  - New: the option `maxMs` of `New` and `jobs:SetMaxMs(ms)`, the ms of each frame that one addon takes at most. It only lowers the common limit, can be changed while playing, and belongs to the name of the addon.
    `DebugLines` says it in its first line when there is one.
  - Better: in the frames in which no waiting job may run, such as those of a fight, the module no longer looks at the jobs. With 200 jobs waiting a frame of a fight costs about 100 instructions of Lua and not 5,000, measured outside the game.
  - Changed: `hold` is asked again for all the held jobs of an object together, so for some of them sooner than half a second. When it lets go they run in their order.
  - The module holds about 6 KB more.
- The test addon has `/aztest limit`, for these two: one command and one fight ([the page](docs/checklists/M6-jobs.md)).
- Tests: the modules of today are also loaded before, after and over the files of `v0.5.0`.
- AzerothLib-Jobs-1.0, groups, **not tried in the game yet** ([ADR 0016](docs/adr/0016-groups-of-jobs-that-stop-and-go-on.md)). An addon that uses no group works as before.
  - New: the option `group` of `Run` and `jobs:SetPaused(group, paused)`: an addon stops the jobs of a group and lets them go on, from an event. While they are stopped they cost no frame anything, and when they go on they are
    back in their place: priority, then age. With 200 jobs that may not work and a short one in each frame, a frame costs 734 instructions of Lua and not 17,231 as with `hold`, measured outside the game.
  - Fixed: a `hold` that cancels all the jobs of its addon and takes the whole frame left the frame of the module shown for ever.
  - The module holds about 4 KB more.
- `/aztest limit` looks at the groups too, in the same command and the same fight.

## 0.5.0 — 2026-12-27

*Store* and *Jobs* are new, and all eight modules are complete: **the names and functions of every module are kept from this version on**. It holds the milestones M2 to M5, which the documents
planned as `v0.2.0`, `v0.3.0` and `v0.4.0`: those versions were never released.

**Coming from `v0.1.0`:** no name of *Bus*, *Comm* and *Timers* changed; *Comm* sends its messages in a new order. Some names of *Client* and *Report*, which were outside the promise, are other ones now
([the list](docs/wiki/Versions-and-Compatibility.md#what-is-promised)).

Not proved in the game yet: that another client receives the messages, group and raid, encounters, PvP, chat lockdown, clients with realms, retail and Classic.

The modules as described below were checked in the game on 2026-12-27 on WoW Forever, with one client and one character ([results](docs/checklists/M6.md#results-of-2026-12-27)), with 42 minutes of play and one
correction seen in a second play. The code of the pages *Send queue* and *Languages* was not run there as it is.

One defect of *Client*, found by the session in the game (2026-12-27) and corrected. The correction was seen in the game the same day.

- AzerothLib-Client-1.0: **fixed**, at a loading screen the client says for an instant that there is no guild, and `Guild`, `GuildKey` and `Listen` said `"none"` to a player who is in one. They say `"wait"` now,
  and a listener that knows the guild is told nothing. A player who had a guild and really leaves it is told `"none"` about two seconds later ([ADR 0007](docs/adr/0007-who-the-player-is-and-what-is-restricted.md), point 13).
- The test addon checks this by itself after a loading screen while the player plays, and records when the world is left. `tools/read_game_report.py` says whether that was done, and how long the example addon was on.
- The test addon also measures the frames while the player plays, and what of them the two addons take, by the client's profiler; `tools/read_game_report.py` says it in plain words.

The last small gaps, found while the example addon was written ([ADR 0009](docs/adr/0009-what-the-addons-need-before-the-names-are-kept.md#added-at-the-gate-m63)).

- AzerothLib-Client-1.0 (`MINOR` 2): `Names` gives every name of the player, the realm and the guild in one new list, also what the other functions still call `"wait"`. `names = Client.Names` is
  enough for a report, where each addon copied about twenty lines; those of the manual left a surname in a report while the realm could not be read.
- AzerothLib-Comm-1.0 (`MINOR` 3): the option `onError` of `Register` gets the errors of the callback, and of the `done` of the messages of that prefix. They still go to the game's error handler each
  time; without the option nothing changes.
- One page for the only session in the game before the release, [M6](docs/checklists/M6.md), and one command of the test addon that leads through it, `/aztest go`: all the checks, a `/reload` in the middle of a
  message, the example addon, and what it reports while the owner plays. `tools/read_game_report.py` reads the result from the saved file. The checks of *Comm* look at `onError` too.
- The manual says what a listener of *Client* may not hear about a surname that comes late, and that `Fill` of *Store* does not look under keys such as dates.

A complete example addon, in `Examples/AzerothLibExample` (M6.2).

- A diary of the character, day by day, that uses all eight modules and tells the guild its version; `/azexample`. It is not part of the package.
  `tools/build_test_addon.py` builds it next to the test addon, and `Tests/test_example.lua` keeps it working.
- The manual has a new page that walks through it, *Example addon*. Corrected while writing it: *Installation* lists *Store* and *Jobs* among the files to load;
  *Report* says how to show a report in a box; *Client* says that a listener may not hear that the chat opened.
  *Comm* says that `maxBytes` does not stop a message of one piece; the addon of *Getting started* checks what `Comm:Register` returns and the length it keeps.

The modules side by side ([How the modules are built](docs/STRUCTURE.md#side-by-side)).

- **Names changed before they are promised**, only in modules that were outside the promise of `v0.1.0`: `Client.Find` is `Client.SavedKey`; `report:Errors()`, the two numbers, is `report:Count()`; the list of the errors
  is `report:Errors()`, and its entries have `message`; the options `errors`, `lines` and `limit` of *Report* are `maxErrors`, `maxLines` and `maxBytes`; the entries of `store.problems` have `message`.
- AzerothLib-Jobs-1.0: `New` raises when the name of the addon is no text or is empty, and when its options are no table. Two addons without a name shared one part of the frames.
- *Bus*, *Comm*, *Timers* and *Jobs*: **fixed**, a value that `canaccessvalue` or `canaccesstable` refuses counts as secret too, as in the other modules.
- *Bus*, *Timers* and *Jobs*: **fixed**, an error whose text cannot be made is kept as `<an error without a text>` in all three; without a game's error handler that can be had, one error no longer counts
  as several, and *Store* keeps the reason of a step that failed. `DebugLines` ends a long message before the word or the link that was cut, so that a report made of them shows no half name. What `errors` keeps is as before.
- *Report*: **fixed**, with more than 5,000 names the others were shown. The limit is 20,000, and a longer list withholds the report, which says why.
- *Timers*: **fixed**, a `GetTime` that answers something else than a number counts as no clock. *Comm*: **fixed**, a check for secrets that raises no longer ends in an error of Lua for a message that arrives, and
  a game's error handler that raises is called once for each error, not again for its own.
- *Client*: **fixed**, an addon whose listener raised fifty different errors took the errors of every other addon's listeners away from the game's handler. The limit is of each listener now.
- The manual of each module says in the same form what is promised: functions, options, fields that may be read, words, and what is not.
- Tests: three addons that use every module at once, with the files of `v0.1.0` and newer copies loaded before, after and in the middle, in both orders; the same values given to every copy of the check for secrets;
  the promises of the manual compared with the code.

Languages, letters and hashes ([ADR 0014](docs/adr/0014-no-module-for-languages-letters-and-hashes.md)).

- There is no module for them. The new page of the manual *Languages* says when AceLocale-3.0 or LibLocaleOverride is enough, and has the code for many languages chosen by the player with only two kept in memory, plurals and numbers included. The new page
  *Letters and accents* has a search without accents, capitals, and a cut that leaves no half letter, with the client's `C_Intl`. Hashes are not needed: the decision says what they protect from.
- The test addon asks the client about them with `/aztest session`, with no `/reload` more and nothing sent. The lines are in `docs/checklists/M5.md`.
- Tests: they run in three processes at once, in less than half the time; `python -X utf8 Tests/run_tests.py test_comm` runs one file, and `-j 1` uses one process.
- Tests: `C_Intl` for the mock client, and the code of both pages as it is written there, in Latin, Greek, Cyrillic, Chinese and Korean.

Texts of other players ([ADR 0013](docs/adr/0013-no-codec-and-a-page-on-texts-of-other-players.md)).

- There is no module *Codec*: the client and the libraries in common use have the parts, and one released addon needs it. The new page of the manual *Texts from other players* has the code to copy: a sum that finds a
  damaged text, limits looked at before the client makes a table, a budget for each sender; and what AceSerializer, LibSerialize and LibDeflate do with a damaged text, measured.
- The test addon runs that code on the client's `C_EncodingUtil` with `/aztest session`, with no `/reload` more and nothing sent, and writes down what the client does with a wrong text.
- Tests: `C_EncodingUtil` for the mock client, with the real zlib; a short text with every byte changed to every other, lost, doubled and swapped; texts made to do harm; Accord's texts next to the new ones.

Messages that wait ([ADR 0012](docs/adr/0012-no-outbox-and-few-pieces-at-a-time.md)).

- There is no module *Outbox*: one released addon needs such a queue, and the page of the manual *A send queue* gives the rules and a queue to copy, run by the tests.
- AzerothLib-Comm-1.0 (`MINOR` 3): **fixed**, a message behind 30 KB or more of another priority, also an `"ALERT"` one, could wait for minutes and end as `"stalled"`, and still leave later. ChatThrottleLib now gets at most four pieces of a prefix at a time, and four of its whispers outside instances, the most urgent first, and who has waited long gets one piece in four. A message that has not begun is never `"stalled"`, and one that stopped for two minutes always is; after `"stalled"` the rest of the message does not leave, and nothing mixes with the next one. A message of a low priority waits longer than before behind an urgent one. Names, arguments, results and pieces are those of `v0.1.0`.
- AzerothLib-Comm-1.0 (`MINOR` 3): **fixed**, a `done` that sends again at once after each refusal ended in an error of Lua, or stopped the game.
- The test addon checks the order of *Comm* with `/aztest session`, with no `/reload` more and 28 short addon messages. The lines are in `docs/checklists/M4.md`.
- Tests: random traffic with refusals, cancellations and a change of copy in the middle; *Comm* of today loaded over that of `v0.1.0` while messages leave; Accord's messages with the queue of the manual, read by AceComm-3.0 and by `v0.1.0`.

Long work that does not freeze the game ([ADR 0011](docs/adr/0011-long-work-in-slices-with-one-limit-for-all-the-addons.md)).

- AzerothLib-Jobs-1.0: `Run` does long work in slices, a little in each frame. All the addons that use it share one limit, 4 ms out of combat and 1 ms in combat for what asks for it, and the one that has used the least time goes first. With priorities, a key that replaces the job that waits, a condition that holds jobs, waiting some seconds inside a job, and cancelling at every moment. Its names are fixed from `v0.5.0`.
- The manual of *Jobs*: what may change while a job waits, why `yield` cannot be inside a `pcall`, what happens at a logout.
- The test addon checks *Jobs* with `/aztest session`, in the same starts as *Store*: the longest frame of the same work with and without the module, two addons that share a frame, the frames of a loading screen. The lines are in `docs/checklists/M4.md`.
- Tests: the module with a clock that the tests move, and the long work of Accord, Threatwarden and Unspoken done with it.

Saved data that survives the versions of its addon ([ADR 0010](docs/adr/0010-saved-data-that-survives-the-versions-of-its-addon.md)).

- AzerothLib-Store-1.0: `Open` brings a saved variable with a schema number to today's shape, whole or not at all, and leaves data that is newer, damaged or that fails to migrate as it was; `Fill` puts in the defaults; `SetAside` keeps what is taken away. It works with parts that have a number of their own, and gives AceDB-3.0 a table it can write in. Its names are fixed from `v0.5.0`.
- The manual of *Store*: when to open, what to tell the player for each reason, steps, resets, parts, AceDB-3.0. The way to write the number again after AceDB's `ResetDB` was wrong in the ADR, and is corrected.
- The test addon checks *Store* with `/aztest session`: one command, then it goes on by itself after each `/reload` and says what to do next. Later modules add their checks to the same starts. `/aztest hands`, optional, is for a file that cannot be read and a client closed by force. The lines are in `docs/checklists/M3.md`.
- Tests: the module with the real AceDB-3.0, and with the shapes of the saved variables of Accord, Threatwarden and Unspoken.

What the released addons and Prestige will need, before the names of *Safe*, *Client* and *Report* are kept ([ADR 0009](docs/adr/0009-what-the-addons-need-before-the-names-are-kept.md)). No name was changed or taken away.

- AzerothLib-Client-1.0 (`MINOR` 2): **fixed**, the second result of `Realm` (and of what uses it) was the realm as `GetRealmName` writes it while `GetNormalizedRealmName` was late, before the login or during a loading screen; an addon that builds its saved keys from it would have missed its data. Before the login it is now `"wait"`; later, the spelling the client gave before is remembered.
- AzerothLib-Client-1.0 (`MINOR` 2): `Identity` gives name, surname and realm in one answer; `PlayerKey` has a second result, `"name only"`, for a key without realm and surname; `Listen(fn, true)` tells the present state at once. No timer runs without a listener.
- AzerothLib-Report-1.0 (`MINOR` 2): `List` gives the errors kept, without paths and names; the option `keep` names the words that are no name in the place of a realm, such as `Forever`; a report withheld for its names says why; the word joined by a hyphen before a name, such as another player's before a realm, is hidden with it. Ids such as `quest#55012` stay hidden, as they cannot be told from a BattleTag.
- AzerothLib-Safe-1.0 (`MINOR` 2): `Copy` takes the number of entries to read, and its third result says why something is missing (`"secret"`, `"error"`, `"limit"`).
- AzerothLib-Bus-1.0 (`MINOR` 3): an unknown event has `kind = "unknown"` in `bus.errors`.
- AzerothLib-Timers-1.0 (`MINOR` 3): the option `maxFailures` stops a repetition that raises that many times in a row; without it nothing changes.
- Tests: what Accord, Threatwarden and Unspoken do today, done with the modules and compared; the modules of today loaded over those of `v0.1.0` while they are in use.
- The test addon checks what is new with `/aztest m2`; the lines to run before `v0.2.0` are in `docs/checklists/M2.md`.

## 0.1.0 — 2026-12-27

The first release, after the pre-release `v0.1.0-beta.1`.

*Bus*, *Comm* and *Timers* are the complete modules of this version: their names and functions are kept from now on. *Safe*, *Client* and *Report* are included too, but their names are fixed only from `v0.2.0`.

Checked in the game only on WoW Forever, with one client. Not proved in the game yet: that another client receives the messages, group and raid, instances, encounters, PvP, chat lockdown, clients with realms, retail and Classic.

- AzerothLib-Bus-1.0: events inside one addon.
- AzerothLib-Bus-1.0: `EmitPaced` delivers an event in slices, `Emitting` says whether an event is being delivered; options `quietErrors` (nothing to the game's error handler), `onMeasure` (the time of each listener) and `events` (the known names).
- AzerothLib-Comm-1.0: long addon messages in the wire format of AceComm-3.0, one at a time for each destination, with limits on size, time and number of the messages arriving.
- AzerothLib-Comm-1.0 (`MINOR` 2): a message of one piece that is never answered also ends as `"stalled"`, so `done` runs for every message. The manual promises `Comm.Frame` and says how to put Comm below a send queue of your own.
- AzerothLib-Timers-1.0 (`MINOR` 2): a `GetTime` that raises or answers a secret value counts as no clock, and an `issecretvalue` that raises counts as no answer, instead of an error.
- AzerothLib-Safe-1.0: calls to functions of the client with a state (`"ok"`, `"secret"`, `"missing"`, `"error"`, `"blocked"`), and `Find`, `IsSecret`, `Value`, `Field`, `Copy` for secret values. Its names are fixed from `v0.2.0`; checked on WoW Forever with one client.
- AzerothLib-Client-1.0: who the player is (`Name`, `Surname`, `Realm`, `Guild`, `IsPlayer`), keys of the player and of the guild that also work on a client without realms, with `Find` for the keys an addon has already saved, and what is restricted (`Restricted`), with `Listen` for every change. Its names and the form of its keys are fixed from `v0.2.0`; checked on WoW Forever with one client.
- AzerothLib-Report-1.0: the last errors of an addon with their count (`Error`), a short log (`Log`), sections (`Add`) and a report in plain text that can be posted in public (`Text`, and `Clean` for one text): no path outside the addons' folder, no BattleTag, none of the names the addon gives. A name it was not given stays in a free text. Its names are fixed from `v0.2.0`; checked on WoW Forever with one client.
- AzerothLib-Bus-1.0 (`MINOR` 2) and AzerothLib-Timers-1.0 (`MINOR` 2): a secret error text of a listener or a callback is kept as `<secret>`. It raised in their own handling, which then recorded that error instead.
- AzerothLib-Comm-1.0: a message that waits can be cancelled (`Cancel`, with the handle `Send` returns) or replaced by a newer one with the same `key`; results `"cancelled"` and `"replaced"`, with their counters.
- AzerothLib-Timers-1.0: calls after a delay (`After`, `Within`) and repeated (`Every`), and work kept until combat ends (`AfterCombat`), with keys and a handle that can always be cancelled.
- A test addon for the game (`Tests/ingame/AzerothLibTest`, built by `tools/build_test_addon.py`): the checks of one client, run by one command (`/aztest all`), with a report that is saved at the next `/reload` or logout and can be copied from a window, and with its own errors said in the chat and saved, and, for a second player, the checks with two. With one client the messages go to the guild and are read back by the sender (`docs/checklists/M1.md`): that another client receives them is not proved that way. Never distributed.
- The test addon checks *Safe*, *Client* and *Report* too (`/aztest m2`), in a report of its own that holds no names; the lines to run in the game are in `docs/checklists/M2.md`. To run it on retail or Classic, `tools/build_test_addon.py --interface <number>` adds that client's interface to the built copy.
- Checked in the game on 2026-12-27, WoW Forever 1.60.1, build 71619, with one client and one character: every check of the modules passed. What the client really does is in the checklists, the ADRs and the manual; the page of *Comm* has a new part, *How fast*, with a limit seen only in a local test.
- Manual: *Getting started* shows the modules working together; the names example of *Report* also hides a realm written with its spaces.
- Releases: a pushed tag `v*` makes a GitHub release with a zip of the modules and the licence; a tag with `-alpha`, `-beta` or `-rc` makes a pre-release. An addon that embeds the repository with the BigWigs packager gets the same files; `tools/release.py` checks what they hold.
- Documentation: the manual in `docs/wiki`, published to the GitHub wiki, and the roadmap with one file for each milestone.
