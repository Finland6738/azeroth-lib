# Changelog

## Unreleased

- AzerothLib-Bus-1.0: events inside one addon.
- AzerothLib-Bus-1.0: `EmitPaced` delivers an event in slices, `Emitting` says whether an event is being delivered; options `quietErrors` (nothing to the game's error handler), `onMeasure` (the time of each listener) and `events` (the known names).
- AzerothLib-Comm-1.0: long addon messages in the wire format of AceComm-3.0, one at a time for each destination, with limits on size, time and number of the messages arriving.
- AzerothLib-Comm-1.0: a message that waits can be cancelled (`Cancel`, with the handle `Send` returns) or replaced by a newer one with the same `key`; results `"cancelled"` and `"replaced"`, with their counters.
- Documentation: the manual in `docs/wiki`, published to the GitHub wiki, and the roadmap with one file for each milestone.
