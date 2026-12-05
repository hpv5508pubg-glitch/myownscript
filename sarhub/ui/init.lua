-- sarhub/ui/init.lua
-- Modular SarHub UI entry: wires theme, fonts, anim, controls, and window.

return function(loadPart)
	local themeMod = loadPart("ui/theme.lua")
	local fontsMod = loadPart("ui/fonts.lua")
	local animMod = loadPart("ui/anim.lua")
	local controlsMod = loadPart("ui/controls.lua")(themeMod, fontsMod, animMod)
	local windowMod = loadPart("ui/window.lua")(themeMod, fontsMod, animMod, controlsMod)

	return {
		Build = windowMod.Build,
		THEME = themeMod.THEME,
	}
end
