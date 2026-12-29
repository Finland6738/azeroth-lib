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
| Is something started that may have to stop? | a handle, which can be cancelled | **handle** | *Timers*, *Comm*, *Jobs* |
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
| A callback of the addon raised | it runs in `xpcall`; the others go on; each distinct text goes once to the game's handler, and only so many of them (in *Comm* [each time](#what-differs-and-stays)) |

A module whose decision says otherwise (*Safe*, *Client* and *Report* never raise, whatever they are given) says it in its header.

**A secret value** is never compared, joined, measured or used as a key before it is known that it can be read; `type()` may be asked. A check that raises, or answers
neither yes nor no, means secret. Each module has its own copy of that check, because each works alone: it is written the same in all of them, and `Tests/test_together.lua` compares the texts and the answers.

## Names and answers

- Functions and methods start with a capital (`Open`, `SetAside`), fields and options with a small letter (`readOnly`, `maxFailures`). `New` makes an object; `Open` one on
  something that exists.
- An answer that may be missing is `nil` and then the reason, a short word such as `"wait"`. Reasons are part of the promise, as names are.
- **One name for one thing.** `errors` is a list, `errorCount` the number of all that came, `Count` how many there are now, `message` the text of an entry, `kind` its sort;
  `max…` is a limit an addon may set. `onError`, `cleanError`, `quietErrors` and `onMeasure` mean the same wherever they are.
- Limits have a name and a reason, and what is over a limit is counted or said, never lost in silence.

## A newer copy over an older one

In the game the newest copy serves every addon, also those written for an older one. So names, arguments, answers and the meaning of kept fields do not change after
the version that promised them; an addition is an option or a new function; and each module has a test that loads the newer file while the older one is in use.

## Side by side

The eight modules were compared in the [review M6.1](roadmap/M6-stable.md) (2026-12-27): every function, option, field, answer and reason, as they are in the part *What is promised* of
each page of the [manual](wiki/Home.md). *Bus*, *Comm* and *Timers* were released, so nothing an addon can notice changed there.

### What was made the same

| Before | Now | Why |
|---|---|---|
| `Report:Errors()` gave two numbers | `Report:Count()` | `Count` is the number in *Bus* and *Jobs* |
| `Report:List()` | `Report:Errors()` | `errors` is the list elsewhere, and "list" did not say of what |
| `text` in an entry of that list, and in `store.problems` | `message` | it is `message` in the lists of *Bus*, *Timers* and *Jobs* |
| options `errors`, `lines`, `limit` of *Report* | `maxErrors`, `maxLines`, `maxBytes` | the limits of *Comm* and *Timers* are `max…`; `errors` was an option here and a list elsewhere |
| `Client.Find` | `Client.SavedKey` | `Safe.Find` looks up a path; this one answers a key |
| `Jobs:New` took any name | it raises when the name is no text, or is empty | an addon is its name there: two without one would share one part of the frame |
| *Bus*, *Comm*, *Timers* and *Jobs* asked only `issecretvalue` | the three checks, as the others | what one module hides another one showed |
| three ways to keep the text of an error | one, in *Bus*, *Timers* and *Jobs* | an error without a readable text became another error; `DebugLines` showed half of a name that was cut, which *Report* cannot hide |

### What differs, and stays

| What | Where | Why |
|---|---|---|
| An error of a callback goes to the game's handler **each time**, with no list, no `cleanError` and no `quietErrors` | *Comm* | released: an addon that listens to the game's handler would lose errors. `onError`, added at the gate M6.3, comes before it and takes nothing away. They come with a message, not at each frame. *Client*, which looks each second, sends each text once |
| Called with a colon, though there is one for all | *Comm* | released. *Safe* and *Client* have a dot because their functions are kept in locals |
| A handle has no methods, and is given to `Comm:Cancel` | *Comm* | released; `Cancel` there may answer "too late", so it is a question to the module |
| `Stats` and not `DebugLines` | *Comm* | numbers for an addon to read, not lines for a person |
| `false` for wrong arguments, where others raise | `bus:On`, `Client.Listen`, `Report:Add`, `Comm:Register` | released, but for `Listen` and `Add`, of modules that never raise. `Register` adds the reason, because each asks for something else |
| The same function a second time: `false`, or `true` | `bus:On`; `Client.Listen` | `On` answers "was it added?", and is released; `Listen` answers "does it listen now?", as calling it again with `true` tells everything again |
| The newest error is the last of the list, or the first | `errors` of *Bus*, *Timers*, *Jobs*; `Report:Errors()` | the first are the kept lists, which grow at the end. The other is made when asked, for a window or the chat, in the order of the report |
| `nil` without a reason | *Timers*, *Jobs*; most of *Safe*; `Restricted`, `IsPlayer` and `SavedKey` of *Client*; `Comm:Stats` | it means one thing in each: the client cannot do it, it cannot be read, it is not known, there is no such key, the prefix is not registered |
| `nil, false` | `Safe.Copy` | the second result says whether all was copied, also when nothing was |
| `onError` has a third argument, the stack | *Jobs* | the stack is in the coroutine of the job, which only the module has |
| A wrong `maxFailures`, or a wrong option of *Report*, counts as missing; a wrong `hold`, `maxMs` or option of *Store* raises | *Timers*, *Report*; *Jobs*, *Store* | without the first two the addon still does its work; without the others it would do something else |
| A `cleanError` that raises leaves the text as it was | *Bus*, *Timers*, *Jobs* | released. A report cleans it again |
| `accept` that raises reaches who called `Emit` | *Bus* | released |
| Two ways to stop a job, and two words: a job is *held* by the option `hold`, and *paused* with its group by `SetPaused` | *Jobs* | with the first the module asks, for one job; with the second the addon says, for many, and they cost nothing meanwhile |
| A key is a text; elsewhere any value | `key` of *Comm* | released; it is joined to the name of the lane |
| The sections of `DebugLines` are sorted; those of *Jobs* are in the order of the work | *Bus*, *Timers*; *Jobs* | in *Jobs* the order is what one looks for |

**Report is the longest file, and has one job:** a text that can be posted in public. More than half of it hides paths and names. Taken out, that part would be a module that nobody uses alone, and the
promise of a report would depend on each addon joining the two rightly. Who wants only the hiding has `report:Clean`.

**Known, in released modules, and left:** `Trap` of *Bus* and *Timers* is private and has no `_`; `Comm:Register` does not look at the values of its options; options
that are no table raise inside *Bus*, *Timers* and *Comm*, not in the addon's line; `Comm:Send` does not ask whether what it gets is secret, and raises inside; `Comm.Frame` is called with a dot.

### Together

`Tests/test_together.lua` runs three addons that use all the modules at once, in both orders of loading: alone, with the files of `v0.1.0` loaded before, after and while all work, and
with newer copies loaded while all work. Each addon must see the same. It also compares the manual with the code: no function or option without a promise, and none promised that is not there.
A new module, function or option is added there.

**Nothing is known that does not follow these rules.** What is found later is written here, with who corrects it.
