# Troubleshooting

| What you see | Why | What to do |
|---|---|---|
| `Cannot find a library instance of "AzerothLib-…"` | the module is not loaded, or is loaded after your file | check the order in `embeds.xml` and in the TOC: [Installation](https://github.com/Finland6738/azeroth-lib/wiki/Installation#load-the-modules) |
| `attempt to index global 'LibStub'` | LibStub is not loaded, or is loaded after the module | load LibStub first |
| `Send: the prefix is not registered` | `Send` before `Register`, or after `Unregister` | register when your file loads |
| `Register` returns `false, "taken"` | another part of your addon, or another addon, uses the prefix | choose a prefix nobody else has |
| `done` gets `"nolib"` | ChatThrottleLib is not loaded | load it before Comm |
| Every message arrives twice | the prefix is registered with Comm and with AceComm | keep one |
| Messages do not arrive, and `done` gets `0` | the other client does not have the prefix registered, or your check refuses the text | call `Comm:Stats(prefix)` on the other client: look at `received`, `expired`, `oversize` |
| A listener of the bus does not run | `On` returned `false`, or `accept` holds the event back | look at `bus:DebugLines()` |
| A listener fails and only the first error is shown | the same text goes to the game once | `bus.errorCount` and `bus.errors` have the others |

Still stuck? [[Reporting Bugs and Feedback|Reporting-Bugs-and-Feedback]].
