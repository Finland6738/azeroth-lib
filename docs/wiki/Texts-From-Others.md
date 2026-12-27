# Texts from other players

There is no module for this. The client already turns a table into a text and back, with `C_EncodingUtil`. It does not say whether a text arrived
as it left, nor how much memory it will take. This page gives the rules, and about 130 lines that you can copy and change.

> The code of this page is run by the tests of the library with a fake `C_EncodingUtil`, and passed on WoW Forever with one client (2026-12-27). Why it is a page and not a module is in
> [ADR 0013](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0013-no-codec-and-a-page-on-texts-of-other-players.md).

## Do you need it?

| Your texts | What to do |
|---|---|
| Short and simple, such as `version:1.2.0` | no table and no `C_EncodingUtil`: read them with `match`, and check what comes out, as in [Getting started](https://github.com/Finland6738/azeroth-lib/wiki/Getting-Started) |
| Tables sent to other players | the code below |
| Texts that a player copies and pastes, such as a backup | the same code, with [other limits](#texts-that-a-player-pastes) |
| You already use LibSerialize with LibDeflate | [Zlib in place of Deflate](#libserialize-libdeflate-and-aceserializer) finds a damaged text, but it is another form: your released versions do not read it. Then read [the limits](#what-the-limits-stop) |

## The code

It uses [[Comm|Comm]] and [[Safe|Safe]]. `write` gives a text or `nil` and a reason, `read` a table or `nil` and a reason. Neither raises.

```lua
local Comm = LibStub("AzerothLib-Comm-1.0")
local Safe = LibStub("AzerothLib-Safe-1.0")

local U, METHOD = C_EncodingUtil, Enum.CompressionMethod
local FORMAT = 1            -- raise it when an older version of your addon would misunderstand the new texts
local MAX_TEXT = 8192       -- bytes of a text
local MAX_DATA = 16384      -- bytes of the data inside it
local MAX_DEPTH = 8         -- tables inside tables, the outer one included; Safe.Copy follows no more

-- Eight digits that change when the text does: the CRC-32 that Gzip writes near the end of what it makes.
local function sum(text)
    return ("%02x%02x%02x%02x"):format(U.CompressString(text, METHOD.Gzip):byte(-8, -5))
end

-- Reads only the lengths in the data (CBOR), before the client makes tables of it. False when it is too long or too deep, says more
-- than it holds, has a number that is infinite or none, or something that the client never writes.
local SIZE = { [24] = 1, [25] = 2, [26] = 4, [27] = 8 }      -- bytes of a number that does not fit in the first byte
local function sound(s)
    if #s > MAX_DATA then return false end
    local at, depth, left = 1, 1, { 1 }      -- left: the values each open table still waits for
    while depth > 0 do
        if left[depth] == 0 then
            depth = depth - 1
        else
            local first = s:byte(at)
            if not first then return false end
            local kind, n = math.floor(first / 32), first % 32
            local size = SIZE[n]
            at, left[depth] = at + 1, left[depth] - 1
            if kind == 6 or n > 27 then return false end
            if size then
                if at + size - 1 > #s then return false end
                local a, b = s:byte(at, at + 1)
                if kind == 7 and (n == 24 or (n == 25 and a % 128 > 123) or (n == 26 and a % 128 == 127 and b > 127)
                    or (n == 27 and a % 128 == 127 and b > 239)) then return false end
                n = 0
                for i = at, at + size - 1 do n = n * 256 + s:byte(i) end
                at = at + size
            end
            if kind > 1 and kind < 6 and n > #s - at + 1 then return false end
            if kind == 2 or kind == 3 then
                at = at + n                  -- a text
            elseif kind == 4 or kind == 5 then
                depth = depth + 1
                if depth > MAX_DEPTH + 1 then return false end
                left[depth] = kind == 5 and n * 2 or n
            end
        end
    end
    return at == #s + 1
end

-- How many entries may still follow those of t, or nil and why t cannot be sent. A table that is there twice counts twice, because
-- the client writes it twice; one inside itself comes to the limit.
local PLAIN = { string = true, number = true, boolean = true }
local function room(t, depth, left)
    for key, value in next, t do
        left = left - 1
        if left < 0 then return nil, "limit" end
        if type(value) == "table" and PLAIN[type(key)] then
            if depth == MAX_DEPTH then return nil, "limit" end
            local why
            left, why = room(value, depth + 1, left)
            if not left then return nil, why end
        elseif not (PLAIN[type(key)] and PLAIN[type(value)]) then
            return nil, "data"
        end
    end
    return left
end

local function pack(cbor)
    local rest = U.EncodeBase64(U.CompressString(cbor, METHOD.Deflate))
    return FORMAT .. ":" .. sum(FORMAT .. ":" .. rest) .. ":" .. rest
end

local function write(data)
    local _, whole, why = Safe.Copy(data, MAX_DATA)      -- it finds the secret values
    if not whole then return nil, why == "limit" and "limit" or "data" end
    local left
    left, why = room(data, 1, MAX_DATA)
    if not left then return nil, why end
    local ok, cbor = pcall(U.SerializeCBOR, data)
    if not ok or type(cbor) ~= "string" then return nil, "data" end
    if #cbor > MAX_DATA then return nil, "limit" end
    if not sound(cbor) then return nil, "data" end
    local done, text = pcall(pack, cbor)
    if not done then return nil, "data" end
    if #text > MAX_TEXT then return nil, "size" end
    return text
end

local function unpackText(rest)
    return U.DecompressString(U.DecodeBase64(rest), METHOD.Deflate)
end

-- The table, and the format it was written in.
local function read(text)
    if type(text) ~= "string" or not text:find("^%d+:%x+:") then return nil, "foreign" end
    if #text > MAX_TEXT then return nil, "size" end
    local format, check, rest = text:match("^(%d+):(%x+):(.*)$")
    local summed, right = pcall(sum, format .. ":" .. rest)
    if not summed or check ~= right then return nil, "damaged" end
    if tonumber(format) > FORMAT then return nil, "newer" end
    local ok, cbor = pcall(unpackText, rest)
    if not ok or type(cbor) ~= "string" then return nil, "data" end
    if not sound(cbor) then return nil, "limit" end
    local fine, data = pcall(U.DeserializeCBOR, cbor)
    if not fine or type(data) ~= "table" then return nil, "data" end
    return data, tonumber(format)
end

-- What one player can make this addon read: BUDGET bytes in a minute, and a text counts as 1 KB at least, because a short one can
-- hold as much work as a long one. The rest is dropped unread.
local BUDGET = 65536
local since, spent = 0, {}
local function mayRead(sender, text)
    local now = GetTime()
    if now - since >= 60 then since, spent = now, {} end
    spent[sender] = (spent[sender] or 0) + math.max(#text, 1024)
    return spent[sender] <= BUDGET
end

local PREFIX = "MyAddon"
assert(Comm:Register(PREFIX, function(text, dist, sender)
    if not mayRead(sender, text) then return end
    local data = read(text)
    -- the text is whole; what it says is still the word of a stranger
    if data and type(data.level) == "number" and data.level >= 1 and data.level <= 60 then
        print(sender, "is level", data.level)
    end
end, { maxBytes = MAX_TEXT }))

local text = write({ level = 42 })
if text then Comm:Send(PREFIX, text, "GUILD") end
```

| Reason of `read` | Meaning | What to do |
|---|---|---|
| `"foreign"` | not a text of this form | try the reader of [your older texts](#if-your-addon-already-sends-texts), if you have one |
| `"size"` | longer than `MAX_TEXT`, of this format or a newer one | drop it |
| `"damaged"` | something was lost, doubled, swapped or changed on the way | drop it, or ask for it again. In a paste: tell the player to copy it again |
| `"newer"` | whole, and written by a newer version of your addon | tell the player once that there is an update |
| `"limit"` | whole, but too big, too deep, or it lies about its lengths | drop it: your addon does not write such a text |
| `"data"` | whole, but not a table | the same |

`write` has three of them, for what the others would refuse: `"data"` when [something in the table cannot be sent](#what-cannot-be-sent), `"limit"` when it is too big or too deep, or inside itself, and `"size"`
when the text would be too long.

## Accident or harm

They are two things, and each has its own answer.

- **An accident:** the game drops a message of a long text, two of them mix, a player copies half of it. The eight digits find it. A change of one to four
  bytes in a row, in what follows the digits, is always found; any other damage passes about once in four thousand million times.
- **Harm:** somebody writes the text by hand. **The digits do not stop it**: who can write a text can also compute its sum. What helps are the limits, the
  budget for each sender, and your check of every field.
- **Who wrote it?** The game says who sent a message, and that cannot be forged. A pasted text can come from anybody, whatever it says.

Without the digits, how much damage is found depends on luck. Measured offline, with the form that several addons use (CBOR, Deflate, Base64):

| Damage | Wrong table read as good, without a sum | With it |
|---|---|---|
| A piece of a long compressed message lost, doubled or swapped, or two messages mixed | 0 of 92,000 | 0 of 129,000 |
| Two pieces swapped, in data that does not get shorter and is sent as it is | 57% | 0 (the tests) |
| One character changed in a compressed text of 400 | 11% | 0 of 3,200 |
| One character changed in a text of 38, not compressed | 39% | 0, every byte at every position |

The client delivers a single message whole or not at all, so the last two happen to texts that a player copies.

## What the limits stop

| A text made to | What stops it |
|---|---|
| fill the memory when it is decompressed | `MAX_TEXT`. Deflate can grow a thousand times, **and the client cannot be told to stop earlier** than at about 100 MB, says Warcraft Wiki: a text of 8 KB may become 6 MB for a moment, about 6 ms on a computer. So the limit that counts is the one on the text |
| fill it with millions of small tables | `MAX_DATA`, looked at before a table is made: 16 KB of empty tables take about 1.3 MB |
| hold tables a hundred thousand deep | `MAX_DEPTH`, looked at before too. Warcraft Wiki says that the client stops with an error at 100 |
| say that a list has four thousand million entries | `sound`: the entries must be there. WoW Forever refuses a list that says a million and has none only after it has used about 23 MB for it |
| break your comparisons with a number that is none, or infinite | `sound` |
| keep you busy | `BUDGET`. 63 bytes can hold 16,381 tables, so a short text counts as 1 KB: at most 64 texts a minute from one sender, and 128 around the end of a minute. Raise it if your addon sends more than one short text a second. `Comm` limits what is kept while it arrives ([options](https://github.com/Finland6738/azeroth-lib/wiki/Comm#options-of-register)), not how much one sender sends in all |

Set `MAX_TEXT` near the longest text your addon really writes. In Lua without the game `sound` takes 0.04 ms for 700 bytes of data, 0.5 ms for 10 KB and 5 ms for the worst 16 KB
that somebody can make; the sum takes less than 0.1 ms.

**No slices.** One call of the client cannot be cut, and with these limits the reading is short. What is long is what you do with the table: give that to [[Jobs|Jobs]].

**What to look at in the table:** the type of each field, its range, the length of each text, how many entries. An unknown field is ignored, and never an error: that is how a newer
version adds one. A name or a note from others may hold `|`, which the game reads as a colour, a picture or a link: write it twice before you show it.

## What cannot be sent

`write` refuses functions, a table as a key, a secret value, a table inside itself, one more than 8 deep, a number that is infinite or none. The usual table inside itself is a link back, such as
`member.guild = guild`: send a name in its place. A table that is there twice is written twice.

A list with holes, or a table with both `1, 2, 3` and names as keys, came back the same on WoW Forever (2026-12-27); other clients were not tried. To be safe, give a list with holes keys that are texts.

## When your texts change

The beginning, `format:digits:`, stays the same for ever; what comes after belongs to the format.

- **A new field:** nothing to do. Older versions ignore it.
- **The meaning of a field changes, or another way to pack:** raise `FORMAT`. Older versions say `"newer"`, or `"size"` when the new texts are longer than their `MAX_TEXT`. `read` gives the format as its second result: keep reading the
  older ones as long as your players may have them.

## If your addon already sends texts

**What you released stays readable, or the players who did not update are cut off.** Do not change the old form in place.

1. **Read both.** When `read` says `"foreign"`, give the text to your old reader. The texts of the two forms must not look alike: `1:` followed by eight digits is
   nearly always enough, but look at your old form. **If old texts can be longer than `MAX_TEXT`,** give `Register` a `maxBytes` and yourself a `BUDGET` that let them in, as long as you read both.
2. **Do not send the new form where old versions listen**, unless you know that they drop it quietly. Take a new prefix, or send the old form until nobody needs it.
3. **A backup is for years.** Its old reader stays.

If your old form works, there is no hurry: the change is worth it the next time your messages change for another reason.

## Texts that a player pastes

- Take out first what is not of this form: `text = text:gsub("[^A-Za-z0-9+/=:]", "")`. Mail, chats and forums put line breaks in, and spaces that `%s` does not know. Your old reader gets the text as it was.
- They are longer. Raise `MAX_TEXT` and `MAX_DATA`, and **leave out `CompressString` and `DecompressString`** in `pack` and `unpackText`: a compressed text of 256 KB may become
  100 MB or more, and one that is not compressed cannot. Its tables still take more than the text: 256 KB of empty ones 16 MB. `MAX_DEPTH` cannot be more than 8, because `Safe.Copy` stops there. Then do it as another form, with a letter in front of the number, so that neither is taken for the other.
- Show the player what the text would change, and ask, before you write anything. A pasted text can come from anybody.

## LibSerialize, LibDeflate and AceSerializer

They work also where the client has no `C_EncodingUtil`. Measured offline, 14 KB of invented members of a guild:

| | Text | Write | Read | A damaged text | A text made to do harm |
|---|---|---|---|---|---|
| AceSerializer-3.0 | 14.2 KB | 1.8 ms | 2.4 ms | a lost piece gives a wrong table 31% of the times | no limits; it cannot grow |
| LibSerialize, LibDeflate with `CompressDeflate` | 2.2 KB | 9.7 ms | 3.3 ms | a doubled piece passes 4% of the times, a changed character 26% | 6 KB become 6 MB, and stop the game for 0.4 s |
| the same with `CompressZlib` and `DecompressZlib` | 2.2 KB | 9.7 ms | 3.6 ms | **found**: Zlib ends with a sum | the same |
| `C_EncodingUtil` | 3.0 KB | 0.2 ms in the game | 0.35 ms in the game | see above | see above |

**From Deflate to Zlib, both ends change.** `DecompressDeflate` does not read a Zlib text, nor `DecompressZlib` an old one: what is above on [an addon that already sends texts](#if-your-addon-already-sends-texts) holds here too.

**With LibSerialize, two more things.** A text of 75 bytes can hold tables that contain each other twice, 24 levels: walking them once took 6 seconds. And it can hold a table inside
itself, where a walk never ends. So look only at the fields you know, and never go through a table of others without a limit on the steps.
