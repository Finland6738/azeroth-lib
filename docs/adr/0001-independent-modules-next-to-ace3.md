# 0001. Independent modules next to Ace3

- Status: Accepted; point 3 amended by [ADR 0004](0004-small-modules-for-the-behaviour-of-the-client.md) (2026-12-26: small modules for the behaviour of the client may enter)
- Date: 2026-12-15

## Context

The first idea was one library in place of Ace3, LibDataBroker and LibDBIcon. Reading them showed few defects, all in how AceComm-3.0 puts long messages together. It also showed why a replacement would hurt:

- LibStub gives every addon the newest copy of a name. A changed library under the old name would replace the one other addons rely on; under a new name it is one more copy in memory.
- ChatThrottleLib shares one budget of the server among all addons. A second one would not know about the first.
- Ace3 follows the changes of the game client. A replacement would have to do the same.

The library should be useful to any addon developer, not to one family of addons.

## Decision

1. AzerothLib is a set of modules. Each has its own LibStub name and needs no other module.
2. Ace3, LibDataBroker, LibDBIcon and ChatThrottleLib are not rewritten.
3. A module enters when it is useful to addons of different kinds. Code tied to one addon (its theme, its settings, its list of client functions) stays there.
4. Comm keeps the wire format of AceComm-3.0. A number in every message would let a receiver separate crossed messages, but clients without Comm could not read it. The sender avoids the crossing instead: one long message at a time for each prefix, distribution and target.
5. Comm removes AceComm's copies of the messages of its own prefixes. AceComm stores the pieces of every prefix, registered or not, so using another receiver would not be enough. It touches the field `multipart_spool`, and only for prefixes that nobody registered with AceComm.

## Consequences

- An addon can take one module and keep everything else.
- Bus gives every addon its own instance. Comm is shared, because a prefix belongs to the whole client.
- A newer copy takes over the data of an older one while the game runs, so released fields cannot change meaning. Each module has a test for it.
- Point 5 depends on an internal field of AceComm. If it is renamed nothing breaks, but the copies stay until the reload, as today.

## In the game, 2026-12-27

The context above says that long messages of AceComm can be put together wrong. The check of step M1.7 (WoW Forever 1.60.1, one client, messages
to itself through the guild) handed AceComm-3.0 10 KB at BULK and 5 KB at ALERT together: **both arrived whole**, read by AceComm and by
Comm. The decision does not change.

- **What the code can do.** A receiver keeps one unfinished message for each prefix, distribution and sender, and a new first piece throws the
  old one away. Two long messages whose pieces alternate are lost.
- **What a local test shows** (`Tests/test_comm.lua`: the real AceComm-3.0 and ChatThrottleLib 32, a fake client). With nothing limiting the
  prefix, two priorities sent together alternate, and both messages are lost. The client limits each prefix, says
  [Warcraft Wiki](https://warcraft.wiki.gg/wiki/API_C_ChatInfo.SendAddonMessage) (10 messages, then 1 each second). With that limit,
  ChatThrottleLib gives each place that comes free to the same priority, so the pieces do not alternate: both messages arrive when no piece of
  the first had left before the second was handed over. When one had, the first is lost if the priority of the second is served before its own.
  Which priority is served first follows the order of `pairs` over a table of ChatThrottleLib. Two messages of one priority never mix.
- **Why both arrived is not proved.** The game did not say whether it refused a piece: ChatThrottleLib tries again by itself. The fake client
  with that limit took 365 s for the whole check (the game took 360 s), with the same counters of Comm.

So AceComm-3.0 r1403 **can** lose long messages, and does not always. An addon cannot choose which of the two happens: the limit, the order of
`pairs` and what is left of the limit are not in its hands.
