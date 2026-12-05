-- sarhub/ui/anim.lua
-- TweenService presets and setthreadidentity(8) guard.

local TweenService = game:GetService("TweenService")

local TWEEN_FAST = TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local TWEEN_MED = TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local TWEEN_POP = TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local function withElevated(fn, ...)
	local prev = nil
	if type(getthreadidentity) == "function" then
		local ok, id = pcall(getthreadidentity)
		if ok then prev = id end
	end
	if type(setthreadidentity) == "function" then
		pcall(setthreadidentity, 8)
	end
	local results = { pcall(fn, ...) }
	if type(setthreadidentity) == "function" and prev ~= nil and prev < 8 then
		if prev >= 6 then
			pcall(setthreadidentity, prev)
		end
	end
	if not results[1] then
		error(results[2], 2)
	end
	return table.unpack(results, 2)
end

local function tween(obj, info, props)
	if not obj then return nil end
	local ok, t = pcall(function()
		local tw = TweenService:Create(obj, info, props)
		tw:Play()
		return tw
	end)
	return ok and t or nil
end

return {
	TWEEN_FAST = TWEEN_FAST,
	TWEEN_MED = TWEEN_MED,
	TWEEN_POP = TWEEN_POP,
	withElevated = withElevated,
	tween = tween,
}
