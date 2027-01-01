# Installation

This page is for addon developers. Players install nothing: the library comes inside the addons that use it.

## What you need

| | For | Where it comes from |
|---|---|---|
| **LibStub** | every module | Ace3, or on its own |
| **ChatThrottleLib** | Comm | the folder `AceComm-3.0` of Ace3, or on its own |

They are not included in AzerothLib. If your addon already embeds AceComm-3.0, you have both.

## With the BigWigs packager

Name a tag of the repository in the `.pkgmeta` of your addon:

```yaml
externals:
  Libs/AzerothLib:
    url: https://github.com/Finland6738/azeroth-lib
    tag: v0.5.0
```

`v0.5.0` is the last version checked whole in the game. `v0.6.0` adds a limit for one addon and groups to [[Jobs|Jobs]], which passed 8 of 9 checks there; `v0.7.0` adds
[the names of players](https://github.com/Finland6738/azeroth-lib/wiki/Client#the-names-of-players) to *Client*, and `v0.7.1` a fix in [[Comm|Comm]], neither tried in the game yet. Take them if you need them. All are among the [tags](https://github.com/Finland6738/azeroth-lib/tags) of the repository. A version looks like `vX.Y.Z`; one that ends in `-alpha`, `-beta` or `-rc` (with an optional number, as in
`-beta.1`) is a pre-release: it is embedded in the same way, and what it offers may still change. Always name a tag: without
one you get whatever is on the main branch that day.

The path is that of the folder inside your addon. If your `.pkgmeta` uses `move-folders`, so that your other externals begin
with the name of the package, write this one like them.

What arrives:

```
Libs/AzerothLib/
  LICENSE
  AzerothLib-Bus-1.0/     AzerothLib-Bus-1.0.lua, AzerothLib-Bus-1.0.xml
  AzerothLib-Client-1.0/  AzerothLib-Client-1.0.lua, AzerothLib-Client-1.0.xml
  AzerothLib-Comm-1.0/    AzerothLib-Comm-1.0.lua, AzerothLib-Comm-1.0.xml
  AzerothLib-Jobs-1.0/    AzerothLib-Jobs-1.0.lua, AzerothLib-Jobs-1.0.xml
  AzerothLib-Report-1.0/  AzerothLib-Report-1.0.lua, AzerothLib-Report-1.0.xml
  AzerothLib-Safe-1.0/    AzerothLib-Safe-1.0.lua, AzerothLib-Safe-1.0.xml
  AzerothLib-Store-1.0/   AzerothLib-Store-1.0.lua, AzerothLib-Store-1.0.xml
  AzerothLib-Timers-1.0/  AzerothLib-Timers-1.0.lua, AzerothLib-Timers-1.0.xml
```

The tests, the tools, the examples, the documents and the pictures of the repository stay out. You load only the modules you use.
`v0.1.0` had no [[Store|Store]] and no [[Jobs|Jobs]], and some names of *Client* and *Report* were [[others|Versions-and-Compatibility#what-is-promised]].

## By hand

1. Download `AzerothLib-v0.5.0.zip`, or the zip of a newer version, from the
   [releases](https://github.com/Finland6738/azeroth-lib/releases). It holds one folder, `AzerothLib`, with what is listed
   above. For what is newer than the last release, download the [repository](https://github.com/Finland6738/azeroth-lib) instead.
2. Copy into `Libs/AzerothLib/` of your addon the folders of the modules you want, for example `AzerothLib-Bus-1.0`, and
   `LICENSE`.
3. [Load them](#load-the-modules).

## Load the modules

Load the modules after the libraries they need and before your own files. In the `embeds.xml` of your addon:

```xml
<Ui xmlns="http://www.blizzard.com/wow/ui/">
	<Script file="Libs\LibStub\LibStub.lua"/>
	<Script file="Libs\ChatThrottleLib\ChatThrottleLib.lua"/>
	<Include file="Libs\AzerothLib\AzerothLib-Bus-1.0\AzerothLib-Bus-1.0.xml"/>
	<Include file="Libs\AzerothLib\AzerothLib-Comm-1.0\AzerothLib-Comm-1.0.xml"/>
	<Include file="Libs\AzerothLib\AzerothLib-Timers-1.0\AzerothLib-Timers-1.0.xml"/>
	<Include file="Libs\AzerothLib\AzerothLib-Safe-1.0\AzerothLib-Safe-1.0.xml"/>
	<Include file="Libs\AzerothLib\AzerothLib-Client-1.0\AzerothLib-Client-1.0.xml"/>
	<Include file="Libs\AzerothLib\AzerothLib-Report-1.0\AzerothLib-Report-1.0.xml"/>
	<Include file="Libs\AzerothLib\AzerothLib-Store-1.0\AzerothLib-Store-1.0.xml"/>
	<Include file="Libs\AzerothLib\AzerothLib-Jobs-1.0\AzerothLib-Jobs-1.0.xml"/>
</Ui>
```

Keep the lines of the modules you use. None needs another, so their order does not matter.

With Ace3, the first two paths are usually `Libs\Ace3\LibStub\LibStub.lua` and
`Libs\Ace3\AceComm-3.0\ChatThrottleLib.lua`.

If your addon stops using AceComm-3.0, load only ChatThrottleLib: replace the line that includes `AceComm-3.0.xml` with the
line of `ChatThrottleLib.lua`. The folder `AceComm-3.0` stays in your addon.

## Check that it works

In the game:

```
/dump LibStub("AzerothLib-Bus-1.0", true) ~= nil
```

`true` means the module is loaded. If not, see [[Troubleshooting|Troubleshooting]].

Next: [[Getting started|Getting-Started]].
