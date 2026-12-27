# AzerothLib

<img src="assets/logo.webp" width="220" align="right" alt="AzerothLib logo: an old book with two parchment scrolls on it and a ribbon of green light rising from them">

[![Licence: MIT](https://img.shields.io/github/license/Finland6738/azeroth-lib)](LICENSE)
![Lua 5.1](https://img.shields.io/badge/Lua-5.1-000080)
![Release: v0.1.0](https://img.shields.io/badge/release-v0.1.0-blue)

**Small, independent libraries for World of Warcraft addons.**

Take one module or all of them: each is a folder with one Lua file, registered with
[LibStub](https://www.wowace.com/projects/libstub) under its own name, and none needs another. AzerothLib works next to Ace3
and does not replace it.

[Manual](docs/wiki/Home.md) · [Install](docs/wiki/Installation.md) · [Getting started](docs/wiki/Getting-Started.md) ·
[Example addon](docs/wiki/Example-Addon.md) ·
[Decisions](docs/adr/README.md) · [Roadmap](ROADMAP.md) · [Changelog](CHANGELOG.md)

> [!IMPORTANT]
> **Version `v0.1.0`, checked in the game only in part.** The modules pass their offline tests on a simulated client, with the real
> ChatThrottleLib and AceComm-3.0, and their checks on WoW Forever 1.60.1 with one client and one character. The modules as they are on `main` were checked there too, on 2026-12-27,
> with one dungeon; one correction of *Client* made after it is not. Not checked: another
> client receiving the messages, group and raid, encounters, PvP, chat lockdown, clients with realms, retail and Classic.
> The names of *Bus*, *Comm* and *Timers* are kept from this version on; those of *Safe*, *Client* and *Report* only from `v0.2.0`.

## Modules

| Module | What it does | Needs |
|---|---|---|
| **[AzerothLib-Bus-1.0](docs/wiki/Bus.md)** | Events between the parts of one addon: an error in one listener does not stop the others, and the listeners of a window go away together | LibStub |
| **[AzerothLib-Comm-1.0](docs/wiki/Comm.md)** | Long addon messages that do not break each other, with limits on what others can make you store. Understands AceComm-3.0 and is understood by it | LibStub, ChatThrottleLib |
| **[AzerothLib-Timers-1.0](docs/wiki/Timers.md)** | Delayed and repeated calls that can always be cancelled, a key that replaces the call that waits, and work kept until combat ends | LibStub |
| **[AzerothLib-Safe-1.0](docs/wiki/Safe.md)** | Calls to the client that say whether the function was missing, raised, was refused or gave secret values, and copies that hold only what can be read. Its names are fixed only from `v0.2.0` | LibStub |
| **[AzerothLib-Client-1.0](docs/wiki/Client.md)** | Who the player is, with keys for saved data that also work on a client without realms, and what is restricted now, with every change. Its names are fixed only from `v0.2.0` | LibStub |
| **[AzerothLib-Report-1.0](docs/wiki/Report.md)** | The last errors with their count, a short log and a report in plain text that can be posted in public: no paths, no account name, none of the names you give it. Its names are fixed only from `v0.2.0` | LibStub |
| **[AzerothLib-Store-1.0](docs/wiki/Store.md)** | Saved variables with a schema number: old data is brought to today's shape whole or not at all, and data of a newer version of the addon is left as it was. Works next to AceDB-3.0. Not in a release yet; its names are fixed only from `v0.3.0` | LibStub |
| **[AzerothLib-Jobs-1.0](docs/wiki/Jobs.md)** | Long work cut into slices, so that the game does not freeze, with one limit for each frame shared by all the addons that use it. Not in a release yet; its names are fixed only from `v0.4.0` | LibStub |

All the modules planned are built. The session in the game that checked everything new is [on one page](docs/checklists/M6.md). Next on the [roadmap](ROADMAP.md): the release.

## Quick start

```lua
local addonName, ns = ...

-- events inside your addon
ns.bus = LibStub("AzerothLib-Bus-1.0"):New(addonName)
ns.bus:On("BAGS_CHANGED", function(bag, count) print(bag, count) end)
ns.bus:Emit("BAGS_CHANGED", 0, 16)

-- one redraw for a burst of changes
local timers = LibStub("AzerothLib-Timers-1.0"):New(addonName)
timers:Within(0.2, function() print("draw the bags") end, "redraw")

-- long messages to other players
local Comm = LibStub("AzerothLib-Comm-1.0")
Comm:Register("MyAddon", function(text, dist, sender) print(sender, "sent", #text, "bytes") end)
Comm:Send("MyAddon", ("x"):rep(5000), "GUILD", nil, "BULK", function(result)
    if result ~= 0 then print("not sent:", result) end
end)
```

A complete small addon is in [Getting started](docs/wiki/Getting-Started.md). A whole one that uses all eight modules, made to be read
and copied, is in [Examples/AzerothLibExample](Examples/AzerothLibExample), and the [manual walks through it](docs/wiki/Example-Addon.md).

## Do I need Comm?

If your messages are short, or all have one priority, AceComm-3.0 is fine. Comm helps when you send long messages with more
than one priority, because those can mix and be lost (not every time: [when](docs/wiki/Comm.md#why-long-messages-get-lost)), or
when you receive from people you do not trust, because it limits what they can make you keep in memory.
[The comparison](docs/wiki/Comm.md#comm-or-acecomm-30).

## Manual

The [wiki](https://github.com/Finland6738/azeroth-lib/wiki) is the manual; its source is [docs/wiki](docs/wiki/Home.md):
[Installation](docs/wiki/Installation.md) · [Getting started](docs/wiki/Getting-Started.md) · [Example addon](docs/wiki/Example-Addon.md) · [Bus](docs/wiki/Bus.md) ·
[Comm](docs/wiki/Comm.md) · [A send queue](docs/wiki/Send-Queue.md) · [Texts from other players](docs/wiki/Texts-From-Others.md) · [Languages](docs/wiki/Languages.md) ·
[Letters and accents](docs/wiki/Letters-And-Accents.md) · [Timers](docs/wiki/Timers.md) · [Safe](docs/wiki/Safe.md) ·
[Client](docs/wiki/Client.md) · [Report](docs/wiki/Report.md) · [Store](docs/wiki/Store.md) · [Jobs](docs/wiki/Jobs.md) ·
[Versions and Compatibility](docs/wiki/Versions-and-Compatibility.md) ·
[Troubleshooting](docs/wiki/Troubleshooting.md) ·
[Reporting bugs](docs/wiki/Reporting-Bugs-and-Feedback.md) · [About](docs/wiki/About.md)

## Contributing

Ideas and questions go to the [discussions](https://github.com/Finland6738/azeroth-lib/discussions), bugs to the
[issues](https://github.com/Finland6738/azeroth-lib/issues). Before writing a new module read the
[rules](ROADMAP.md#rules-for-every-step): it must be useful to addons of different kinds, work alone, and have tests. How a module is built,
with its patterns, is in [How the modules are built](docs/STRUCTURE.md).

```
python -m pip install lupa==2.8
python -X utf8 Tests/run_tests.py
python -X utf8 tools/check_docs.py
python -X utf8 tools/release.py
```

The tests run in three processes at once: `-j 1` uses one, and a word after the command runs only what holds it, such as `test_comm` for one file.
They run the modules in Lua 5.1 on a small mock client, with the real ChatThrottleLib, AceComm-3.0 and AceDB-3.0:
downloaded the first time into `Tests/.libs`, or read from the folder in `AZLIB_ACE3`. `tools/release.py` checks that the package holds only the
modules and the licence; a pushed tag `v*` makes a release from it.

## Licence

[MIT](LICENSE). You can embed AzerothLib in any addon, whatever its own licence; keep the copyright line at the top of each file.

A fan-made project, not affiliated with Blizzard Entertainment.
