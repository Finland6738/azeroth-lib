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
| `Comm:Send(prefix, text, dist [, target [, prio [, done]]])` | sends; the prefix must be registered first. `done(result)` runs once |
| `Comm:Stats(prefix)` | a table with the [counters](#counters) of a prefix |
| `Comm.Frame(text, limit)` | the pieces of a text, for your tests (called with a dot) |

- `dist` and `target` are those of the game's `SendAddonMessage`: `"GUILD"`, `"PARTY"`, `"RAID"`, `"WHISPER"` with a name…
- `prio` is `"ALERT"`, `"NORMAL"` (used when missing) or `"BULK"`, the priorities of ChatThrottleLib.
- `Send` raises an error when the prefix is not registered, or when `text` or `dist` is not a text.

### Reasons of Register

| Reason | Meaning |
|---|---|
| `"prefix"` | not a text, empty, or longer than 16 characters |
| `"handler"` | `fn` is not a function |
| `"taken"` | the prefix is already registered with Comm, by you or by another addon |
| `"client"` | this client cannot register prefixes |

### Results of Send

| Result | Meaning |
|---|---|
| `0` | the client accepted every piece. It does not mean somebody received it |
| another number | the first refusal of the client, a value of `Enum.SendAddonMessageResult` |
| `"nolib"` | ChatThrottleLib is not loaded |
| `"error: …"` | ChatThrottleLib raised an error |
| `"stalled"` | no answer for 120 seconds |

When the client answers `AddonMessageThrottle` (too many messages), ChatThrottleLib tries again by itself: you do not see it.

### Options of Register

| Option | When missing | Meaning |
|---|---|---|
| `maxBytes` | 65536 | a longer message is thrown away while it arrives |
| `timeout` | 120 | seconds without a new piece before an unfinished message is forgotten |
| `maxStreams` | 64 | long messages arriving at the same time; past it, the one silent for longest is dropped |
| `wireLimit` | 255 minus the length of the prefix | bytes of each piece |

Set `maxBytes` near the longest message your addon really sends: it is what a stranger can make you keep in memory.

### Counters

`sent` and `refused` count your messages, `waited` those that had to wait for another one. `received` counts whole messages;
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
arrive before a long one that you sent earlier.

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
