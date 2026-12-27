-- Runs before the libraries of this addon are loaded: were the modules there already, from an addon that loaded before?
-- Meter.lua says it, because the frames and timers of a module count to the addon whose copy created them.
local _, ns = ...
ns.loadedBefore = type(LibStub) == "table" and LibStub("AzerothLib-Client-1.0", true) ~= nil
