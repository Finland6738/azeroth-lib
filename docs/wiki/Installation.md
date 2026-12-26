# Installation

This page is for addon developers. Players install nothing: the library comes inside the addons that use it.

## What you need

| | For | Where it comes from |
|---|---|---|
| **LibStub** | every module | Ace3, or on its own |
| **ChatThrottleLib** | Comm | the folder `AceComm-3.0` of Ace3, or on its own |

They are not included in AzerothLib. If your addon already embeds AceComm-3.0, you have both.

## Copy the folders

1. Download the [repository](https://github.com/Finland6738/azeroth-lib).
2. Copy the folders of the modules you want, for example `AzerothLib-Bus-1.0`, into `Libs/AzerothLib/` of your addon.
   Copy [LICENSE](https://github.com/Finland6738/azeroth-lib/blob/main/LICENSE) too.
3. [Load them](#load-the-modules).

## With the BigWigs packager

There is no tag yet, so this works from the first release on. In the `.pkgmeta` of your addon:

```yaml
externals:
  MyAddon/Libs/AzerothLib:
    url: https://github.com/Finland6738/azeroth-lib
    tag: v0.1.0
```

Always name a tag: without one you get whatever is on `main` that day.

## Load the modules

Load the modules after the libraries they need and before your own files. In the `embeds.xml` of your addon:

```xml
<Ui xmlns="http://www.blizzard.com/wow/ui/">
	<Script file="Libs\LibStub\LibStub.lua"/>
	<Script file="Libs\ChatThrottleLib\ChatThrottleLib.lua"/>
	<Include file="Libs\AzerothLib\AzerothLib-Bus-1.0\AzerothLib-Bus-1.0.xml"/>
	<Include file="Libs\AzerothLib\AzerothLib-Comm-1.0\AzerothLib-Comm-1.0.xml"/>
	<Include file="Libs\AzerothLib\AzerothLib-Timers-1.0\AzerothLib-Timers-1.0.xml"/>
</Ui>
```

With Ace3, the first two paths are usually `Libs\Ace3\LibStub\LibStub.lua` and
`Libs\Ace3\AceComm-3.0\ChatThrottleLib.lua`.

## Check that it works

In the game:

```
/dump LibStub("AzerothLib-Bus-1.0", true) ~= nil
```

`true` means the module is loaded. If not, see [[Troubleshooting|Troubleshooting]].

Next: [[Getting started|Getting-Started]].
