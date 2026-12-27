# A send queue

There is no module for this. A queue that holds the messages of your addon until they may leave is about a hundred lines, and most of them are
rules that only you can choose. This page gives the rules that hold for everybody, and a queue that you can copy and change.

> The queue is run by the tests of the library with a fake client, and was never tried in the game. Why it is a page and not a module is in
> [ADR 0012](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0012-no-outbox-and-few-pieces-at-a-time.md).

## Do you need one?

| Your messages | What to do |
|---|---|
| Are lost without harm, or are sent again anyway: a state, a version | [Comm](https://github.com/Finland6738/azeroth-lib/wiki/Comm) alone. Give them a [key](https://github.com/Finland6738/azeroth-lib/wiki/Comm#replace-with-a-newer-one), so that only the latest one waits |
| Must arrive also when the chat is closed to addons, such as in a boss fight | a queue |
| Must arrive also after a `/reload` or a logout | a queue that is saved |
| Have to be slowed down so as not to flood the channel | nothing: [ChatThrottleLib and Comm](https://github.com/Finland6738/azeroth-lib/wiki/Comm#how-fast) do it |

## The queue

It uses [[Comm|Comm]], [[Client|Client]] and [[Timers|Timers]]. `MyAddonCharDB` is a saved variable **of the character**
(`## SavedVariablesPerCharacter` in the `.toc`): what one character wrote is not sent by another one.

```lua
local Comm = LibStub("AzerothLib-Comm-1.0")
local Client = LibStub("AzerothLib-Client-1.0")
local timers = LibStub("AzerothLib-Timers-1.0"):New("MyAddon")

local PREFIX = "MyAddon"
local FORMAT = 1       -- raise it when your messages change: older saved ones are then dropped
local MAX = 50         -- messages that wait
local PAUSE = 5        -- seconds before another try
local RANK = { ALERT = 1, NORMAL = 2, BULK = 3 }
local AGAIN = { [3] = true, [8] = true, [11] = true }      -- too many, too many on the channel, the chat is closed

local waiting = {}     -- the most urgent first, then the oldest
local leaving          -- the one that Comm has

assert(Comm:Register(PREFIX, function(text, dist, sender) end))      -- your handler

-- An error in `done` goes to the game, and the queue goes on.
local function tell(entry, result)
    if entry.done then xpcall(entry.done, geterrorhandler(), result) end
end

-- Behind those of its priority; a refused one in front of them.
local function put(entry, first)
    local at, rank = 1, RANK[entry.prio]
    while waiting[at] and (RANK[waiting[at].prio] < rank or (waiting[at].prio == entry.prio and not first)) do at = at + 1 end
    table.insert(waiting, at, entry)
end

local function same(a, b)
    return a.key ~= nil and a.key == b.key and a.dist == b.dist and a.target == b.target
end

local function find(entry)
    for at, other in ipairs(waiting) do
        if same(other, entry) then return at, other end
    end
end

local function mayLeave(entry, now)
    if Client.Restricted("chat") or (entry.again and entry.again > now) then return false end
    return not entry.guild or entry.guild == Client.GuildKey()      -- a guild's message is not for the next guild
end

local pump

local function hand(entry)
    leaving = entry
    Comm:Send(PREFIX, entry.text, entry.dist, entry.target, entry.prio, function(result)
        leaving = nil
        if not AGAIN[result] then
            tell(entry, result)
        elseif find(entry) then
            tell(entry, "replaced")
        else
            entry.again = GetServerTime() + PAUSE
            put(entry, true)
        end
        pump()
    end)
end

function pump()
    timers:Cancel("again")
    local now, expired = GetServerTime(), {}
    for at = #waiting, 1, -1 do
        if waiting[at].till <= now then table.insert(expired, table.remove(waiting, at)) end
    end
    for _, entry in ipairs(expired) do tell(entry, "expired") end
    if leaving then return end
    local held = {}      -- the places with a message that must wait: the later ones to the same place wait behind it
    for at, entry in ipairs(waiting) do
        local place = entry.dist .. "\t" .. (entry.target or "") .. "\t" .. (entry.guild or "")
        if not held[place] and mayLeave(entry, now) then return hand(table.remove(waiting, at)) end
        held[place] = true
    end
    if waiting[1] then timers:After(PAUSE, pump, "again") end      -- nothing runs while the queue is empty
end

-- seconds: how long the message is worth sending. done(result): as in Comm, or "expired", "full".
local function send(text, dist, target, prio, seconds, key, done)
    assert(type(text) == "string" and type(dist) == "string" and type(seconds) == "number"
        and (target == nil or type(target) == "string"), "wrong text, dist, target or seconds")
    local entry = { text = text, dist = dist, target = target, prio = RANK[prio] and prio or "NORMAL", key = key, done = done,
        till = GetServerTime() + seconds, guild = dist == "GUILD" and Client.GuildKey() or nil }
    local at, old = find(entry)
    if old and old.prio == entry.prio then
        waiting[at] = entry
    else
        if old then table.remove(waiting, at) end
        put(entry)
    end
    local full
    if #waiting > MAX then      -- the oldest one of the lowest priority goes
        local last = #waiting
        while last > 1 and waiting[last - 1].prio == waiting[last].prio do last = last - 1 end
        full = table.remove(waiting, last)
    end
    if old then tell(old, "replaced") end
    if full then tell(full, "full") end
    pump()
end

Client.Listen(function(what, value)
    if (what == "chat" and value == false) or (what == "guild" and value) then pump() end
end)

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:SetScript("OnEvent", function(_, event)
    MyAddonCharDB = MyAddonCharDB or {}
    if event == "PLAYER_LOGOUT" then
        local list = {}
        for at, e in ipairs(waiting) do      -- not `done`: a function cannot be saved
            list[at] = { text = e.text, dist = e.dist, target = e.target, prio = e.prio, key = e.key, till = e.till, guild = e.guild }
        end
        MyAddonCharDB.queue = { format = FORMAT, list = list }
        return
    end
    local saved = MyAddonCharDB.queue
    MyAddonCharDB.queue = nil
    if saved and saved.format == FORMAT then
        for _, entry in ipairs(saved.list) do
            if not find(entry) then put(entry) end      -- a newer one may be there already
        end
    end
    pump()
end)

send("hello", "GUILD", nil, "NORMAL", 600, "greeting", function(result) print("result:", result) end)
```

It hands over **one message at a time**, so what waits can still be replaced, dropped or saved. That is right for messages of a few KB; if some of
yours are much longer, an urgent one waits for them: send those with *Comm* directly, or keep one place for each priority.

## The rules behind it

**A key.** The newer message takes the place of the one that waits. The one that is leaving is not stopped: the newer one follows it. If the older
one is then refused it is not tried again, or it would arrive after the newer one.

**A lifetime for each message.** It ends the tries too, so there is no count of them. An invitation is worth a minute, a vote a day.

**A limit.** A queue that can grow without end does, in a long fight. The oldest one of the lowest priority goes, and its `done` says so.

**No pause of your own.** ChatThrottleLib keeps the pace of all the addons, *Comm* gives it a few pieces at a time, and the client refuses what
is too much. A third brake on top only makes everything later. Limit how often you *make* a message, for example with
[[timers:Within|Timers#one-call-for-many]] and a key.

**Hold only for what stops the sending.** That is `"chat"`, not combat. Hold for a boss fight only if your messages would disturb it, with a
condition of yours in `mayLeave`, and call `pump` when it ends. Do not look many times a second: here the change wakes the queue, and one look every five
seconds covers a change that the client did not tell. A message that must wait holds only those to the same place.

**A new try only after a refusal that passes.**

| Result of *Comm* | Try again? |
|---|---|
| `3`, `8` (too many), `11` (the chat is closed) | yes, after some seconds |
| `5` (not in a group), `10` (not in a guild), `12` (the target is offline) | not by itself: wait for the event that changes it, or tell the player |
| the other numbers, `"nolib"`, `"error: …"` | no: it would fail again |
| `"stalled"` | **no: up to four pieces may still leave, and the message could arrive twice** |

**Two copies.** A refused message of one piece did not leave, so a new try sends no second copy. A long one refused in the middle has left in part: the others may put a
**wrong text** together from what arrived, and then get the whole one from the new try. So [check what you receive](https://github.com/Finland6738/azeroth-lib/wiki/Texts-From-Others). If your messages must be done once and no more, such as a payment, put an id in the text and let the
receiver ignore one it knows: no sender can promise it alone.

**Logout and `/reload`.** What waits is saved; what was handed over and has not left is lost, and its `done` never runs. If it matters, keep it until the others confirm it.
At the login drop what is too old, of another format of your messages, or for another guild.

**What you receive.** A queue does not protect the others from a flood. `maxBytes` and `maxStreams` limit what [[Comm|Comm#options-of-register]] keeps;
if reading a message costs you much, count the bytes of each sender before you decode: `mayRead` in [[Texts from other players|Texts-From-Others]] does it.
