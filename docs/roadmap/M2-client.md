# M2 — The client

**Goal:** ask the client something without an error (*Safe*), know who the player is and what is restricted now (*Client*), and give
the author of an addon an error report that can be posted in public (*Report*).

**Exit criterion:** an addon using the three reads the client with no Lua error on every client checked, and always learns why
an answer is missing; its error report names no account, path, character or realm.

*State (2026-12-27): started. Safe (M2.1, M2.2), Client (M2.3) and Report (M2.4) are built as [ADR 0006](../adr/0006-safe-calls-with-a-state.md),
[ADR 0007](../adr/0007-who-the-player-is-and-what-is-restricted.md) and [ADR 0008](../adr/0008-a-report-that-can-be-posted-in-public.md) say,
with offline tests; they are part of `v0.1.0`, with names not yet fixed. Their checks in the game (M2.5) passed on WoW Forever with
one client. What the addons will need (M2.6) is built as [ADR 0009](../adr/0009-what-the-addons-need-before-the-names-are-kept.md) says, with offline
tests. What M2.6 changed was checked in the game at the end, with everything else, on 2026-12-27 ([M6.3](M6-stable.md)); no client with realms was checked.*

**Why:** the clients of the game do not have the same functions, and the newest ones return *secret values* that raise an
error when compared. All six addons compared wrap this again, and the same fact about the client was fixed in one and
not in another.

### M2.1 — Safe: specification
- Branch: `step/m2-1-safe-spec`
- Scope: find a function by its path (`"C_ChatInfo.SendAddonMessage"`), call it and get a state before the values (done, missing,
  raised, secret), ask if a value is secret, read a value or nothing, copy the readable part of a table, notice a protected call
  that was refused without an error. One form without new tables, for code that runs often. The wrappers of today disagree, so
  the ADR settles:
  - the names of the states;
  - whether the question "is it readable" gives back the value or yes and no;
  - what is assumed when the check for secrets itself fails.
- Done when:
  - [x] An ADR says what the module promises and what it leaves to the addon
    ([ADR 0006](../adr/0006-safe-calls-with-a-state.md)). **No list of client functions** goes in.

### M2.2 — Safe: the module
- Branch: `step/m2-2-safe`
- Depends on: M2.1
- Scope: the seven functions of [ADR 0006](../adr/0006-safe-calls-with-a-state.md): `Find`, `Call`, `Get`, `IsSecret`, `Value`,
  `Field`, `Copy`.
- Done when:
  - [x] The tests listed in the ADR are written and pass, and the manual has the page of *Safe*
    (`Tests/test_safe.lua`, one section for each of the groups 1 to 11; [Safe](../wiki/Safe.md)).
  - [x] Tests cover a missing function, a missing table on the path, an error, a secret among several results, `nil` in the middle
    and at the end of the results (groups 1 to 4).
  - [x] No function of the module raises, whatever it is given (a test gives each function odd values of every type, with each
    check for secrets present, missing, raising and answering nonsense).

### M2.3 — Client: specification and module
- Branch: `step/m2-3-client`
- Scope: `AzerothLib-Client-1.0`, two parts only:
  - **who:** name, surname, realm, a key of the player and of the guild that works when the client gives no realm, comparing a
    sender with the player;
  - **what is restricted:** combat, chat lockdown, the restrictions the client reports, and an event when they change.
- Done when:
  - [x] An ADR lists each fact about the client with its source, and says what happens when the client does not answer
    ([ADR 0007](../adr/0007-who-the-player-is-and-what-is-restricted.md): the table of facts, and points 1, 4 and 7).
  - [x] Tests run on a mock client with and without a realm, with and without a surname (`Tests/test_client.lua`).
  - [x] An addon can go on using the keys it has already saved (`Find`, `SavedKey` since M6.1, point 6 of the ADR; a test with the keys the addons save today;
    [the manual](../wiki/Client.md#if-your-addon-already-has-keys)).

### M2.4 — Report: specification and module
- Branch: `step/m2-4-report`
- Scope: `AzerothLib-Report-1.0`: the last errors with their count, removal of paths, account names and the names the addon gives, a
  short log, and a report made of sections the addon adds. It shows no window: the text goes to the addon.
- Done when:
  - [x] Tests try every form of path the client writes, `WTF\Account\<name>` included, and none leaves a name (`Tests/test_report.lua`:
    the forms of [ADR 0008](../adr/0008-a-report-that-can-be-posted-in-public.md#paths) with invented names; which of them the client really
    writes is for M2.5).
  - [x] An error whose text is secret is counted, and its text is neither read nor kept (a test on a fake client; in the game, M2.5).
  - [x] The module does not replace the game's error handler (point "Errors" of the ADR; a test).
  - [x] A secret error text of a listener or a callback no longer raises in *Bus* and *Timers* (a test that failed before, in each).

### M2.5 — Manual and check in the game
- Branch: `step/m2-5-manual`
- Depends on: M2.2 to M2.4
- State: run on WoW Forever on 2026-12-27 with one client and one character: `/aztest all` of the
  [test addon](../../Tests/ingame/AzerothLibTest/README.md) after a login, then `/aztest m2` after a `/reload`, in one session
  with M1 ([the checklist of M2](../checklists/M2.md), with the results).
- Checked with this: the three modules on Forever, after a login and after a `/reload`, out of combat, in a fight and after it,
  and what *Client* says of the player's own message.
- Not checked, and why: a client with realms (the owner's computer has Forever only), what *Client* says of **another**
  player's message (no second player), and a boss or a battleground (a dungeon was entered later, in [M6.3](M6-stable.md)). None of this holds
  `v0.2.0` back; the facts about realms stay *not yet* in the ADRs.
- Done when:
  - [x] The checks, added to the test addon, ran on Forever, after a login and after a `/reload`.
  - A client with realms: not needed, as the library is made for WoW Forever only (the owner's decision, 2026-12-27).
  - [x] The facts marked *not yet* in [ADR 0006](../adr/0006-safe-calls-with-a-state.md) were tried on a client that gives
    secret values, `pcall` and `select` first. Not tried, because the test addon cannot make them: a table marked to give secrets,
    and an event of a refused call that names another addon.
  - [x] The list "To check in the game" of [ADR 0007](../adr/0007-who-the-player-is-and-what-is-restricted.md) was tried without realms, as far
    as one client can, and its table of facts corrected; what needs realms or a second player stays *not yet*. No group, instance,
    boss or battleground happened in the session: those parts of questions 4 and 5 stay open, as question 6.
  - [x] The same for the list of [ADR 0008](../adr/0008-a-report-that-can-be-posted-in-public.md#to-check-in-the-game-m25).
    Not tried: the error of a saved variables file that cannot be read.

### M2.6 — What the addons will need
- Branch: `step/m2-6-needs`
- Depends on: M2.5
- Scope: the names of the three modules are kept from `v0.2.0`, and no addon will have used them by then. So their code is held against
  the code they will replace, by reading only: first Accord, Threatwarden and Unspoken, which are released and in use, then the eleven
  requests in Prestige's own plan. No addon is changed.
- Done when:
  - [x] Each need is met, met in another way, or refused with a reason
    ([ADR 0009](../adr/0009-what-the-addons-need-before-the-names-are-kept.md#each-need-and-what-became-of-it)).
  - [x] For each of the three addons, its real calls written with the modules run in a test here, or the difference is written
    (`Tests/test_adoption.lua`; [the differences](../adr/0009-what-the-addons-need-before-the-names-are-kept.md#what-would-still-differ-for-the-released-addons)).
  - [x] A copy of `v0.1.0` in use goes on when the new one is loaded over it (`Tests/test_upgrade.lua`, with the files of the tag).
  - [x] The changed parts are in the checks for the game ([two lines](../checklists/M2.md#before-v020-what-m26-changed), passed on 2026-12-27 with [M6](../checklists/M6.md#results-of-2026-12-27)).

### M2.R — Release
Done with the other milestones, after the check of [M6.3](M6-stable.md): [`v0.5.0`](https://github.com/Finland6738/azeroth-lib/releases/tag/v0.5.0).
