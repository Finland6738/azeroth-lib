# Getting started

A complete small addon: it tells the guild which version of it you run, collects the versions of the others, and shows
them. It uses *Bus* and *Comm*.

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
    if not version then return end          -- never trust what another client sends
    ns.versions[sender] = version
    ns.bus:Emit("VERSION_RECEIVED", sender, version)
end
Comm:Register(PREFIX, onMessage)

-- 2. Another part of the addon listens. It knows nothing about messages.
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

## Good habits

- **Check every text you receive.** Anybody can send anything on your prefix.
- **Send tables as text.** Comm moves text: turn a table into text with the serializer you prefer, such as AceSerializer-3.0.
- **Give listeners an owner** when they belong to a window or a feature that can be turned off, and remove them together with
  [[OffOwner|Bus#owners]].

Next: every function of [[Bus|Bus]], [[Comm|Comm]], [[Timers|Timers]], [[Safe|Safe]], [[Client|Client]] and [[Report|Report]].
