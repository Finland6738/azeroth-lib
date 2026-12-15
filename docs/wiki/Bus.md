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
| `bus:Count(event)` | | how many listeners the event has |
| `bus:DebugLines()` | | lines of text: the events, their listeners, the last errors |

The name of an event is any text. `bus.errorCount` counts the errors of the listeners and `bus.errors` keeps the last ten, each with `event` and `message`.

## Options

The second argument of `New` is a table; every field is optional.

| Option | Meaning |
|---|---|
| `passEvent` | `true`: listeners get the name of the event before the other arguments |
| `accept(event, ...)` | runs before every delivery; if it returns `false` or `nil`, nobody gets the event |
| `onError(err, event)` | runs at every error of a listener, while the stack of the error is still there |
| `cleanError(err)` | returns the text to keep in `bus.errors`, for example without the names of players |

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

## Rules you can count on

- **An error stops nobody.** The other listeners still run. Each distinct error text goes once to the game's error handler, so a
  listener that fails a hundred times does not open a hundred windows.
- **Removed means removed.** A listener taken away while an event is being delivered does not run any more, not even in that
  delivery. One added meanwhile starts at the next `Emit`.
- **`Emit` makes no tables**, so it is fit for events that come often.
- **`Emit` waits.** The listeners run before it returns, in the same frame.
