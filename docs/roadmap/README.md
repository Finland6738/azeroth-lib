# Development roadmap

One file per milestone; each file lists the **development steps** of that milestone. A step is one branch and one pull
request. The short overview and the rules of every step are in [ROADMAP.md](../../ROADMAP.md).

## The library

| Milestone | File | Goal | Steps | Release | State |
|---|---|---|---|---|---|
| **M0** | [M0-foundations.md](M0-foundations.md) | Repository, tests, *Bus*, *Comm*, documentation | 4 | — | done |
| **M1** | [M1-first-release.md](M1-first-release.md) | *Bus* and *Comm* completed, *Timers*, package, check in the game | 7 + R | `v0.1.0` | done |
| **M2** | [M2-client.md](M2-client.md) | *Safe*, *Client*, *Report*: calls without errors, who the player is, error reports | 6 + R | in `v0.5.0` | done |
| **M3** | [M3-store.md](M3-store.md) | *Store*: saved variables with schema and migrations | 4 + R | in `v0.5.0` | done |
| **M4** | [M4-jobs-and-messages.md](M4-jobs-and-messages.md) | *Jobs*, *Comm*, two pages of the manual: long work, waiting messages, damaged messages | 7 + R | in `v0.5.0` | done: *Jobs*, and *Comm* corrected; no *Outbox* and no *Codec*, a page for each |
| **M5** | [M5-texts.md](M5-texts.md) | Language, text and hash: two pages of the manual, no module | 3 | `v0.5.0` | done |
| **M6** | [M6-stable.md](M6-stable.md) | Review, example addon, the gate for the addons, distribution | 8 + R | `v1.0.0` | M6.1 and M6.2 done; M6.3 passed in the game ([results](../checklists/M6.md)); `v0.5.0` released; M6.6 and M6.7, three additions to *Jobs* for Accord, in `v0.6.0`; M6.8, the names of players, in `v0.7.0`; a fix in *Comm*, in `v0.7.1`; all of them [passed in the game](../checklists/v1.md) on 2027-01-01; `v1.0.0` released, and in all five addons; left: M6.4 |

## The kit and the owner's addons

These pages concern the owner's six addons only ([ADR 0003](../adr/0003-one-library-for-everybody-one-kit-for-the-owners-addons.md)).
The kit has its own repository, its own versions and [its own roadmap](https://github.com/Finland6738/azeroth-kit/blob/main/docs/roadmap/README.md): `v1.0.0` came out on 2027-01-01. The three pages K here are the first plan, kept as it was written.

| Milestone | File | Goal | Steps | State |
|---|---|---|---|---|
| **F0** | [F0-urgent-fixes.md](F0-urgent-fixes.md) | Corrections that do not wait for the library | 6 | F0.6 left |
| **K1** | [K1-kit-tools.md](K1-kit-tools.md) | Repository, tools, workflows, mock client | 6 + R | moved to the kit: [state](https://github.com/Finland6738/azeroth-kit/blob/main/docs/roadmap/K1-tools.md) |
| **K2** | [K2-kit-look.md](K2-kit-look.md) | Theme, motion, keys | 4 + R | moved to the kit: [state](https://github.com/Finland6738/azeroth-kit/blob/main/docs/roadmap/K2-look.md) |
| **K3** | [K3-kit-widgets.md](K3-kit-widgets.md) | Widgets, window, tables | 4 + R | moved to the kit: [state](https://github.com/Finland6738/azeroth-kit/blob/main/docs/roadmap/K3-widgets.md) |
| — | [adoption.md](adoption.md) | Which addon takes what, and in which order | — | all five have `v1.0.0` on their main branch; only Threatwarden is released with the library, *Jobs* of `v0.5.0`. Next: what is left in each, then the kit |

```mermaid
flowchart LR
  F0[F0 Urgent corrections]
  M0[M0 Foundations] --> M1[M1 First release]
  M1 --> M2[M2 The client] --> M6[M6 Stable = v1.0.0]
  M1 --> M3[M3 Store] --> M6
  M1 --> M4[M4 Long work and messages] --> M6
  M1 --> M5[M5 Texts] --> M6
  M6 -->|gate M6.3| A[Adoption in the addons]
  K[The kit, in its own repository] --> A
```

**One check in the game, at the end:** each step writes its checks in the test addon, and the owner runs them all in one session (M6.3). The `R`
steps of M2 to M5 waited for it and became one release, `v0.5.0`.

**The addons come after the library:** adoption starts only when the gate M6.3 is passed ([adoption](adoption.md)).

M2 to M5 do not need each other, but M4 is easier after M2; the order written is the one proposed. F0, M1 and the kit can go on at the same
time, because they are in different repositories. The `R` step prepares the release: changelog, version, tag.

## Where the proposals come from

M1 to M5 are needs met again and again in existing addons, each time with a new copy of the same code. On 2026-12-26 the six addons of
the owner were compared: guarded calls and saved variables were written in every one, the event bus and timers in five, long work and
messages in fewer. The modules start from that code, without what ties it to one addon.
