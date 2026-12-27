# 0005. Timers with a handle of the library

- Status: Accepted (built in step M1.3; checked on WoW Forever with one client on 2026-12-27, step M1.7); the option `maxFailures` added by [ADR 0009](0009-what-the-addons-need-before-the-names-are-kept.md)
- Date: 2026-12-26

## Context

[ADR 0004](0004-small-modules-for-the-behaviour-of-the-client.md) names timers as the first behaviour of the client that every
addon must handle in the same way. Five of the owner's addons were read for this specification, on their main branch: Prestige,
Threatwarden, Accord, Finland Dragon Credit Points and Unspoken. They are GPL-3.0; their needs were taken, not their code.

### Facts about the client

"Dump" is an export of the API documentation of WoW Forever 1.60.1 (build 70170, interface 16001, exported on 2026-10-01). It says
what a function is declared to do, not what it does.

| Fact | Source | Checked in the game |
|---|---|---|
| `C_Timer.NewTimer` and `NewTicker` return a userdata, a "LuaFunctionContainer", not a table | comment in Prestige, `Core/Compat.lua`: seen on WoW Forever on 2026-11-29 | yes, by that addon |
| The dump calls that value `cbObject`, and gives it the type of a callback | dump; comment in Accord, `Core/Compat.lua` | — |
| Code that wanted a table took a running timer for no timer and made a new ticker at each pass: 113493 passes in 53 seconds, the game at 2 fps | comment in Accord, `Core/Compat.lua`: a report of the owner, fixed on 2026-12-05 | yes, by that addon |
| The userdata has a `Cancel` that works | the addons call it and ignore its errors | yes: M1.7, `NewTimer` and `NewTicker` |
| `C_Timer.After(seconds, callback)` returns nothing | dump | yes: M1.7 |
| A delay of 0 runs at the next frame, not inside the call | Accord cuts long work into frames this way (`Data/Social.lua`) | yes: M1.7, one `OnUpdate` (0.043 s) later |
| What the client does with a negative delay, or with a ticker that falls behind | unknown: the module does not depend on it | M1.7: `After` and `NewTimer` **raise** for a negative delay, "requires a non-negative duration". A `NewTicker` 500 ms behind ran at most once in a frame |
| `GetTime` does not change during a frame | common knowledge among addon authors; the dump only says that it returns a number | yes: M1.7 |
| `PLAYER_REGEN_DISABLED` and `PLAYER_REGEN_ENABLED` exist and carry nothing | dump | yes: M1.7 |
| `InCombatLockdown` may still answer `false` while `PLAYER_REGEN_DISABLED` is delivered | comment in Prestige, `Core/Restrictions.lua` | yes: M1.7, `false` then, `true` at the next frame |
| While `PLAYER_REGEN_ENABLED` is delivered, protected frames can be changed again | the addons do so | yes: M1.7, the lockdown was off and a protected frame was changed |
| `PLAYER_REGEN_ENABLED` comes at every end of a fight, also around a loading screen | unknown | at the one fight of M1.7; a loading screen during a fight was not tried |
| The dump documents `InCombatLockdown` in `C_RestrictedActions`, but lists only the global one among the functions that exist | dump | M1.7: the global one exists, `C_RestrictedActions` has none |
| `RegisterEvent` returns whether it registered | dump | yes: M1.7, `true` |
| `RegisterEvent` raises for an event the client does not have | comment in Prestige, `Core/Restrictions.lua` | by that addon; and M1.7 |

The step M1.4 puts what can be tried in the test addon, and M1.7 writes down the answers.

### What the addons need

- **One call after a delay, and a repetition**, both cancelled by handle: all five.
- **A key whose newer call starts the wait again**: a search that waits for the last letter, an item that may come back. Prestige
  (`Debounce`), Accord (the global search).
- **A key whose first deadline stays**: one redraw after a burst of data, that a steady flow cannot put off for ever. Accord does it
  by hand in about 26 files; Threatwarden and Unspoken with a flag for each case.
- **Whether something waits with a key**: Prestige, Threatwarden.
- **Work kept until combat ends**, with a key: Prestige as a function; Accord and Unspoken by hand, in several places.
- **The time each callback takes**: Threatwarden shows it, Accord measures every timer.

## Decision

`AzerothLib-Timers-1.0`, with one instance for each addon.

| Name | Meaning |
|---|---|
| `lib:New(name, opts)` | the timers of one addon |
| `timers:After(seconds, fn, key)` | once; with a key the wait starts again |
| `timers:Within(seconds, fn, key)` | once; the first deadline of the key stays |
| `timers:Every(seconds, fn, key)` | again and again |
| `timers:AfterCombat(fn, key)` | now, or when combat ends |
| `handle:Cancel()`, `handle:Waiting()` | |
| `timers:Cancel(key)`, `timers:Waiting(key)` | the same by key |
| `timers:DebugLines()`, `timers.errors`, `timers.errorCount` | as in *Bus* |

1. **One instance for each addon**, as in *Bus*. Keys of two addons never meet, and each addon has its own errors and options. Only the
   frame that hears the combat events, and the line of the work that waits for them, are shared.

2. **The handle is a table of the library.** What the client returns is never looked at: a call that did not raise is a timer that
   runs. Cancelling marks the handle, so `fn` does not run even if the client goes on. The client's own `Cancel` is called too, and
   its failure is ignored.

3. **A repetition is a chain of single timers of the client**, not a `NewTicker`. A ticker that could not be cancelled would run until
   the reload; here at most one empty wake is left. `NewTimer` is used where it exists, else `After`.

4. **One key, one thing that waits**, whatever its kind. The two rules the addons need have two names, because an option is easy to
   forget and the difference matters: `After` and `Every` cancel what waited; `Within` and `AfterCombat` leave the older one in its
   place, give it the newer `fn` and return the same handle. `Within` promises "at most `seconds` from now": something that would end
   later than that is replaced. The key is any value except `nil`, NaN and a handle.

5. **No timers in the client: `nil`.** Nothing is kept and `fn` does not run; the caller chooses to run it at once or to do without. It
   means only this. **Wrong arguments raise an error** in the caller's line, so `if not timers:After(...) then fn() end` cannot hide
   them.

6. **Delays.** Zero and negative run at the next frame: a time computed from a clock may already be past. A delay that is not a finite
   number raises, and so does a repetition of zero or less.

7. **A repetition keeps its beat**: a pass that comes some milliseconds late does not move the next ones, so a countdown of one second
   does not skip a number. **One that falls behind runs once**, and the beat starts again from there. The next timer is asked for before
   `fn` runs, so `fn` can cancel or replace its own repetition, and nothing that happens in it ends the repetition.

8. **Errors** follow *Bus*: the last ten are kept, each distinct text goes once to the game's error handler, at most fifty, and the
   options `onError`, `cleanError`, `quietErrors` have the same meaning. `onMeasure(ms, key, fn)` gives the time of each call.

9. **The end of combat.**
   - Out of combat `fn` runs inside the call. In combat it waits, and runs when the event of the end is delivered, in the order of the
     first request, over all the addons.
   - In combat means: the last event said so, or `InCombatLockdown()` does. The event covers a lockdown that is late, the function a
     `/reload` in the middle of a fight. When neither can say, it counts as out of combat: work kept for an end that nobody announces
     would be lost.
   - Before each piece of work the module looks whether a new fight was announced. If so, the rest keeps its place for the next end.
   - One that raises stops nobody and is not tried again. One that was cancelled does not run.
   - After a loading screen, if the lockdown is off, the fight counts as over.
   - Where the client has no frames or no `PLAYER_REGEN_ENABLED`, a call in combat returns `nil`.

10. **When the client is asked.** At load: `CreateFrame` and the three events, each guarded, because the start of a fight must be heard.
    At each call: `C_Timer`, `GetTime`, `InCombatLockdown`, `debugprofilestop`, `geterrorhandler`. So nothing missing breaks the load.

### Left out

- A number of repetitions (`NewTicker` has it), a call that cancels everything, a count of what waits: **no addon uses them**.
- Several timers under one name. Prestige has them in two places (the search for an explored area, the short message of each window):
  there it needs a key for each, or none.
- Slices of long work and limits per frame: *Jobs* (M4). Restrictions other than combat: *Client* (M2). Messages that wait: *Outbox* (M4).
- A repetition that stops by itself when combat ends (Threatwarden): the addon cancels it at its own event.

## Alternatives considered

- **AceTimer-3.0** ([rule 3](../../ROADMAP.md#rules-for-every-step) of the roadmap). It has delayed and repeated calls with a handle of
  its own, but no keys and no end of combat, and in Ace3 r1403 (read, not run) a callback that raises ends its
  own repetition. An addon that needs only the first two can keep it.
- **One shared module, as *Comm*.** Nothing here belongs to the whole client, and keys would need the name of the addon.
- **One timer of the client for everything**, with a sorted list. Fewer timers, but more code, and one mistake would stop every addon.
- **`NewTicker` for repetitions.** One object of the client for the whole repetition instead of one for each pass; but see point 3.
- **`InCombatLockdown` alone.** Work asked for while a fight begins would then run in it.

## Consequences

- An addon can drop its own handle, its waiting flags and its frame for the end of combat.
- Each pass of a repetition makes one small object in the client. For work at each frame use `OnUpdate`.
- The module hears two events for each fight and one for each loading screen, also when nothing waits. No timer runs then.
- If the lockdown were still on while `PLAYER_REGEN_ENABLED` is delivered, protected work would fail in it. The check in the game decides
  whether to wait one more frame; the names would not change.

## In the game, 2026-12-27

Every check of *Timers* passed on WoW Forever 1.60.1, with one client. The lockdown was off while `PLAYER_REGEN_ENABLED` was delivered, so no
frame is waited. The client raises for a negative delay: *Timers* gives it 0 (point 6), so nothing changes for an addon.
