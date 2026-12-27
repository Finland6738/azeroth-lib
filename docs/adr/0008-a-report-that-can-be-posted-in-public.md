# 0008. A report that can be posted in public

- Status: Accepted (built in step M2.4; checked on WoW Forever with one client on 2026-12-27, step M2.5); "Names" and "The functions" amended by [ADR 0009](0009-what-the-addons-need-before-the-names-are-kept.md)
  (2026-12-27: `List`, `keep`, why a report is withheld, the word before a name).
  Names amended by the [review M6.1](../STRUCTURE.md#side-by-side) (2026-12-27): `Errors()`, the two numbers, is `Count()`; `List()` is `Errors()`, and its entries have `message`; the options `errors`, `lines` and `limit` are
  `maxErrors`, `maxLines` and `maxBytes`; a list of more than 20,000 names withholds the report
- Date: 2026-12-26

## Context

A player who finds a bug pastes a text in a public issue. In several of the owner's addons that text could show the name of the player's game
account, and two of them have just corrected it, each in its own way. [ADR 0004](0004-small-modules-for-the-behaviour-of-the-client.md) left
*Report* as the last module of M2.

Six of the owner's addons were read on their main branch: Threatwarden, Prestige, Accord, Unspoken, Guild Finder and Finland Dragon Credit
Points. They are GPL-3.0; their needs and cases were taken, not their code. All names here are invented.

What they do, by reading their code:

- **The message after a path is lost.** The rule of Prestige, Accord and Guild Finder takes a path together with the words that follow it, up to
  a `:`, a quote or a `|`, or stops at the first space. Run on Prestige's rule, `cannot open D:\Games\file.lua because it is locked` becomes
  `cannot open <path>`.
- **A part of a user name can stay**, when the path is shortened or the name holds a space or an apostrophe: `D:/Games/Jane O'Neil/x.lua` becomes
  `<path>'Neil/x.lua`.
- One addon prints its errors as they are; one removes quoted texts and only the folders up to `AddOns/`.

### Facts about the client

"Wiki" is [warcraft.wiki.gg](https://warcraft.wiki.gg), read on 2026-12-26. "Yes" means that somebody saw it: an addon's record, or the check of
this library in the game, "M2.5" (2026-12-27, WoW Forever 1.60.1, build 71619, one client).

| Fact | Source | Checked in the game |
|---|---|---|
| An error names its file relative to the game, with forward slashes: `Interface/AddOns/Addon/Folder/File.lua:12:` | Accord, issues [552](https://github.com/Finland6738/azeroth-accord/issues/552), [571](https://github.com/Finland6738/azeroth-accord/issues/571), [799](https://github.com/Finland6738/azeroth-accord/issues/799) | **yes**, by that addon; and M2.5 |
| The lines of a stack are relative to the addon's folder (`Core/File.lua:168 in function <Core/File.lua:168>`), and `[C]: ?` | the same issues | **yes**, by that addon; M2.5 saw another form: `[Interface/AddOns/Addon/File.lua]:12: in function <Interface/AddOns/Addon/File.lua:10>`, and `[C]: ?` |
| Lua shortens a long name of a file with `...` at its start | Lua 5.1, seen on a computer | yes: M2.5 |
| A path shortened in the middle | **no source found** | not seen |
| The client writes an absolute path in a text | **no source found**. A program outside the game, or an addon, can | none seen in M2.5 |
| Saved variables are in `WTF/Account/<account>/SavedVariables/`, and for a character in `WTF/Account/<account>/<realm>/<character>/SavedVariables/` | wiki, [SavedVariables](https://warcraft.wiki.gg/wiki/SavedVariables) | seen on the computer of M2.5: the account's folder is one word in capital letters; inside it a folder of two digits, where other clients have the realm; inside that, one folder for each character, `first name-surname` |
| The name of a Battle.net friend is a code such as `\|Kq1\|k`: the game draws the name, an addon reads only the code | wiki, [UI escape sequences](https://warcraft.wiki.gg/wiki/UI_escape_sequences) | yes: M2.5 |
| A link is `\|Htype:data\|h[text]\|h`; a link to a player holds the name in its data, a `unit` link of the combat log holds GUID and name | wiki, [Hyperlinks](https://warcraft.wiki.gg/wiki/Hyperlinks) | M2.5: the link `GetPlayerLink` gives has this form |
| The text of an error can be secret | [ADR 0006](0006-safe-calls-with-a-state.md) | yes: M2.5 |
| A wrapper of the game's error handler can make the client name the wrapping addon for work that is not its own | Accord, issue 571, its analysis | not tried |

## Decision

`AzerothLib-Report-1.0`: one object for each addon, six functions on it, **no window**, nothing saved, no frame, no event, no timer. The text goes
to the addon.

### What never is in a report

1. The name of the game account, and the name of the user of the computer, **in a path**.
2. Any path outside the addons' folder.
3. The names of characters, realms and guilds that the addon gives.
4. BattleTags, player GUIDs, names inside links to players and in `|K` codes.

### What cannot be promised

The module reads text; it does not know who anybody is. These stay:

- **A name the addon did not give**, inside a free text: another player in a line of chat, or the account's or the computer's user name outside a path;
- another way of writing a given name: a nickname, a short form, a letter outside ASCII in another case, a name glued to letters (`AnnaFrame`), a
  name of one letter;
- a path in a form of point "Paths" below that is not there: a part of a path without any slash, a relative path outside the addons' folder that does not
  go through `WTF/Account` or `Account/`, a path that starts at a slash whose first folder holds a space and is no home folder;
- anything else that is private and no name: what a player said, what an item is called. The addon must not log it.

The manual says this in the same words.

### One object for each addon

As *Bus*: errors, log, sections and names are one addon's. A shared store would mix two addons' errors in one report, and one list of names would
hide words in another's. A newer `MINOR` takes over the objects already made.

### The functions

`report = LibStub("AzerothLib-Report-1.0"):New(name [, opts])` always returns an object. **No function raises**, whatever it is given.

| Function | Returns |
|---|---|
| `report:Error(err [, stack])` | how many times this text has come: 1, 2, ...; `nil` when not called on a report |
| `report:Log(text)` | nothing |
| `report:Add(title, fn)` | `true`; `false` when `title` is no text or is empty, or `fn` is no function, or one is secret |
| `report:Errors()` | how many different errors are kept, and how many errors came in all; `0, 0` |
| `report:Clean(text)` | the text without paths and names; `"<withheld>"` when the names cannot be had; `""` |
| `report:Text()` | the report; `""` |

The last value of each row is the answer when the function is not called on a report. A value that is no text is taken as one: a number or a boolean as
written, a secret as `<secret>`, anything else as its type, `<table>`. No metamethod of it runs.

| Option | Default | |
|---|---|---|
| `version` | none | the version of the addon |
| `names` | none | a list of names, a set `{ [name] = true }`, or a function that gives one |
| `errors` | 10 | different errors kept, 1 to 100 |
| `lines` | 100 | lines of the log, 0 to 1000 |
| `limit` | 30000 | bytes of the whole report, 1000 to 200000 |

An option of another type counts as missing, but for `names`: one that is no list and no function, or is secret, withholds everything.

### Paths

A path is looked for only at a slash, of either kind. One that starts in the addons' folder is kept from `Interface` or `AddOns` on: it says which file
failed. All the others go, and **the text after them stays**.

| In | Out |
|---|---|
| `Interface/AddOns/MyAddon/Core.lua:3:` | the same |
| `D:\Games\World of Warcraft\_forever_\Interface\AddOns\MyAddon\Core.lua:3:` | `Interface\AddOns\MyAddon\Core.lua:3:` |
| `...aft/_forever_/Interface/AddOns/MyAddon/Core.lua:3:` | `Interface/AddOns/MyAddon/Core.lua:3:` |
| `...face/AddOns/MyAddon/Core.lua:3:` | the same |
| `cannot read /Users/<name>/notes.txt: Permission denied` | `cannot read <path>: Permission denied` |
| `/home/<name>/.wine/drive_c/x:`, `~/Games/x.lua:1:`, `\\NAS\Jane Doe\x.lua:1:` | `<path>:`, `<path>:1:` |
| `cannot open 'D:/Jane O'Neil/My Stuff' now` | `cannot open '<path>' now` |
| `D:/Games/Jane Doe/old.txt is bad` | `<path> is bad` |
| `cannot open D:/Games/Jane Doe/My Stuff and stop` | `cannot open <path>` |
| `D:/WoW/WTF/Account/ZORBLAX#1/SavedVariables/MyAddon.lua:7:` | `WTF/Account/<account>/SavedVariables/MyAddon.lua:7:` |
| `WTF\Account\ZORBLAX\Vex Marsh\Quibble\SavedVariables\MyAddon.lua` | `WTF\Account\<account>\<realm>\<character>\SavedVariables\MyAddon.lua` |
| `.../ZORBLAX/SavedVariables/MyAddon.lua:7:` | `.../SavedVariables/MyAddon.lua:7:` |
| `...Jane Doe/x.lua:1:` | `.../x.lua:1:` |
| `Interface/Icons/INV_Misc_Coin_01`, `use /reload, or /help`, `3/4`, `http://...` | the same |

**Where a path ends.** At a `:`, a `"`, a `|`, `<`, `>`, `*`, `?`, a tab or a new line; at the end of a file name whose extension is known, when no
further slash says that it was a folder; at the closing quote of a path in quotes. **A folder that none of these ends takes the rest of its line**:
a folder's name can hold any words, and between losing a word and showing a name, the word is lost.

Also removed, before the paths: colour codes and control characters, a link keeps only its shown text, a link to a player and a `|K` code become
`<name>`, a player GUID becomes `<guid>`; after the paths, `Name#1234` (four digits or more) becomes `<battletag>`.

### Names

The list is asked **each time** a report or a `Clean` is made: a realm that comes late, or a guild joined meanwhile, is hidden in what was kept before.
The function returns a list, empty when it has no name yet. When it raises, returns no table or a secret one, **the whole report is withheld** but
for its first two lines: a report without its names list would look clean and not be.

- A name is cut at `-` and `/` (`Name-Realm`, `Realm/Guild`). Each part is found in any case of its ASCII letters, as written, without spaces and
  apostrophes, and with `-` for a space; the two parts of a name written together are found too. A trailing `#1234` is also left out.
- Each word of a name with spaces is found on its own, as written and only when it starts with a capital: `The` of a guild does not take every `the`.
- A name is found at the start of a word and when no letter follows: `Anna` is not found in `Annamaria`, and is found in `Anna's` and `Anna_2`.
- A word next to a name, the way a surname or a realm is written (`Anna Farshore`, `Anna-Farshore`), goes with it. So a capitalised word after a
  name is sometimes lost.
- A name that is a common word is hidden everywhere it stands as that word. A name of one byte is not looked for.
- Lua's classes of letters follow the locale of the computer, so the bytes are spelled out: capitals outside ASCII are recognised for the Latin and
  Cyrillic letters of UTF-8.

Each name becomes `<name 1>`, `<name 2>`, ... in the order in which they first appear in the report. The same name, however written, has the same
number in one report, so two players can still be told apart; no number is kept from a report to the next.

### Errors

- The same text counts once: how many times, the first and the last. Times are seconds since `New`, from `GetTime`; without a clock there is none.
- 10 different ones are kept. When there is no room, the one that came longest ago makes it; the total goes on counting.
- A stack is kept only when the caller passes one, and only that of the first time. The module does not take one itself: it cannot know which
  function it is being called from.
- Of a huge text 4000 bytes are kept, and two errors that are equal up to there are one. The report shows 1000 bytes of the message and 1500 of the
  stack, and drops the end of a text that was cut: it may be half a name.
- **A secret text** is counted and never read, compared or kept: all of them are one entry, `<secret>`. A stack that can be read is kept.
- **Cleaned when it is read**, not when it is stored. A name may not be known at the time of the error, and nothing is paid when nobody asks. So the
  raw text is in memory until the session ends: the module saves nothing, and no function gives it back uncleaned.

**The module does not replace the game's error handler and registers no event.** There is one handler for the whole client, other addons wrap it
too, a wrapper can make the client blame the wrapping addon, and it would bring the errors of others into the report. The addon passes its own:

```lua
local function onError(err) report:Error(err, debugstack and debugstack()) end
local bus = LibStub("AzerothLib-Bus-1.0"):New("MyAddon", { onError = onError })
local timers = LibStub("AzerothLib-Timers-1.0"):New("MyAddon", { onError = onError })
xpcall(work, onError)
```

### The log

A ring of 100 lines, **no levels**: a level is a filter for reading, and the addon that wants one decides what it passes. A line is kept as it
comes, at most 1000 bytes: no format, no table made for it, nothing read but the clock. `Log` costs the same whether a report is ever asked.

### The report

```
MyAddon 1.4.0
client 1.60.1, build 71619, interface 16001

== Errors: 2 different, 3 in all ==
x2 from 12 s to 31 s: Interface/AddOns/MyAddon/Core.lua:40: attempt to index a nil value
    Core.lua:40: in function <Core.lua:38>
x1 at 20 s: <name 1> did not answer

== Settings ==
sound = on

== Log ==
[3 s] login
[19 s] asked <name 1>
```

- The header is the name and version of the addon, and the client from `GetBuildInfo`, `?` where it does not say. **Nothing about the player goes in by
  itself**, and no date: the same input gives the same text.
- Errors, the latest first. Then the sections in the order of `Add`; adding a title again replaces its function and keeps its place. Then the log.
- A section's function returns a list of lines (in the order of its numbers) or one text. `nil` or `false` leaves the section out, `{}` shows
  `(nothing)`, a function that raises shows `error: ` and its message, a secret shows `<secret>`. Everything, the titles too, is cleaned.
- At most `limit` bytes. The log gets what is left, the newest lines first, and says how many older ones are not there. A report that is too long is
  cut at the end of a line and says so.

### Independence

Only LibStub. The check for secrets is the one of *Safe*, written again: a check that raises or answers nonsense means secret.

### Left to the addon

The window and its buttons, translations (the few words of the report are English, as the issue they are pasted in), saved variables, wrapping the
game's error handler if it wants to, levels, and **what it logs**.

## Cost

Lua 5.1 on a computer: **not in the game**.

| | Time |
|---|---|
| `Clean` of 100 kB, six shapes of text, 10 names / 1000 names | 36 to 175 ms / 104 to 253 ms |
| building the list of 1000 names, at each `Clean` and `Text` | 80 ms |
| `Text`: 10 errors of 200 bytes with stacks of 600, 100 lines of 80, 10 names (18 000 characters) | 12 ms |
| `Text`: 10 errors and stacks of 4000 bytes, 100 lines of 1000, 1000 names (127 000 characters) | 200 ms |
| `Log` | 1.2 µs, no memory |
| `Error`, a text already kept / a new one with 10 kept | 1.6 µs / 4 µs |

The time grows with the length of the text: 24 hostile shapes (slashes, dots, quotes, half links, names) were run at 50 and 400 kB. `Clean` is made
for a text that goes to the public, not for each frame.

## How Prestige moves

Its file is `Core/Diagnostics.lua`, read on its main branch (`4c7278d`).

| Today | Becomes |
|---|---|
| `Diag.CleanError(message)`, also in `Core/Export.lua` | `report:Clean(message)` |
| `Diag.Record(message)` | `report:Error(message, stack)` |
| `Diag.Errors()` | `report:Errors()`, numbers only: the list is in the report |
| `Diag.ClearErrors()` | no function: only its tests call it, and they can make a new report |
| `Diag.Install()` | stays in the addon, and calls `report:Error` |
| `Diag.Redact(text)`, `knownNames` | `names = knownNames` as a function that returns the names alone |
| `errorLines`, `Diag.Collect()` | built in; `addon:AddDebugSection(title, fn)` calls `report:Add(title, fn)` |
| `headerLines()` | the built-in header, and a section for locale, realm type and switches |
| `Diag.Report()` | `report:Text()` |
| `Diag.Show`, `Diag.ShowText`, the box | stay |
| `Log.Debug` to `Log.Error`, with areas and levels | stay; its "Log" section stays too, or `Log.Warn` and `Log.Error` also call `report:Log` |

## Tests of step M2.4

`Tests/test_report.lua`: every form of path crossed with invented accounts, users, characters, realms and guilds (spaces, apostrophes, accents,
characters that mean something to Lua's patterns), in both slashes: **no name is left, the message is, and cleaning twice changes nothing**; the
cases of the addons' own tests with invented names; how names are matched and numbered; errors with their count, room, secrets and huge texts; the
log; sections that raise or give secrets; the limit; odd values of every type given to each function, a client without clock, build or checks; 100 kB
in under 2 s for hostile shapes; a newer `MINOR` over an older one; the errors of *Bus*, *Timers* and `xpcall` passed in.

In the same step, *Bus* (`MINOR` 2) and *Timers*: a secret text of a listener's or callback's error made their own handling raise inside the message
handler, and they recorded that error instead. They now keep `<secret>`.

## To check in the game (M2.5)

On a client with realms and on Forever.

1. What the text of an error looks like, from a short and from a very long path, from `loadstring` and from a saved variables file that cannot be read.
   **Does the client ever write an absolute path, or `...`, and where?**
2. `debugstack()` called from `onError` of *Bus* and *Timers* and from an `xpcall` handler: what it gives.
3. On Forever, the folders under `WTF\Account`: how the account's folder is named, and where a surname goes.
4. With the names of `Client` given as `names`: are the names in the game's own error lines hidden, with a surname and with a realm?
5. An error whose text is secret: it is counted as `<secret>`, nothing raises, and what its stack shows.
6. What a link to a player and a `|K` code look like in a text.
7. How long `Text()` takes with a full log and the names of a real guild.
8. A report of a test, pasted in an editor: search it for the account, the character, the realm and the guild.

## Alternatives considered

- **Cleaning when a text is stored.** It keeps no raw text, but misses a name learned later and is paid at every line of the log.
- **Replacing the game's error handler, or listening to its events.** See "Errors".
- **Asking *Client* for the names.** The module would need it, and would hide the player only; the addon knows which others it has.
- **Removing every quoted text.** It hides names and most of what an error says.
- **`<character 1>`, `<realm 1>`, `<guild 1>`.** It needs a list with kinds, and a wrong kind is one more mistake; a number tells two names apart.
- **One report for all addons.** See "One object for each addon".
- **Withholding only the names when the list cannot be had.** There is no such thing: without the list they cannot be found.

## Consequences

- An addon can drop its rules for paths and names and its ring of errors. What it keeps is its window and what it logs.
- The rules are a promise in one direction only: **a word may be lost**. A change of a rule that loses fewer words is a new `MINOR`.
- From `v0.2.0` the names of the functions and options are fixed, not the form of the report: nobody should read it with code.
- If the game shows a form of path or name that is missed, it is added with its case in the tests.

## In the game, 2026-12-27

Every check of *Report* passed on WoW Forever, with one client. No rule of the module changes.

- No absolute path and no backslash in any error or stack. A long path begins with `...`, also inside `<...>` in a stack.
- The stack lines have the whole path from `Interface` on, in square brackets: not relative to the addon's folder, as an addon had recorded.
- A secret error text is a secret string; it was counted as `<secret>`, and *Bus* and *Timers* kept `<secret>`.
- With the names of `Client` and of the guild, no name of the character or of the guild was left in a report made in the game.
- `Text()` of 15462 bytes, with a full log, 10 errors and 78 names, took 8 ms; `Clean` of one line 2 ms.
- Not tried: the error of a saved variables file that cannot be read, a client with realms, a line of chat of the game with a link to a player.
