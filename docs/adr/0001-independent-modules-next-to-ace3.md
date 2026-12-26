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
