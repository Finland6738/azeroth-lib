# Roadmap

This page is the short version and the rules every step follows. **The development steps of each milestone are in
[docs/roadmap/](docs/roadmap/README.md)**, one file per milestone.

## Where things stand (2026-12-15)

- **Built:** M0, the modules *Bus* and *Comm* with their offline tests. Nothing is released and nothing has run in the
  game client yet.
- **Next:** M1, the check in the game and the first release, `v0.1.0`.
- **Proposed:** M2 to M5, one new module each, and M6, `v1.0.0`. Their order and content may change until they start.

## Milestones

| Milestone | Branch prefix | Content | Exit criterion | Release |
|---|---|---|---|---|
| **[M0 – Foundations](docs/roadmap/M0-foundations.md)** | `step/m0-…` | Repository, offline tests with the real ChatThrottleLib and AceComm-3.0, *Bus*, *Comm*, documentation | both modules pass their tests, the manual covers every function | — |
| **[M1 – First release](docs/roadmap/M1-first-release.md)** | `step/m1-…` | A test addon for the game, the check with two clients, the package, the first addon that embeds the library | two long messages of different priorities arrive whole in the game | `v0.1.0` |
| **[M2 – Safe](docs/roadmap/M2-safe.md)** | `step/m2-…` | Calls to client functions that may be missing, raise or return secret values | an addon reads the client without an error on every client checked | `v0.2.0` |
| **[M3 – Jobs](docs/roadmap/M3-jobs.md)** | `step/m3-…` | Long work cut into slices, under a time limit for each frame | a job of one second never holds a frame longer than its limit | `v0.3.0` |
| **[M4 – Store](docs/roadmap/M4-store.md)** | `step/m4-…` | Saved variables with a schema number, migrations and defaults | data of a newer version is never damaged by an older one | `v0.4.0` |
| **[M5 – Codec](docs/roadmap/M5-codec.md)** | `step/m5-…` | **Feasibility first**: tables to checked text and back, for Comm | a damaged message is refused, never read wrong | `v0.5.0`, or a documented *not needed* |
| **[M6 – Stable](docs/roadmap/M6-stable.md)** | `step/m6-…` | Review of every public function, a complete example addon, distribution | checked in the game on every client named as supported | `v1.0.0` |

**Versions:** the milestone N is released as `v0.N.0`; fixes raise only the last number. The tag of the repository and
the `MINOR` of a module are separate numbers ([Versions](docs/wiki/Versions-and-Compatibility.md)).

## Rules for every step

1. One step is one branch and one pull request, merged when the checks are green.
2. A module enters only when it is useful to addons of different kinds, works alone, and keeps no data of the addon that
   uses it ([ADR 0001](docs/adr/0001-independent-modules-next-to-ace3.md)).
3. If a library in common use already does the job well, the result of the step is to say so, not to write another one.
4. Every public function has a test and a line in the manual. Every module has a test that loads a newer `MINOR` over a
   running older one.
5. What was released stays: a change that would break an addon needs a new name, not a new `MINOR`.
6. A change of code updates `CHANGELOG.md`, and `docs/wiki/` when a developer can see it.
7. What was not checked in the game is said, in the pull request and in the manual.
