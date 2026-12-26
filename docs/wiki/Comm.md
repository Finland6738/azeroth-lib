# Comm

`AzerothLib-Comm-1.0` sends texts of any length between the addons of different players. It cuts them into pieces the game
accepts, hands them to ChatThrottleLib and puts them together on the other side.

```lua
local Comm = LibStub("AzerothLib-Comm-1.0")

Comm:Register("MyAddon", function(text, dist, sender)
    print(sender, "sent", #text, "bytes on", dist)
end)

Comm:Send("MyAddon", ("x"):rep(5000), "GUILD", nil, "BULK", function(result)
    print(result == 0 and "sent" or "not sent: " .. result)
end)
```

## Functions

| Call | What it does |
|---|---|
| `Comm:Register(prefix, fn [, opts])` | `fn(text, dist, sender)` runs for every whole message. Returns `true`, or `false` and a [reason](#reasons-of-register) |
| `Comm:Unregister(prefix)` | stops, and forgets what was arriving; what you gave to `Send` still leaves |
| `Comm:Send(prefix, text, dist [, target [, prio [, done [, key]]]])` | sends; the prefix must be registered first. `done(result)` runs once. Returns a handle for `Cancel` |
| `Comm:Cancel(handle)` | withdraws a message that [waits](#messages-that-wait). Returns `true`, or `false` when it is too late |
| `Comm:Stats(prefix)` | a table with the [counters](#counters) of a prefix |
| `Comm.Frame(text, limit)` | the pieces of a text, for [a queue of yours](#if-your-addon-already-has-a-send-queue) or your tests (called with a dot). `limit` is the `wireLimit` of the prefix |

- `dist` and `target` are those of the game's `SendAddonMessage`: `"GUILD"`, `"PARTY"`, `"RAID"`, `"WHISPER"` with a name…
- `prio` is `"ALERT"`, `"NORMAL"` (used when missing) or `"BULK"`, the priorities of ChatThrottleLib.
- `key` is a text of yours that lets a newer message [replace](#replace-with-a-newer-one) this one while it waits.
- `Send` raises an error when the prefix is not registered, when `text` or `dist` is not a text, or when `key` is neither
  a text nor `nil`.
- `done` may run before `Send` returns, and may call `Send` and `Cancel`. When it gets `"replaced"`, do not send again with the same
  key: you would replace the newer message, and so on without end.

### Reasons of Register

| Reason | Meaning |
|---|---|
| `"prefix"` | not a text, empty, or longer than 16 characters |
| `"handler"` | `fn` is not a function |
| `"taken"` | the prefix is already registered with Comm, by you or by another addon |
| `"client"` | this client cannot register prefixes |

Do not ignore a `false`. `Send` raises an error for a prefix that Comm does not have, so after `"prefix"` or `"client"` it raises
at every message. After `"taken"` it does not raise: your messages leave, but what arrives goes to the handler registered first.

### Results of Send

| Result | Meaning |
|---|---|
| `0` | the client accepted every piece. It does not mean somebody received it |
| another number | the first refusal of the client, a value of `Enum.SendAddonMessageResult` |
| `"nolib"` | ChatThrottleLib is not loaded |
| `"error: …"` | ChatThrottleLib raised an error |
| `"stalled"` | ChatThrottleLib answered nothing about it for 120 to 135 seconds. It may still send it later |
| `"replaced"` | a newer message with the same key took its place: it did not leave |
| `"cancelled"` | you called `Cancel` while it waited: it did not leave |

When the client answers `AddonMessageThrottle` (too many messages), ChatThrottleLib tries again by itself: you do not see it.

## Messages that wait

A long message [waits](#why-long-messages-get-lost) while another long one leaves for the same destination. While it waits
you can still take it back. What was already handed to ChatThrottleLib is not taken back: it will reach the others.

### Cancel

```lua
local Comm = LibStub("AzerothLib-Comm-1.0")
Comm:Register("MyAddon", function() end)

local function done(result) print("result:", result) end
-- two long messages to the guild: the second one waits
Comm:Send("MyAddon", ("x"):rep(5000), "GUILD", nil, "BULK", done)
local handle = Comm:Send("MyAddon", ("y"):rep(5000), "GUILD", nil, "BULK", done)

if Comm:Cancel(handle) then
    print("not sent")   -- it was waiting: done("cancelled") has already run
end
```

`false` means too late: the message is leaving or has ended, and nothing changes. Keep the handle only to give it to
`Cancel`; its fields are not part of the library's promises.

### Replace with a newer one

When only the latest text matters, such as your current state, give it a key, the last argument of `Send`:

```lua
local Comm = LibStub("AzerothLib-Comm-1.0")
Comm:Register("MyAddon", function() end)

local function sendState(state)
    Comm:Send("MyAddon", state, "GUILD", nil, "BULK", nil, "state")
end

sendState(("a"):rep(5000))
sendState(("b"):rep(5000))   -- waits behind the first one
sendState(("c"):rep(5000))   -- takes the place of the second, which never leaves
```

A newer message with the same key, prefix, distribution and target takes the place of the one that waits, whose `done`
gets `"replaced"`. The key is any text you choose; messages without a key never replace one another.

- **Where the newer one goes.** With the same priority, to the place of the old one, so a text that changes often is not
  pushed to the back each time. It may then leave before a message you sent between the two. With another priority, where
  that priority puts a new message. The other messages keep their order.
- **A short newer text.** A message of one piece replaces the long one that waits, and leaves at once. If the older one is
  already leaving, the short one waits for it and goes next, so that the older text does not arrive after the newer one.
  While it waits it can be cancelled or replaced, like any other.
- **What has already left** is not replaced. ChatThrottleLib keeps the order of one priority, not the order between two:
  a message of one piece that left at once may be overtaken by a newer one of a higher priority.

### Options of Register

| Option | When missing | Meaning |
|---|---|---|
| `maxBytes` | 65536 | a longer message is thrown away while it arrives |
| `timeout` | 120 | seconds without a new piece before an unfinished message is forgotten |
| `maxStreams` | 64 | long messages arriving at the same time; past it, the one silent for longest is dropped |
| `wireLimit` | 255 minus the length of the prefix | bytes of each piece |

Set `maxBytes` near the longest message your addon really sends: it is what a stranger can make you keep in memory.

Set `maxStreams` to the long messages that can be arriving together: one for each sender and distribution. A raid of 40 that
answers on two distributions makes 80, more than 64. Each unfinished one can hold up to `maxBytes`.

### Counters

`sent` and `refused` count your messages, `waited` those that had to wait for another one, `replaced` and `cancelled`
those withdrawn while they waited: they count neither as sent nor as refused. `received` counts whole messages;
`expired`, `oversize` and `evicted` those dropped by the three limits; `crossed` those replaced by another one of the same
sender; `orphans` the pieces with no beginning. `streams` and `waiting` are what is arriving and waiting now.

## Why long messages get lost

A piece does not say which message it belongs to. The receiver puts together one message for each prefix, distribution and
sender, and a new beginning throws the old one away. ChatThrottleLib sends the different priorities in turns, so two long
messages sent together can mix:

```mermaid
sequenceDiagram
  participant S as Sender
  participant R as Receiver
  S->>R: BULK, first piece
  S->>R: NORMAL, first piece
  Note right of R: the BULK message is thrown away
  S->>R: BULK, next piece
  Note right of R: added to the NORMAL message
  S->>R: BULK, last piece
  Note right of R: a wrong text comes out
  S->>R: NORMAL, last piece
  Note right of R: no message to end: lost
```

Comm sends **one long message at a time** to each destination (prefix, distribution and target). The others wait, and the
one with the highest priority leaves next. Messages of one piece do not wait, because they cannot mix: so a short message may
arrive before a long one that you sent earlier (but not before an [older one with its key](#replace-with-a-newer-one)).

## Comm or AceComm-3.0

Both use the same wire format: an addon with Comm and one with AceComm-3.0 understand each other.

| | AceComm-3.0 (r1403) | Comm |
|---|---|---|
| Long messages with different priorities | can be lost | arrive, one after the other |
| A message that never ends | stays in memory until the reload | forgotten after `timeout` |
| Longest message accepted | no limit | `maxBytes` |
| Answer about the sending | at every piece | once, with the result |
| Handlers for a prefix | several | one |
| Tested in the game | for many years | not yet |

Use AceComm-3.0 if your messages are short, or if they all have one priority: you do not need this module.

## Good to know

- **One library for each prefix.** Register a prefix with Comm or with AceComm. With both, each one delivers the message.
- **AceComm keeps copies.** When any addon loads AceComm, it stores the long messages of every prefix, yours too. Comm removes
  the copies of its own prefixes, and touches nothing else.
- **No checksum.** If a piece is lost on the way, a wrong text may come out, as with AceComm. Check what you receive.
- **Secret values** are ignored on clients that have them.

## If your addon already has a send queue

Keep it, and put Comm below it: Comm cuts, hands over to ChatThrottleLib, tells the result and puts together what arrives.
Look at these points:

- **Give Comm a message only when it may leave.** One that waits in Comm leaves when its turn comes: your lockdown, the
  lifetime of your messages and a queue you save do not reach it. So keep "one long message at a time for each destination" in
  your own queue. `#Comm.Frame(text, limit) > 1` says that a text is long; `limit` is the `wireLimit` of your prefix, the option
  of `Register` or else 255 minus the length of the prefix. A message of one piece without a key never waits in Comm.
- **A key belongs to one prefix, distribution and target**, not to the whole addon. If a key of yours lets a message to a player
  replace one to the guild, keep it in your queue and give Comm none.
- **A refusal is known only when the whole message has been answered**, when `done` runs. If you send a refused message again
  and your messages must stay in order, hold the later ones of its priority to its destination until then: ChatThrottleLib
  would send them before your new try.
