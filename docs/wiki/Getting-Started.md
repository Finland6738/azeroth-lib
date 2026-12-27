# Getting started

A complete small addon: it tells the guild which version of it you run, collects the versions of the others, and shows
them. It uses *Bus* and *Comm*; [below](#with-the-other-modules) the other modules join them.

## The files

`MyAddon/MyAddon.toc` (write the interface number of your client):

```
## Interface: 16001
## Title: My Addon

embeds.xml
MyAddon.lua
```

`MyAddon/embeds.xml` is the one in [[Installation|Installation#load-the-modules]].

`MyAddon/MyAddon.lua`:

```lua
local addonName, ns = ...
local VERSION = "1.2.0"
local PREFIX = "MyAddon"          -- at most 16 characters, the same for everybody who runs the addon

local Comm = LibStub("AzerothLib-Comm-1.0")
ns.bus = LibStub("AzerothLib-Bus-1.0"):New(addonName)
ns.versions = {}

-- 1. A message arrives: check it, keep it, tell the rest of the addon.
local function onMessage(text, dist, sender)
    local version = text:match("^version:([%d%.]+)$")
    if not version or #version > 20 then return end          -- never trust what another client sends
    ns.versions[sender] = version
    ns.bus:Emit("VERSION_RECEIVED", sender, version)
end
local ready, why = Comm:Register(PREFIX, onMessage)
if not ready then print("MyAddon: no messages:", why) end

-- 2. Another part of the addon listens. It knows nothing about messages.
--    (To see it work it writes in the chat. A real addon writes there only when asked: see the Example addon.)
ns.bus:On("VERSION_RECEIVED", function(sender, version)
    print(sender, "has version", version)
end)

-- 3. Send.
SLASH_MYADDON1 = "/myaddon"
SlashCmdList.MYADDON = function()
    Comm:Send(PREFIX, "version:" .. VERSION, "GUILD", nil, "NORMAL", function(result)
        if result ~= 0 then print("Not sent:", result) end
    end)
end
```

Type `/myaddon` in the game: everybody in the guild who runs the addon, you included, sees your version.

## What each part does

- **`Comm:Register`** asks the client for the messages of a prefix. `onMessage` gets whole messages, whatever their length.
- **`Comm:Send`** cuts long texts and calls the last function once, when everything has left or when it could not.
- **`ns.bus`** belongs to your addon only. The part that receives does not need to know who is interested.

## With the other modules

Each module works alone; together they are a few lines. *Client* says who the player is, *Report* hides those names, *Bus* carries
what changes, *Timers* waits for the end of combat and *Safe* asks the client. In the addon above, this bus would be `ns.bus`.

```lua
local Client = LibStub("AzerothLib-Client-1.0")
local Safe = LibStub("AzerothLib-Safe-1.0")

-- the names a report must not show (why each one: Report, "Names")
local function names()
    local list = {}
    local function add(name) list[#list + 1] = name end      -- adding nil adds nothing
    add((Client.Name()))
    add((Client.Surname()))
    local realm, written = Client.Realm()
    if realm then add(realm) add(written) end
    local ok, spaced = pcall(GetRealmName)                   -- with its spaces
    if ok then add(spaced) end
    local guild, _, guildRealm = Client.Guild()
    if guild then add(guild) add(guildRealm) end
    -- and every other player your addon knows, such as those who sent a version
    return list
end

local report = LibStub("AzerothLib-Report-1.0"):New("MyAddon", { names = names })
local function onError(err) report:Error(err, debugstack and debugstack()) end

local bus = LibStub("AzerothLib-Bus-1.0"):New("MyAddon", { onError = onError })
local timers = LibStub("AzerothLib-Timers-1.0"):New("MyAddon", { onError = onError })

Client.Listen(function(what, value) bus:Emit("CLIENT_CHANGED", what, value) end)

bus:On("CLIENT_CHANGED", function(what, value)
    report:Log(what .. " = " .. tostring(value))             -- a key of the player is hidden in the report
    if what ~= "guild" then return end
    timers:AfterCombat(function()
        local zone = Safe.Get("GetRealZoneText")             -- nil when the client cannot say
        report:Log("guild changed in " .. (zone or "an unknown zone"))
    end, "guild")
end)

-- report:Text() is what you give the player to copy
```

## Good habits

- **Check every text you receive.** Anybody can send anything on your prefix.
- **Send tables as text.** Comm moves text: turn a table into text with the serializer you prefer, such as AceSerializer-3.0.
- **Give listeners an owner** when they belong to a window or a feature that can be turned off, and remove them together with
  [[OffOwner|Bus#owners]].

A whole addon that uses all eight modules, file by file: [[Example addon|Example-Addon]].

Next: every function of [[Bus|Bus]], [[Comm|Comm]], [[Timers|Timers]], [[Safe|Safe]], [[Client|Client]] and [[Report|Report]]; for the data your addon saves,
[[Store|Store]]; for work that takes longer than a frame, [[Jobs|Jobs]].
