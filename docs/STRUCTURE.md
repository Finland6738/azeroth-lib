# How the modules are built

The rules every module follows, for who writes or reviews one. Why a module exists, and what it promises, is in the
[decisions](adr/README.md). A module that needs an exception says so in its own decision.

## Which pattern

| The question | The answer | Pattern | Today |
|---|---|---|---|
| Does each addon have its own? | an object made by `New` or `Open` | **class**: a prototype and one metatable | *Bus*, *Timers*, *Report*, *Store*, *Jobs* |
| Is there only one in the client? | the functions of the library table itself | **shared service** | *Safe*, *Client*, *Comm* |
| Does somebody want to know when it happens? | a function is registered, and called at the change | **observer** | *Bus*, `Client.Listen`, `done` of *Comm* |
| Does the client answer in a way that may raise, be missing or be secret? | one function in front of it, with an answer that can always be read | **facade** | *Safe*, *Client* |
| Is something started that may have to stop? | a handle with `Cancel` | **handle** | *Timers*, *Comm*, *Jobs* |
| Does an addon differ in one point? | an option with a value or a function; never a copy of the module | **strategy** | `cleanError`, `check`, `names` |
| May it fail half way? | work on a copy, then write it whole or not at all | **transaction** | *Store* |

**No inheritance.** No class here is a kind of another. What two classes share is a value or a function given as an option.
A pattern is used where it answers a question of the table, and not to have it.

## A module

1. **One job, one folder, one file**, `AzerothLib-Name-1.0`, with an `.xml` that loads it. If its job needs an "and", it is two modules.
2. **It needs no other module**, only LibStub (and ChatThrottleLib for *Comm*). An addon joins modules by its own code.
3. **It writes no global.** What an addon can reach is what `LibStub` returns. What is private is `local`; a private function that a newer copy must
   replace starts with `_`.
4. **It knows no addon**: no name, no text for the player, no setting, no saved variable.
5. **The order of the file:** the functions with their options and the rules; `MAJOR, MINOR`; locals; limits, as named constants; state that a newer copy
   finds; helpers; the public functions.
6. **Nothing runs when nobody asked**: no timer, no visible frame, no event without a listener, unless the header says which and why.

## A class

```lua
lib.prototype = lib.prototype or {}
lib.meta = lib.meta or { __index = lib.prototype }
local Bus = lib.prototype

function lib:New(name, opts)
	return setmetatable({ name = tostring(name), listeners = {} }, lib.meta)
end

function Bus:On(event, fn) end
```

- **One prototype, one metatable, both kept in the library table.** A newer copy fills the same prototype, so the objects already made get its methods.
- **The state is in the object**, made whole by its constructor: every field is there from the start, or named in a comment there.
- **Two objects share only the code.** No list of all objects, unless they must meet (in *Jobs* they share the time of a frame); the file then says why.
- The fields an addon may read are in the header and in the manual. The others may change.

## A shared service

- Its state is in the library table, with `lib.x = lib.x or {}`, so that a newer copy goes on with it. The header says what each field holds.
- One addon must not be able to break it for another: arguments are checked, callbacks run protected, and what one addon registers only it can take away.

## Errors

| What went wrong | What the module does |
|---|---|
| The addon gave wrong arguments | `error("AzerothLib-Name-1.0: Function: what is wrong", 2)`, in the line of the addon |
| The client raised, was silent, or gave a secret value | an answer that says so; never an error |
| What is in a file or comes from another player is wrong | the same: never an error |
| A callback of the addon raised | it runs in `xpcall`; the others go on; each distinct text goes once to the game's handler, and only so many of them |

A module whose decision says otherwise (*Safe*, *Client* and *Report* never raise, whatever they are given) says it in its header.

**A secret value** is never compared, joined, measured or used as a key before it is known that it can be read; `type()` may be asked. A check that raises, or answers
neither yes nor no, means secret. Each module has its own copy of that check, because each works alone: the copies answer the same.

## Names and answers

- Functions and methods start with a capital (`Open`, `SetAside`), fields and options with a small letter (`readOnly`, `maxFailures`). `New` makes an object; `Open` one on
  something that exists.
- An answer that may be missing is `nil` and then the reason, a short word such as `"wait"`. Reasons are part of the promise, as names are.
- Limits have a name and a reason, and what is over a limit is counted or said, never lost in silence.

## A newer copy over an older one

In the game the newest copy serves every addon, also those written for an older one. So names, arguments, answers and the meaning of kept fields do not change after
the version that promised them; an addition is an option or a new function; and each module has a test that loads the newer file while the older one is in use.

## What does not follow this yet

Found by reading the modules side by side on 2026-12-27. The [review M6.1](roadmap/M6-stable.md) corrects each one or writes why it stays.

- *Bus*, *Timers* and *Jobs* ask only `issecretvalue`; *Safe*, *Client*, *Report* and *Store* also ask `canaccessvalue` and `canaccesstable`. No test compares the copies.
- *Comm* sends an error of a callback to the game's handler each time, not once for each text, and keeps no list of errors.
- *Report* is the longest file, more than twice most of the others: to see whether it has two jobs.
