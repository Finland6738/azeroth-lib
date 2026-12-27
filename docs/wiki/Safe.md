# Safe

`AzerothLib-Safe-1.0` calls a function of the client that may be missing, raise an error, be refused, or give *secret values* that an
addon cannot read. You learn what happened, and you get nothing that raises later in your code.

```lua
local Safe = LibStub("AzerothLib-Safe-1.0")

local state, name, realm = Safe.Call("UnitName", "player")
if state == "ok" then print(name, realm) end

local now = Safe.Get("GetTime")      -- nil when the client cannot say
```

> Checked on WoW Forever with one client: see [What is not known](#what-is-not-known). **Its names are fixed only from `v0.2.0`**:
> until then they may change. The full rules, and their sources, are in
> [ADR 0006](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0006-safe-calls-with-a-state.md).

## Functions

Call them with a **dot**: there is no object to make. `what` is a path, such as `"C_ChatInfo.SendAddonMessage"`, or a function, for
example a method: `Safe.Call(frame.Hide, frame)`.

| Call | Returns |
|---|---|
| `Safe.Call(what, ...)` | a [state](#states), then what the state says |
| `Safe.Get(what, ...)` | the results alone, in `"ok"` and `"secret"`; one `nil` in every other state |
| `Safe.Find(path)` | what is at the path; `nil` if it is not there or cannot be read |
| `Safe.IsSecret(value)` | `true` when the addon cannot read the value; `false` for `nil` |
| `Safe.Value(value)` | the value (`false` stays `false`), or `nil` when it is secret |
| `Safe.Field(t, key)` | `t[key]`; `nil` when it cannot be read, or `t` is not a table |
| `Safe.Copy(t [, max])` | a new table with what can be read, then `true` if nothing was left out, else `false` and [why](#copies); or `nil, false` |

**No function of the module raises**, whatever you give it. A path is looked up at every call, so a table that loads later is found. In
code that runs very often keep the function and pass it: you then decide how long to trust it.

## States

| State | Meaning | What follows it |
|---|---|---|
| `"ok"` | it ran, and every result can be read | the results |
| `"secret"` | it ran, and at least one result is secret | the results, each secret one as `nil` |
| `"missing"` | there is no function | nothing |
| `"error"` | it raised | the text of the error, or `nil` |
| `"blocked"` | the client said during the call that it refused it | the name the client gives the function, or `nil` |

Results keep their place and their count, `nil` in the middle and at the end included. Errors are not sent to the game's error
handler and are not kept: use `Call` for functions of the client, not for your own code. The text may hold a path or a name: clean it
before you show it.

## What "ok" does not mean

- **That it was done.** A refusal announced after the call, a call the client drops without an event, or a request the server refuses
  cannot be seen. Listen to the event that confirms what you asked for.
- **That a table in the results can be read.** It may hold secret values: read it with `Field` or `Copy`.

`"blocked"` can also come for a call that ran, when another addon hooked the function and its hook was refused. Without frames or
without the two events (`ADDON_ACTION_BLOCKED`, `ADDON_ACTION_FORBIDDEN`) it never comes.

## Secret values

A value is secret when the client's checks do not clearly say it can be read. A check that raises, or answers anything but yes or no,
also means secret. On a client without the checks nothing is secret.

```lua
local Safe = LibStub("AzerothLib-Safe-1.0")
local info = { name = "Hearthstone", count = 1 }          -- as a table the client gives

local count = Safe.Field(info, "count")
local copy, whole = Safe.Copy(info)
```

- `Field` cannot tell a field that is not there from one that cannot be read. `Copy` can: its second and third results.
- `Copy` keeps texts, numbers, booleans and tables, under a key that is a text, a number or a boolean. Functions and userdata are
  skipped. A secret is left out, so a list may have holes: go through it with `pairs`.
- Some widgets of the game accept a secret value. Every result of this module can be read, so there call `pcall` yourself.

## Copies

`Copy` goes 8 levels deep, the table you give included, and reads at most `max` entries in all: 20,000 when you do not say. When something
is left out the second result is `false`, and the third says why:

| Third result | Meaning |
|---|---|
| `"secret"` | a value or a key cannot be read |
| `"error"` | a table raised while it was read |
| `"limit"` | too many entries, or too many levels. What was not reached may hold secrets too |

With more than one reason you get the lowest of this table.

```lua
local Safe = LibStub("AzerothLib-Safe-1.0")
local saved = { sound = true, volume = 5 }

local copy, whole, why = Safe.Copy(saved, 100000)
if not whole then print("not all was copied: " .. (why or "it is no table that can be read")) end
```

## From a pcall of your own

```lua
local function itemCount(id)
    if not C_Item or type(C_Item.GetItemCount) ~= "function" then return nil end
    local ok, count = pcall(C_Item.GetItemCount, id)
    if not ok or (issecretvalue and issecretvalue(count)) then return nil end
    return count
end
```

With the module:

```lua
local Safe = LibStub("AzerothLib-Safe-1.0")
local function itemCount(id) return (Safe.Get("C_Item.GetItemCount", id)) end
```

## What is promised

From `v0.2.0`, in the sense of [[Versions and Compatibility|Versions-and-Compatibility#what-is-promised]]:

| | |
|---|---|
| Functions | `Find`, `Call`, `Get`, `IsSecret`, `Value`, `Field`, `Copy`, with their arguments and what they return |
| Fixed words | the states `"ok"`, `"secret"`, `"missing"`, `"error"`, `"blocked"`; the reasons of `Copy` `"secret"`, `"error"`, `"limit"` |
| Not promised | every field of the library; the text after `"error"`; how many levels and entries `Copy` reads when you do not say |

## If your addon already has a wrapper

- **The states are five plain texts.** There is no `restricted`, and the text of an error is not searched for words: a call that the
  client refuses with an error is `"error"`.
- **`Value` gives the value.** If yours answered yes or no, write `not Safe.IsSecret(value)`.
- **`Get` gives every result.** Where only one may pass, as in the last argument of a call, put it in parentheses.
- **After `"error"` comes the text**, not a result. Whoever does not look at the state uses `Get`.
- **Your fake client** may answer `canaccesstable` with `false` for a table with one secret field. The client's documentation says
  otherwise, and `Safe` would then lose the whole table.
- **Which functions exist stays yours.** `Safe.Find(path) ~= nil` answers for one of them.

## Cost

No table is made for up to 40 results. On a computer, with a fake client, a call by path takes about 3 µs and one by function about
1.3 µs, most of it the checks for secrets. It was not measured in the game:
[the numbers](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0006-safe-calls-with-a-state.md#cost).

## What is not known

Seen on WoW Forever with one client (2026-12-27), where every check of the module passed:

- `pcall`, `select` and the three checks accept secret values from an addon;
- a refused protected call sends `ADDON_ACTION_BLOCKED` while the call runs. With two addons that carry AzerothLib on, the event named another addon than the one that
  made the call, so do not count on that name. `Safe.Call` does not use it;
- a secret compared with `nil` does **not** raise there: `== nil` is `false`, also for a secret. A secret string compared with a
  text raises. Ask `Safe.IsSecret`, never `== nil`.

Not checked:

- any other client: which have the checks, and what their secret values do. Blizzard's notes for 12.0.0 say that a comparison with
  `nil` raises;
- a table marked to give secrets, and the event `ADDON_ACTION_FORBIDDEN`;
- what is secret in a fight inside an instance, in an encounter or in PvP. In a party dungeon the player's own name and guild were not secret.
