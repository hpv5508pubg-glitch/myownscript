-- SarHub Modular Standalone Entrypoint
-- Supports: loadstring(game:HttpGet("https://raw.githubusercontent.com/hpv5508pubg-glitch/myownscript/main/sarhub/init.lua"))()

local LogService = game:GetService("LogService")

local BASE_URL = (shared and type(shared.SarHubBaseUrl) == "string" and shared.SarHubBaseUrl ~= "" and shared.SarHubBaseUrl)
	or "https://raw.githubusercontent.com/hpv5508pubg-glitch/myownscript/main/sarhub/"
local customMain = shared and type(shared.SarHubMainUrl) == "string" and shared.SarHubMainUrl ~= "" and shared.SarHubMainUrl or nil
if customMain and not (shared and type(shared.SarHubBaseUrl) == "string" and shared.SarHubBaseUrl ~= "") then
	BASE_URL = customMain:match("^(https?://.*/)[^/]+$") or BASE_URL
end
if BASE_URL:sub(-1) ~= "/" then BASE_URL = BASE_URL .. "/" end
local INIT_URL = customMain or (BASE_URL .. "init.lua")
if shared then
	shared.SarHubBaseUrl = BASE_URL
	shared.SarHubMainUrl = INIT_URL
	shared.WrenchHubMainUrl = INIT_URL
end
local LOCAL_ROOTS = { "sarhub/", "myownscript-repo/sarhub/", "" }

if shared and type(shared.slinky) == "table" and type(shared.slinky.uninject) == "function" then
	pcall(shared.slinky.uninject, shared.slinky)
end
if shared then
	if shared.__SarHubTeleportConn and type(shared.__SarHubTeleportConn.Disconnect) == "function" then
		pcall(function() shared.__SarHubTeleportConn:Disconnect() end)
	end
	shared.__SarHubTeleportConn = nil
	shared.slinky = nil
	shared.bedwars = nil
	shared.PistonwareCombatWorldWired = nil
	shared.PistonwareVisualsEspPortedWired = nil
	shared.PistonwareModules = nil
end

local function readLocal(relPath)
	if type(readfile) ~= "function" then return nil end
	for _, root in ipairs(LOCAL_ROOTS) do
		local full = root .. relPath
		if type(isfile) == "function" then
			local okEx, exists = pcall(isfile, full)
			if okEx and exists then
				local okR, body = pcall(readfile, full)
				if okR and type(body) == "string" and #body > 0 then return body, full end
			end
		else
			local okR, body = pcall(readfile, full)
			if okR and type(body) == "string" and #body > 0 then return body, full end
		end
	end
	return nil
end

local function fetchSource(relPath)
	local localBody, localPath = readLocal(relPath)
	if localBody then return localBody, localPath end
	local okHttp, body = pcall(function()
		return game:HttpGet(BASE_URL .. relPath)
	end)
	if okHttp and type(body) == "string" and #body > 0 then
		return body, BASE_URL .. relPath
	end
	return nil, tostring(body)
end

local slinkyRef = nil
local log = nil

local function loadPart(relPath)
	local src, srcLabel = fetchSource(relPath)
	if not src then
		local msg = "fetch failed: " .. tostring(srcLabel)
		if log then log.logMsg("ERR", "Loader:" .. relPath, msg) else warn("[SarHub][ERR][Loader:" .. relPath .. "] " .. msg) end
		return nil
	end
	local fn, compileErr = loadstring(src, "=" .. relPath)
	if type(fn) ~= "function" then
		if log then log.logMsg("ERR", "Loader:" .. relPath, "compile failed: " .. tostring(compileErr)) else warn("[SarHub][ERR][Loader:" .. relPath .. "] " .. tostring(compileErr)) end
		return nil
	end
	local traceFn = log and log.withTrace or tostring
	local okRun, res = xpcall(fn, traceFn)
	if not okRun then
		if log then log.logMsg("ERR", "Loader:" .. relPath, "runtime failed:\n" .. tostring(res)) else warn("[SarHub][ERR][Loader:" .. relPath .. "] " .. tostring(res)) end
		return nil
	end
	return res
end

local identity = loadPart("core/identity.lua")
local loggerMod = loadPart("core/logger.lua")
local bridge = loadPart("core/bedwars_bridge.lua")
local uiMod = loadPart("ui/init.lua")
if not (identity and loggerMod and bridge and uiMod) then return nil end

local placeInfo = bridge.resolvePlace()
log = loggerMod.new(function() return slinkyRef end)
local uiLib = type(uiMod) == "function" and uiMod(loadPart) or uiMod
if type(uiLib) ~= "table" or type(uiLib.Build) ~= "function" then
	log.logMsg("ERR", "Loader:ui/init.lua", "ui/init.lua did not return { Build = fn }")
	return nil
end

local slinky = uiLib.Build({ title = "SarHub", place = placeInfo.place })
slinkyRef = slinky
slinky.branch = placeInfo.branch
slinky.isBedWars = placeInfo.isBedWars
slinky.isLobby = placeInfo.isLobby
slinky.isMatch = placeInfo.isMatch
shared.slinky = slinky
shared.vape = slinky._vape

local logConn = LogService.MessageOut:Connect(function(msg, msgType)
	if type(msg) == "string" and msg:sub(1, 8) == "[SarHub]" then return end
	if msgType == Enum.MessageType.MessageError then
		log.logMsg("ERR", "RobloxLog", msg)
	end
end)
slinky:clean(logConn)

local entitylib = loadPart("modules/libs/entity.lua")
local prediction = loadPart("modules/libs/prediction.lua")
slinky.libraries.entity = entitylib
slinky.libraries.prediction = prediction

local MODULE_LIST = {
	{ key = "13_fps_booster", short = "fpsBooster", path = "modules/visuals/13_fps_booster.lua" },
	{ key = "14_motion_predictor", short = "motionPredictor", path = "modules/combat/14_motion_predictor.lua" },
	{ key = "15_memory_fixer", short = "memoryFixer", path = "modules/visuals/15_memory_fixer.lua" },
	{ key = "16_projectile_tracer", short = "projectileTracer", path = "modules/combat/16_projectile_tracer.lua" },
	{ key = "17_target_scanner", short = "targetScanner", path = "modules/combat/17_target_scanner.lua" },
	{ key = "18_killaura", short = "killaura", path = "modules/combat/18_killaura.lua" },
	{ key = "19_scaffold", short = "scaffold", path = "modules/world/19_scaffold.lua" },
	{ key = "20_autobank", short = "autoBank", path = "modules/world/20_autobank.lua" },
	{ key = "22_self_knockback", short = "selfKnockback", path = "modules/combat/22_self_knockback.lua" },
	{ key = "23_esp_boxes", short = "espBoxes", path = "modules/visuals/23_esp_boxes.lua" },
	{ key = "24_region_lock", short = "regionLock", path = "modules/world/24_region_lock.lua" },
	{ key = "25_item_list", short = "itemList", path = "modules/world/25_item_list.lua" },
	{ key = "28_skin_armor_changer", short = "skinArmorChanger", path = "modules/visuals/28_skin_armor_changer.lua" },
	{ key = "29_esp_health_nametags", short = "espHealthNametags", path = "modules/visuals/29_esp_health_nametags.lua" },
	{ key = "30_movement_antidebuff_shop", short = "movementAntiDebuffShop", path = "modules/kits_movement/30_movement_antidebuff_shop.lua" },
	{ key = "31_kit_automations", short = "kitAutomations", path = "modules/kits_movement/31_kit_automations.lua" },
}

local modulesMap = {}
for _, spec in ipairs(MODULE_LIST) do
	local mod = loadPart(spec.path)
	if type(mod) == "table" then
		modulesMap[spec.key] = mod
		modulesMap[spec.short] = mod
	end
end
shared.PistonwareModules = modulesMap

local runtimeCtx, probed = bridge.buildRuntimeContext({
	slinky = slinky,
	identity = identity,
	log = log,
	entitylib = entitylib,
	prediction = prediction,
	modulesMap = modulesMap,
	placeInfo = placeInfo,
})
runtimeCtx.vape = slinky._vape
shared.bedwars = runtimeCtx

local function runWiring(relPath, callFn)
	identity.restoreIdentity(8)
	local mod = loadPart(relPath)
	if type(mod) ~= "table" then return end
	local ok, err = xpcall(function()
		identity.restoreIdentity(8)
		return callFn(mod)
	end, log.withTrace)
	identity.restoreIdentity(8)
	if not ok then
		log.logMsg("ERR", relPath, tostring(err))
	else
		log.logMsg("PASS", relPath, "Wired cleanly.")
	end
end

if placeInfo.isMatch then
	runWiring("modules/wiring/26_wire_combat_world.lua", function(m) return m.Init(runtimeCtx, modulesMap) end)
end
runWiring("modules/wiring/27_wire_utility_visuals.lua", function(m) return m.Wire(runtimeCtx, modulesMap) end)
runWiring("modules/wiring/32_wire_visuals_esp_ported.lua", function(m) return m.Init(runtimeCtx, modulesMap) end)
if placeInfo.isMatch then
	runWiring("modules/wiring/33_wire_kits_movement_ported.lua", function(m)
		return m.Wire(runtimeCtx, modulesMap["30_movement_antidebuff_shop"], modulesMap["31_kit_automations"])
	end)
end
runWiring("modules/vw/extra_utils.lua", function(m) return m.Wire(runtimeCtx) end)

local EXTRA_PACKS = {
	{ path = "modules/pw_extra/combat_extra.lua", matchOnly = true },
	{ path = "modules/pw_extra/move_extra.lua" },
	{ path = "modules/pw_extra/world_extra.lua" },
	{ path = "modules/pw_extra/visuals_extra.lua" },
	{ path = "modules/pw_extra/projectile_aimbot.lua", matchOnly = true },
	{ path = "modules/pw_extra/target_info.lua", matchOnly = true },
	{ path = "modules/pw_extra/combat_debug.lua" },
	{ path = "modules/pw_extra/missing_a_combat.lua", matchOnly = true },
	{ path = "modules/pw_extra/missing_a_move.lua" },
	{ path = "modules/pw_extra/missing_b_visuals.lua" },
	{ path = "modules/pw_extra/missing_b_utility.lua" },
}
for _, pack in ipairs(EXTRA_PACKS) do
	if not pack.matchOnly or placeInfo.isMatch then
		runWiring(pack.path, function(m)
			if type(m.Wire) == "function" then return m.Wire(runtimeCtx) end
			if type(m.Init) == "function" then return m.Init(runtimeCtx) end
		end)
	end
end

if placeInfo.isLobby and type(slinky.remove) == "function" then
	local toRemove = {}
	for name, mod in pairs(slinky.modules) do
		if mod.category == "Combat" or mod.category == "Minigames" then
			table.insert(toRemove, name)
		end
	end
	for _, name in ipairs(toRemove) do
		slinky:remove(name)
	end
end

local customProfile = shared and (shared.SlinkyCustomProfile or shared.VapeCustomProfile)
if type(slinky.load) == "function" then
	slinky:load(customProfile)
end
slinky.loaded = true

bridge.wireTeleportReexecute({
	slinky = slinky,
	lplr = runtimeCtx.lplr,
	log = log,
	mainUrl = INIT_URL,
	baseUrl = BASE_URL,
})
local Players = runtimeCtx.playersService
if Players and Players.PlayerRemoving then
	slinky:clean(Players.PlayerRemoving:Connect(function(p)
		if p == runtimeCtx.lplr and type(slinky.save) == "function" then
			pcall(slinky.save, slinky)
		end
	end))
end

local function addToggleQuick(label, desc, modName)
	slinky:addQuickAction(label, desc, function()
		local m = slinky.modules and slinky.modules[modName]
		if m and type(m.flip) == "function" then m:flip() end
	end)
end

addToggleQuick("Toggle Killaura", "Quick switch combat aura", "Killaura")
addToggleQuick("Toggle AimAssist", "Quick switch aim assist", "AimAssist")
addToggleQuick("Toggle AutoClicker", "Quick switch auto clicker", "AutoClicker")
addToggleQuick("Toggle Scaffold", "Quick switch block bridge", "Scaffold")
addToggleQuick("Toggle Speed", "Quick switch movement speed", "Speed")
addToggleQuick("Toggle Fly", "Quick switch flight", "Fly")
addToggleQuick("Toggle PlayerBoxes", "Quick switch player ESP", "PlayerBoxes")
addToggleQuick("Toggle FPSBoost", "Simplify blocks & effects", "FPSBooster")
slinky:addQuickAction("Copy Error Log", "Copy hub logs to clipboard", function()
	local copied, msg = log.copyToClipboard()
	slinky:notify("SarHub", msg, copied and 3 or 4)
end)
slinky:addQuickAction("Unload Hub", "Stop loops & remove UI", function()
	slinky:uninject()
	shared.slinky = nil
	shared.bedwars = nil
	shared.PistonwareModules = nil
end)

if slinky.homeSummaryLabel then
	slinky.homeSummaryLabel.Text = string.format(
		"SarHub Clean · BedWars Modular [%s:%d]\nModules: %d | Live TS: %s | Knit: %s | Errors: %d\nPress RightShift to toggle UI · Logs: %s",
		tostring(placeInfo.branch),
		tonumber(placeInfo.place) or 0,
		slinky.moduleCount,
		tostring(probed.isLiveMatch),
		tostring(probed.Knit ~= nil),
		log.state.errCount,
		tostring(log.state.path or "memory")
	)
end

log.logMsg("PASS", "Boot", string.format("SarHub ready (%s place=%d, %d modules, liveTS=%s, errors=%d)", tostring(placeInfo.branch), tonumber(placeInfo.place) or 0, slinky.moduleCount, tostring(probed.isLiveMatch), log.state.errCount))
slinky:notify("SarHub", string.format("Loaded %d modules (%d errors).", slinky.moduleCount, log.state.errCount), 4)
return slinky
