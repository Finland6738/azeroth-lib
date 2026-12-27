# Bus

`AzerothLib-Bus-1.0` carries events between the parts of one addon. One part says what happened; the others listen, and
none needs to know the other.

```lua
local bus = LibStub("AzerothLib-Bus-1.0"):New("MyAddon")

bus:On("GOLD_CHANGED", function(old, new) print("You have", new - old, "more copper") end)
bus:Emit("GOLD_CHANGED", 100, 250)
```

These are your own events, not the events of the game: for those use a frame, or AceEvent-3.0.

## Functions

| Call | What it does | Returns |
|---|---|---|
| `lib:New(name [, opts])` | makes a bus; no other addon sees it | the bus |
| `bus:On(event, fn [, owner])` | `fn` runs at every `event` | `true`; `false` if the arguments are wrong or the same `fn` and `owner` already listen |
| `bus:Off(event, fn)` | removes `fn` from `event`, whatever its owner | `true` if something was removed |
| `bus:OffOwner(owner [, event])` | removes every listener of `owner`, from one event or from all | how many were removed |
| `bus:Emit(event, ...)` | runs the listeners now, in the order they were added | how many ran without an error |
| `bus:EmitPaced(pause, event, ...)` | the same, calling `pause()` between two listeners: see [Long deliveries](#long-deliveries) | how many ran without an error |
| `bus:Emitting(event)` | | `true` while a listener of `event` runs, also through the events that listener emits |
| `bus:Count(event)` | | how many listeners the event has |
| `bus:DebugLines()` | | lines of text: the events, their listeners, the last errors |

The name of an event is any text. `bus.errorCount` counts the errors and `bus.errors` keeps the last ten, the newest last, each with `event` and `message` (cut at 160 bytes, also in the middle of a name: for a [[Report|Report]] use `onError` or `DebugLines`); an [unknown name](#mistyped-names) also has `kind = "unknown"`.

## Options

The second argument of `New` is a table; every field is optional.

| Option | Meaning |
|---|---|
| `passEvent` | `true`: listeners get the name of the event before the other arguments |
| `accept(event, ...)` | runs before every delivery; if it returns `false` or `nil`, nobody gets the event |
| `onError(err, event)` | runs at every error of a listener and at every unknown name (`events`), while the stack of the error is still there |
| `cleanError(err)` | returns the text to keep in `bus.errors`, for example without the names of players |
| `quietErrors` | `true`: errors never reach the game's error handler; they stay in `bus.errors` and go to `onError` |
| `onMeasure(ms, event, fn, owner)` | runs after each listener with the milliseconds it took: see [Slow listeners](#slow-listeners) |
| `events` | the names you use, as `{ NAME = true }`: see [Mistyped names](#mistyped-names) |

## Owners

A window that listens to five events can stop with one call:

```lua
local bus = LibStub("AzerothLib-Bus-1.0"):New("MyAddon")
local window = CreateFrame("Frame")
local function refresh() end

window:SetScript("OnShow", function()
    bus:On("GOLD_CHANGED", refresh, window)
    bus:On("BAGS_CHANGED", refresh, window)
end)
window:SetScript("OnHide", function() bus:OffOwner(window) end)
```

The owner can be any value except `nil`: a table, a frame, a text.

## Long deliveries

When many listeners together take too long for one frame, `EmitPaced` lets you spread them. It calls your `pause` between two
listeners, never before the first or after the last. `pause` is usually `coroutine.yield`, inside a coroutine that you resume at
the next frame:

```lua
local bus = LibStub("AzerothLib-Bus-1.0"):New("MyAddon")
bus:On("ROSTER_CHANGED", function(count) print(count, "members") end)
bus:On("ROSTER_CHANGED", function() print("sorted") end)

local job = coroutine.create(function() bus:EmitPaced(coroutine.yield, "ROSTER_CHANGED", 40) end)
local function step()
    coroutine.resume(job)
    if coroutine.status(job) ~= "dead" then C_Timer.After(0, step) end
end
step()
```

With the module [[Jobs|Jobs]] the coroutine is made for you: inside a job, `bus:EmitPaced(yield, "ROSTER_CHANGED", 40)`.

While a delivery is paused:

- **The same event can be emitted again.** The second `Emit` reaches every listener at once, also those the first has not reached
  yet. Then the first goes on **with its own, older arguments**: those listeners get the new values first and the old ones after.
  If the order matters, let the listeners read the current state instead of trusting the arguments.
- A listener removed in the pause does not run; one added in it, or removed and added again, runs from the next `Emit`.
- `Emitting` does not count it: between two listeners nothing is being delivered.
- You may drop it. Nothing stays behind; the listeners not reached do not run.

`accept` is asked once, at the start. An error raised by `pause` reaches whoever called `EmitPaced`, and ends the delivery. If `pause`
is not a function, `EmitPaced` is `Emit`.

One limit comes from Lua 5.1: a coroutine cannot yield from inside a listener. So a listener that wants to emit in slices starts
its own coroutine.

## Events inside events

`Emitting` tells a listener what it is part of. Here a change of the settings also changes the theme, and
the window is drawn once:

```lua
local bus = LibStub("AzerothLib-Bus-1.0"):New("MyAddon")
local function draw() end

bus:On("SETTINGS_CHANGED", function() bus:Emit("THEME_CHANGED") end)
bus:On("SETTINGS_CHANGED", draw)
bus:On("THEME_CHANGED", function()
    if not bus:Emitting("SETTINGS_CHANGED") then draw() end
end)
```

## Slow listeners

```lua
local bus = LibStub("AzerothLib-Bus-1.0"):New("MyAddon", {
    onMeasure = function(ms, event) if ms > 5 then print(event, "has a slow listener:", ms) end end,
})
```

The time includes the events that the listener emits, and not the pauses of `EmitPaced`. A listener that raised is measured too. An
error in `onMeasure` is ignored. The clock is `debugprofilestop`: without it `onMeasure` never runs, and if some addon calls
`debugprofilestart` during a listener that one time is wrong. Measuring costs a little at every listener, so set the option only when you
want the numbers.

## Mistyped names

With `events`, a name that is not in the list is recorded as an error, by `On`, by `Emit` and by `EmitPaced`, also when nobody listens:

```lua
local bus = LibStub("AzerothLib-Bus-1.0"):New("MyAddon", { events = { GOLD_CHANGED = true }, quietErrors = true })
bus:Emit("GOLD_CHANGD")
print(bus.errors[1].message)   -- Emit of an unknown event: GOLD_CHANGD
print(bus.errors[1].kind)      -- unknown: a mistyped name, not an error of a listener
```

It follows the way of every error: `bus.errors`, `onError`, and once for each text the game's error handler, unless `quietErrors`.
The event still works, so a forgotten name breaks nothing for your players. The table is read at every call: a name added to it
later is known from then on.

## Rules you can count on

- **An error stops nobody.** The other listeners still run. Each distinct error text goes once to the game's error handler, and at most fifty of them, so a
  listener that fails a hundred times does not open a hundred windows. With `quietErrors` nothing goes there.
- **Removed means removed.** A listener taken away while an event is being delivered does not run any more, not even in that
  delivery. One added meanwhile starts at the next `Emit`.
- **`Emit` makes no tables**, so it is fit for events that come often.
- **`Emit` waits.** The listeners run before it returns, in the same frame. Only `EmitPaced` can take longer.

## Tests outside the game

The client's `xpcall` passes the arguments on to the function. That of plain Lua 5.1 drops them, so your listeners would get
none. Give your mock client one that passes them, before it loads the module (*Comm* needs it too):

```lua
local plain = xpcall
function xpcall(fn, handler, ...)
    local n, args = select("#", ...), { ... }
    return plain(function() return fn(unpack(args, 1, n)) end, handler)
end
```

## What is promised

From `v0.1.0`, in the sense of [[Versions and Compatibility|Versions-and-Compatibility#what-is-promised]]:

| | |
|---|---|
| Functions | `New`, `On`, `Off`, `OffOwner`, `Emit`, `EmitPaced`, `Emitting`, `Count`, `DebugLines`, with their arguments and what they return |
| Options | `passEvent`, `accept`, `onError`, `cleanError`, `quietErrors`, `onMeasure`, `events` |
| Fields you may read | `bus.errorCount` and `bus.errors`, whose entries have `event`, `message` and, from `v0.2.0`, `kind` |
| Fixed words | `"unknown"`, the `kind` of a mistyped name, from `v0.2.0` |
| Not promised | every other field of a bus and of the library, `Trap` included; the words of `DebugLines` and of the messages; how many errors are kept, and how long a text |

## If your addon already has a bus

Most addons have a small one. Before you replace it, look at these points:

- **A listener removed during a delivery no longer runs.** A bus that copies its list before a delivery still runs it that
  once. Look for listeners that count on a last call after `Off`.
- `Off(event, fn)` wants the function. It does not remove by owner, and without `fn` it removes nothing: use `OffOwner`.
- The same `fn` with the same owner is registered once for each event; the second `On` returns `false`.
- `On` returns `true` or `false`, not a handle.
- `Emit` counts only the listeners that did not raise.
- Listeners get the arguments without the name of the event, unless you set `passEvent`.
- An error reaches the game's error handler, unless you set `quietErrors`.
- When `accept` refuses an event nothing is recorded: if you want a trace, leave it in `accept`.
- The functions are called with a colon. If your code calls `Bus.Emit(event)` with a dot, or needs work around every `Emit`, keep a small
  table of your own functions that call the bus.
