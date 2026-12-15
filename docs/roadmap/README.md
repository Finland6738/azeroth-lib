# Development roadmap

One file per milestone; each file lists the **development steps** of that milestone. A step is one branch and one pull
request. The short overview and the rules of every step are in [ROADMAP.md](../../ROADMAP.md).

| Milestone | File | Goal | Steps | Release | State |
|---|---|---|---|---|---|
| **M0** | [M0-foundations.md](M0-foundations.md) | Repository, tests, *Bus*, *Comm*, documentation | 4 | — | done |
| **M1** | [M1-first-release.md](M1-first-release.md) | Check in the game, package, first release | 4 + R | `v0.1.0` | next |
| **M2** | [M2-safe.md](M2-safe.md) | *Safe*: the client's functions without errors or secret values | 3 + R | `v0.2.0` | proposed |
| **M3** | [M3-jobs.md](M3-jobs.md) | *Jobs*: long work spread over frames | 3 + R | `v0.3.0` | proposed |
| **M4** | [M4-store.md](M4-store.md) | *Store*: saved variables with schema and migrations | 4 + R | `v0.4.0` | proposed |
| **M5** | [M5-codec.md](M5-codec.md) | *Codec*, **feasibility first**: tables to checked text | 3 + R | `v0.5.0` | proposed |
| **M6** | [M6-stable.md](M6-stable.md) | Review, example addon, distribution | 4 + R | `v1.0.0` | proposed |

```mermaid
flowchart LR
  M0[M0 Foundations] --> M1[M1 First release]
  M1 --> M2[M2 Safe] --> M3[M3 Jobs] --> M4[M4 Store] --> M5[M5 Codec] --> M6[M6 Stable = v1.0.0]
```

M2 to M5 do not need each other: their order can change. The `R` step prepares the release: changelog, version, tag.

## Where the proposals come from

M2 to M5 are needs met again and again in existing addons, each time with a new copy of the same code. *Safe* and *Store*
were written anew in every addon looked at, *Jobs* in three of them, *Codec* in two. The modules start from that code,
without what ties it to one addon.
