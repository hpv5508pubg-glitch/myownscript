-- 1:1 từ dump_14 [11192]: Đồng bộ cấu hình pistonware/regionlock.txt sau khi script load xong.

local HttpService = game:GetService("HttpService")

local function SyncRegionLock11192(ctx)
	while true do
		task.wait(0.5)
		if ctx.scriptState.loaded == true or ctx.scriptState.loaded == nil then break end
	end
	if ctx.scriptState.loaded == nil then return end

	local cfg
	pcall(function()
		if isfile("pistonware/regionlock.txt") then
			cfg = HttpService:JSONDecode(readfile("pistonware/regionlock.txt"))
		end
	end)

	if type(cfg) == "table" then
		if type(cfg.regions) == "table" then
			local wanted = {}
			for _, r in ipairs(cfg.regions) do
				local code = tostring(r):gsub("%s+", ""):upper()
				wanted[ctx.regionAlias[code] or code] = true
			end
			for regionName, toggle in pairs(ctx.regionToggles) do
				if (wanted[regionName] == true) ~= toggle.enabled then
					toggle:flip()
				end
			end
		end
		if tonumber(cfg.timeout) then
			ctx.timeoutSlider:set(tonumber(cfg.timeout))
		end
		if (cfg.requeue == true) ~= ctx.requeueToggle.enabled then
			ctx.requeueToggle:flip()
		end
		if (cfg.enabled == true) ~= ctx.enabledToggle.enabled then
			ctx.enabledToggle:flip()
		end
	end

	ctx.readyFlag.value = true
	while true do
		ctx.flushRegionLockFile()
		task.wait(1)
		if ctx.scriptState.loaded == nil then break end
	end
end

return {
	SyncRegionLock = SyncRegionLock11192,
}
