# Versions and Compatibility

## What is verified

| Where | State |
|---|---|
| Offline tests: Lua 5.1 on a simulated client, with ChatThrottleLib, AceComm-3.0 and AceDB-3.0 of Ace3 r1403 | passing |
| World of Warcraft: Forever 1.60.1, build 71619, enUS, on 2026-12-27: one client, one character in a guild | the checks of every module of `v0.1.0` passed |
| On WoW Forever: what was added after `v0.1.0`, in every module | not checked yet |
| On WoW Forever: another client receiving the messages, group and raid, instances, encounters, PvP, chat lockdown | not checked yet |
| Clients with realms, retail, Classic, other clients of the game | not checked yet |

The check in the game is a step of the milestones [M1](https://github.com/Finland6738/azeroth-lib/blob/main/docs/roadmap/M1-first-release.md)
(*Bus*, *Comm*, *Timers*), [M2](https://github.com/Finland6738/azeroth-lib/blob/main/docs/roadmap/M2-client.md) (*Safe*, *Client*, *Report*),
[M3](https://github.com/Finland6738/azeroth-lib/blob/main/docs/roadmap/M3-store.md) (*Store*)
and [M4](https://github.com/Finland6738/azeroth-lib/blob/main/docs/roadmap/M4-jobs-and-messages.md) (*Jobs*, and the new order in which *Comm* sends).

## What a client must have

| Module | Functions of the client |
|---|---|
| Bus | `xpcall` that passes arguments on; `geterrorhandler`; `debugprofilestop`, only for the option `onMeasure` |
| Comm | the same, with `CreateFrame`, `GetTime`, `Ambiguate`, `C_Timer.After`, `C_ChatInfo.RegisterAddonMessagePrefix` and the event `CHAT_MSG_ADDON`; `IsInInstance` and `issecretvalue`, asked only where they exist |
| Timers | `geterrorhandler`; for timers `C_Timer.NewTimer` or `C_Timer.After`, and `GetTime`; for the end of combat `CreateFrame`, `InCombatLockdown` and the events `PLAYER_REGEN_DISABLED`, `PLAYER_REGEN_ENABLED`, `PLAYER_ENTERING_WORLD`; `debugprofilestop`, only for `onMeasure`. It loads without any of them |
| Safe | `issecretvalue`, `canaccessvalue`, `canaccesstable`, each asked only where it exists; `CreateFrame` and the events `ADDON_ACTION_BLOCKED`, `ADDON_ACTION_FORBIDDEN`, only for `"blocked"`. It loads without any of them |
| Client | for who the player is `UnitName`, `UnitFullName`, `GetNormalizedRealmName`, `GetRealmName`, `IsInGuild`, `GetGuildInfo`, `C_Club`; for the restrictions `InCombatLockdown`, `C_ChatInfo.InChatMessagingLockdown`, `C_RestrictedActions.GetAddOnRestrictionState`, `Enum.AddOnRestrictionType`; for the changes `CreateFrame`, `C_Timer.After`, `GetTime` and the events of the login, the guild, combat and the restrictions; the three checks for secrets of *Safe*. What is missing is no answer, or no restriction. It loads without any of them |
| Report | `GetTime`, `GetBuildInfo`; the three checks for secrets of *Safe*. It loads without any of them |
| Store | `geterrorhandler`; the three checks for secrets of *Safe*. It loads without any of them |
| Jobs | `CreateFrame` and its script `OnUpdate`; `debugprofilestop`, or there is one unit for each frame; `GetTime`, `InCombatLockdown`; `geterrorhandler`; `debugstack`, only for `onError`; `issecretvalue`, asked only where it exists. It loads without any of them, and `Run` then returns `nil` |

No module depends on an interface number.

## Two numbers

- **The tag of the repository**, such as `v0.1.0`, is what you name in `.pkgmeta`. It covers all the modules together.
- **The MINOR of a module** is a whole number inside its file. LibStub compares it.

When several addons embed the same module, LibStub keeps the copy with the highest `MINOR` and all of them use it, also for what
was created before it loaded. So your addon may run with a newer copy than the one you embed.

## What is promised

From the first release, `v0.1.0`, on:

- a function or a field described in this manual keeps its name and its meaning;
- new versions add, or fix;
- a change that would break your addon gets a new name, such as `AzerothLib-Bus-2.0`, and lives next to the old one.

Names that begin with `_`, and everything this manual does not describe, can change at any time.

*Bus*, *Comm* and *Timers* are under this promise since `v0.1.0`. [[Safe|Safe]], [[Client|Client]] and [[Report|Report]] are in `v0.1.0`
but stay outside it until `v0.2.0`: their names, options, states, keys and order of results may change before that. The text of a report is not part of the
promise: do not read it with code. [[Store|Store]] is in no release yet: its names, and the form of the list `setAside` in the saved data, are promised from
`v0.3.0`. [[Jobs|Jobs]] is in no release either: its names are promised from `v0.4.0`, and the numbers of its limit are not.
