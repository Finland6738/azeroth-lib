# Comm

`AzerothLib-Comm-1.0` sends texts of any length between the addons of different players. It cuts them into pieces the game
accepts, gives them to ChatThrottleLib a few at a time and puts them together on the other side.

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
| `Comm:Register(prefix, fn [, opts])` | `fn(text, dist, sender)` runs for every whole message. Returns `true`, or `false`, a [reason](#reasons-of-register) and, for `"refused"`, what the client answered |
| `Comm:Unregister(prefix)` | stops, and forgets what was arriving; what you gave to `Send` still leaves |
| `Comm:Send(prefix, text, dist [, target [, prio [, done [, key]]]])` | sends; the prefix must be registered first. `done(result)` runs once. Returns a handle for `Cancel` |
| `Comm:Cancel(handle)` | withdraws a message that [waits](#messages-that-wait). Returns `true`, or `false` when it is too late |
| `Comm:Stats(prefix)` | a table with the [counters](#counters) of a prefix, or `nil` when it is not registered |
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
| `"refused"` | the client did not take this prefix, so no message of it would arrive. The third value is its answer: `3` too many prefixes are registered, `2` it calls the prefix invalid, `false` a client that gives no code |

Do not ignore a `false`. `Send` raises an error for a prefix that Comm does not have, so after `"prefix"`, `"client"` or `"refused"` it raises
at every message. After `"taken"` it does not raise: your messages leave, but what arrives goes to the handler registered first.

After `"refused"` *Comm* keeps nothing of the prefix: you can call `Register` again later. The client accepts a limited number of prefixes, for all addons together.
A prefix that is already registered with the client, such as by AceComm, is not refused. An answer that *Comm* cannot read or does not know is taken as a yes.
`"refused"` comes with `v0.7.1` (`MINOR` 4 of *Comm*): older copies return `true` there. In the game only the answer `0` has been seen; the refusals are those of the
[documentation of the client](https://warcraft.wiki.gg/wiki/API_C_ChatInfo.RegisterAddonMessagePrefix), tried with the offline tests.

### Results of Send

| Result | Meaning |
|---|---|
| `0` | the client accepted every piece. It does not mean somebody received it |
| another number | the first refusal of the client, a value of `Enum.SendAddonMessageResult` |
| `"nolib"` | ChatThrottleLib is not loaded |
| `"error: …"` | ChatThrottleLib raised an error |
| `"stalled"` | nothing of it left for 120 to 135 seconds after it had begun, so the others have forgotten what they had. [Up to four of its pieces](#how-fast) may still leave |
| `"replaced"` | a newer message with the same key took its place: it did not leave |
| `"cancelled"` | you called `Cancel` while it waited: it did not leave |

When the client answers `AddonMessageThrottle` (too many messages), ChatThrottleLib tries again by itself: you do not see it.

## Messages that wait

A long message [waits](#why-long-messages-get-lost) while another long one leaves for the same destination. While it waits
you can still take it back. A message that has begun is not taken back, nor one of one piece: it will reach the others.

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

`false` means too late, and nothing changes: the message has ended, or is not behind another one any more. It may still wait for its turn to leave. Keep the handle only to give it to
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
- **A short newer text.** A message of one piece replaces the long one that waits, and does not wait for the others. If the older one is
  already leaving, the short one waits for it and goes next, so that the older text does not arrive after the newer one.
  While it waits it can be cancelled or replaced, like any other.
- **What does not wait for another message** is not replaced: one of one piece, or one that has begun. A message of one piece may
  be overtaken by a newer one of another priority, now and then also a lower one: give both the same priority if their order matters.

### Options of Register

| Option | When missing | Meaning |
|---|---|---|
| `maxBytes` | 65536 | a message in pieces that grows longer is thrown away while it arrives. One that fits in one piece, up to 255 bytes, arrives whatever `maxBytes` says |
| `timeout` | 120 | seconds without a new piece before an unfinished message is forgotten |
| `maxStreams` | 64 | long messages arriving at the same time; past it, the one silent for longest is dropped |
| `wireLimit` | 255 minus the length of the prefix | bytes of each piece |
| `onError` | none | `onError(err, prefix)` runs at every error of `fn`, and of the `done` of a message of this prefix, while the stack of the error is still there: [below](#errors) |

Set `maxBytes` near the longest message your addon really sends: it is what a stranger can make you keep in memory.

Set `maxStreams` to the long messages that can be arriving together: one for each sender and distribution. A raid of 40 that
answers on two distributions makes 80, more than 64. Each unfinished one can hold up to `maxBytes`.

### Errors

An error in `fn` or in `done` stops nobody. It goes to the game's error handler **each time**, also with `onError`: *Comm* keeps no list and has no `quietErrors`.
With `onError` it also reaches your addon, such as its [[report|Report]]:

```lua
local Comm = LibStub("AzerothLib-Comm-1.0")
local report = LibStub("AzerothLib-Report-1.0"):New("MyAddon")
local function onError(err) report:Error(err, debugstack and debugstack()) end
Comm:Register("MyAddon", function(text) print(text) end, { onError = onError })
```

- It is the function you gave to `Register` when the message was sent: a `done` that runs after `Unregister` still has it.
- `err` is the error as it was raised, so it may be any value, also a secret one: `report:Error` takes it as it is.
- An error in `onError` itself is lost, and the first one still reaches the game.
- A copy of *Comm* of `v0.1.0` ignores the option. That copy serves only addons that all embed `v0.1.0`: with yours loaded, yours is used.
  An addon that kept a function of the older copy in a local, such as `local Send = Comm.Send`, goes on calling the older one: call `Comm:Send`.

### Counters

`sent` and `refused` count your messages, `waited` those that had to wait for another one, `replaced` and `cancelled`
those withdrawn while they waited: they count neither as sent nor as refused. `received` counts whole messages;
`expired`, `oversize` and `evicted` those dropped by the three limits; `crossed` those replaced by another one of the same
sender; `orphans` the pieces with no beginning. `streams` are the long messages arriving now, and `waiting` those of yours that wait for another one to the same destination.

## Why long messages get lost

A piece does not say which message it belongs to. The receiver puts together one message for each prefix, distribution and
sender, and a new beginning throws the old one away. So two long messages whose pieces alternate are lost. When nothing but
ChatThrottleLib holds the pieces back, it sends the different priorities in turns, and two long messages sent together
alternate:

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

The client also limits each prefix ([How fast](#how-fast)), and then ChatThrottleLib may send one message whole before the
other, so that both arrive. What is known of AceComm-3.0:

- **In a local test**, with the real AceComm-3.0 and ChatThrottleLib 32 and a fake client: with no limit both messages are lost.
  With the limit of each prefix, both arrive when no piece of the first had left before the second was handed over. When one had,
  the first is lost if ChatThrottleLib serves the priority of the second before its own. Two messages of one priority never mix.
- **In the game** (WoW Forever, one client, 2026-12-27): 10 KB at BULK and 5 KB at ALERT handed over together both arrived
  whole. It was one try, and why is
  [not proved](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0001-independent-modules-next-to-ace3.md#in-the-game-2026-12-27).

Comm sends **one long message at a time** to each destination (prefix, distribution and target). The others wait, and the
one with the highest priority leaves next. Messages of one piece do not wait for them, because they cannot mix: so a short message may
arrive before a long one that you sent earlier (but not before an [older one with its key](#replace-with-a-newer-one)).

## How fast

ChatThrottleLib sends about 800 bytes a second, for all addons together. The client also limits each prefix:
[Warcraft Wiki](https://warcraft.wiki.gg/wiki/API_C_ChatInfo.SendAddonMessage) says 10 messages, then 1 each second, whispers
outside instances not counted, and the server can change it. ChatThrottleLib tries a refused piece again by itself, so an addon
sees only the time. 20 KB is about 85 pieces: with that limit, more than a minute. On WoW Forever the messages of the test addon
took 360 s, about what that limit gives.

**Who leaves first.** All your messages of one prefix share that limit, so *Comm* chooses the order:

- the highest priority first, in turns if it has several destinations, and to one destination in the order you sent them;
- **an urgent message waits for four pieces at most**, about four seconds with that limit, also behind 40 KB. *Comm* gives ChatThrottleLib no more than that at a time;
- a lower priority waits for the higher ones, but not for ever: after ten seconds it gets one piece in four, so a message that has begun goes on;
- outside instances the whispers have four pieces of their own, because the client counts them apart. In an instance they are with the rest,
  but for those that were already waiting when you entered: behind a very long one of these an urgent message can still wait for minutes.

A flood is still a flood: with 200 messages waiting the last one leaves after three minutes, and with long ones to many destinations at once some can stop for two minutes and end as `"stalled"`. Spread out what can wait, such as a history or a full copy
of your data, and give it `"BULK"`.

**After `"stalled"`** nothing more of the message is handed over. The pieces that ChatThrottleLib still has cannot mix with your next message. If they were the last ones of the message it
can still arrive whole, so do not send it again without an id in it.

**Do not send again at once from `done` after a refusal**: the client would refuse again, up to a hundred times in each frame. Wait some seconds: [[a send queue|Send-Queue]] shows how.

> Until `v0.1.0` *Comm* gave everything to ChatThrottleLib at once: a message behind 30 KB of another priority, also an `"ALERT"` one, could wait for more than two
> minutes and end as `"stalled"`. In the game (WoW Forever, one client, 2026-12-27) a short `"ALERT"` behind 6 KB of `"BULK"` came back after 4 s, the long one after 17 s. The reasons are in
> [ADR 0012](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0012-no-outbox-and-few-pieces-at-a-time.md).

## Comm or AceComm-3.0

Both use the same wire format: an addon with Comm and one with AceComm-3.0 understand each other.

| | AceComm-3.0 (r1403) | Comm |
|---|---|---|
| Long messages with different priorities | [can mix and be lost](#why-long-messages-get-lost) | arrive, one after the other |
| A message that never ends | stays in memory until the reload | forgotten after `timeout` |
| Longest message accepted | no limit | `maxBytes` |
| Answer about the sending | at every piece | once, with the result |
| Handlers for a prefix | several | one |
| Tested in the game | for many years | on WoW Forever with one client and messages to itself; not yet with a second client |

Use AceComm-3.0 if your messages are short, or if they all have one priority: you do not need this module.

## Good to know

- **One library for each prefix.** Register a prefix with Comm or with AceComm. With both, each one delivers the message.
- **AceComm keeps copies.** When any addon loads AceComm, it stores the long messages of every prefix, yours too. Comm removes
  the copies of its own prefixes, and touches nothing else.
- **No checksum.** If a piece is lost on the way, a wrong text may come out, as with AceComm. [[Texts from other players|Texts-From-Others]] has the code that refuses it, and the limits for a text made to do harm.
- **Secret values** are ignored on clients that have them.
- **An error in `fn` or in `done`** stops nobody: [Errors](#errors). To keep it from the game's error handler, put your own `pcall` in your function.
- **The 255 bytes of the client** are those of the text: on WoW Forever the prefix is not counted, and a longer text is cut while
  the client answers that it was sent. Comm leaves room for the prefix all the same.

## What is promised

From `v0.1.0`, in the sense of [[Versions and Compatibility|Versions-and-Compatibility#what-is-promised]]:

| | |
|---|---|
| Functions | `Register`, `Unregister`, `Send`, `Cancel`, `Stats`, `Frame`, with their arguments and what they return |
| Options | `maxBytes`, `timeout`, `maxStreams`, `wireLimit`, and what each is when missing; `onError` from `v0.5.0` |
| Fields you may read | those of the table of `Stats`: `sent`, `refused`, `waited`, `replaced`, `cancelled`, `received`, `expired`, `oversize`, `evicted`, `crossed`, `orphans`, `streams`, `waiting` |
| Fixed words | of `Register`: `"prefix"`, `"handler"`, `"taken"`, `"client"`, `"refused"` (from `v0.7.1`); of `Send`: `"nolib"`, `"stalled"`, `"replaced"`, `"cancelled"`, and a text that begins with `"error: "` |
| The pieces | the wire format: AceComm-3.0 and every version of *Comm* read them |
| Not promised | every field of a handle and of the library; the order in which messages of different priorities leave, and how fast; the text after `"error: "` |

## If your addon already has a send queue

Keep it, and put Comm below it: Comm cuts, hands over to ChatThrottleLib, tells the result and puts together what arrives. To write
one, begin from [[A send queue|Send-Queue]]. Look at these points:

- **Give Comm a message only when it may leave.** One that waits in Comm leaves when its turn comes: your lockdown, the
  lifetime of your messages and a queue you save do not reach it. So keep "one long message at a time for each destination" in
  your own queue. `#Comm.Frame(text, limit) > 1` says that a text is long; `limit` is the `wireLimit` of your prefix, the option
  of `Register` or else 255 minus the length of the prefix. A message of one piece without a key waits only for its turn to leave.
- **A key belongs to one prefix, distribution and target**, not to the whole addon. If a key of yours lets a message to a player
  replace one to the guild, keep it in your queue and give Comm none.
- **A refusal is known only when the whole message has been answered**, when `done` runs. If you send a refused message again
  and your messages must stay in order, hold the later ones of its priority to its destination until then: ChatThrottleLib
  would send them before your new try.
