# Timers

`AzerothLib-Timers-1.0` runs a function later, runs it every so often, and keeps work until combat ends. Whatever it starts can
always be cancelled.

```lua
local timers = LibStub("AzerothLib-Timers-1.0"):New("MyAddon")

timers:After(5, function() print("five seconds later") end)

local seconds = 0
local clock = timers:Every(1, function() seconds = seconds + 1 end)
clock:Cancel()
```

> Checked on WoW Forever with one client: see [[Versions and Compatibility|Versions-and-Compatibility]]. What is known of the client, and from
> where, is in [ADR 0005](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0005-timers-with-a-handle-of-the-library.md).

## Functions

| Call | What it does | Returns |
|---|---|---|
| `lib:New(name [, opts])` | makes the timers of your addon; no other addon sees them or their keys | the timers |
| `timers:After(seconds, fn [, key])` | `fn` runs once. With a key, what waited with it is cancelled | a handle, or `nil` |
| `timers:Within(seconds, fn, key)` | `fn` runs once, at most `seconds` after the first call: see [One call for many](#one-call-for-many) | a handle, or `nil` |
| `timers:Every(seconds, fn [, key])` | `fn` runs again and again. With a key, what waited with it is cancelled | a handle, or `nil` |
| `timers:AfterCombat(fn [, key])` | `fn` runs now, or when combat ends: see [The end of combat](#the-end-of-combat) | a handle, or `nil` |
| `handle:Cancel()` | `fn` will not run any more | `true`; `false` if it was not waiting |
| `handle:Waiting()` | | `true` while `fn` will still run |
| `timers:Cancel(key)` | cancels what waits with a key | `true` if something waited |
| `timers:Waiting(key)` | | `true` while something waits with the key |
| `timers:DebugLines()` | | lines of text: what waits, the last errors |

- `fn` gets no arguments.
- `Cancel` and `Waiting` of `timers` also take a handle.
- `timers.errorCount` counts the errors and `timers.errors` keeps the last ten, the newest last, each with `key` and `message` (cut at 160 bytes, also in the middle of a name: for a [[Report|Report]] use `onError` or `DebugLines`); the one that says
  that a repetition [stopped](#a-repetition-that-always-fails) also has `kind = "stopped"`.

**`nil` means one thing:** the client cannot do it. `fn` is then neither kept nor run, and you choose:

```lua
local timers = LibStub("AzerothLib-Timers-1.0"):New("MyAddon")
local function draw() end
if not timers:After(0.2, draw) then draw() end
```

**Wrong arguments raise an error** in your line: seconds that are not a finite number, an `fn` that is not a function, `Every` with zero
or less, `Within` without a key. `After` with zero or less is right, and runs at the next frame.

## Options

The second argument of `New` is a table; every field is optional. All but the last are those of [[Bus|Bus#options]].

| Option | Meaning |
|---|---|
| `onError(err, key)` | runs at every error of a callback, while the stack of the error is still there |
| `cleanError(err)` | returns the text to keep in `timers.errors`, for example without the names of players |
| `quietErrors` | `true`: errors never reach the game's error handler; they stay in `timers.errors` and go to `onError` |
| `onMeasure(ms, key, fn)` | runs after each call with the milliseconds it took. It needs the client's `debugprofilestop` |
| `maxFailures` | a number: a repetition that raises so many times in a row [stops](#a-repetition-that-always-fails) |

## One call for many

A key stands for one thing that waits. There are two ways to use it, and the difference matters:

```lua
local timers = LibStub("AzerothLib-Timers-1.0"):New("MyAddon")
local function search() end
local function redraw() end

-- after the LAST letter: each one starts the wait again
local function onLetter() timers:After(0.3, search, "search") end

-- after the FIRST change: the others join the call that waits
local function onChange() timers:Within(0.2, redraw, "redraw") end
```

| | `After` with a key | `Within` |
|---|---|---|
| Calls that keep coming | put it off, without end | cannot put it off |
| The function that runs | the newest | the newest |
| What it returns | a new handle; the old one no longer waits | the handle that already waits |
| Good for | "when it is quiet" | "soon, but once" |

If what waits with the key would run later than `Within` asks, or is a repetition, it is replaced.

The key is any value except `nil`, NaN and a handle. It is one for all the functions: `AfterCombat` with a key also cancels a timer
with the same key.

## Repetitions

- **Late passes do not add up.** `Every(1, …)` stays on the beat of one second, so a countdown does not skip a number. Two passes may be
  a little closer than `seconds`.
- **One that falls behind runs once.** After a loading screen of a minute there is one pass, not sixty.
- An interval shorter than a frame runs at most once for each frame. For work at every frame use `OnUpdate`.
- `fn` may cancel its own repetition, or start another with the same key.

### A repetition that always fails

A repetition goes on after an error, for ever if the error always comes. With `maxFailures` it stops after that many in a row:

```lua
local timers = LibStub("AzerothLib-Timers-1.0"):New("MyAddon", {
    maxFailures = 5,
    onError = function(err, key) print(tostring(key) .. ": " .. tostring(err)) end,
})
timers:Every(1, function() end, "clock")
```

- `onError` runs for each of the errors, then once more with `the repetition stopped: 5 error(s) in a row`.
- One call without an error begins the count again. `After`, `Within` and `AfterCombat` run once and have nothing to stop.
- The key is free then: you may start the repetition again.

## The end of combat

In combat an addon may not move or show protected frames, such as buttons that cast a spell.

```lua
local timers = LibStub("AzerothLib-Timers-1.0"):New("MyAddon")
local bar = CreateFrame("Frame")
timers:AfterCombat(function() bar:Show() end, "bar")
```

- **Out of combat it runs at once**, before `AfterCombat` returns. The handle you get no longer waits.
- **In combat it waits** and runs when the fight ends, in the order of the requests. A newer call with the same key takes the place of
  the older one, and returns the same handle.
- If a new fight begins while the work runs, the rest waits for the next end.
- Work that raises an error is not tried again; the others still run.
- What waits is lost at a `/reload` or at logout.
- `nil` means that you are in combat and the client cannot say when it ends.

All of it runs in one frame. If the work is long, start it from there in smaller parts.

## Rules you can count on

- **Cancelled means cancelled.** `fn` does not run any more, also when the client goes on with its own timer.
- **An error stops nobody**, not even its own repetition. Each distinct error text goes once to the game's error handler, and at most fifty of them.
- **Nothing runs when nothing waits.** No hidden timer and no `OnUpdate`.
- **Never inside the call**, except `AfterCombat` out of combat.
- **No order is promised** between timers that end in the same frame.

## What is promised

From `v0.1.0`, in the sense of [[Versions and Compatibility|Versions-and-Compatibility#what-is-promised]]:

| | |
|---|---|
| Functions | `New`, `After`, `Within`, `Every`, `AfterCombat`, `Cancel`, `Waiting`, `DebugLines`, with their arguments and what they return; `Cancel` and `Waiting` of a handle |
| Options | `onError`, `cleanError`, `quietErrors`, `onMeasure`; `maxFailures` from `v0.2.0` |
| Fields you may read | `timers.errorCount` and `timers.errors`, whose entries have `key`, `message` and, from `v0.2.0`, `kind` |
| Fixed words | `"stopped"`, the `kind` of a repetition that stopped, from `v0.2.0` |
| Not promised | every other field of the timers, of a handle and of the library, `Trap` included; the words of `DebugLines` and of the messages; how many errors are kept, and how long a text |

## If your addon already has timers

- **Do not look at what the client returns.** On WoW Forever `C_Timer.NewTimer` and `NewTicker` return a userdata: a test such as
  `type(handle) == "table"` takes a running timer for none. Code that then starts another one at each pass can bring the game to a
  halt. With this module test the handle for `nil` and nothing else.
- `handle:Cancel()` is written as before. For `handle:IsCancelled()` use `not handle:Waiting()`, which is also true after a single
  call has run.
- A flag such as `if waiting then return end` before a delayed call is `Within`. A counter that lets only the last call act is `After`
  with a key.
- **A key replaces.** If your timers have a label that several can share, those need different keys, or none.
- `After` without a key never replaces anything.
- Wrong arguments raise. If yours returned `nil` or used zero instead, look at delays that come from a calculation. Negative ones run
  at the next frame. The client's own `C_Timer.After` raises for them on WoW Forever.
- There is no number of repetitions: count in `fn`, then cancel.
- A repetition goes on after an error. If yours stopped there, give `maxFailures = 1`.
- For a repetition given as times per second, write `1 / hz`.
- To stop a repetition when combat ends, cancel it at your own event.
- The functions are called with a colon. If your code calls `Timers.After(…)` with a dot, keep a small table of your own functions.
