# Client

`AzerothLib-Client-1.0` says **who the player is**, with keys for your saved data that also work on a client without realms, and **what is
restricted now**: combat, the chat, the restrictions the client reports.

```lua
local Client = LibStub("AzerothLib-Client-1.0")

local name, why = Client.SavedName()      -- "Anna-Bell-Forever": for your files
if not name then print("not known: " .. why) end
print(Client.ShownName())                 -- "Anna Bell": for the screen

if Client.Restricted("combat") then print("in combat") end
```

> Checked on WoW Forever with one client: see [What is not known](#what-is-not-known). Its names are kept from `v0.5.0` on.
> `SavedName` and `ShownName` are newer, from `v0.7.0`, and passed in the game on 2027-01-01 with the name of the player; no name of another player was met there.
> The facts about the client, and their sources, are in
> [ADR 0007](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0007-who-the-player-is-and-what-is-restricted.md)
> and, for the names of players, [ADR 0017](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0017-one-rule-for-the-names-of-players.md).

## Functions

Call them with a **dot**: there is no object to make. **No function raises**, whatever you give it.

| Call | Returns |
|---|---|
| `Client.Name()` | the first name |
| `Client.Surname()` | the surname, on a client without realms |
| `Client.Realm()` | the realm without spaces, hyphens and apostrophes, then as `GetNormalizedRealmName` writes it (as `GetRealmName` does, on a client where the first never answers) |
| `Client.Guild()` | the guild's name, its realm, its realm as the client writes it; without realms the name alone |
| `Client.Identity()` | the first name, the surname, and the two results of `Realm`, [all of one moment](#the-parts-of-the-name); or `nil, "wait"` |
| `Client.SavedName([name [, second]])` | [the name for your files](#the-names-of-players): `Anna-Bell-Forever`. Without arguments the player, with them another player |
| `Client.ShownName([name [, second]])` | [the name for the screen](#the-names-of-players): `Anna Bell` |
| `Client.PlayerKey()` | the older form of [the key](#keys) of the character, `Anna Bell-`; then `"name only"` when it holds neither a realm nor a surname |
| `Client.GuildKey()` | [the key](#keys) of the guild |
| `Client.Names()` | a new list of every name the client gives of the player, [to hide them](#names-to-hide) |
| `Client.SavedKey(saved, key, ...)` | the first of the older keys (`...`) with data in `saved`, else `key`: see [below](#if-your-addon-already-has-keys) |
| `Client.IsPlayer(sender)` | `true`, `false`, or `nil` when it cannot be sure |
| `Client.Restricted(kind)` | `true`, `false`, or `nil` when the client cannot say |
| `Client.Listen(fn [, now])` | `true`, or `false` when `fn` is no function; `fn(what, value, why)` then runs at each [change](#changes). With `now` `true` it is also told at once everything as it is |
| `Client.Unlisten(fn)` | `true` when it was listening |

When there is no answer, all those before `Names` give `nil` and one of two words (`SavedName` and `ShownName` have [their own](#without-an-answer)):

- `"none"`: the client said that there is none, such as a player without a guild;
- `"wait"`: the client has not said it yet, not in a way that can be read, or not in a way that is [believed](#at-a-loading-screen).

## The names of players

**The rule for an addon: show `Name Surname`, write `Name-Surname-Realm`.** WoW Forever has no realms, so `Forever` stands there.

| | On WoW Forever | With realms | Use it for |
|---|---|---|---|
| `Client.SavedName(...)` | `Anna-Bell-Forever` | `Anna-StormHill` | keys and names in your saved data |
| `Client.ShownName(...)` | `Anna Bell` | `Anna-StormHill` | windows, tooltips, the chat |

```lua
local Client = LibStub("AzerothLib-Client-1.0")

print(Client.SavedName("Anna Bell"))             -- Anna-Bell-Forever
print(Client.ShownName("Anna-Bell-Forever"))     -- Anna Bell
if UnitIsPlayer and UnitIsPlayer("target") then
    print(Client.SavedName(UnitName("target")))  -- both results of UnitName: the second one is the surname
end
```

- **Without arguments it is the player.** With one, also `nil`, it is somebody else: `SavedName(UnitName("target"))` without a target is `nil` and never you.
- Another player is taken in every form the client and the addons write: `Anna Bell`, `Anna-Bell`, `Anna-Bell-Forever`, `Anna Bell-Forever`, the older key `Anna Bell-`, and the two results of `UnitName`.
- Each takes its own answer and the other's: `ShownName(SavedName())` is right, and a name that has its form already does not change.
- **Give both results of `UnitName`**, not the first alone.
- For the screen, `Client.ShownName(name) or name` shows a name that is not sure as it came.

### Without an answer

| Answer | When | What to do |
|---|---|---|
| `nil, "wait"` | too early; or no name was given that can be read: `nil`, a secret value, a unit that is not loaded | ask again later. For the player, [listen](#changes) |
| `nil, "name only"` | the first name alone of another player. Others may have the same | do not save it as a name. Look for the surname |
| `nil, "unclear"` | a text that can be read in two ways, such as `Anna Bell-Hill` | leave it as it is |
| `"Anna-Forever", "name only"`, or `"Anna", "name only"` | the player, when the client gives no surname | wait some seconds and ask again, before you save under it |

So **a second result always means "not sure"**.

### The limits

- `Anna-Bell` is read by what the client is, not by the text: a surname without realms, a realm with them. If an older version of your addon wrote a realm after the hyphen on WoW Forever, leave those names alone.
- A realm that the client added to a first name alone, inside an instance, would be taken for the surname. Nobody has seen one.
- `Anna-Forever` can be read in two ways, a first name as it is saved or the surname Forever: for another player it is `nil, "name only"`. Somebody called Anna Forever is `Anna-Forever-Forever`.
- **A creature may have a name of two words**, which looks like a name and a surname: ask `UnitIsPlayer` first.
- A surname that comes late [may not be told](#changes). A character that changes name has a new one here too.
- With realms a first name alone is `nil, "name only"` too, also when it is somebody of your realm.
- **The ruleset** (Normal, PvP, Roleplay, Roleplay PvP, Hardcore) **is not in the name, and should not be added:** [Blizzard says](https://news.blizzard.com/en-us/article/24303313/world-of-warcraft-forever-deep-dive-panel-recap) that a full name
  is unique in its region, and [that a Hardcore character that dies can move](https://worldofwarcraft.blizzard.com/en-us/news/24302070) to another ruleset: it would become another character in your data. To show it, keep it in a field of its own.
- *Foreseen, not seen in the game:* if WoW Forever gives a realm one day, the form for files will be `Name-Surname-Realm-Forever`. Today's version answers `nil, "wait"` there, and does not guess.

### Moving saved names to this form

The module never changes your data: your addon does it, once.

- Keep a copy of the old data.
- A name that is not sure stays as it is, and your addon still reads it.
- Two forms of one player become one entry: join what they hold, and lose nothing.
- Try it on files written by the versions you released.
- **Do not do it inside a step of [[Store|Store#steps]]:** steps run at `ADDON_LOADED`, when every answer is still `"wait"`. The step keeps the copy and leaves a mark, and the rest follows when the player's name is known.
- What you send to other players, or sign, is another matter: their version may not know the new form.

```lua
local Client = LibStub("AzerothLib-Client-1.0")
local Store = LibStub("AzerothLib-Store-1.0")

local store = Store:Open("MyAddonDB", { schema = 2, steps = {      -- at ADDON_LOADED
    function(data) end,
    function(data, store)
        store:SetAside("kills", data.kills)      -- a copy, as it was
        data.oldNames = true                     -- there is work to do, below
    end,
} })
store:Fill({ kills = {} })                       -- name -> how many

local function moveNames()
    local data = store.data
    if not data.oldNames or not Client.SavedName() then return end      -- done already, or too early
    local moved = {}
    for old, count in pairs(data.kills) do
        local name, why = Client.SavedName(old)
        if why then name = old end                       -- not sure: it stays as it is
        moved[name] = (moved[name] or 0) + count         -- two forms of one player become one
    end
    data.kills, data.oldNames = moved, nil
end
Client.Listen(function(what) if what == "player" then moveNames() end end, true)
```

The number of the schema goes up because an older version of your addon would not find the new names.

## Keys

`GuildKey` is the key of a guild. **`PlayerKey` is the older form of the player's key:** it stays as it is for the addons that use it. A new addon takes [`SavedName`](#the-names-of-players), and finds older data with
`Client.SavedKey(saved, Client.SavedName(), (Client.PlayerKey()))`.

| | With a realm | Without |
|---|---|---|
| Player | `Anna-StormHill` | `Anna Bell-`, or `Anna-` without a surname |
| Guild | `StormHill/The Lamps` | `/The Lamps` |

A key without a realm has nothing where the realm would be, so it is never the key of somebody on a client with realms. On connected realms
the guild's key has the guild's own realm: all its members have the same.

**A key asked too early is `nil`, not a wrong one.** Do not save anything under a word of your own meanwhile: wait.

```lua
local Client = LibStub("AzerothLib-Client-1.0")
MyAddonDB = MyAddonDB or {}

local data
local function load()
    local key = Client.SavedName()
    if not key then return end
    MyAddonDB[key] = MyAddonDB[key] or {}
    data = MyAddonDB[key]
end
Client.Listen(function(what) if what == "player" then load() end end, true)      -- true: it may be ready already
```

Start this at `ADDON_LOADED` or later, when your saved data is there. A key can also change while you play: another guild, or no guild.
A guild that is `nil` for a moment may be a late answer: do not delete its data.

A character or a guild that changes name has a new key.

**The first name alone, `Anna-Forever` or the older `Anna-`, is the least sure key:** the client gave neither a realm nor a surname, and one may still come. It has a second result, so that you do
not write it over a better one:

```lua
local Client = LibStub("AzerothLib-Client-1.0")
local key, why = Client.SavedName()
if key and why ~= "name only" then print("sure: " .. key) end
```

## At a loading screen

While the world is being left, the client says for an instant that you are in no guild: WoW Forever did it on 2026-12-27, entering a dungeon.
An addon that believed it would think that you left your guild. So the module does not believe it:

- from `PLAYER_LEAVING_WORLD` to `PLAYER_ENTERING_WORLD`, a "no guild" of the client is `"wait"`;
- for a player who had a guild, it is `"wait"` also in the world, until the client has said it at three moments about a second apart, as the
  event of the leaving may come late, or never. **A player who really leaves a guild is told `"none"` about two seconds later.**
  A long loading screen does not make it true: moments are counted, not seconds;
- **a listener that knows your guild is told nothing meanwhile**: it keeps what it knew, and hears of a change when there is one. So too
  afterwards, until the client gives the name of the guild again. `Client.Guild` and `Client.GuildKey` answer `"wait"` then. Without a listener,
  ask again: the third time, a second or more after the second, the answer is `"none"`.

In the game your own key did not change at that moment. A realm that the module gave stays while the world is left, also if the client stops giving it.

## The parts of the name

For a key of your own form ask all the parts together: they are of the same moment, and one test is enough.

```lua
local Client = LibStub("AzerothLib-Client-1.0")

local function myKey()
    local name, surname, realm = Client.Identity()
    if not name then return nil end      -- not known yet
    if realm then return name .. "-" .. realm end
    return surname and name .. "." .. surname or name
end
print(myKey())
```

With realms the surname is `nil`; without them the realm is.

## Names to hide

`Client.Names()` gives the first name, the surname, the realm and the guild, with the realm of the guild, each in every form the client writes. It is made for the
option `names` of [[Report|Report#names]], which takes the function itself:

```lua
local Client = LibStub("AzerothLib-Client-1.0")
local report = LibStub("AzerothLib-Report-1.0"):New("MyAddon", { names = Client.Names })
```

- It also holds what the others still call `"wait"`: to hide a name a doubtful one is good enough. **Do not make a key from it**, and do not count on its order.
- A name that is not known is not there; the list may be empty. No name is there twice.
- The list is new each time and yours to change: [add the names your addon knows](https://github.com/Finland6738/azeroth-lib/wiki/Report#names), such as your other characters.

## Is this sender the player?

`Client.IsPlayer(sender)` takes the sender of an addon message or of a chat message.

- With realms: `Anna` and `Anna-` with the player's realm, written in any way, are the player.
- Without realms: `Anna Bell` and `Anna-Bell` are the player with the surname Bell. **`Anna` alone is `nil`**, because another player may have
  the same first name. So is `Anna-Stone`: another player, or a realm that the client added.
- The player's own saved name, `Anna-Bell-Forever`, is `true` too, and so are `Anna Bell-Forever` and the older key `Anna Bell-`. `Anna-Forever` is `nil`.
- `nil` also while the client is not ready.

`if Client.IsPlayer(sender) then` takes "not sure" for another player.

## What is restricted

| `kind` | Means |
|---|---|
| `"combat"` | protected frames cannot be changed |
| `"chat"` | the chat is closed to addons |
| `"addon.Combat"`, `"addon.Encounter"`, `"addon.ChallengeMode"`, `"addon.PvPMatch"`, `"addon.Map"`, `"addon.Chat"` | the client's own restrictions for addons: `"addon."` and a name of `Enum.AddOnRestrictionType`, with its capital letters |

- `false` also on a client that does not have the restriction, and for a name after `"addon."` that the client does not know.
- `nil` when the client gives no readable answer, or `kind` has another form. To be careful, write `Client.Restricted("chat") ~= false`.
- `"addon.Encounter"` is the restriction, not the boss: for the fight itself use `ENCOUNTER_START` and `ENCOUNTER_END`.
- The module does not say "you may send now": that rule is yours. To run something when combat ends, use [[AfterCombat|Timers#the-end-of-combat]].

## Changes

```lua
local Client = LibStub("AzerothLib-Client-1.0")
Client.Listen(function(what, value, why)
    if what == "guild" then
        print(value or why)
    elseif what == "chat" and value == false then
        print("the chat is open again")
    end
end)
```

| `what` | `value` | `why` |
|---|---|---|
| `"player"`, `"guild"` | the new key, as `PlayerKey` and `GuildKey` give it, or `nil` | `"none"` or `"wait"` when there is no key |
| a `kind` | as `Restricted` answers | |

- `fn` runs only at a change, never for what is already true. What changes together comes in no fixed order.
- **Do not count on being told that the chat opened.** The client has no event for it that the module knows: the module sees a closed chat only
  if something else made it look. To send when the chat is open, ask `Client.Restricted("chat")` when you are about to send, and ask again
  later while it is not `false`, as [the example addon](https://github.com/Finland6738/azeroth-lib/blob/main/Examples/AzerothLibExample/Guild.lua) does.
- **`Client.Listen(fn, true)` first tells `fn` everything as it is**, before it returns, so that you write one function and not two. Calling it again for
  the same `fn` tells everything again.
- **A surname that comes late may not be told either**, when the key was the name alone: nothing looks again for it without an event. Ask `SavedName()` again after some seconds
  before you save under such a key.
- `why` is also `"name only"`, with a key that is [the name alone](#keys).
- A guild you have is not told as gone [at a loading screen](#at-a-loading-screen).
- An error in a listener stops nobody. Each distinct text goes once to the game's error handler, and at most fifty of one listener.
- With [[Bus|Bus]], pass them on: `Client.Listen(function(...) bus:Emit("CLIENT_CHANGED", ...) end)`.

**What it costs.** The client's events are heard at once. While something is restricted the module also looks once a second, and every five
seconds while a key is not known; otherwise nothing runs. One look takes about 0.03 ms on a computer, with a fake client. **Without a listener
there is no timer**, and the module asks the client only when you call it; once when it loads, at the login and at each loading screen it asks the name of the realm, and whether you are in a guild; this also when the game says that your guild changed.

## What is promised

From `v0.5.0`, and `SavedName`, `ShownName` and `"unclear"` from `v0.7.0`, in the sense of [[Versions and Compatibility|Versions-and-Compatibility#what-is-promised]]:

| | |
|---|---|
| Functions | `Name`, `Surname`, `Realm`, `Guild`, `Identity`, `SavedName`, `ShownName`, `PlayerKey`, `GuildKey`, `Names`, `SavedKey`, `IsPlayer`, `Restricted`, `Listen`, `Unlisten`, with their arguments and what they return |
| Fixed words | `"none"`, `"wait"`, `"name only"`, `"unclear"`; `"player"`, `"guild"`, `"combat"`, `"chat"`, and `"addon."` with a name of the client |
| What you save | the form of the two keys and of `SavedName`: the same character and the same guild have the same key in every version |
| Not promised | every field of the library; the order of the changes told together; how often the module looks, and how long it takes to believe a "no guild" |

## If your addon already has keys

**The module never writes or moves your data.** With a realm, `PlayerKey` is the usual `Name-Realm`, but the realm has no apostrophe:
if yours comes straight from `GetNormalizedRealmName`, it may keep it. Use the second result of `Realm` for those: while the client is late to
give that spelling the module says `"wait"`, or gives the one it had, and never the other spelling, which would miss what you saved.

There are two ways to go on:

1. **Keep your form**, and build it from the parts. Best when the key is inside your records or goes to other players. Do not build it while a
   part says `"wait"`.
2. **Give your older keys to `SavedKey`**, in the order you trust them. The first one with data stays in use. A new guild gets the new key.

```lua
local Client = LibStub("AzerothLib-Client-1.0")
MyAddonDB = MyAddonDB or {}

local function guildKey()
    local guild, realm, written = Client.Guild()
    if not guild then return nil end
    return Client.SavedKey(MyAddonDB, Client.GuildKey(),
        written and written .. "/" .. guild,       -- with the realm as the client writes it
        not realm and "Forever/" .. guild)         -- a word of your own for "no realm"
end
```

- An empty table is no data. An older key that is `nil` or `false` is skipped. While the key is `nil`, `SavedKey` gives `nil`.
- When both the old and the new key have data, the old one wins.
- Other things to look at:
  - a second result of `UnitFullName` used as a realm: on WoW Forever it is the surname;
  - a test such as `realm ~= nil`: on WoW Forever the realm is an empty text;
  - a sender compared only with `Name-Realm`.

## What is not known

Seen on WoW Forever with one client and one character (2026-12-27), outside instances and in one party dungeon, where every check of the module passed:

- the realm is an empty text, and the surname is the second result of `UnitName`, from the loading on; the player's key is ready at
  `PLAYER_ENTERING_WORLD`. After a login the guild came one to two seconds later;
- the sender of one's own guild message is the name, a space and the surname, in the dungeon too, and `IsPlayer` answers `true`;
- in a fight `"combat"` and `"addon.Combat"` changed with the events, and `Listen` told both; in the dungeon `"addon.Map"` was on;
- entering the dungeon, the client said for a moment that there was no guild, from `PLAYER_LEAVING_WORLD` until about a second later. A listener that knew the guild was told nothing: see [At a loading screen](#at-a-loading-screen).

The rest relies on the client's documentation, on the wiki and on what the owner's addons saw. Not checked:

- `SavedName` and `ShownName`, and what `IsPlayer` says of a saved name: written after the last session in the game;
- **how the surname of another player arrives.** That `UnitName` gives it as the second result, as for the player, is how Blizzard's own code reads it;
- a client with realms, which WoW Forever is not: every rule for it, and that `GetNormalizedRealmName` is silent before the login and during a loading screen, as the wiki says;
- `"name only"`, `SavedKey`, and `IsPlayer` of another player;
- a client with neither realms nor `UnitFullName`: `PlayerKey` would say `"wait"` for ever. None is known;
- that a realm or a surname never comes after `PLAYER_ENTERING_WORLD`. If one did, the key would change, and your listener would hear it;
- in which form the sender of a message comes inside a group;
- the restrictions other than combat and the map: an encounter, a battleground;
- whether two guilds may have the same name on WoW Forever: they would have the same key;
- when the chat closes and opens. If it closes with no event and nothing else is restricted, a listener hears it late;
  `Client.Restricted("chat")` always asks the client.
