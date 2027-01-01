# 0006. Safe calls with a state

- Status: Accepted (built in step M2.2; checked on WoW Forever with one client on 2026-12-27, step M2.5); point 10 amended by [ADR 0009](0009-what-the-addons-need-before-the-names-are-kept.md) (2026-12-27: `Copy` takes a limit and says why something is missing)
- Date: 2026-12-26

## Context

[ADR 0004](0004-small-modules-for-the-behaviour-of-the-client.md) decided on a module that calls functions of the client that may be
missing, raise, or give values an addon cannot read. Seven of the owner's addons were read, on their main branch: Prestige, Accord,
Threatwarden, Unspoken, Finland Dragon Credit Points (FDCP below), Guild Finder and one that is not public. They are GPL-3.0; their needs were
taken, not their code.

### The wrappers disagree

| Addon | States | What `restricted` means | A check for secrets that raises | `Readable(value)` |
|---|---|---|---|---|
| Prestige | available, missing, error, restricted | a result is secret | the value is secret | yes or no |
| FDCP | the same | a result is secret, **or** the error text holds one of five English words | secret | the value |
| Threatwarden | the same | as FDCP | **readable** | the value |
| Accord | the same | as FDCP, **or** the client refused the call | **raises in the caller** | the value |
| Guild Finder | the same | as FDCP | raises in the caller | the value |
| Unspoken | AVAILABLE, MISSING, RESTRICTED | a result is secret, **or any error** | raises in the caller | the value |
| The one not public | none | — | raises in the caller | — |

### Facts about the client

"M2.5" is the check of this library in the game, on 2026-12-27 (WoW Forever 1.60.1, build 71619, one client).
"Docs" is the documentation Blizzard generates, for WoW Forever 1.60.1 build 71619, in a
[public copy](https://github.com/Gethe/wow-ui-source/tree/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated)
(`FrameScript` and `RestrictedActions`). "Wiki" is the page [Secret Values](https://warcraft.wiki.gg/wiki/Secret_Values). Both were
read on 2026-12-26. They say what should happen, not what was seen.

| Fact | Source | Checked in the game |
|---|---|---|
| Comparing a secret string with another string raises | Accord, [issue 799](https://github.com/Finland6738/azeroth-accord/issues/799): an error of the owner's client on 2026-12-20 | **yes**, by that addon; and M2.5 |
| `type()` of a secret gives the type it hides | the same error: the code had just asked for `"string"`; wiki | **yes**, by that addon; and M2.5 |
| Comparing with `nil` raises too | Blizzard's [notes for 12.0.0](https://warcraft.wiki.gg/wiki/Patch_12.0.0/Planned_API_changes): with "another value (Secret or not)" | M2.5: **no**. `== nil` gave `false` and `~= nil` `true` for a secret number, string, boolean and table. Compared with a text, the string raised; the other three answered `false` |
| An addon may keep a secret, pass it to Lua functions, and join it to a text. It may not calculate with it, take its length, index it, call it, use it as a key or, for a boolean, test it: each raises at once | wiki | M2.5: keeping and `tostring` worked for all four; joining and `string.format` worked for a number and a string and raised for a boolean and a table; arithmetic, length, index, call and use as a key raised; a boolean test raised for a boolean only |
| A table that is not secret may hold secrets. It may also be marked so that every field reads as a secret, or so that indexing and going through it raise | wiki | not tried: marked tables |
| `canaccesstable` tells that indexing is allowed. `issecrettable` is true when the table is secret or marked to give secrets | docs | M2.5, for a secret table: `false` and `true`; a marked table not tried |
| `issecretvalue`, `canaccessvalue`, `canaccesstable` exist on Forever, and on other clients of today | docs; wiki | on Forever: yes, M2.5; on other clients: not tried |
| All three are declared as not taking secrets from the code of an addon (`AllowedWhenUntainted`). Read to the letter, they raise on the very values they are for | docs; every wrapper relies on the opposite | M2.5: **they take them**. `issecretvalue` answered `true` and `canaccessvalue` `false`; `canaccesstable` `false` for a secret table |
| `pcall` and `select` take secrets from an addon | **no source found**; every wrapper relies on it | yes: M2.5 |
| The text of an error can be secret | comment in Blizzard's `Blizzard_ScriptErrors.lua` | yes: M2.5 |
| A protected call that is refused raises nothing; `ADDON_ACTION_BLOCKED` or `ADDON_ACTION_FORBIDDEN` comes instead | comments in Accord, Unspoken, Guild Finder; [wiki](https://warcraft.wiki.gg/wiki/ADDON_ACTION_FORBIDDEN): "non-blocking" | yes: M2.5, `ADDON_ACTION_BLOCKED` (`FORBIDDEN` not seen) |
| Both events are declared `SynchronousEvent`. We take it to mean: delivered inside the call | docs | M2.5: `ADDON_ACTION_BLOCKED` came inside the call |
| Their first value may name an addon that did not make the call | the same wiki page | M2.5, one addon on: it named the addon that made the call. 2026-12-27, with the example addon on too: it named another one, which the report does not say. The module does not use that value |

## Decision

`AzerothLib-Safe-1.0`: seven functions, no object, nothing to set. They are called with a **dot**, because none has a state for each
addon and they are often kept in a local (`local Get = Safe.Get`). **None of them ever raises**, whatever it is given.

`what` is a path (`"C_ChatInfo.SendAddonMessage"`) or a function, for example a method: `Safe.Call(frame.Hide, frame)`.
Anything else is `"missing"`, a table with `__call` and a secret function included. Empty parts of a path are skipped.

| Function | Returns |
|---|---|
| `Safe.Find(path)` | what is at the path; `nil` if any part is missing, is not a table or raises, if the value is secret, or if `path` is not a text with a name in it |
| `Safe.Call(what, ...)` | a state, then what the table below says |
| `Safe.Get(what, ...)` | the results without the state, as in `"ok"` and `"secret"`; one `nil` in every other state |
| `Safe.IsSecret(value)` | `true` when the addon cannot read it, else `false`; `false` for `nil` |
| `Safe.Value(value)` | the value (`false` stays `false`), or `nil` when it is secret |
| `Safe.Field(t, key)` | `t[key]`; `nil` when `t` is not a table or cannot be read, when the field is secret or indexing raises |
| `Safe.Copy(t)` | a new table with what can be read, then `true` if nothing was left out, else `false`; `nil, false` when `t` is not a table or cannot be read |

1. **Five states, one meaning each.** They are plain strings: an addon that wants constants writes its own.

   | State | Meaning | What follows it |
   |---|---|---|
   | `"ok"` | it ran, and every result can be read | the results |
   | `"secret"` | it ran, and at least one result is secret | the results, each secret one as `nil` |
   | `"missing"` | there is no function | nothing |
   | `"error"` | it raised | the text of the error, or `nil` |
   | `"blocked"` | the client said during the call that it refused it | the name the client gives the function, or `nil` |

   `restricted` is not used: it means four things today. The text of an error is not searched for words: nobody promises its wording.

2. **`Value` gives the value**, as in five of the addons. The yes or no is `IsSecret`. The name `Readable` is not used, because in
   Prestige it answers yes or no: under the same name `if Readable(v)` would go on working, and be wrong for `false` and `nil`.

3. **What counts as secret.** The three checks are looked up each time.
   - `type(value)` comes first and answers for `nil`: `value == nil` could raise, and the docs do not let `issecretvalue` take `nil`.
   - Then `issecretvalue` must say `false` and `canaccessvalue` `true`; for a table, `canaccesstable` `true` too.
   - **A check that raises, or answers anything else, means secret.** The value is lost, but nothing is read that raises later in the
     addon. Given how the docs declare the checks, it is also the case that must not go wrong.
   - **A check that is missing is not asked.** With none, nothing is secret: such a client has no secret values.
   - `issecrettable` is not asked, though every wrapper but Prestige's does. A table marked to give secrets can be indexed without an error,
     and `Field` and `Copy` look at each field anyway. If it were also true for a table with one secret field, the readable ones would be lost.

4. **`"ok"` speaks of the results, not of what is in a table.** A table may come with `"ok"` and hold secrets; as far as the code shows,
   issue 799 was that. A field of a client's table is read with `Field` or `Copy`.

5. **Results keep their place and their count.** `nil` in the middle and at the end is kept, so `select("#", ...)` is right (`#` on
   a table of results had lost values in Accord). A secret among the results hides itself and nothing else.

6. **No new table, so no second form for fast code.** Up to 40 results `Call` and `Get` go through the results as arguments; above, they may
   use a table, so that a very long list cannot overflow the stack. [The numbers](#cost). Lua cannot give back a table of more than
   about 8,000 values: a longer list with a secret in it comes as `"secret"` with no results.

7. **The function is looked up at each call; only the split path is remembered**, in one table for all addons (at most 500 paths; above,
   split each time). A table of the client may load later, an addon may hook the function, a test may replace it. It costs about
   1.5 µs for each call. Code that wants to save it passes the function, and so decides itself how long to trust it.

8. **Errors.** The caller learns the state and the text, only when the text is a readable string. The module never calls the game's
   error handler and keeps no text. It does not clean it either: a text may hold a path or a name, and whoever shows it must take them out
   (*Report*, M2.4). As with `pcall`, the second value of a failed call is no result: whoever does not look at the state uses `Get`. Since
   errors go nowhere by themselves, `Call` is for functions of the client, not for the addon's own code.

9. **A refused call.** At load the module registers the two events on one frame of its own, each guarded, and counts them. `Call` compares the
   count before and after.
   - **Any refusal announced during the call counts**, whatever addon it names, because the name can be wrong. If another addon hooked the
     function and its hook is refused, the answer is `"blocked"` although the call ran.
   - `"blocked"` wins over the results and over `"error"`. The name is that of the last refusal announced.
   - **`"ok"` does not mean that it was done.** The module cannot know of a refusal announced after the call, of a call the client drops
     without an event, or of a request the server refuses. The event that confirms the action is the addon's to hear.
   - The game may still show its own message about the refusal.
   - Without frames or without the events, `"blocked"` is never answered.

10. **`Copy`.**
    - Kept: texts, numbers, booleans and tables, under a key that is a text, a number or a boolean. Functions, userdata and other keys are
      skipped, and do not count as left out.
    - A secret value or key is left out, and the second result is `false`. A list may then have holes: go through it with `pairs`.
    - Tables inside are copied down to 8 levels, `t` being the first, and at most 20,000 entries are read in all, skipped ones included
      (about 23 ms). Beyond, the rest is left out and the second result is `false`. The addons need 4 levels; the limits are there for a
      frame passed by mistake.
    - A table met twice, or inside itself, is copied once and stays shared.
    - Metatables are neither copied nor followed. A table that raises while it is read gives what was read before, and `false`.

11. **What a newer `MINOR` finds:** the frame, the count and the split paths are fields of the library. Functions kept in a local by
    an addon stay the old ones and go on working with them.

### Left to the addon

- **Which functions exist.** No list goes in, no table of capabilities, no `available` for a feature: `Safe.Find(path) ~= nil` answers.
- **Handing a secret to the game**, for example to a status bar that accepts it. Every result of this module can be read, so there the
  addon calls `pcall` itself.
- Asking in advance: `C_Secrets`, `C_RestrictedActions.CheckAllowProtectedFunctions`, `IsForbidden` of a frame.
- Small filters such as "a text that is not empty" or "a number that is not NaN": one line each, and the addons differ.
- Refusals announced later: three of the addons listen to the events for some seconds after a call.

*Client* (M2.3) says who the player is and what is restricted now. *Safe* says only what happened to one call.

### *Bus*, *Comm* and *Timers* do not use it

Each module needs no other ([ADR 0001](0001-independent-modules-next-to-ace3.md)). *Timers* asks two functions of the client and *Comm* looks
at the four values of a message: a few lines each, less than one more file to embed and an order of loading. *Timers* already takes a check
that raises as "cannot be read". If the game shows that a rule of point 3 is wrong, all three are corrected.

## Cost

The module of step M2.2, measured with Lua 5.1 on a computer, on a fake client, the best of five runs: **not in the game**. The
checks and `type` of the fake client are Lua functions, so the real ones should cost less.

| One call | Cost |
|---|---|
| by path, 1 result | 2.9 µs, 0 bytes |
| by function, 1 result | 1.3 µs, 0 bytes |
| by path, 5 results | 4.9 µs, 0 bytes |
| by path, 5 results, one secret | 5.9 µs, 0 bytes |

| Alone | Cost |
|---|---|
| `pcall` and `IsSecret` written by hand, 1 result | 0.4 µs |
| `Find`, one name / two names | 1.1 / 1.9 µs |
| the same, splitting the path each time | 1.7 / 2.8 µs, about 180 bytes |
| `IsSecret` of a number / a table | 0.4 / 0.5 µs |
| `Copy` of 8 fields / of 10,000 entries | 12 µs / 12 ms |

A thousand calls each second cost about three milliseconds each second. Most of it is the checks: for a path of two names, the path,
the table, the function and each result are asked about. Before the module was built, a form with a new table for each call, as in the
wrappers of today, took 176 to 328 bytes and up to 0.7 µs more than a form without.

## How Prestige moves

It was meant to adopt first; the order is now in [adoption](../roadmap/adoption.md). Its wrapper is `Core/Compat.lua`; the counts are of its main branch on 2026-12-26 and approximate.

| Today | Becomes | Places |
|---|---|---|
| `Resolve(path)` | `Safe.Find` | 7, same name |
| `first(path, ...)` | `Safe.Get` | 77, same name; `Get` gives every result, so in parentheses where only one may pass |
| `field(t, key)` | `Safe.Field` | 48, same name |
| `IsSecret`, `Compat.IsSecret` | `Safe.IsSecret` | 13 and, in other files, 13 more, same name |
| `call(path, ...)`, then `values[2]` | `local _, second = Safe.Get(...)`; `Safe.Call` where the state is used or only "did it run" | **23, by hand** |
| `Compat.Call`, `Compat.Run` | `Safe.Call` | 7 |
| `available` / `restricted` / `missing` / `error` | `ok` / `secret` / `missing` / `error`; new: `blocked` | **10 comparisons, by hand** |
| `Compat.Readable(value)`: yes or no | `not Safe.IsSecret(value)` | 0 in the addon, 3 in its tests |
| `Restrictions.SafeGet(fn, ...)` | `Safe.Get` | 0 in the addon, 11 in its tests |
| `method(frame, name)` | `Safe.Get(Safe.Field(frame, name), frame)` | 1 helper |
| loops over a list of the client | `Safe.Copy`; its second result where they count what could not be read | 6 loops |

About 30 places, and the 6 loops, change by hand; the others keep their name through a `local`. Three things to know:
- the state of a call that raised is now followed by a text;
- its fake client answers `canaccesstable` with `false` for a table with one secret field. The docs say otherwise, and *Safe* would then lose
  the whole table: the fake client is corrected in the same pull request;
- `Player.*`, the realm and the keys wait for *Client*, the timers for *Timers*.

## Tests of step M2.2

The fake client needs secrets that raise when compared, joined, indexed, called, measured or used as a key, while `type` gives the hidden
type. Lua cannot stop `==` between a userdata and a text, nor a userdata used as a key: for these the tests look at the result.

1. **Find:** one name, two, three; a missing table on the path, a value that is not a table, an index that raises; `nil`, `""`, `"."`, a
   number, a secret as path; a value that is secret; a function that appears, is replaced or goes away between two calls; 600 paths.
2. **Call:** each of the five states, by path and by function; `what` that is `nil`, a number, a secret, a table with `__call`; arguments that
   hold `nil` in the middle and at the end.
3. **Results:** none; one `nil`; `nil` in the middle and at the end with their count; `false`; one secret first, in the middle, last; all
   secret; 40, 41 and 300 results, with and without a secret.
4. **Errors:** a text, a table, `nil`, a secret text. The game's error handler hears nothing.
5. **Get:** the results of `"ok"` and `"secret"`; exactly one `nil` for the other three; never a text of an error.
6. **IsSecret, Value:** each check alone, the three, none; each one that raises or answers `nil`; `nil` when `issecretvalue(nil)` raises;
   `Value(false)`.
7. **Field:** a readable field, a secret one, a missing one; a secret key; a table that cannot be read; an index that raises; not a table.
8. **Copy:** nested tables, 8 levels and 9, 20,000 entries and one more; a table inside itself and one met twice; a secret value, a secret
   key, functions and userdata; a table that raises half way; a list with a hole; the original does not change.
9. **Blocked:** either event during the call, with this addon's name, another's, none; with an error too; an event before and one after the
   call; a call inside another; the name of the function secret; no `CreateFrame`, and `RegisterEvent` that raises.
10. **No new table:** a thousand calls with five results, one of them secret, leave no garbage.
11. **A newer `MINOR` over an older one:** one frame, and a `Call` kept in a local before the change still answers `"blocked"`.

## Alternatives considered

- **An object for each addon**, as in *Bus* and *Timers*. It would only carry a function for errors and the name of the addon: the first is
  the second result of `Call`, and the second cannot be trusted.
- **A function of its own for protected calls**, as Accord has. Comparing one number costs nothing, and nobody has to know which functions
  are protected.
- **The text of the last error kept by the module.** It would hold data of one addon where all can read it.
- **`scrubsecretvalues` and `securecopy` of the client.** The first gives no state; how the second treats secrets is not documented. Neither
  exists on a client without secrets.
- **A state for "the client restricts this now".** That is not known from one call: it is *Client*.

## Consequences

- An addon can drop its own guards, its table of split paths and its copies. It keeps its list of functions.
- A field that cannot be read and one that is not there look the same in `Field`: whoever must tell them apart uses `Copy`, or
  `IsSecret(t[key])` where indexing is known to work.
- If the client refused secrets in `pcall` or `select`, the module would raise, and so would every wrapper of today. It is the first
  thing the test addon must try, on a client that gives a secret (M2.5).
- The names of the states and the order of what follows them cannot change after `v0.2.0`.

## In the game, 2026-12-27

Every check of *Safe* passed on WoW Forever, so no rule of the module changes. The secrets were a number from `UnitHealth("player")`, out of
combat too, a string joined to it, and a boolean and a table from `secretwrap`.

- **A secret compared with `nil` does not raise there.** Point 3 asks `type(value)` first, which also answers for `nil`: it stays, and is safe
  on a client that does raise, as Blizzard's notes for 12.0.0 say.
- `pcall` and `select` take secrets, so the first risk of the consequences above is gone on this client.
- Also seen: `C_UnitAuras.GetAuraDataByIndex` raised during a fight, and gave a plain table out of it; `C_Spell.GetSpellCooldown(61304)` gave
  `nil`, in and out of the fight.
- Not tried: a table marked to give secrets, `ADDON_ACTION_FORBIDDEN`, an event that names another addon, any other client.
