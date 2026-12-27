# AzerothLib

![AzerothLib logo: an old book with two parchment scrolls on it and a ribbon of green light rising from them](../../assets/social-preview.jpg)

**Small, independent libraries for World of Warcraft addons.**

AzerothLib is a set of modules for addon developers. Each module is one Lua file registered with LibStub, and none needs
another: take the one you want and leave the rest. It works next to Ace3 and does not replace it.

> **Version `v0.1.0`.** The modules pass their offline tests on a simulated client, with the real ChatThrottleLib and
> AceComm-3.0, and their checks in the game on WoW Forever **with one client only**. The names of *Safe*, *Client* and *Report*
> are fixed only from `v0.2.0`. See [[Versions and Compatibility|Versions-and-Compatibility]].

## Start here

| I want to… | Read |
|---|---|
| Put the library in my addon | [Installation](https://github.com/Finland6738/azeroth-lib/wiki/Installation) |
| See a complete small addon that uses it | [Getting started](https://github.com/Finland6738/azeroth-lib/wiki/Getting-Started) |
| Read a whole addon that uses all eight modules, and start mine from it | [Example addon](https://github.com/Finland6738/azeroth-lib/wiki/Example-Addon) |
| Let the parts of my addon talk to each other | [Bus](https://github.com/Finland6738/azeroth-lib/wiki/Bus) |
| Send long messages to other players' addons | [Comm](https://github.com/Finland6738/azeroth-lib/wiki/Comm) |
| Hold messages until they may leave, and keep them over a logout | [A send queue](https://github.com/Finland6738/azeroth-lib/wiki/Send-Queue) |
| Read the tables that other players send, or a text that a player pastes, and refuse a damaged one | [Texts from other players](https://github.com/Finland6738/azeroth-lib/wiki/Texts-From-Others) |
| Translate my addon, and let the player choose the language | [Languages](https://github.com/Finland6738/azeroth-lib/wiki/Languages) |
| Search, cut and write in capitals texts with accents | [Letters and accents](https://github.com/Finland6738/azeroth-lib/wiki/Letters-And-Accents) |
| Run something later, or when combat ends | [Timers](https://github.com/Finland6738/azeroth-lib/wiki/Timers) |
| Ask the client something without an error, secret values included | [Safe](https://github.com/Finland6738/azeroth-lib/wiki/Safe) |
| Know who the player is, with a key for my saved data, and what is restricted now | [Client](https://github.com/Finland6738/azeroth-lib/wiki/Client) |
| Give the player an error report that can be posted in public | [Report](https://github.com/Finland6738/azeroth-lib/wiki/Report) |
| Keep saved data safe when my addon changes version, forward and back | [Store](https://github.com/Finland6738/azeroth-lib/wiki/Store) |
| Do long work without freezing the game | [Jobs](https://github.com/Finland6738/azeroth-lib/wiki/Jobs) |
| Decide between Comm and AceComm-3.0 | [Comm or AceComm](https://github.com/Finland6738/azeroth-lib/wiki/Comm#comm-or-acecomm-30) |
| Know what may change in the next version | [Versions and Compatibility](https://github.com/Finland6738/azeroth-lib/wiki/Versions-and-Compatibility) |
| Fix something that does not work | [Troubleshooting](https://github.com/Finland6738/azeroth-lib/wiki/Troubleshooting) |

## The modules

| Module | In one line | Needs |
|---|---|---|
| [AzerothLib-Bus-1.0](https://github.com/Finland6738/azeroth-lib/wiki/Bus) | events between the parts of one addon; an error in one listener does not stop the others | LibStub |
| [AzerothLib-Comm-1.0](https://github.com/Finland6738/azeroth-lib/wiki/Comm) | long addon messages that do not break each other, with limits on what others can make you store | LibStub, ChatThrottleLib |
| [AzerothLib-Timers-1.0](https://github.com/Finland6738/azeroth-lib/wiki/Timers) | delayed and repeated calls that can always be cancelled, and work kept until combat ends | LibStub |
| [AzerothLib-Safe-1.0](https://github.com/Finland6738/azeroth-lib/wiki/Safe) | calls to the client that say whether it ran, raised, was refused or gave secret values (names fixed only from `v0.2.0`) | LibStub |
| [AzerothLib-Client-1.0](https://github.com/Finland6738/azeroth-lib/wiki/Client) | who the player is, with keys that also work on a client without realms, and what is restricted, with every change (names fixed only from `v0.2.0`) | LibStub |
| [AzerothLib-Report-1.0](https://github.com/Finland6738/azeroth-lib/wiki/Report) | the last errors, a short log and a report without paths, account names and the names you give it (names fixed only from `v0.2.0`) | LibStub |
| [AzerothLib-Store-1.0](https://github.com/Finland6738/azeroth-lib/wiki/Store) | saved variables with a schema number: old data comes to the shape of today, newer data is left as it was (not in a release, not checked in the game; names fixed only from `v0.3.0`) | LibStub |
| [AzerothLib-Jobs-1.0](https://github.com/Finland6738/azeroth-lib/wiki/Jobs) | long work in slices, with one limit for each frame shared by all the addons (not in a release, not checked in the game; names fixed only from `v0.4.0`) | LibStub |

More modules are proposed in the [roadmap](https://github.com/Finland6738/azeroth-lib/blob/main/ROADMAP.md).

## Help

- [[Reporting Bugs and Feedback|Reporting-Bugs-and-Feedback]]: how to report a problem or propose a module.
- [[About and credits|About]].

What changed in each version: the [changelog](https://github.com/Finland6738/azeroth-lib/blob/main/CHANGELOG.md).
