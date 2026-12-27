# 0012. No Outbox: a page of the manual, and Comm gives ChatThrottleLib a few pieces at a time

- Status: Accepted (steps M4.3 and M4.4; [checked on WoW Forever](#in-the-game-2026-12-27) with one client on 2026-12-27)
- Date: 2026-12-27

## Context

The roadmap proposed a module *Outbox*: the queue that an addon keeps above its sending code, for messages that wait for the right moment. The
question of [rule 3](../../ROADMAP.md#rules-for-every-step) is whether it is worth one. The step also had to settle the known limit of *Comm*: a message
behind 30 KB or more could end as `"stalled"`.

Read for it, on the main branches of 2026-12-27 and by reading only: Accord, Threatwarden and Unspoken, which are released and in use, then Finland Dragon
Credit Points (FDCP) and Prestige; their changelogs and issues. The addons are GPL-3.0: their needs were taken, not their code.

### Who holds messages in a queue

| | Messages to other addons | A queue |
|---|---|---|
| **Accord** | yes, much | **yes**: `Net/Transport.lua`, for what two players say to each other (votes, ballots, applications, kudos), nearly all whispers. The guild's data left it with `v1.0.0`: that has a sending of its own, with its own pace, and so has the auction data |
| **Threatwarden** | none. One line of text in the chat, from one place | no |
| **Unspoken** | none. A text in the chat when the player asks, refused at once in a lockdown | no |
| FDCP | yes, by *Comm* | yes, **adapted from Accord's**: its file says so. The same needs, once |
| Prestige | none yet | its plan writes one of its own before the library comes |

So of the released addons **one** has the need. The two queues that exist are one queue and its copy.

### What the queue of Accord is made of

| Common | Its own |
|---|---|
| a key that replaces, a lifetime for each type, 200 messages at most, a hold in a lockdown, a new try after a refusal, a copy in the saved file | the guild a message belongs to, and what to do with no guild or one not known yet |
| | how a whisper's target is spelled, chosen when it leaves; partners of an older version |
| | types only for officers, types that may be paused, the silence during a boss, the demonstration |
| | a rate for each type and a pause for each channel, from a time before the client's limit was known |
| | the conversion of a saved queue when the protocol changes |
| | the quarantine of who sends too much, tied to its guild sync |

The left column is about a hundred lines. The right one is most of the file, and stays in the addon with or without a module.

### Facts about the client

| Fact | Source | Checked in the game |
|---|---|---|
| Each prefix may send 10 messages, then 1 each second; whispers outside instances are not counted; the server can change it | [wiki](https://warcraft.wiki.gg/wiki/API_C_ChatInfo.SendAddonMessage) | not proved; the time of the checks of M1.7 agrees |
| A piece refused with `3` is tried again by ChatThrottleLib; one refused with `8` or `11` is answered to the sender | its code, version 32 | no |
| ChatThrottleLib serves its three priorities in the order of `pairs`, at each round the same | its code | no |
| `InChatMessagingLockdown` says whether the chat is closed to addons; when it closes and opens is not known | [ADR 0007](0007-who-the-player-is-and-what-is-restricted.md) | only that it answers `false` outside instances |
| `AreOutgoingAddonChatMessagesRestricted` says yes on WoW Forever while messages go through | ADR 0007 | yes: it must not hold a queue |

## Decision

### 1. No module

**`AzerothLib-Outbox-1.0` is not written.** [A page of the manual](../wiki/Send-Queue.md) gives the rules and a queue of about 130 lines on
*Comm*, *Client* and *Timers*, which the tests run.

1. **One released addon needs it.** Rule 2 of the roadmap asks for addons of different kinds.
2. **Nothing in it must be shared.** *Jobs* is a module because addons that do not know each other share a frame. What messages share, the pace, is
   already in one place: ChatThrottleLib.
3. **It would be mostly questions to the addon**: what may leave now, to whom, for how long, what is still true at the next login. A module that asks for
   all of it is longer to learn than the page.

What each released addon would have gained: Accord some of the hundred lines of the left column, and a second place to look when a vote is
lost; Threatwarden and Unspoken nothing.

**When to ask again:** when FDCP's turn comes and Prestige has its queue. If three addons of different kinds then hold the same rules, the page becomes a module, and its
code is a beginning.

**Who does what:**

| | *Comm* | The page's queue, so the addon | The addon alone |
|---|---|---|---|
| Cut, put together, one long message at a time | yes | | |
| Pace | with ChatThrottleLib | no second brake | how often it makes a message |
| A newer message in place of an older one | among those that wait in *Comm* | among those that wait in the queue | the key |
| Hold, lifetime, limit, new try | | yes | the numbers, the reasons to hold |
| Logout | | saves plain fields | which saved variable, what is still true |
| Told once how it ended | yes | yes, with two results more | |
| Limits on what arrives | bytes, time, number | | how much a sender may make it decode |

### 2. The limit of Comm: corrected in Comm

**What happened.** *Comm* gave ChatThrottleLib all the pieces of a message at once. With 40 KB of one priority waiting, a message of another priority has a
queue of its own there; the client accepts one piece each second, and ChatThrottleLib offers it to its priorities always in the same order. The first takes
every place. In a fake client with the limit of the wiki, with the real ChatThrottleLib, seconds from the sending to the arrival:

| 40 KB to the guild, then | `v0.1.0` | Now |
|---|---|---|
| BULK, then 100 bytes ALERT to the guild | 157, **told `"stalled"` at 120** | 5 |
| BULK, then 5 KB ALERT to the group | 177, **`"stalled"`** | 26 |
| ALERT, then 100 bytes BULK | 1 | 14 |
| ALERT, then 5 KB BULK to the group | 21 | 177, not stalled |
| the 40 KB themselves | 155 to 177 | 157 to 177 |

Which of the two orders suffers depends on a table of ChatThrottleLib, so the urgent message was the one held back as often as not.

**Why in *Comm* and not in the page.** An addon cannot avoid it from above: it does not know what *Comm* still has, and one with no queue has the same defect. The addon that
measured it uses *Comm* below a queue.

**The rules now** (`MINOR` 3):

1. **A feed for each prefix, and outside instances one more for its whispers**, which the client counts apart there. ChatThrottleLib holds at most **4 pieces** of a feed; the next one goes when one
   is answered. *Comm* has **no clock and no pace of its own**: it is ChatThrottleLib's, so there is no double brake, and all the messages together take no
   longer than before (a test compares the two).
2. **Those four have one priority.** Before the priority changes they have all left. So ChatThrottleLib never has two to choose from.
3. **The most urgent first; the destinations of one priority in turns; to one destination in the order of sending.**
4. **One piece in four goes to who was served the longest ago**, if that is more than 10 seconds. A receiver forgets a message that stops for 120 seconds, also in the
   versions already released, so one that has begun must go on. With many destinations at once it can still stop for 120 seconds: then it is `"stalled"`, and not `0`, because the
   receiver has forgotten it.
5. **If the other feed of the prefix has had no answer for 10 seconds, this one stops handing** until it has, for 20 seconds at most. This is for a client that counts the whispers also where rule 1 does not
   expect it: neither feed takes every place, but priorities do not count between the two.
6. **`"stalled"` is only for a message that has begun**: 120 seconds without an answer about it. One that waits in *Comm* for its first piece is not stalled. The rest of a stalled message does not leave any
   more: at most four pieces still may, and nobody can put them together, unless they were the last of the message.
7. **After `"stalled"` nothing mixes**: the next long message to that destination goes to the same queue of ChatThrottleLib, behind those pieces, until they are answered.
8. **After 100 refused pieces in one frame nothing more is handed until the next one**, so a `done` that sends again at once cannot stop the game. In `v0.1.0`, with a client that refuses at once, that ended in an error of Lua or in a frame without end.

**What does not change:** the names, the arguments, the results and the pieces, byte for byte (a test compares them with `v0.1.0`). `Cancel` still answers `false` for a message that
has begun, and for one of one piece, also when it still waits: a new answer there would break who relies on it.

**Loaded over `v0.1.0` while messages wait.** What the older copy gave to ChatThrottleLib counts as handed, and the new messages wait for it. So once, at that moment, a message can wait
longer than with either copy: all that the older one had given comes first, minutes if it was 40 KB. It is not told as stalled. The copies load at the login, when little has been sent.

### 3. The rules of the page

| Question | Answer |
|---|---|
| A key, and the older one is already leaving | the newer waits and follows. If the older is refused, it is not tried again |
| Useless after some time | each message has its seconds; `done("expired")`. That also ends the tries |
| Too many | 50, and one more when a refused one comes back; the oldest of the lowest priority goes, `done("full")` |
| Pauses, a rate for each kind | none. ChatThrottleLib and the client already keep the pace; Accord's were written before that was known. A rate belongs where messages are made |
| A condition that holds | a closed chat, and what the addon adds. `Client.Listen` wakes the queue; one timer of 5 seconds, only while something waits, covers a change nobody told |
| A new try | after `3`, `8` and `11`, 5 seconds later, until the message expires. Not after the others |
| Two copies | see below |
| Logout | what waits is saved with its deadline; what *Comm* has is lost, and is not saved, or it could leave twice. At the login: too old, another format, another guild, are dropped. No module writes a saved variable |
| An error in `done` | goes to the game, and the queue goes on |
| Order | by priority, then by age; one message at a time. One that must wait holds only those to the same place |

**Never two copies, but for two cases.** A refused message of one piece did not leave. A long one refused in part did not arrive whole; the receiver may put a wrong text together from the rest, because the
wire format has no checksum, and then gets the right one. What stays: after `"stalled"` a piece may still leave, so the page
does not try again; and a client that stops between the sending and the writing of its file may send again what it saved before. Who cannot accept it puts an id in the text.

### 4. Two questions left by the roadmap

- **A function called at each answered piece: no.** The addon that uses *Comm* below its queue does without it. A new try must wait for the whole message to be answered in any case, or its pieces would mix with
  the rest. An optional argument can still be added later.
- **A limit on what one sender can make an addon decode: not here.** Accord alone has it, tied to its sync. *Comm* limits the bytes, the time and the number of what arrives; decoding comes after. *Codec* is where to ask it again.

### 5. For the released addons

| Addon | Today | With *Comm* and the page | Can it live with it? |
|---|---|---|---|
| **Accord** | takes the pieces to ChatThrottleLib by itself, and holds a second long message to the same place for 60 s | *Comm* keeps one at a time | yes, and its own guard goes away |
| | a vote behind the guild's data can wait for minutes | seconds, if both go by *Comm*. Its guild sync goes straight to the client on other prefixes, and is not touched | yes |
| | a key, a lifetime, 200 messages, a file at logout | the same, with its numbers | yes; tried in the tests |
| | three tries after a refusal | tries until the lifetime ends | yes; a refusal costs the client nothing |
| | pauses and rates | none | yes, to look at in its own measures |
| | saved messages of the last release | brought over by the addon, field by field | yes; tried in the tests |
| | partners with older versions | the pieces are the same | yes: read by AceComm-3.0 and by `v0.1.0` in the tests |
| | the queue as it is | may also stay, above *Comm* | yes, and that is less work |
| **Threatwarden** | sends nothing to other addons | nothing | nothing to do |
| **Unspoken** | sends nothing to other addons | nothing | nothing to do |

## Alternatives considered

- **The module, for Accord and FDCP.** FDCP's is a copy, so it proves one need and not two; and its turn is after the others.
- **A larger time before `"stalled"`.** The receivers, also those of the released versions, forget after 120 seconds: the sender would say "sent" of a message that was lost.
- **One long message for each prefix**, instead of one for each destination. Simpler; but a short urgent message, or an urgent long one, would wait for all of a BULK one.
- **All the pieces in one priority of ChatThrottleLib.** It keeps their order, so an urgent message would wait behind 170 pieces.
- **Fewer than 4 pieces.** With one, each piece would wait for the next round of ChatThrottleLib. With more, the urgent message waits longer: each piece is a second.
- **A pace in *Comm*, as the wiki says it.** The number is the server's and can change; ChatThrottleLib already finds it by trying.
- **Taking pieces back from ChatThrottleLib.** Its lists are its own, and every addon shares it.

## Consequences

- A low priority waits longer than before behind a high one: that is what a priority means.
- *Comm* has some 240 lines more, and a mistake in the feed would hold every message of a prefix. The tests send random traffic of every kind, with refusals, cancellations and a change of copy, and ask for each
  message one answer that is true.
- Messages of other addons on other prefixes are not held: ChatThrottleLib shares its bytes among them as before.
- The pieces that wait are in *Comm* and not in ChatThrottleLib. Both lose them at a `/reload`.

- While the client refuses everything for a long time, ChatThrottleLib gets 4 pieces more every two minutes, for those told as `"stalled"`. The older copy gave it everything at once.

## The second look

Before this was proposed, a reader who had not written it looked for a way to lose a message, to send it twice, to block a prefix or to flood a channel, and proved each by running it; then looked again at the corrections. What was found is
corrected, and has a test:

| Found | Now |
|---|---|
| The queue of the page stopped for ever when a `done` raised, or when the text was not a text | the error goes to the game; wrong arguments raise in the caller's line |
| In the queue, a place that keeps being refused held all the others until its message expired | it holds only what goes to the same place |
| In the queue, the newest text of a key could be thrown out because the queue was full, and the older one was given up too | the older one is tried again |
| A long message that stopped for more than two minutes was told `0`, and the receivers had forgotten it | `"stalled"`, and its rest does not leave |
| In an instance an urgent whisper waited up to three minutes behind a long message to the guild, and the other way round | there whispers and the rest are one feed, but for whispers that waited since before the door |
| Whispers that the client keeps refusing held the messages to the guild for minutes | 20 seconds at most, and then until the next look, every 15 |
| The newer copy loaded inside a `done("stalled")` of the older one: the prefix was blocked for ever | what the older one has ended is let go |
| A ChatThrottleLib that answers one piece twice blocked the prefix for ever | the second answer does not count |
| An addon that kept the older `Send` and sends again at each refusal stopped the game | rule 8 looks at the refusals and not at who sends |
| An error in the middle of the feed, or of a lane, would have blocked it | only until the next look |
| At the door of an instance a new whisper could overtake older ones to the same player | it goes behind those of its priority |

Not corrected:

- **A ChatThrottleLib that never calls the function it is given.** `v0.1.0` gave it everything and told `"stalled"`; now four pieces leave every two minutes, and a longer message does not arrive. No such version is known, and AceComm-3.0
  needs that call too.
- **`"GUILD"` and `"guild"` are two destinations** for *Comm*, so two long messages could mix. It was so in `v0.1.0`; the manual writes them in capital letters.
- **A long whisper begun outside an instance** keeps a feed of its own inside. In the fake client a 5 KB ALERT message to the raid behind 60 KB of it took 222 seconds; with `v0.1.0` it was `"stalled"`.
- What `v0.1.0` had already told as `"stalled"` before the newer copy loaded, and ChatThrottleLib still holds, could mix with the next long message, as it could before.

## To check in the game

In `/aztest session` ([M4](../checklists/M4.md)), one client: a short ALERT message sent behind 6 KB of BULK to the guild comes back before it, both whole; when each comes back; and how
long a whisper to oneself takes meanwhile, which says whether whispers are counted apart.

Not shown by it: 40 KB, which would hold the prefix for minutes; a closed chat; an instance; another player who receives.

## In the game, 2026-12-27

WoW Forever 1.60.1, one client, to the guild, outside instances. A short ALERT message sent behind 6 KB of BULK came back after 4.4 s, the long one after 16.7 s, both whole and once. 16.7 s
for 26 pieces is the limit of the wiki, so the server holds the messages and not only ChatThrottleLib. A whisper to oneself sent meanwhile came back after 0.2 s: **whispers are counted apart** there.
