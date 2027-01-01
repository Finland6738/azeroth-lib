# Troubleshooting

| What you see | Why | What to do |
|---|---|---|
| `Cannot find a library instance of "AzerothLib-…"` | the module is not loaded, or is loaded after your file | check the order in `embeds.xml` and in the TOC: [Installation](https://github.com/Finland6738/azeroth-lib/wiki/Installation#load-the-modules) |
| `attempt to index global 'LibStub'` | LibStub is not loaded, or is loaded after the module | load LibStub first |
| `Send: the prefix is not registered` | `Send` before `Register`, or after `Unregister` | register when your file loads |
| `Register` returns `false, "refused"` | the client did not take the prefix: with the third value `3`, too many prefixes are registered by all the addons together | use one prefix for the whole addon; you can call `Register` again later |
| `Register` returns `false, "taken"` | another part of your addon, or another addon, uses the prefix | choose a prefix nobody else has |
| `done` gets `"nolib"` | ChatThrottleLib is not loaded | load it before Comm |
| `done` gets `"stalled"` | the client accepted none of its pieces for two minutes: the chat may be closed | hold what must arrive: [A send queue](https://github.com/Finland6738/azeroth-lib/wiki/Send-Queue) |
| `done` gets `11` | the chat is closed to addons, as in some fights | wait until it opens: [A send queue](https://github.com/Finland6738/azeroth-lib/wiki/Send-Queue) |
| Every message arrives twice | the prefix is registered with Comm and with AceComm | keep one |
| Messages do not arrive, and `done` gets `0` | the other client does not have the prefix registered, or your check refuses the text | call `Comm:Stats(prefix)` on the other client: look at `received`, `expired`, `oversize` |
| A message arrives, and its table is wrong or cannot be read | a piece was lost, or it was made by hand | refuse it before you use it: [Texts from other players](https://github.com/Finland6738/azeroth-lib/wiki/Texts-From-Others) |
| `ATTIVITà`, or a search that does not find `Élodie` | `string.upper` and `string.lower` only know A to Z | ask the client: [Letters and accents](https://github.com/Finland6738/azeroth-lib/wiki/Letters-And-Accents) |
| Some texts stay in English after the player chose a language | they were read while the files load | read them when you draw: [Languages](https://github.com/Finland6738/azeroth-lib/wiki/Languages#the-rules) |
| A listener of the bus does not run | `On` returned `false`, or `accept` holds the event back | look at `bus:DebugLines()` |
| A listener fails and only the first error is shown | the same text goes to the game once | `bus.errorCount` and `bus.errors` have the others |
| A call set with a key never runs | each `After` with that key starts the wait again | use [Within](https://github.com/Finland6738/azeroth-lib/wiki/Timers#one-call-for-many) |
| `After` or `Every` returns `nil` | the client has no timers | run the function at once, or do without |
| The settings are lost at every start | `Store:Open` ran before `ADDON_LOADED`, or the variable is not in the `.toc` | open at your addon's own `ADDON_LOADED`: [Store](https://github.com/Finland6738/azeroth-lib/wiki/Store) |
| Changes to the settings are not saved | `store.readOnly` is set, or something put a new table in `store.data` or in a part | look at `store.readOnly`, `store.why` and `store.problems` |
| `open the part … before Fill gives it defaults` | the outer `Fill` ran first | open the parts, then `Fill`: [Parts](https://github.com/Finland6738/azeroth-lib/wiki/Store#parts-with-a-number-of-their-own) |
| `yield() was called inside a pcall…` | Lua 5.1 cannot give way there | put the `pcall` around one unit: [Jobs](https://github.com/Finland6738/azeroth-lib/wiki/Jobs#pcall-and-yield) |
| The game still stutters with *Jobs* | one unit takes too long: the module cannot cut it | set `onMeasure`, find the slices above 4 ms, and call `yield()` more often |
| A job never starts | a fight, or `hold` returns `true` | `combat = true`, and look at `jobs:DebugLines()` |

Still stuck? [[Reporting Bugs and Feedback|Reporting-Bugs-and-Feedback]].
