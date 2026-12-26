-- The Lua examples of the documentation: all compile, and the addon of "Getting started" runs.
local PAGES = { "README.md", "docs/wiki/Getting-Started.md", "docs/wiki/Bus.md", "docs/wiki/Comm.md", "docs/wiki/Timers.md",
	"docs/wiki/Safe.md", "docs/wiki/Client.md", "docs/wiki/Report.md" }

local function examples(page)
	local out = {}
	for code in readFile(page):gmatch("```lua\n(.-)```") do out[#out + 1] = code end
	return out
end

local function run(code, name)
	setfenv(assert(loadstring(code, "@" .. name)), getfenv(LibStub.GetLibrary))("MyAddon", {})
end

it("every example runs", function()
	for _, page in ipairs(PAGES) do
		local list = examples(page)
		eq(#list > 0, true, page .. " has examples")
		for i, code in ipairs(list) do
			-- each on its own, as a reader would try it
			LibStub.libs, LibStub.minors = {}, {}
			load("AzerothLib-Bus-1.0/AzerothLib-Bus-1.0.lua")
			load("AzerothLib-Comm-1.0/AzerothLib-Comm-1.0.lua")
			load("AzerothLib-Timers-1.0/AzerothLib-Timers-1.0.lua")
			load("AzerothLib-Safe-1.0/AzerothLib-Safe-1.0.lua")
			load("AzerothLib-Client-1.0/AzerothLib-Client-1.0.lua")
			load("AzerothLib-Report-1.0/AzerothLib-Report-1.0.lua")
			local E = getfenv(LibStub.GetLibrary)
			E.print, E.SlashCmdList = function() end, {}
			run(code, page .. " example " .. i)
		end
	end
	Client.advance(60)
end)

it("the addon of Getting started shows the version of everybody in the guild", function()
	load("AzerothLib-Bus-1.0/AzerothLib-Bus-1.0.lua")
	load("AzerothLib-Comm-1.0/AzerothLib-Comm-1.0.lua")
	local E, shown = getfenv(LibStub.GetLibrary), {}
	E.print, E.SlashCmdList = function(...) shown[#shown + 1] = table.concat({ ... }, " ") end, {}
	run(examples("docs/wiki/Getting-Started.md")[1], "Getting-Started")
	E.SlashCmdList.MYADDON()
	Client.hear("MyAddon", "version:2.0", "GUILD", "Ann")
	Client.hear("MyAddon", "version:|cffff0000", "GUILD", "Eve")
	Client.advance(1)
	eq(table.concat(shown, "; "), "Ann has version 2.0; Me has version 1.2.0")
end)
