-- sarhub/ui/init.lua
-- Modular SarHub UI entry: wires WrenchHub adapter.

return function(loadPart)
	local adapter = loadPart("ui/wrench_adapter.lua")
	return {
		Build = adapter.Build,
	}
end
