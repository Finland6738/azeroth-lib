-- An error from a long path, for the checks of Report: the name of this file is long on purpose, so that the text of
-- the error shows how the client shortens a path. It is only raised inside a pcall of the checks.
local _, ns = ...

function ns.m2.longError()
	local nothing
	return nothing.field
end
