# Versions and Compatibility

## What is verified

| Where | State |
|---|---|
| Offline tests: Lua 5.1 on a simulated client, with ChatThrottleLib, AceComm-3.0 and AceDB-3.0 of Ace3 r1403 | passing |
| World of Warcraft: Forever 1.60.1, build 71619, enUS, on 2026-12-27: one client, one character in a guild | the checks of every module of `v0.1.0` passed |
| On WoW Forever: the modules of `v0.5.0`, all of them, on 2026-12-27: one client, one character, one party dungeon | the checks passed (51 of 51); one defect of *Client* at a loading screen found, corrected, and seen correct in the game the same day |
| On WoW Forever: what *Jobs* gained in `v0.6.0`, on 2026-12-29: one client, one character, one fight | the limit of one addon, the frames without work and the stop of a group passed |
| On WoW Forever: the modules of `v1.0.0`, all of them, on 2027-01-01 (from `v0.7.1`, whose files are the same): one client, one character in a guild | [the checks passed](https://github.com/Finland6738/azeroth-lib/blob/main/docs/checklists/v1.md#results-of-2027-01-01) (51 of 51, and 9 of 9 of *Jobs*): also a group that goes on again, and `SavedName` and `ShownName` of *Client* |
| On WoW Forever: `"refused"` of `Comm:Register`, new in `v0.7.1` | not seen in the game: the client has only answered `0`, the prefix is registered. Offline tests only |
| On WoW Forever: another client receiving the messages, group and raid, encounters, PvP, chat lockdown | not checked yet |
| Other versions of the game: retail, Classic | not planned for now, and never tried: the library is made for WoW Forever |

The check in the game is a step of the milestones [M1](https://github.com/Finland6738/azeroth-lib/blob/main/docs/roadmap/M1-first-release.md)
(*Bus*, *Comm*, *Timers*), [M2](https://github.com/Finland6738/azeroth-lib/blob/main/docs/roadmap/M2-client.md) (*Safe*, *Client*, *Report*),
[M3](https://github.com/Finland6738/azeroth-lib/blob/main/docs/roadmap/M3-store.md) (*Store*)
and [M4](https://github.com/Finland6738/azeroth-lib/blob/main/docs/roadmap/M4-jobs-and-messages.md) (*Jobs*, and the new order in which *Comm* sends). What was added after `v0.1.0` was checked in one session, in [M6](https://github.com/Finland6738/azeroth-lib/blob/main/docs/checklists/M6.md).

## What a client must have

| Module | Functions of the client |
|---|---|
| Bus | `xpcall` that passes arguments on; `geterrorhandler`; `debugprofilestop`, only for the option `onMeasure`; the three checks for secrets of *Safe* |
| Comm | the same, with `CreateFrame`, `GetTime`, `Ambiguate`, `C_Timer.After`, `C_ChatInfo.RegisterAddonMessagePrefix` and the event `CHAT_MSG_ADDON`; `IsInInstance`, asked only where it exists |
| Timers | `geterrorhandler`; for timers `C_Timer.NewTimer` or `C_Timer.After`, and `GetTime`; for the end of combat `CreateFrame`, `InCombatLockdown` and the events `PLAYER_REGEN_DISABLED`, `PLAYER_REGEN_ENABLED`, `PLAYER_ENTERING_WORLD`; `debugprofilestop`, only for `onMeasure`; the three checks for secrets of *Safe*. It loads without any of them |
| Safe | `issecretvalue`, `canaccessvalue`, `canaccesstable`, each asked only where it exists; `CreateFrame` and the events `ADDON_ACTION_BLOCKED`, `ADDON_ACTION_FORBIDDEN`, only for `"blocked"`. It loads without any of them |
| Client | for who the player is `UnitName`, `UnitFullName`, `GetNormalizedRealmName`, `GetRealmName`, `IsInGuild`, `GetGuildInfo`, `C_Club`, and `WOW_PROJECT_ID`, asked only where it exists; for the restrictions `InCombatLockdown`, `C_ChatInfo.InChatMessagingLockdown`, `C_RestrictedActions.GetAddOnRestrictionState`, `Enum.AddOnRestrictionType`; for the changes `CreateFrame`, `C_Timer.After`, `GetTime` and the events of the login, the guild, combat and the restrictions; the three checks for secrets of *Safe*. What is missing is no answer, or no restriction. It loads without any of them |
| Report | `GetTime`, `GetBuildInfo`; the three checks for secrets of *Safe*. It loads without any of them |
| Store | `geterrorhandler`; the three checks for secrets of *Safe*. It loads without any of them |
| Jobs | `CreateFrame` and its script `OnUpdate`; `debugprofilestop`, or there is one unit for each frame; `GetTime`, `InCombatLockdown`; `geterrorhandler`; `debugstack`, only for `onError`; the three checks for secrets of *Safe*. It loads without any of them, and `Run` then returns `nil` |

No module depends on an interface number.

## Two numbers

- **The tag of the repository**, such as `v1.0.0`, is what you name in `.pkgmeta`. It covers all the modules together.
- **The MINOR of a module** is a whole number inside its file. LibStub compares it.

When several addons embed the same module, LibStub keeps the copy with the highest `MINOR` and all of them use it, also for what
was created before it loaded. So your addon may run with a newer copy than the one you embed.

## What is promised

From the first release, `v0.1.0`, on:

- a function or a field described in this manual keeps its name and its meaning;
- new versions add, or fix;
- a change that would break your addon gets a new name, such as `AzerothLib-Bus-2.0`, and lives next to the old one.

The page of each module has a part *What is promised*, in the same form for all: its functions, options, fields and words, and what is **not** promised. Names that begin with
`_`, and everything the manual does not describe, can change at any time.

| Module | Promised from |
|---|---|
| [[Bus]], [[Comm]], [[Timers]] | `v0.1.0`; of *Comm*, the word `"refused"` from `v0.7.1` |
| [[Safe]], [[Client]], [[Report]], [[Store]], [[Jobs]] | `v0.5.0`; of *Jobs*, `maxMs`, `SetMaxMs`, `group` and `SetPaused` from `v0.6.0`; of *Client*, `SavedName` and `ShownName` from `v0.7.0` |

*Safe*, *Client* and *Report* are in `v0.1.0` too, outside the promise. If you use them from there, these names are other ones now:

| Module | In `v0.1.0` | Now |
|---|---|---|
| Client | `Client.Find(saved, key, ...)` | `Client.SavedKey(saved, key, ...)` |
| Report | `report:Errors()`, two numbers | `report:Count()`; `report:Errors()` is now the list of the errors |
| Report | the options `errors`, `lines`, `limit` | `maxErrors`, `maxLines`, `maxBytes` |
