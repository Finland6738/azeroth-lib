# AzerothLib

Small, independent libraries for World of Warcraft addons. Take one module or all of them: each is a folder with one Lua file, registered with [LibStub](https://www.wowace.com/projects/libstub) under its own name, and none needs another.

| Module | What it does | Needs |
|---|---|---|
| **AzerothLib-Bus-1.0** | Events between the parts of one addon: safe against errors, with removal by owner | LibStub |
| **AzerothLib-Comm-1.0** | Long addon messages that do not break each other, with limits on what others can make you store | LibStub, ChatThrottleLib |

**Status: not released yet.** The modules pass their offline tests; they have not been run in the game client. Names and functions may still change before the first tag.

AzerothLib does not replace Ace3. It works next to it, and Comm speaks the same wire format as AceComm-3.0.

## Install

Copy the folders you want into your addon, or let the [BigWigs packager](https://github.com/BigWigsMods/packager) fetch them once there is a tag:

```yaml
externals:
  MyAddon/Libs/AzerothLib:
    url: https://github.com/Finland6738/azeroth-lib
    tag: <version>
```

Then load them before your own files, after LibStub (and ChatThrottleLib for Comm):

```xml
<Script file="Libs\LibStub\LibStub.lua"/>
<Script file="Libs\ChatThrottleLib\ChatThrottleLib.lua"/>
<Include file="Libs\AzerothLib\AzerothLib-Bus-1.0\AzerothLib-Bus-1.0.xml"/>
<Include file="Libs\AzerothLib\AzerothLib-Comm-1.0\AzerothLib-Comm-1.0.xml"/>
```

LibStub and ChatThrottleLib are not included. If you already embed AceComm-3.0 you have both.

## Bus

```lua
local addonName, ns = ...
ns.bus = LibStub("AzerothLib-Bus-1.0"):New(addonName)

ns.bus:On("BAGS_CHANGED", function(bag, count) print(bag, count) end)
ns.bus:Emit("BAGS_CHANGED", 0, 16)

-- listeners with an owner go away together
ns.bus:On("BAGS_CHANGED", refresh, window)
ns.bus:On("GOLD_CHANGED", refresh, window)
ns.bus:OffOwner(window)
```

| Call | Returns |
|---|---|
| `lib:New(name [, opts])` | a bus of your own; nothing is shared with other addons |
| `bus:On(event, fn [, owner])` | `true`, or `false` for bad arguments or a listener already there |
| `bus:Off(event, fn)` | `true` when something was removed |
| `bus:OffOwner(owner [, event])` | how many listeners were removed |
| `bus:Emit(event, ...)` | how many listeners ran without an error |
| `bus:Count(event)` | how many listeners the event has |
| `bus:DebugLines()` | lines of text with the events and the last errors |

Options of `New`: `passEvent` (listeners get the event name first), `accept(event, ...)` (return `false` to hold an event back), `onError(err, event)`, `cleanError(err)` (the text to keep in `bus.errors`).

- A listener that raises an error does not stop the others. Each distinct error goes once to the game's error handler.
- A listener removed during a delivery does not run any more, not even in that delivery.
- `Emit` creates no tables.

## Comm

```lua
local Comm = LibStub("AzerothLib-Comm-1.0")

Comm:Register("MyAddon", function(text, dist, sender)
    print(sender, "sent", #text, "bytes")
end)

Comm:Send("MyAddon", longText, "GUILD", nil, "BULK", function(result)
    if result ~= 0 then print("not sent:", result) end
end)
```

| Call | Notes |
|---|---|
| `Comm:Register(prefix, fn [, opts])` | `true`, or `false` and `"prefix"`, `"handler"`, `"taken"` or `"client"` |
| `Comm:Unregister(prefix)` | forgets the prefix and what was arriving for it |
| `Comm:Send(prefix, text, dist, target, prio, done)` | `prio` is `"ALERT"`, `"NORMAL"` (default) or `"BULK"`; `done(result)` runs once, after the last piece |
| `Comm:Stats(prefix)` | counters: sent, refused, waited, received, expired, oversize, crossed, ... |

`result` is `0`, the first refusal of the client (a value of `Enum.SendAddonMessageResult`), or a text when the message never reached it: `"nolib"`, `"error: ..."`, `"stalled"`.

Options of `Register`: `maxBytes` (65536, longest message accepted), `timeout` (120 seconds without a piece), `maxStreams` (64 messages arriving at once), `wireLimit` (255 minus the length of the prefix).

### When to use it instead of AceComm-3.0

- **You send long messages with more than one priority.** A receiver puts together one message per prefix, distribution and sender. ChatThrottleLib sends different priorities in turns, so two long messages can cross and both are lost. Comm sends one long message at a time to each destination; short ones do not wait.
- **You receive from people you do not trust.** AceComm-3.0 (r1403) keeps an unfinished message until the next reload and has no size limit. Comm has both limits.
- **You need to know whether a message left.** `done` runs once with the result.

If you send short messages, or always with one priority, AceComm-3.0 is fine.

### Good to know

- Both sides do not need Comm: it reads what AceComm sends, and AceComm reads what it sends.
- Register a prefix with Comm **or** with AceComm. With both, each delivers the message.
- When another addon loads AceComm, AceComm also stores the pieces of your prefix. Comm removes those copies, only for prefixes registered with Comm and not with AceComm.
- The wire format has no checksum. If the server drops a piece the text arrives wrong, as with AceComm: check it when you decode it.
- A short message may overtake a long one that waits.

## Versions

The number in the name (`-1.0`) changes only when old code would break; the new library then lives next to the old one. Every other change raises `MINOR`, and when several addons embed a module the newest copy serves all of them, including what was created before it loaded. So a field or a function that was released stays.

## Develop

```
python -m pip install lupa==2.8
python -X utf8 Tests/run_tests.py
```

The tests run the modules in Lua 5.1 on a small mock client, with the real ChatThrottleLib and AceComm-3.0 (downloaded the first time into `Tests/.libs`, or read from the folder in `AZLIB_ACE3`).

A new module is welcome when it is useful to addons of different kinds, works alone, keeps no data of the addon that uses it, and has tests. Decisions are in [docs/adr](docs/adr).

## License

[MIT](LICENSE). You can embed AzerothLib in any addon, whatever its own license; keep the copyright line at the top of each file.
