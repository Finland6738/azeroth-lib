# 0010. Saved data that survives the versions of its addon

- Status: Accepted (specification, step M3.1; nothing built, nothing of it checked in the game)
- Date: 2026-12-27

## Context

An addon's saved data outlives the version that wrote it. It meets newer versions, which change its shape, and older ones, when a player
goes back. AceDB-3.0 gives profiles and defaults, and no schema number.

The question of this step is whether the rest is a module or a page of advice. Read for it, on the main branches of 2026-12-27 and by
reading only: Accord, Threatwarden and Unspoken, which are released and in use (the file that loads their data is the same in `v1.0.1`,
`v1.1.0` and `v0.3.9`); then Prestige, Finland Dragon Credit Points (FDCP), Guild Finder and Chronicle; their changelogs and issues;
AceDB-3.0 of Ace3 r1403. The addons are GPL-3.0: their needs were taken, not their code. No player's file was opened.

### The loaders disagree where it matters

| | Accord | Threatwarden | Unspoken | Prestige | FDCP (AceDB) |
|---|---|---|---|---|---|
| Steps run on | a copy | a copy | **the live table** | a copy | **the live table** |
| A step is missing | **skipped in silence** | a failure | **skipped in silence** | a failure | a failure |
| After a failure | read-only | read-only | **goes on, and saves what is half changed** | read-only | read-only for the addon; AceDB still writes |
| Newer data | a copy | a copy | a copy; also for each part of the character's data | a copy | not written by the addon; AceDB still writes |
| Number that is no number | 0, all steps again | 0, all steps again | 0, all steps again | 0, all steps again | raises |
| Wrong type | reset, only noted | a cut copy is kept | reset, only noted | kept, for the character's data | not looked at |
| Why it is read-only | not told apart | told apart | newer only | told apart | not told apart |

### What went wrong with saved data

| What | Where |
|---|---|
| An older version wrote its defaults over the values of a newer one | [Unspoken 3](https://github.com/Finland6738/azeroth-unspoken/issues/3), [10](https://github.com/Finland6738/azeroth-unspoken/issues/10); again in two parts of the same data, [154](https://github.com/Finland6738/azeroth-unspoken/issues/154) |
| All steps ran again on data already new, because the number was lost or damaged: a profile was converted twice, a rank rose | [Unspoken 154](https://github.com/Finland6738/azeroth-unspoken/issues/154), [Prestige 92](https://github.com/Finland6738/azeroth-prestige/issues/92) |
| A number that is a text raised at the login, and left the addon writing on data it did not know | [FDCP 169](https://github.com/Finland6738/finland-dragon-credit-points/issues/169) |
| The player was not told that nothing would be saved, or was told to update when a step had failed | [Unspoken 389](https://github.com/Finland6738/azeroth-unspoken/issues/389), [FDCP 147](https://github.com/Finland6738/finland-dragon-credit-points/issues/147), [Prestige 117](https://github.com/Finland6738/azeroth-prestige/issues/117) |
| A default was changed, and who already played kept the old one: a filled default cannot be told from a choice | [Accord 375](https://github.com/Finland6738/azeroth-accord/issues/375); steps 5 and 8 of Threatwarden |
| A value of the wrong type blocked a function at every start | [Unspoken 49](https://github.com/Finland6738/azeroth-unspoken/issues/49) |

Most of these were corrected in one addon and stayed, or came again, in another.

### Facts about the client

"Yes" means seen on WoW Forever by this library's check M1.7 or by an addon in use. The wiki is the [Warcraft
Wiki](https://warcraft.wiki.gg/wiki/Saving_variables_between_game_sessions), read on 2026-12-27.

| Fact | Source | Checked in the game |
|---|---|---|
| Saved variables, of the account and of the character, are there at the addon's own `ADDON_LOADED`; before, while its files run, they are not | wiki; also [ADDON_LOADED](https://warcraft.wiki.gg/wiki/ADDON_LOADED) | **yes** for the account: Accord loads there. The character's: not by us |
| With `LoadSavedVariablesFirst` in the `.toc` they come before the files | [loading process](https://warcraft.wiki.gg/wiki/AddOn_loading_process) | no |
| They are written at logout, quit, disconnection and `/reload`, after `PLAYER_LOGOUT`; `ADDONS_UNLOADING` comes later still | wiki, loading process | `/reload`: **yes**, M1.7 (the report was on disk). The others: no |
| They are read again at the next login or `/reload` | wiki | **yes**: Accord kept one list over five of them ([its SPEC-28](https://github.com/Finland6738/azeroth-accord/blob/main/docs/specs/SPEC-28-sync-v2.md)) |
| A beta client of Forever wrote them and did not read them back | the page of [an addon that works around it](https://www.curseforge.com/wow/addons/foreversvbridge), which gives no build | not seen on the owner's client |
| After a crash or Alt+F4 nothing of the session is written | loading process, marked there as needing a source | no |
| Only the global with that name counts, by its value at that moment | wiki: "global names"; the rest is a guess | no |
| Texts, numbers, booleans and tables are written. Functions, userdata and coroutines are not; a table inside itself may be lost; one table met twice becomes two | wiki | no |
| What is written for NaN, an infinite number, a secret value | **no source found** | no |
| When the client has no memory left to load them, `SAVED_VARIABLES_TOO_LARGE` comes after `ADDON_LOADED`, and that addon's data are not written at the next logout | [wiki](https://warcraft.wiki.gg/wiki/SAVED_VARIABLES_TOO_LARGE) | no |
| What an addon gets when its file cannot be read (cut, or edited wrongly), and whether the file is then written over | **no source found**. Guess: `nil`, as at a first start, and yes | no |
| The client keeps the save before the last as `.lua.bak` | an addon of the owner reads it from outside the game | not by us |
| Two clients on one account: the last to log out wins | guess | no |

### What AceDB does

Read in its code and tried with the real file on a fake client. A newer addon, whose default is 60, had saved `rollSeconds = 30`, the
player's choice. An older one, whose default is 30, opened it, **set nothing**, and logged out. **The 30 was gone from the file**: at
`PLAYER_LOGOUT` AceDB takes out every value equal to the default it was given. It also adds the character to `profileKeys`. So an addon on
AceDB cannot keep the promise of this milestone by refusing its own writes: AceDB must work on another table.

`AceDB:New` accepts a table in place of a name. That is all that is needed to use the two together.

### What else exists

| Library | Why it does not do the job |
|---|---|
| [OmniBase](https://www.curseforge.com/wow/addons/omnibase) | has migrations; its page asks **not to embed it**, all rights reserved, so it would be one more addon to install. It does not say what happens with newer data |
| [Archivist](https://github.com/Stanzilla/Archivist) | keeps compressed archives, each with a version. Its page says nothing of newer data |
| [LibDBLayers](https://www.curseforge.com/wow/addons/libdblayers-1-0) | in place of AceDB; abandoned since 2010 |

None was tried: this is what their pages say.

## Decision

### A module, and a small one

**`AzerothLib-Store-1.0` is worth writing: three functions, about 150 lines, no event, no timer, nothing at logout.** The reasons:

1. The part that can destroy data (the copy, the write-back, the newer version) is the same everywhere, and has been written seven times
   with differences that lose data. A page of advice does not stop that: Threatwarden, Unspoken and Prestige have the rule in decisions of
   their own, and Unspoken still needed three corrections.
2. AceDB alone changes newer data, and what is in common use does not solve it.
3. It leaves out everything in which the addons really differ: ranges, lists of choices, paths, events, texts.

**What the three released addons would gain, honestly:**

- **Unspoken: safety.** A step that raises would no longer leave half-changed data in use, and its parts get the same rule from the same
  code.
- **Accord: a little.** A forgotten step is noticed, a wrong value is kept, the reason of the read-only state is known.
- **Threatwarden: almost nothing.** Its loader already does this. It would lose about 170 lines.
- All three: the next defect is corrected once. For Threatwarden alone this module would not be worth it.

### The functions

```lua
local Store = LibStub("AzerothLib-Store-1.0")
```

| Call | What it does |
|---|---|
| `Store:Open(name, options)` | opens the saved variable `name` and brings it to `options.schema`; returns the store. **At the addon's `ADDON_LOADED`, once** |
| `store:Fill(defaults)` | puts in `store.data` what is missing, and [sets aside](#fill-defaults-and-wrong-types) what has the wrong type |
| `store:SetAside(path, value)` | keeps `value` in the list `setAside` of the data, before the addon takes it out; `nil` is not kept |

`Fill` and `SetAside` return nothing.

| Option | Meaning |
|---|---|
| `schema` | **required**: the number this version of the addon writes, 1 or more |
| `steps` | `steps[n](data, store)` changes data of schema `n - 1` into `n`, in place |
| `field` | where the number is: `"schema"` when not given; a path such as `"global.schema"` too |
| `unnumbered` | the schema of data that has no number, or a [damaged](#the-number) one |
| `check` | `check(new, old)` after all the steps; anything but `true` is a failure, and a second result says why. `old` is only to be looked at |
| `within` | a store: `name` is then a table in its `data`, with a number of its own ([parts](#parts-with-a-number-of-their-own)) |

| Field of the store | Holds |
|---|---|
| `data` | **the table to work on**, always. Never the global |
| `readOnly` | `nil`, or why nothing will be saved: `"newer"`, `"damaged"`, `"failed"` |
| `why` | after `"failed"`: the step and the text of the error. It may hold a path or a name: clean it (*Report*) |
| `found`, `schema` | the number found (`nil` for none), and the one of today. `found < schema` and not read-only: the data was moved |
| `fresh` | `true` when nothing was saved, or an empty table |
| `problems` | what was found wrong, at most 50: `{ kind = "number" \| "type" \| "dropped", path, text }`. The text is English, for a report, and holds no value |

**Errors.** Wrong arguments raise in the caller's line. What is in the file never raises. A step or a check that raises is a failure, and
its error goes once to the game's error handler, as in *Bus* and *Timers*.

### When data can be read and written

- `Open` is for the addon's own `ADDON_LOADED`, or later. **Too early is the one mistake the module cannot see:** the variable is `nil`, a
  new table is made, the client then puts the saved one in its place, and all the session is lost. The manual says it first.
- `Open` does everything before it returns. Nothing is cut in slices: a logout between two slices would find data that is neither old nor
  new.
- **Nothing happens at logout.** The global is always a table that can be written, whole, at any moment. A crash loses the session, never
  what was there before.
- A file that could not be read looks like a first start, as far as we know. `fresh` therefore does not prove that the player is new.
- An addon that wants to delete its data does as today: the global to `nil`, then a `/reload`.

### Steps

1. The saved table is copied whole. The steps `found + 1` to `schema` run on the copy; the module writes the number.
2. It is a failure when a step is missing, when one raises, when `check` does not say `true`, or when the result holds what the client
   cannot save: a function, a userdata, a coroutine, a secret value, a table inside itself, a key that is no text, number or boolean.
3. **Success:** the values go into the same saved table, the new ones first; then the keys that are gone are taken out. Who already holds
   the table keeps it.
4. **Failure:** the saved table was never touched. `readOnly` is `"failed"` and `data` is a second copy **of the old shape**. The next login
   tries again, so a corrected version of the addon repairs it.
5. A result that can be saved and is wrong cannot be seen by the module. `check` is for that: it gets both tables, so it can say that
   nothing was lost. Prestige has such a rule.
6. An empty table, or none, gets the number and no step.
7. A number that is not finite, somewhere in the data, does not fail a migration: it can only have been there before.

**Cost.** It follows the count of values, not the bytes, because a text is not copied. Lua 5.1 on a computer, invented data of the size the
addons reach, best of 7 (of 3 for the last), **not in the game**:

| Data | File, about | Values | Copy | Look at the result | Memory meanwhile |
|---|---|---|---|---|---|
| settings | 5 KB | 320 | under 0.1 ms | under 0.1 ms | — |
| Unspoken: 1,000 people, 800 memories and places | 0.5 MB | 32,000 | 6 ms | 7 ms | 2 MB |
| Accord, a guild of 1,000, records as tables | 2.9 MB | 182,000 | 46 ms | 43 ms | 10 MB |
| Accord's file of today, records as texts | 4.2 MB | 2,200 | under 1 ms | under 1 ms | 0.2 MB |
| Threatwarden, recordings at their limit | 7.8 MB | 8,500 | 2 ms | 2 ms | 0.5 MB |
| far more than any of them | 19 MB | 1,200,000 | 0.5 s | 0.4 s | 83 MB |

It is paid once for each update, during the loading, and at every login (the copy only) while the data is read-only. **So there is no limit
in the module:** one would turn large data into data that can never be brought up. Who has much more puts the large part in a saved variable
of its own, whose number rarely changes, or keeps it as texts, as Accord does.

### Data of a newer version

**This is the promise of the milestone.** When the number is higher than `schema`:

- no step runs, and `readOnly` is `"newer"`;
- `store.data` is a copy of everything. `Fill`, `SetAside`, the addon's own corrections and the player's changes go there, and are lost at
  the end of the session;
- the global still holds what the client loaded, and nothing of the module writes in it. **At logout the client writes the same content
  again.** The module cannot promise the same bytes: the order of the keys is the client's;
- **a library that writes by itself gets the copy**: AceDB, or LibDBIcon for the place of its button, are given tables of `store.data`;
- the player learns it from the addon, once for each session, in the addon's language, and differently for each reason: *update the addon*
  for `"newer"`, *report it* for `"failed"` and `"damaged"`. The module has no texts. The first example of the manual has this line, so that
  whoever copies it has it.

What still breaks the promise is the addon's own code writing in the global by its name.

**When to raise the number:** when an older version would misread or change what is new, a new choice in a list of known ones included. New
keys with defaults do not need it, because unknown keys stay. A number raised without need makes the data read-only for who goes back (the
rule of Threatwarden's ADR 0005).

### The number

- `field` names it as the addon already does, so nothing is converted.
- Data without it counts as `unnumbered`, or 0: every step runs.
- **Damaged** means there, and not a whole number of 0 or more: a text, `-1`, 2.5, an infinite number. It could be newer, so without
  `unnumbered` it is not touched: `readOnly` is `"damaged"`. With `unnumbered` it counts as that number: right only when every step does
  nothing on data that is already new. The three released addons work so and test it; the two issues above say what happens otherwise.
- No released version writes a damaged number: it takes an edit by hand, or a defect.

### Each file of today, opened without conversion

| Addon | Variables | Number today | Opened with |
|---|---|---|---|
| **Accord** `v1.0.1` | `AzerothAccordDB`, `AzerothAccordCharDB`, `AzerothAccordPersonalDB` | `schemaVersion`, 6 | `field = "schemaVersion"`, `unnumbered = 0`, its own steps. **The personal data has no step at all, and today nobody notices: it needs six that do nothing** |
| | `AzerothAccordVaultDB` | `format`, 1 | stays with its engine, which checks it in slices. It could be opened: `field = "format"`, `unnumbered = 1` |
| | `AzerothAccordDiagDB` | `schemaVersion`, 1 | stays as it is: a log |
| **Threatwarden** `v1.1.0` | `AzerothThreatwardenDB`, `AzerothThreatwardenCharDB` | `schema`, 9 and 3 | `unnumbered = 0`, its own steps |
| **Unspoken** `v0.3.9` | `AzerothUnspokenDB`, `AzerothUnspokenCharacterDB` | `schemaVersion`, 7 | `field = "schemaVersion"`, `unnumbered = 0`, its own steps |
| | the parts `personality`, `emotion`, `memories`, `relationships`, `arcs`, `songbook`, `sharedPlayers` | `version`, from 1 to 13 | `within`, `field = "version"`, one at a time and only if wanted |
| Prestige `v0.3.0` | two | `schema`, 2 | its own steps, and `check` for what must not go down |
| FDCP `v1.0.5` | `FinlandDragonCreditPointsDB` (AceDB) | `global.schema`, 1 | `field = "global.schema"` ([below](#with-acedb)) |
| | the character's | none | not needed: positions of windows |
| Guild Finder, Chronicle | one or two each | `schemaVersion` | as Accord |

**Tried, with a prototype that is not committed.** For every tag of the three released addons, that version's own code wrote its first file,
with the switches as they come and with a third of them flipped, plus an unknown key. Each file was opened by today's loader and by the
prototype with the addon's own steps, defaults and rules: **142 files, the same result in all.** So were the seven files that Unspoken's
releases 0.2.1 to 0.3.8 wrote and its repository keeps. The comparison does fail when it should: with the defaults filled before
Threatwarden's own conversion, the size of its plates is lost. That is why `Fill` is a function and not an option.

These files hold settings and Unspoken's small sample of people and memories, not the guild data of Accord nor recordings: no loader changes
those, the copy only carries them.

**And back:** the data written with the module is opened by the released versions. The number does not rise because of the module, and
`setAside` is a key they do not know, which all three keep.

### Fill: defaults and wrong types

- **Missing** gets a copy of the default. What is there stays. **Unknown keys stay**, at every level.
- **The wrong type** is a type other than the default's, or NaN or an infinite number where the default is a number. It is set aside whole,
  the default takes its place, and `problems` says so.
- Tables are filled level by level. **A default that is a list (it has a `[1]`) is given whole or not at all**: otherwise what a player took
  out of a list would come back.
- A key that may be `nil` or of two types is not put in the defaults: the addon looks after it.
- **Defaults are written in the file**, as all the loaders but AceDB do. So a default that changes needs a step, and the step cannot tell
  the old default from a choice. A key left out of the defaults and read with `or` does not have the problem.
- Several calls are allowed. The addon's old conversions come first, then `Fill`, then its own rules on `store.data`, which work the same
  when it is a copy.

**`setAside`** is a list in the data itself, `{ { path, value }, ... }`, at most **10**; the oldest goes out, which is one more problem. The
value is moved, not copied, so the file does not grow by it: of a large one the addon gives a part. What cannot be saved is kept as the name
of its type. The module never reads the list again: it is for the author, or for a later step. A step uses it for what it takes away
(`store:SetAside("sound", data.sound)`); if the migration fails, that goes with the copy. The name `setAside` in the saved table belongs to
the module.

### What must never be in a saved table

Functions, frames and other userdata, coroutines, a table inside itself, secret values. The module looks for them only in the result of the
steps. While the addon runs it is the addon's to keep them out: `Safe.Value` before saving what the client gave. No source says what the
client writes for a secret value, so the check in the game asks it. A table met twice is allowed, and comes back as two.

### No copy of the old data is kept

A copy of what was before would double the file, and the time to read it at every login, until somebody took it away. No addon read keeps
one, and without a window to put it back nobody could use it. A failed migration leaves the old data whole, `check` can compare, and a step
sets aside what it takes away, which is the small part that matters. An author who wants the whole copy writes `store:SetAside("all", copy)`
in the first line of the step, and takes it out in the next schema.

### Parts with a number of their own

`Store:Open("memories", { within = character, schema = 3, field = "version", steps = ... })` opens a table inside the data of another store.
If that part is newer, only it is read-only: its `data` is a copy, and the part in the file is left alone while everything around it is
saved. If the outer store is read-only, so is the part. The outer `Fill` leaves an opened part alone, so the parts are opened first. This is
how Unspoken lets relationships change without making all the character's data read-only for who goes back.

Two saved variables are two stores, and one may be read-only while the other is not. **To move data from one to the other: copy when both
can be written, and take it out of the first in a later schema.**

### With AceDB

```lua
local store = Store:Open("MyAddonDB", { schema = 2, field = "global.schema", steps = steps })
local db = LibStub("AceDB-3.0"):New(store.data, defaults, true)
```

- The steps get the whole saved table (`data.global`, `data.profiles`), before AceDB sees it. What was equal to a default is not there.
- With newer data AceDB gets the copy, and takes its defaults out of that. Tried with the real AceDB: the saved table did not change.
- The defaults stay with AceDB, and `Fill` is not used. **The number is not put in AceDB's defaults:** it would be taken out at logout.
  `db:ResetDB()` takes it out too; `ResetProfile` does not.

### A newer copy of the module over an older one

The module keeps nothing about opened data: no list, no frame, no event. A store is a plain table with its fields; `Fill` and `SetAside` are
looked up in one table of the library, which a newer copy fills again. So:

- data already opened goes on as it was, and is not opened again. `store.data` is the same table;
- a store of the older copy gets the newer `Fill` and `SetAside`, which must accept its fields; a function kept in a local goes on as the
  old one;
- the form of `setAside`, the names of the fields and the three reasons cannot change, because files and addons rely on them.

### What stays with the addon

| | Why |
|---|---|
| Ranges, lists of choices, patterns, what to round | they are the addon's rules, and no two addons agree. They run after `Fill`, on `store.data` |
| Reading and writing by path, a check at each write, an event at a change, several changes in one | a few lines on *Bus*; Threatwarden's must not make a table, Accord's knows its token, Unspoken's turns words into switches |
| The words for the player, and when to say them | they are in the player's language, and the chat may not be ready at `ADDON_LOADED` |
| How long data is kept, how many records | rules of the addon |
| The size of the data in the file | fifteen lines, for a debug page, in two of the released addons |
| Refusing work while read-only | the addon knows what would be useless. Without it nothing breaks: the changes go to the copy |
| Which character or guild a table belongs to | *Client*. The key may come after `ADDON_LOADED`; the store does not need it |

## Example

```lua
local Store = LibStub("AzerothLib-Store-1.0")
local steps = {
    function(data) end,                                   -- 1: the first shape
    function(data, store)                                 -- 2: "sound" was "on" or "off", now it is a switch
        if data.sound ~= "on" and data.sound ~= "off" then store:SetAside("sound", data.sound) end
        data.sound = data.sound ~= "off"
    end,
}
local settings, told

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == "MyAddon" then
        settings = Store:Open("MyAddonDB", { schema = 2, steps = steps })
        settings:Fill({ sound = true, volume = 5, window = { shown = true } })
    elseif event == "PLAYER_ENTERING_WORLD" and settings and settings.readOnly and not told then
        told = true
        print(settings.readOnly == "newer" and "MyAddon: these settings come from a newer version. Update it: changes are not saved."
            or "MyAddon: the settings could not be read. They are kept as they were; changes are not saved. Please report it.")
    end
end)
-- everywhere else: settings.data.volume = 7
```

## For the released addons

What does not change is not listed: the files, the defaults, the order of the steps, and what the player sees with good data.

| Addon | Today | With the module | Can it live with it? |
|---|---|---|---|
| **Accord** | a missing step is skipped | the data is read-only | yes, with six empty steps for the personal data; a test opens each number from 0 to 5 |
| | a wrong type is reset, and lost | reset, and kept in `setAside` | yes, better |
| | places without a rule (`groups.next`, `groups.apps`, `groups.mine`) keep a wrong type | mended | yes, better |
| | "newer" and "failed" look the same; the player reads it only in the debug report, or where a write is refused | two reasons | yes; its line for the player is work of the addon |
| | a new token when the saved one is wrong | its own rule, after `Fill` | yes |
| **Threatwarden** | a wrong table is kept cut to 50 keys, in `corrupt`, at most 5 | kept whole, in `setAside`, at most 10; also single values | yes. `corrupt` stays its own, for damaged recordings; *Reset settings* must empty both |
| | the old plate size is converted at every load, before the defaults | the same, between `Open` and `Fill` | yes: the order matters, and a test must hold it |
| | the pairs of thresholds, the profiles | its own rules, after `Fill` | yes |
| **Unspoken** | a step that raises leaves the live data half changed, and it is saved | the old data stays, read-only until it is corrected | yes, better: it is the reason to move. Its notice needs a second text |
| | a missing step is skipped | a failure | yes: it has all seven |
| | a player's own list of the emote wheel, found shorter than the default, is filled up again | stays short | yes, better |
| | `reduceMotion` and the retired keys are handled at every load | the same, between `Open` and `Fill` | yes |
| | seven parts, each with a loader | may become `within`, one pull request each | yes; they can also stay as they are |

With one wrong value at a time put in each addon's data (400 trials each), Threatwarden's result was the same in all; Accord's differed in
35 and Unspoken's in 17. Those that were read, not all, are places where today's loader leaves the wrong value and the module mends it.
Damaged numbers (`"3"`, -1, 2.5, infinite, `"x"`) gave the same result in the three.

## Tests of step M3.2

1. **Open:** nothing saved, an empty table, a text in place of a table; each `field`, a path too, with a missing table on it; data at the
   number of today, which is not copied.
2. **Steps:** from each number to the last; a missing one; one that raises at the start, half way and after `SetAside`; the saved table
   compared whole before and after, and still the same table.
3. **Results that cannot be saved:** each of point 2 of "Steps", deep in the data; a table met twice passes; an infinite number that was
   there passes.
4. **`check`:** true, false with and without a reason, `nil`, one that raises.
5. **Newer:** after `Fill`, `SetAside` and writes at every level the global has the same content; the same for `"failed"` and `"damaged"`.
6. **The number:** missing, `"3"`, -1, 2.5, NaN, infinite; with and without `unnumbered`.
7. **Fill:** each type against each other; nested tables; a list shorter than the default, and an empty one; unknown keys; `false`; called
   twice; the defaults never shared with the data.
8. **`setAside`:** 10 and 11; `nil`; a function, a secret value; something else found under that name.
9. **Parts:** newer inside data that can be written; inside read-only data; the outer `Fill` before and after.
10. **AceDB**, the real one: newer data through a logout, today's data, nothing saved.
11. **Wrong arguments** raise in the caller's line; nothing in a file raises: odd values in every place.
12. **A newer `MINOR`** over an older one with stores open, one of them read-only.
13. **The three addons:** invented files in their shapes, opened as in the table of this ADR (`Tests/test_adoption.lua`).

## To check in the game

One client, one character, only the data of the test addon. Its commands play the older and the newer version, chosen by a word it saves, so
nothing is built twice.

| # | Question | How |
|---|---|---|
| 1 | Is what was saved there at `ADDON_LOADED`, for the account and for the character? | written, `/reload`, compared; once after a full logout |
| 2 | Does data go up one schema, and stay so? | schema 1, `/reload`, opened as 2, `/reload`, compared |
| 3 | **Is newer data left as it was by an older version?** | written as 3, `/reload`, opened as 2, filled and changed, `/reload`, compared with a text kept apart; once with a full logout |
| 4 | Does a step that raises leave the old data? | the same way |
| 5 | The same as 3 with AceDB | the same way |
| 6 | Is a value written at `PLAYER_LOGOUT` saved? At `ADDONS_UNLOADING`? | a value at each, `/reload` |
| 7 | What comes back of a function, a table inside itself, one met twice, NaN, an infinite number, a secret number? | in the file **of the character**, so that a file it spoils is not the one of the reports; `/reload`, described |
| 8 | What does an addon get when its file cannot be read, and what is written after it? Is there a `.lua.bak`? | with the game closed, a line is broken in the test addon's file **of the character**, which holds no report |
| 9 | What is left after the client is closed by force? | a value, `/reload`, another value, then the client is ended from the Task Manager |
| 10 | How long does the copy of 182,000 values take in the client? | measured in the addon's own command, not saved |

1 to 5 must pass for `v0.3.0`; 6 to 10 are facts. If 7 shows that a secret value damages the whole file, the manual warns of it before
anything else.

**What this cannot show:** a file too large for the client's memory; a beta client that does not read the files; two clients on one account;
a real disconnection; retail, Classic, clients with realms; and the players' real files, which nobody opens. The last is why each addon's
step of adoption starts from files its own released versions wrote.

## Alternatives considered

- **A page of advice about AceDB.** The rules were already written in three addons (above). It would also have to teach the copy to give to
  AceDB, which is most of the module.
- **To replace AceDB:** no. Profiles are its work, and [ADR 0001](0001-independent-modules-next-to-ace3.md) leaves it in place.
- **To add the number to AceDB's callbacks:** it creates and later cleans the live table, whatever the callbacks do.
- **`Open` with the defaults in it:** one call less, and Threatwarden and Unspoken would lose choices (above).
- **Defaults taken out at logout**, as AceDB does: the file is smaller and a new default reaches everybody. But it needs the last word at
  logout, and two versions with different defaults read different things from the same file.
- **The new table put in the place of the global**, instead of filling the old one: one assignment, but whoever already held the table would
  write in one that is not saved.
- **A failed migration that keeps the steps that went well:** the data would have a shape that no released version wrote.
- **A second `Open` that gives back the first store:** the module would need a list of all stores, and a newer copy would inherit it. The
  addon keeps its store.
- **A message of the module to the player:** it has no translations, and would speak in the name of an addon.

## Consequences

- An addon gives up its copy, its runner of steps and its merge of defaults. It keeps its steps, its rules and its words.
- From `v0.3.0` a form of data is promised too: the list `setAside`. Everything else in the file is the addon's.
- The addon must use `store.data` everywhere. A forgotten use of the global works, until the day the data is newer.
- An addon that raises its number for nothing takes the settings away from who goes back.
- Two things were found in addons that are not changed here: Unspoken's steps work on the live data, and Accord does not say at the login
  that its data is read-only. Both matter only at the next change of schema, so they can wait for the adoption; if one of them raises its
  number before, that correction comes first.
