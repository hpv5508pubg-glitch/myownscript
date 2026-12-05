-- Adapter / wiring layer bridging shared.bedwars + slinky into pistonware_clean utility, visual, inventory & queue modules:
-- 13_fps_booster.lua, 15_memory_fixer.lua, 20_autobank.lua, 23_esp_boxes.lua, 24_region_lock.lua, 25_item_list.lua.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local EFFECT_CLASSES = {
	ParticleEmitter = true,
	Trail = true,
	Beam = true,
	Fire = true,
	Smoke = true,
	Sparkles = true,
	Explosion = true,
	Highlight = true,
}

local REGION_ALIASES = {
	US = "NA",
	USA = "NA",
	NA = "NA",
	CA = "NA",
	MX = "NA",
	BR = "NA",
	["US-EAST"] = "NA",
	["US-WEST"] = "NA",
	["US-CENTRAL"] = "NA",
	DE = "EU",
	NL = "EU",
	FR = "EU",
	GB = "EU",
	UK = "EU",
	PL = "EU",
	SE = "EU",
	EU = "EU",
	SG = "SEA",
	SGP = "SEA",
	JP = "SEA",
	AU = "SEA",
	OCE = "SEA",
	SEA = "SEA",
	IN = "SEA",
	ID = "SEA",
	PH = "SEA",
	VN = "SEA",
	TH = "SEA",
	MY = "SEA",
}

local AUTOBANK_REASONS = {
	nochest = "No personal chest found in match.",
	range = "Move closer to your personal chest.",
	dead = "Cannot deposit while dead.",
	busy = "Chest is busy with another action.",
	open = "Close the current chest first.",
	rate = "Waiting on chest remote cooldown.",
	unavailable = "Personal chest or inventory folder unavailable.",
	empty = "No matching items left to deposit.",
}

local MODULE_FILENAMES = {
	fpsBooster = { "pistonware_clean/13_fps_booster.lua", "13_fps_booster.lua" },
	memoryFixer = { "pistonware_clean/15_memory_fixer.lua", "15_memory_fixer.lua" },
	autoBank = { "pistonware_clean/20_autobank.lua", "20_autobank.lua" },
	espBoxes = { "pistonware_clean/23_esp_boxes.lua", "23_esp_boxes.lua" },
	regionLock = { "pistonware_clean/24_region_lock.lua", "24_region_lock.lua" },
	itemList = { "pistonware_clean/25_item_list.lua", "25_item_list.lua" },
}

local function safeRawGet(targetTable, key)
	if type(targetTable) ~= "table" then
		return nil
	end
	local direct = rawget(targetTable, key)
	if direct ~= nil then
		return direct
	end
	local ok, value = pcall(function()
		return targetTable[key]
	end)
	return ok and value or nil
end

local function pickCategory(categories, ...)
	if type(categories) ~= "table" then
		return nil
	end
	local candidateNames = { ... }
	for _, name in ipairs(candidateNames) do
		local category = categories[name]
		if type(category) == "table" and type(category.module) == "function" then
			return category
		end
	end
	return nil
end

local function makeNotifier(runtime)
	local directNotif = runtime and runtime.notif
	local slinky = runtime and runtime.slinky
	return function(title, text, duration, level)
		if type(directNotif) == "function" then
			local ok = pcall(directNotif, title, text, duration or 3, level)
			if ok then
				return
			end
		end
		if type(slinky) == "table" and type(slinky.notify) == "function" then
			pcall(slinky.notify, slinky, title, text, duration or 3, level)
		end
	end
end

local function makeLogger(runtime)
	local bufferApi = runtime and runtime.buffer
	return function(level, tag, message)
		if type(bufferApi) == "table" then
			local logMethod = bufferApi[level] or bufferApi.warn or bufferApi.log
			if type(logMethod) == "function" then
				local ok = pcall(logMethod, tag, message)
				if ok then
					return
				end
			end
		end
		warn(string.format("[%s:%s] %s", tostring(level), tostring(tag), tostring(message)))
	end
end

local function resolveModule(modulesArg, key, cache)
	if cache[key] ~= nil then
		return cache[key]
	end
	if type(modulesArg) == "table" and type(modulesArg[key]) == "table" then
		cache[key] = modulesArg[key]
		return cache[key]
	end
	local sharedRegistry = type(shared) == "table" and rawget(shared, "PistonwareModules")
	if type(sharedRegistry) == "table" and type(sharedRegistry[key]) == "table" then
		cache[key] = sharedRegistry[key]
		return cache[key]
	end
	local candidates = MODULE_FILENAMES[key]
	if type(candidates) == "table" and type(isfile) == "function" and type(loadfile) == "function" then
		for _, path in ipairs(candidates) do
			local okFile, exists = pcall(isfile, path)
			if okFile and exists then
				local okChunk, chunk = pcall(loadfile, path)
				if okChunk and type(chunk) == "function" then
					local okExec, loaded = pcall(chunk)
					if okExec and type(loaded) == "table" then
						cache[key] = loaded
						return loaded
					end
				end
			end
		end
	end
	return nil
end

local function resolveRuntime(runtimeArg)
	local runtime = runtimeArg or (type(shared) == "table" and rawget(shared, "bedwars"))
	if type(runtime) ~= "table" then
		return nil, "missing shared.bedwars runtime"
	end
	if type(runtime.slinky) ~= "table" or type(runtime.slinky.categories) ~= "table" then
		return nil, "missing slinky.categories in runtime"
	end
	return runtime, nil
end

local function isUiHidden(slinky)
	if type(slinky) ~= "table" then
		return false
	end
	if slinky.menuOpen == true then
		return true
	end
	local gui = slinky.gui
	local scaledGui = gui and gui:FindFirstChild("ScaledGui")
	local clickGui = scaledGui and scaledGui:FindFirstChild("ClickGui")
	return clickGui ~= nil and clickGui.Visible == true
end

local function isOwnedUiAncestor(inst, uiRootGui, maxDepth)
	local current = inst
	local depth = 0
	while current and depth < (maxDepth or 4) do
		if uiRootGui and current == uiRootGui then
			return true
		end
		if current:IsA("ScreenGui") and (current.Name == "Slinky" or current.Name == "Pistonware") then
			return true
		end
		current = current.Parent
		depth += 1
	end
	return false
end

local function colorFromOption(option, fallbackColor)
	if type(option) ~= "table" then
		return fallbackColor, 0.35
	end
	if option.rainbow and type(os) == "table" then
		local cycleHue = ((os.clock() * 0.25) + (option.rainbowOffset or 0)) % 1
		return Color3.fromHSV(cycleHue, option.sat or 1, option.value or 1), 1 - (option.opacity or 0.5)
	end
	return Color3.fromHSV(option.hue or 0.08, option.sat or 0.9, option.value or 1), 1 - (option.opacity or 0.5)
end

-- shortcut: 25_item_list.lua exports ItemList.Build instead of BuildMergedList, call ItemList.BuildMergedList directly once 25_item_list.lua adds that alias
local function BuildMergedList(bedwarsData, itemListModule)
	local mod = itemListModule or resolveModule(nil, "itemList", {})
	if type(mod) ~= "table" then
		return {}
	end
	local buildFn = mod.BuildMergedList or mod.Build
	if type(buildFn) ~= "function" then
		return {}
	end
	local snapshot = {
		ItemMeta = safeRawGet(bedwarsData, "ItemMeta"),
		match = safeRawGet(bedwarsData, "match"),
	}
	local okSnapshot, built = pcall(buildFn, snapshot)
	if okSnapshot and type(built) == "table" then
		return built
	end
	local okDirect, directBuilt = pcall(buildFn, bedwarsData)
	return (okDirect and type(directBuilt) == "table") and directBuilt or {}
end

local function WireItemList(runtime, modulesArg, cache)
	local resolvedRuntime, runtimeErr = resolveRuntime(runtime)
	if not resolvedRuntime then
		return nil, runtimeErr
	end
	local moduleCache = cache or {}
	local itemListMod = resolveModule(modulesArg, "itemList", moduleCache)
	if type(itemListMod) ~= "table" then
		return nil, "missing 25_item_list.lua module"
	end

	local bedwarsData = resolvedRuntime.bedwars
	local mergedList = BuildMergedList(bedwarsData, itemListMod)
	local byNormalized = {}

	local function indexEntry(idKey, displayName, imageId)
		local record = {
			Id = idKey,
			Name = displayName or idKey,
			Image = imageId,
		}
		if type(idKey) == "string" and idKey ~= "" then
			byNormalized[string.lower(idKey)] = record
		end
		if type(displayName) == "string" and displayName ~= "" then
			byNormalized[string.lower(displayName)] = record
		end
	end

	for _, entry in ipairs(mergedList) do
		if type(entry) == "table" and entry.Id then
			indexEntry(entry.Id, entry.Name, entry.Image)
		end
	end
	if type(itemListMod.ById) == "table" then
		for idKey, entry in pairs(itemListMod.ById) do
			if type(idKey) == "string" and type(entry) == "table" and not byNormalized[string.lower(idKey)] then
				indexEntry(idKey, entry.displayName, entry.image)
			end
		end
	end

	local function resolveId(query)
		if type(query) ~= "string" then
			return nil
		end
		local trimmed = (query:gsub("^%s+", ""):gsub("%s+$", ""))
		if trimmed == "" then
			return nil
		end
		local matched = byNormalized[string.lower(trimmed)]
		if matched then
			return matched.Id
		end
		local underscored = string.lower(trimmed):gsub("%s+", "_")
		return byNormalized[underscored] and byNormalized[underscored].Id or underscored
	end

	local function resolveIcon(entry, showInv)
		local itemType = type(entry) == "table" and entry.itemType or entry
		if type(bedwarsData) == "table" and type(bedwarsData.getIcon) == "function" then
			local okIcon, iconAsset = pcall(bedwarsData.getIcon, type(entry) == "table" and entry or { itemType = itemType }, showInv ~= false)
			if okIcon and type(iconAsset) == "string" and iconAsset ~= "" then
				return iconAsset
			end
		end
		if type(itemType) == "string" and type(itemListMod.GetImage) == "function" then
			local okImg, imgAsset = pcall(itemListMod.GetImage, itemType)
			if okImg and type(imgAsset) == "string" and imgAsset ~= "" then
				return imgAsset
			end
		end
		return ""
	end

	local function resolveName(itemId)
		if type(itemId) ~= "string" then
			return tostring(itemId or "")
		end
		local matched = byNormalized[string.lower(itemId)]
		if matched and matched.Name then
			return matched.Name
		end
		if type(itemListMod.GetName) == "function" then
			local okName, displayName = pcall(itemListMod.GetName, itemId)
			if okName and type(displayName) == "string" and displayName ~= "" then
				return displayName
			end
		end
		return itemId
	end

	return {
		Module = itemListMod,
		MergedList = mergedList,
		BuildMergedList = function(targetBedwars)
			return BuildMergedList(targetBedwars or bedwarsData, itemListMod)
		end,
		ResolveId = resolveId,
		GetIcon = resolveIcon,
		GetName = resolveName,
	}
end

local function WireMemoryFixer(runtime, modulesArg, cache)
	local resolvedRuntime, runtimeErr = resolveRuntime(runtime)
	if not resolvedRuntime then
		return nil, runtimeErr
	end
	local execCaps = resolvedRuntime.exec
	if type(execCaps) == "table" and type(execCaps.skip) == "function" and execCaps.skip("MemoryFixer") then
		return nil, "skipped by exec.skip"
	end

	local moduleCache = cache or {}
	local memoryFixerMod = resolveModule(modulesArg, "memoryFixer", moduleCache)
	if type(memoryFixerMod) ~= "table" or type(memoryFixerMod.InitMemoryFixer) ~= "function" then
		return nil, "missing 15_memory_fixer.lua module"
	end

	local categories = resolvedRuntime.slinky.categories
	if not pickCategory(categories, "Utility") then
		return nil, "missing slinky.categories.Utility"
	end

	memoryFixerMod.InitMemoryFixer(
		categories,
		resolvedRuntime.lplr,
		resolvedRuntime.playersService or Players,
		resolvedRuntime.bedwars,
		makeNotifier(resolvedRuntime),
		execCaps,
		resolvedRuntime.runService or RunService
	)
	return categories.Utility.modules and categories.Utility.modules.MemoryFixer or true
end

local function WireFPSBooster(runtime, modulesArg, cache)
	local resolvedRuntime, runtimeErr = resolveRuntime(runtime)
	if not resolvedRuntime then
		return nil, runtimeErr
	end
	local execCaps = resolvedRuntime.exec
	if type(execCaps) == "table" and type(execCaps.skip) == "function" and execCaps.skip("FPSBooster") then
		return nil, "skipped by exec.skip"
	end

	local moduleCache = cache or {}
	local fpsBoosterMod = resolveModule(modulesArg, "fpsBooster", moduleCache)
	if type(fpsBoosterMod) ~= "table" or type(fpsBoosterMod.ProcessVisualInstance) ~= "function" then
		return nil, "missing 13_fps_booster.lua module"
	end

	local slinky = resolvedRuntime.slinky
	local renderCategory = pickCategory(slinky.categories, "Render", "Utility")
	if not renderCategory then
		return nil, "missing Render/Utility category"
	end

	local lightingService = resolvedRuntime.lightingService or Lighting
	local playersService = resolvedRuntime.playersService or Players
	local handStore = resolvedRuntime.store and safeRawGet(resolvedRuntime.store, "hand")

	local savedProps = {}
	local savedEnv = {}
	local scanGeneration = 0
	local NIL_SENTINEL = {}
	local fpsModule

	local function saveAndSetProp(inst, propName, targetValue)
		if typeof(inst) ~= "Instance" then
			return
		end
		local record = savedProps[inst]
		if not record then
			record = {}
			savedProps[inst] = record
		end
		if record[propName] == nil then
			local okRead, oldValue = pcall(function()
				return inst[propName]
			end)
			if not okRead then
				return
			end
			record[propName] = (oldValue == nil) and NIL_SENTINEL or oldValue
		end
		pcall(function()
			inst[propName] = targetValue
		end)
	end

	local function restoreAllProps()
		for inst, record in pairs(savedProps) do
			if inst and inst.Parent ~= nil then
				for propName, originalValue in pairs(record) do
					local restoreValue = if originalValue == NIL_SENTINEL then nil else originalValue
					pcall(function()
						inst[propName] = restoreValue
					end)
				end
			end
		end
		table.clear(savedProps)

		if savedEnv.lighting ~= nil then
			for propName, originalValue in pairs(savedEnv.lighting) do
				pcall(function()
					lightingService[propName] = originalValue
				end)
			end
			savedEnv.lighting = nil
		end
		if savedEnv.decoration ~= nil then
			local terrain = Workspace:FindFirstChildOfClass("Terrain")
			if terrain then
				pcall(function()
					terrain.Decoration = savedEnv.decoration
				end)
			end
			savedEnv.decoration = nil
		end
		if savedEnv.quality ~= nil then
			pcall(function()
				settings().Rendering.QualityLevel = savedEnv.quality
			end)
			savedEnv.quality = nil
		end
	end

	local function classifyInstance(inst)
		if inst:IsA("BasePart") then
			return "part"
		end
		if inst:IsA("FaceInstance") then
			return "face"
		end
		if EFFECT_CLASSES[inst.ClassName] or inst:IsA("Light") or inst:IsA("PostEffect") then
			return "effect"
		end
		if inst:IsA("ImageLabel") or inst:IsA("ImageButton") then
			return "image"
		end
		return nil
	end

	local function isProtectedTexture(inst)
		local camera = resolvedRuntime.gameCamera or Workspace.CurrentCamera
		local viewmodel = camera and camera:FindFirstChild("Viewmodel")
		if viewmodel and inst:IsDescendantOf(viewmodel) then
			return true
		end
		local handTool = handStore and safeRawGet(handStore, "tool")
		if typeof(handTool) == "Instance" and inst:IsDescendantOf(handTool) then
			return true
		end
		if inst:IsA("Decal") and inst.Name == "face" and inst.Parent and inst.Parent.Name == "Head" then
			return true
		end
		return false
	end

	local function isCharacterNonAccessory(inst)
		local model = inst:FindFirstAncestorOfClass("Model")
		if not model then
			return false
		end
		local owner = playersService:GetPlayerFromCharacter(model)
		if not owner then
			return false
		end
		return inst:FindFirstAncestorWhichIsA("Accessory") == nil
	end

	local fpsCtx = {
		classify = classifyInstance,
		setProp = saveAndSetProp,
		isProtectedTexture = isProtectedTexture,
		mapContainer = nil,
	}

	-- shortcut: isAllowedKind/isIgnoredByDefault/isCustomPart predicates reconstructed from toggle semantics because [10129] VM predicates were not lifted; adjust if custom map parts differ
	function fpsCtx.isAllowedKind(kind)
		if kind == "effect" then
			return fpsCtx.hideEffectsToggle.enabled
				or fpsCtx.hideLightsToggle.enabled
				or fpsCtx.hideExplosionsToggle.enabled
				or fpsCtx.hideCustomPartToggle.enabled
		end
		if kind == "face" or kind == "image" then
			return fpsCtx.stripTexturesToggle.enabled or fpsCtx.stripAllToggle.enabled
		end
		if kind == "part" then
			return fpsCtx.simplifyMapToggle.enabled
				or fpsCtx.potatoModeToggle.enabled
				or fpsCtx.hideCustomPartToggle.enabled
				or fpsCtx.clearReflectanceToggle.enabled
				or fpsCtx.hideAccessoryToggle.enabled
		end
		return false
	end

	function fpsCtx.isIgnoredByDefault(inst)
		if isOwnedUiAncestor(inst, slinky.gui, 4) then
			return true
		end
		return isCharacterNonAccessory(inst)
	end

	function fpsCtx.isCustomPart(inst)
		if not (inst:IsA("MeshPart") or inst:IsA("UnionOperation")) then
			return false
		end
		if fpsCtx.mapContainer and inst:IsDescendantOf(fpsCtx.mapContainer) then
			return not inst.CanCollide
		end
		return false
	end

	local simpleLightingToggle
	local lowQualityToggle

	local function applyEnvironmentSettings()
		if not (fpsModule and fpsModule.enabled) then
			return
		end
		if simpleLightingToggle.enabled then
			if not savedEnv.lighting then
				savedEnv.lighting = {
					GlobalShadows = lightingService.GlobalShadows,
					FogEnd = lightingService.FogEnd,
				}
			end
			pcall(function()
				lightingService.GlobalShadows = false
				lightingService.FogEnd = 9e9
			end)
			local terrain = Workspace:FindFirstChildOfClass("Terrain")
			if terrain and savedEnv.decoration == nil then
				local okDec, dec = pcall(function()
					return terrain.Decoration
				end)
				if okDec then
					savedEnv.decoration = dec
					pcall(function()
						terrain.Decoration = false
					end)
				end
			end
		end
		if lowQualityToggle.enabled then
			if savedEnv.quality == nil then
				local okQuality, currentQuality = pcall(function()
					return settings().Rendering.QualityLevel
				end)
				if okQuality then
					savedEnv.quality = currentQuality
				end
			end
			pcall(function()
				settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
			end)
		end
	end

	local function runScan()
		scanGeneration += 1
		local currentGen = scanGeneration
		restoreAllProps()
		if not (fpsModule and fpsModule.enabled) then
			return
		end

		fpsCtx.mapContainer = Workspace:FindFirstChild("Map")
		applyEnvironmentSettings()

		task.spawn(function()
			local descendants = Workspace:GetDescendants()
			local sliceStart = os.clock()
			for _, inst in ipairs(descendants) do
				if scanGeneration ~= currentGen or not fpsModule.enabled then
					return
				end
				if inst.Parent ~= nil and not isOwnedUiAncestor(inst, slinky.gui, 4) then
					pcall(fpsBoosterMod.ProcessVisualInstance, inst, fpsCtx)
				end
				if (os.clock() - sliceStart) >= 0.004 then
					task.wait()
					sliceStart = os.clock()
				end
			end
		end)
	end

	local function onOptionChanged()
		if fpsModule and fpsModule.enabled then
			runScan()
		end
	end

	fpsModule = renderCategory:module("FPSBooster", {
		about = "Strips particles, lights, textures, and heavy map geometry to improve frame rate.",
		toggled = function(enabled)
			if not enabled then
				scanGeneration += 1
				restoreAllProps()
				return
			end
			runScan()
			fpsModule:clean(Workspace.DescendantAdded:Connect(function(inst)
				if fpsModule.enabled and inst.Parent ~= nil and not isOwnedUiAncestor(inst, slinky.gui, 4) then
					pcall(fpsBoosterMod.ProcessVisualInstance, inst, fpsCtx)
				end
			end))
		end,
	})

	fpsCtx.masterToggle = fpsModule:toggle({ name = "Master Mode", default = false, changed = onOptionChanged })
	fpsCtx.hideEffectsToggle = fpsModule:toggle({ name = "Hide Effects", default = true, changed = onOptionChanged })
	fpsCtx.hideLightsToggle = fpsModule:toggle({ name = "Hide Lights", default = true, changed = onOptionChanged })
	fpsCtx.hideExplosionsToggle = fpsModule:toggle({ name = "Hide Explosions", default = true, changed = onOptionChanged })
	fpsCtx.hideCustomPartToggle = fpsModule:toggle({ name = "Hide Custom Parts", default = false, changed = onOptionChanged })
	fpsCtx.stripTexturesToggle = fpsModule:toggle({ name = "Strip Textures", default = true, changed = onOptionChanged })
	fpsCtx.stripAllToggle = fpsModule:toggle({ name = "Strip All Textures", default = false, changed = onOptionChanged })
	fpsCtx.simplifyMapToggle = fpsModule:toggle({ name = "Simplify Map", default = false, changed = onOptionChanged })
	fpsCtx.potatoModeToggle = fpsModule:toggle({ name = "Potato Mode", default = false, changed = onOptionChanged })
	fpsCtx.hideAccessoryToggle = fpsModule:toggle({ name = "Hide Accessories", default = false, changed = onOptionChanged })
	fpsCtx.clearReflectanceToggle = fpsModule:toggle({ name = "Clear Reflectance", default = true, changed = onOptionChanged })
	simpleLightingToggle = fpsModule:toggle({ name = "Simple Lighting", default = false, changed = onOptionChanged })
	lowQualityToggle = fpsModule:toggle({ name = "Low Quality", default = false, changed = onOptionChanged })

	return fpsModule
end

local function WireAutoBank(runtime, modulesArg, cache, itemListAdapter)
	local resolvedRuntime, runtimeErr = resolveRuntime(runtime)
	if not resolvedRuntime then
		return nil, runtimeErr
	end
	local moduleCache = cache or {}
	local autoBankMod = resolveModule(modulesArg, "autoBank", moduleCache)
	if type(autoBankMod) ~= "table"
		or type(autoBankMod.RunAutoBank) ~= "function"
		or type(autoBankMod.TickAutoBank) ~= "function"
		or type(autoBankMod.BuildAutoBankUI) ~= "function"
		or type(autoBankMod.DrawAutoBankDisplay) ~= "function"
	then
		return nil, "missing 20_autobank.lua module"
	end

	local slinky = resolvedRuntime.slinky
	local inventoryCategory = pickCategory(slinky.categories, "Inventory", "World", "Utility")
	if not inventoryCategory then
		return nil, "missing Inventory/World/Utility category"
	end

	local itemAdapter = itemListAdapter or select(1, WireItemList(resolvedRuntime, modulesArg, moduleCache))
	local localPlayer = resolvedRuntime.lplr or Players.LocalPlayer
	local replicatedStorage = resolvedRuntime.replicatedStorage or ReplicatedStorage
	local bedwars = resolvedRuntime.bedwars
	local store = resolvedRuntime.store
	local notifyFn = makeNotifier(resolvedRuntime)
	local logFn = makeLogger(resolvedRuntime)
	local guiService = resolvedRuntime.guiService or GuiService
	local watchChests = resolvedRuntime.collection

	if type(watchChests) ~= "function" then
		return nil, "missing shared.bedwars.collection chest watcher"
	end

	local moduleObj
	local modeSetting
	local rangeSetting
	local keybindToggle
	local itemsSetting
	local displaySetting

	local remoteWindows = {}
	local REMOTE_WINDOW_CAPS = {
		SetObservedChest = 10,
		ChestGiveItem = 12,
	}

	local function pruneWindow(remoteName, now)
		local stamps = remoteWindows[remoteName]
		if not stamps then
			stamps = {}
			remoteWindows[remoteName] = stamps
		end
		local cutoff = now - 2
		for idx = #stamps, 1, -1 do
			if stamps[idx] < cutoff then
				table.remove(stamps, idx)
			end
		end
		return stamps
	end

	local bankState = {
		mod = nil,
		UI = nil,
		Box = nil,
		Cap = nil,
		Sort = nil,
		Counters = {},
		CounterKey = nil,
		Chests = {},
		Remotes = {},
		Backoff = {},
		Gen = 0,
		Busy = false,
		Hold = false,
		HoldClosedAt = nil,
		Request = nil,
		NextPass = 0,
		Warned = false,
	}

	local function resolveChestPos(chest)
		if typeof(chest) ~= "Instance" then
			return nil
		end
		if chest:IsA("BasePart") then
			return chest.Position
		end
		if chest:IsA("Model") then
			local okPivot, pivot = pcall(chest.GetPivot, chest)
			if okPivot and typeof(pivot) == "CFrame" then
				return pivot.Position
			end
			local part = chest.PrimaryPart or chest:FindFirstChildWhichIsA("BasePart")
			return part and part.Position or nil
		end
		return nil
	end

	local function isPersonalChest(inst, tag)
		if typeof(inst) ~= "Instance" then
			return false
		end
		if tag == "personal-chest" or CollectionService:HasTag(inst, "personal-chest") then
			return true
		end
		return string.find(string.lower(inst.Name), "personal", 1, true) ~= nil
	end

	function bankState.addChest(list, inst, tag)
		if not isPersonalChest(inst, tag) then
			return
		end
		if not table.find(list, inst) then
			table.insert(list, inst)
		end
	end

	function bankState.removeChest(list, inst)
		local foundIdx = table.find(list, inst)
		if foundIdx then
			table.remove(list, foundIdx)
		end
	end

	local function validPersonalFolder(candidate)
		if typeof(candidate) ~= "Instance" or not localPlayer then
			return nil
		end
		local ownerAttr = candidate:GetAttribute("PersonalChest")
		if ownerAttr ~= nil and tonumber(ownerAttr) ~= localPlayer.UserId then
			return nil
		end
		return candidate
	end

	function bankState.personalFolder()
		if not localPlayer then
			return nil
		end
		local inventories = replicatedStorage:FindFirstChild("Inventories")
		if not inventories then
			return nil
		end
		local personalNamed = validPersonalFolder(inventories:FindFirstChild(localPlayer.Name .. "_personal"))
		if personalNamed then
			return personalNamed
		end
		local userDirect = validPersonalFolder(inventories:FindFirstChild("personal_chest_" .. tostring(localPlayer.UserId)))
		if userDirect then
			return userDirect
		end
		local userSuffix = "_" .. tostring(localPlayer.UserId)
		for _, child in ipairs(inventories:GetChildren()) do
			if string.find(child.Name, userSuffix, 1, true) and string.find(string.lower(child.Name), "personal", 1, true) then
				local matched = validPersonalFolder(child)
				if matched then
					return matched
				end
			end
		end
		return nil
	end

	function bankState.inventoryFolder(char)
		local charFolderVal = char and char:FindFirstChild("InventoryFolder")
		if charFolderVal and charFolderVal:IsA("ObjectValue") and charFolderVal.Value then
			return charFolderVal.Value
		end
		local inventories = replicatedStorage:FindFirstChild("Inventories")
		return inventories and localPlayer and inventories:FindFirstChild(localPlayer.Name) or nil
	end

	function bankState.observedValue(char)
		local charObs = char and char:FindFirstChild("ObservedChestFolder")
		if charObs then
			return charObs
		end
		return localPlayer and localPlayer:FindFirstChild("ObservedChestFolder") or nil
	end

	function bankState.chestAppOpen()
		local appCtrl = safeRawGet(bedwars, "AppController")
		if type(appCtrl) == "table" and type(appCtrl.isAppOpen) == "function" then
			local okOpen, isOpen = pcall(appCtrl.isAppOpen, appCtrl, "ChestApp")
			if okOpen then
				return isOpen == true
			end
		end
		local playerGui = localPlayer and localPlayer:FindFirstChildOfClass("PlayerGui")
		local chestApp = playerGui and playerGui:FindFirstChild("ChestApp")
		return chestApp ~= nil and chestApp.Enabled == true
	end

	function bankState.nearestChest(char)
		local root = char and (char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart)
		if not root then
			return nil, math.huge
		end
		local rootPos = root.Position
		local closestChest = nil
		local closestDist = math.huge
		for _, chest in ipairs(bankState.Chests) do
			if chest.Parent ~= nil then
				local chestPos = resolveChestPos(chest)
				if chestPos then
					local dist = (chestPos - rootPos).Magnitude
					if dist < closestDist then
						closestDist = dist
						closestChest = chest
					end
				end
			end
		end
		return closestChest, closestDist
	end

	function bankState.alive(char)
		local humanoid = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and (char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart)
		return humanoid ~= nil and humanoid.Health > 0 and root ~= nil
	end

	local function ensureChestLock()
		if type(bedwars) ~= "table" then
			return nil
		end
		local lock = rawget(bedwars, "ChestLock")
		if type(lock) ~= "table" or type(lock.Holds) ~= "table" then
			lock = { Serial = 0, Holds = {} }
			rawset(bedwars, "ChestLock", lock)
		end
		return lock
	end

	local function chestLockHeld(lock, now)
		if type(lock) ~= "table" then
			return false
		end
		if type(lock.Holds) == "table" then
			for _, expiry in pairs(lock.Holds) do
				if now < expiry then
					return true
				end
			end
			return false
		end
		return lock.Owner ~= nil
	end

	function bankState.lockedByOther()
		local lock = safeRawGet(bedwars, "ChestLock")
		return type(lock) == "table"
			and lock.Owner ~= nil
			and lock.Owner ~= "AutoBank"
			and chestLockHeld(lock, os.clock())
	end

	local function claimAutoBankLock(seconds)
		local lock = ensureChestLock()
		if not lock then
			return 0
		end
		local now = os.clock()
		if lock.Owner ~= "AutoBank" then
			if lock.Owner ~= nil and chestLockHeld(lock, now) then
				return nil
			end
			lock.Owner = "AutoBank"
			table.clear(lock.Holds)
		end
		lock.Serial = (lock.Serial or 0) + 1
		lock.Holds[lock.Serial] = now + (seconds or 10)
		return lock.Serial
	end

	local function releaseAutoBankLock(holdSerial)
		if type(bedwars) ~= "table" or not holdSerial or holdSerial == 0 then
			return
		end
		local lock = rawget(bedwars, "ChestLock")
		if type(lock) == "table" and lock.Owner == "AutoBank" and type(lock.Holds) == "table" and lock.Holds[holdSerial] then
			lock.Holds[holdSerial] = nil
			if next(lock.Holds) == nil then
				lock.Owner = nil
			end
		end
	end

	-- shortcut: sliding-window remote budget and deposit pass reconstructed from dump_12 Inventory remotes because [10129] VM closures were not lifted
	function bankState.budget(remoteName)
		local now = os.clock()
		local stamps = pruneWindow(remoteName, now)
		local cap = REMOTE_WINDOW_CAPS[remoteName] or 8
		return math.max(0, cap - #stamps)
	end

	local function recordRemoteUse(remoteName)
		local now = os.clock()
		local stamps = pruneWindow(remoteName, now)
		local cap = REMOTE_WINDOW_CAPS[remoteName] or 8
		if #stamps >= cap then
			return false
		end
		table.insert(stamps, now)
		return true
	end

	function bankState.amount(child)
		if typeof(child) ~= "Instance" then
			return 1
		end
		local attrAmt = child:GetAttribute("Amount")
		if tonumber(attrAmt) then
			return tonumber(attrAmt)
		end
		local amtObj = child:FindFirstChild("Amount")
		if amtObj and (amtObj:IsA("NumberValue") or amtObj:IsA("IntValue")) then
			return amtObj.Value
		end
		return 1
	end

	local function resolvedWantedItems()
		local wantedMap = {}
		local ordered = {}
		local active = itemsSetting and itemsSetting.active or {}
		for _, rawEntry in ipairs(active) do
			local itemId = itemAdapter and itemAdapter.ResolveId(rawEntry) or string.lower(tostring(rawEntry))
			if itemId and itemId ~= "" and not wantedMap[itemId] then
				wantedMap[itemId] = true
				table.insert(ordered, itemId)
			end
		end
		return wantedMap, ordered
	end

	function bankState.displayTypes()
		if not (displaySetting and displaySetting.enabled) then
			return {}
		end
		local _, ordered = resolvedWantedItems()
		return ordered
	end

	function bankState.nextItem(invFolder, skipped, manual, now)
		local wantedMap = resolvedWantedItems()
		for _, child in ipairs(invFolder:GetChildren()) do
			if child:IsA("Accessory") and not (skipped and skipped[child]) then
				local itemType = child.Name
				if wantedMap[itemType] then
					local untilTime = bankState.Backoff[itemType] or 0
					if manual or now >= untilTime then
						return child
					end
				end
			end
		end
		return nil
	end

	function bankState.reasonText(reason)
		return AUTOBANK_REASONS[reason] or ("AutoBank paused: " .. tostring(reason))
	end

	function bankState.notify(message, duration)
		notifyFn("AutoBank", message, duration or 3)
	end

	function bankState.press(runGen)
		if not bankState.live(runGen) then
			return
		end
		bankState.Request = { Until = os.clock() + 3 }
		table.clear(bankState.Backoff)
	end

	function bankState.live(runGen)
		return moduleObj ~= nil and moduleObj.enabled and bankState.Gen == runGen and slinky.loaded ~= nil
	end

	function bankState.buildDisplay()
		local iconResolver = itemAdapter and itemAdapter.GetIcon or function()
			return ""
		end
		autoBankMod.BuildAutoBankUI(bankState, slinky, iconResolver)
	end

	function bankState.addCounter(itemType, layoutOrder)
		if not bankState.Box then
			return
		end
		local slotFrame = Instance.new("Frame")
		slotFrame.Name = itemType
		slotFrame.BackgroundTransparency = 1
		slotFrame.LayoutOrder = layoutOrder or 1
		slotFrame.Size = UDim2.fromOffset(48, 28)
		slotFrame.Parent = bankState.Box

		local icon = Instance.new("ImageLabel")
		icon.Name = "Icon"
		icon.BackgroundTransparency = 1
		icon.Position = UDim2.fromOffset(0, 2)
		icon.ScaleType = Enum.ScaleType.Fit
		icon.Size = UDim2.fromOffset(24, 24)
		icon.Image = itemAdapter and itemAdapter.GetIcon({ itemType = itemType }, true) or ""
		icon.Parent = slotFrame

		local qtyLabel = Instance.new("TextLabel")
		qtyLabel.Name = "Qty"
		qtyLabel.BackgroundTransparency = 1
		qtyLabel.Position = UDim2.fromOffset(26, 0)
		qtyLabel.Size = UDim2.fromOffset(22, 28)
		qtyLabel.Font = Enum.Font.GothamMedium
		qtyLabel.TextSize = 13
		qtyLabel.TextColor3 = Color3.fromRGB(235, 235, 235)
		qtyLabel.TextXAlignment = Enum.TextXAlignment.Left
		qtyLabel.Text = "0"
		qtyLabel.Parent = slotFrame

		bankState.Counters[itemType] = {
			Frame = slotFrame,
			Label = qtyLabel,
			Text = "",
		}
	end

	function bankState.drawDisplay()
		autoBankMod.DrawAutoBankDisplay(moduleObj, bankState, shared, localPlayer, guiService, function()
			return isUiHidden(slinky)
		end)
	end

	function bankState.tick(runGen)
		autoBankMod.TickAutoBank(runGen, bankState, modeSetting, rangeSetting, {
			localPlayer = localPlayer,
		})
	end

	local function resolveInventoryRemotes()
		if bankState.Remotes.SetObservedChest and bankState.Remotes.ChestGiveItem then
			return bankState.Remotes.SetObservedChest, bankState.Remotes.ChestGiveItem
		end
		local clientApi = safeRawGet(bedwars, "Client")
		if type(clientApi) ~= "table" or type(clientApi.GetNamespace) ~= "function" then
			return nil, nil
		end
		local okNs, invNamespace = pcall(clientApi.GetNamespace, clientApi, "Inventory")
		if not okNs or type(invNamespace) ~= "table" or type(invNamespace.Get) ~= "function" then
			return nil, nil
		end
		local okObs, setObsRemote = pcall(invNamespace.Get, invNamespace, "SetObservedChest")
		local okGive, giveRemote = pcall(invNamespace.Get, invNamespace, "ChestGiveItem")
		if okObs and setObsRemote then
			bankState.Remotes.SetObservedChest = setObsRemote
		end
		if okGive and giveRemote then
			bankState.Remotes.ChestGiveItem = giveRemote
		end
		return bankState.Remotes.SetObservedChest, bankState.Remotes.ChestGiveItem
	end

	function bankState.run(runGen, manual)
		local holdSerial = claimAutoBankLock(10)
		if not holdSerial then
			bankState.Busy = false
			return
		end

		local setObsRemote, giveRemote = resolveInventoryRemotes()
		local openedPersonal = false
		local personalFolder = bankState.personalFolder()

		local okPass, errPass = pcall(function()
			if not (setObsRemote and giveRemote and personalFolder) then
				return
			end
			local char = localPlayer and localPlayer.Character
			local obsVal = bankState.observedValue(char)
			local currentObserved = obsVal and obsVal.Value or nil
			if currentObserved ~= personalFolder then
				if not recordRemoteUse("SetObservedChest") then
					return
				end
				local okSet = pcall(function()
					setObsRemote:SendToServer(personalFolder)
				end)
				if not okSet then
					return
				end
				openedPersonal = true
			end

			local skipped = {}
			while bankState.live(runGen) and bankState.budget("ChestGiveItem") >= 1 do
				local liveChar = localPlayer and localPlayer.Character
				local invFolder = bankState.inventoryFolder(liveChar)
				local _, dist = bankState.nearestChest(liveChar)
				if not (invFolder and dist <= rangeSetting.value and bankState.alive(liveChar)) then
					break
				end
				local item = bankState.nextItem(invFolder, skipped, manual, os.clock())
				if not item then
					break
				end
				if not recordRemoteUse("ChestGiveItem") then
					break
				end
				local okGive, giveRes = pcall(function()
					return giveRemote:CallServer(personalFolder, item)
				end)
				if not okGive or giveRes == false then
					skipped[item] = true
					bankState.Backoff[item.Name] = os.clock() + 1.5
				end
				task.wait(0.05)
			end
		end)

		if openedPersonal and setObsRemote and recordRemoteUse("SetObservedChest") then
			pcall(function()
				setObsRemote:SendToServer(nil)
			end)
		end

		releaseAutoBankLock(holdSerial)
		bankState.Busy = false

		if not okPass and not bankState.Warned then
			bankState.Warned = true
			logFn("warn", "autobank.pass", tostring(errPass))
		end
	end

	moduleObj = inventoryCategory:module("AutoBank", {
		about = "Automatically banks selected currencies/items into your personal chest when nearby.",
		toggled = function(enabled)
			bankState.mod = moduleObj
			autoBankMod.RunAutoBank(enabled, bankState, watchChests, moduleObj, keybindToggle, slinky, logFn, shared)
		end,
	})
	bankState.mod = moduleObj

	modeSetting = moduleObj:dropdown({
		name = "Mode",
		choices = { "Auto", "On bind" },
		default = "Auto",
		changed = function(selected)
			if keybindToggle and keybindToggle.row then
				keybindToggle.row.Visible = (selected == "On bind")
			end
			if selected ~= "On bind" then
				bankState.Request = nil
			end
		end,
	})
	rangeSetting = moduleObj:slider({ name = "Range", min = 4, max = 30, default = 16, decimal = 10, suffix = "st" })
	keybindToggle = moduleObj:keybind({ name = "Bank Key", visible = false })
	itemsSetting = moduleObj:list({
		name = "Items",
		default = { "emerald", "diamond", "iron" },
		placeholder = "Item id or name...",
	})
	displaySetting = moduleObj:toggle({ name = "Display", default = true })

	if type(store) == "table" then
		store.AutoBank = store.AutoBank or {}
		store.AutoBank.GetAvailable = function(_, currency)
			local personalFolder = bankState.personalFolder()
			if not personalFolder then
				return 0
			end
			local total = 0
			for _, child in ipairs(personalFolder:GetChildren()) do
				if child:IsA("Accessory") and child.Name == currency then
					total += bankState.amount(child)
				end
			end
			return total
		end
	end

	return moduleObj
end

local function WireESPBoxes(runtime, modulesArg, cache, itemListAdapter)
	local resolvedRuntime, runtimeErr = resolveRuntime(runtime)
	if not resolvedRuntime then
		return nil, runtimeErr
	end
	local moduleCache = cache or {}
	local espBoxesMod = resolveModule(modulesArg, "espBoxes", moduleCache)
	if type(espBoxesMod) ~= "table"
		or type(espBoxesMod.CreateItemBox) ~= "function"
		or type(espBoxesMod.ToggleTenPlayerBoxes) ~= "function"
	then
		return nil, "missing 23_esp_boxes.lua module"
	end

	local slinky = resolvedRuntime.slinky
	local renderCategory = pickCategory(slinky.categories, "Render", "World")
	if not renderCategory then
		return nil, "missing Render/World category"
	end

	local itemAdapter = itemListAdapter or select(1, WireItemList(resolvedRuntime, modulesArg, moduleCache))
	local runLoops = resolvedRuntime.RunLoops
	local entityLib = resolvedRuntime.entitylib
	local targetInfo = resolvedRuntime.targetinfo
	local localPlayer = resolvedRuntime.lplr or Players.LocalPlayer

	-- ItemESP wired via CreateItemBox
	local itemEspMod
	local itemRangeSlider
	local itemColorOption
	local itemFilterList
	local shadowCoinsToggle
	local showNameToggle
	local showAmountToggle
	local showDistanceToggle

	local trackedDrops = {}
	local itemFolder = nil

	local function resolveDropPart(inst)
		if typeof(inst) ~= "Instance" then
			return nil
		end
		if inst:IsA("BasePart") then
			return inst
		end
		if inst:IsA("Model") then
			return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")
		end
		return inst:FindFirstChildWhichIsA("BasePart")
	end

	local function clearItemDrops()
		for inst, entry in pairs(trackedDrops) do
			pcall(function()
				entry.Box:Destroy()
			end)
			if entry.LabelGui then
				pcall(function()
					entry.LabelGui:Destroy()
				end)
			end
			trackedDrops[inst] = nil
		end
		if itemFolder then
			pcall(function()
				itemFolder:Destroy()
			end)
			itemFolder = nil
		end
	end

	local function buildDropLabel(part, boxParent)
		local gui = Instance.new("BillboardGui")
		gui.Name = "ItemLabel"
		gui.AlwaysOnTop = true
		gui.Adornee = part
		gui.Size = UDim2.fromOffset(140, 24)
		gui.StudsOffsetWorldSpace = Vector3.new(0, 1.8, 0)
		gui.Enabled = false
		gui.Parent = boxParent

		local textLabel = Instance.new("TextLabel")
		textLabel.BackgroundTransparency = 1
		textLabel.Size = UDim2.fromScale(1, 1)
		textLabel.Font = Enum.Font.GothamMedium
		textLabel.TextSize = 12
		textLabel.TextStrokeTransparency = 0.45
		textLabel.TextColor3 = Color3.new(1, 1, 1)
		textLabel.Parent = gui

		return gui, textLabel
	end

	local function addDropEntry(inst, tag)
		if not (itemEspMod and itemEspMod.enabled and itemFolder) or trackedDrops[inst] then
			return
		end
		local part = resolveDropPart(inst)
		if not part then
			return
		end
		local box = espBoxesMod.CreateItemBox(part, itemFolder)
		local labelGui, textLabel = buildDropLabel(part, itemFolder)
		local isCoin = tag == "shadow_coin" or CollectionService:HasTag(inst, "shadow_coin")
		local itemType = inst:GetAttribute("ItemType") or (isCoin and "shadow_coin" or inst.Name)
		trackedDrops[inst] = {
			Part = part,
			Box = box,
			LabelGui = labelGui,
			TextLabel = textLabel,
			IsCoin = isCoin,
			ItemType = tostring(itemType),
		}
	end

	local function removeDropEntry(inst)
		local entry = trackedDrops[inst]
		if not entry then
			return
		end
		pcall(function()
			entry.Box:Destroy()
		end)
		if entry.LabelGui then
			pcall(function()
				entry.LabelGui:Destroy()
			end)
		end
		trackedDrops[inst] = nil
	end

	itemEspMod = renderCategory:module("ItemESP", {
		about = "Draws 3D boxes and labels over dropped BedWars items and shadow coins.",
		toggled = function(enabled)
			if runLoops and type(runLoops.UnbindFromRenderStep) == "function" then
				pcall(runLoops.UnbindFromRenderStep, runLoops, "ItemESPBoxes")
			end
			clearItemDrops()
			if not enabled then
				return
			end

			itemFolder = Instance.new("Folder")
			itemFolder.Name = "ItemESP"
			itemFolder.Parent = slinky.gui or resolvedRuntime.coreGui
			itemEspMod:clean(itemFolder)
			itemEspMod:clean(clearItemDrops)

			if type(resolvedRuntime.collection) == "function" then
				resolvedRuntime.collection({ "ItemDrop", "shadow_coin" }, itemEspMod, function(_, inst, tag)
					addDropEntry(inst, tag)
				end, function(_, inst)
					removeDropEntry(inst)
				end)
			else
				for _, tagName in ipairs({ "ItemDrop", "shadow_coin" }) do
					itemEspMod:clean(CollectionService:GetInstanceAddedSignal(tagName):Connect(function(inst)
						addDropEntry(inst, tagName)
					end))
					itemEspMod:clean(CollectionService:GetInstanceRemovedSignal(tagName):Connect(removeDropEntry))
					for _, inst in ipairs(CollectionService:GetTagged(tagName)) do
						addDropEntry(inst, tagName)
					end
				end
			end

			if runLoops and type(runLoops.BindToRenderStep) == "function" then
				runLoops:BindToRenderStep("ItemESPBoxes", function()
					if not itemEspMod.enabled then
						return
					end
					local char = localPlayer and localPlayer.Character
					local root = char and (char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart)
					local origin = root and root.Position
					local boxColor, boxTrans = colorFromOption(itemColorOption, Color3.fromRGB(240, 122, 31))
					local wantedSet = {}
					for _, rawEntry in ipairs(itemFilterList.active or {}) do
						local resolved = itemAdapter and itemAdapter.ResolveId(rawEntry) or string.lower(tostring(rawEntry))
						if resolved then
							wantedSet[resolved] = true
						end
					end

					local staleEntries = {}
					for inst, entry in pairs(trackedDrops) do
						if inst.Parent == nil or entry.Part.Parent == nil then
							table.insert(staleEntries, inst)
							continue
						end
						local dist = origin and (entry.Part.Position - origin).Magnitude or 0
						local allowType = entry.IsCoin and shadowCoinsToggle.enabled or (next(wantedSet) == nil or wantedSet[string.lower(entry.ItemType)] == true)
						local visible = allowType and dist <= itemRangeSlider.value
						entry.Box.Visible = visible
						if visible then
							entry.Box.Color3 = boxColor
							entry.Box.Transparency = boxTrans
						end

						local wantText = visible and (showNameToggle.enabled or showAmountToggle.enabled or showDistanceToggle.enabled)
						entry.LabelGui.Enabled = wantText
						if wantText then
							local parts = {}
							if showNameToggle.enabled then
								local pretty = itemAdapter and itemAdapter.GetName(entry.ItemType) or entry.ItemType
								table.insert(parts, pretty)
							end
							if showAmountToggle.enabled then
								local qty = tonumber(inst:GetAttribute("Amount")) or 1
								if qty > 1 then
									table.insert(parts, "x" .. tostring(qty))
								end
							end
							if showDistanceToggle.enabled then
								table.insert(parts, string.format("[%dm]", math.floor(dist + 0.5)))
							end
							entry.TextLabel.Text = table.concat(parts, " ")
							entry.TextLabel.TextColor3 = boxColor
						end
					end
					for _, staleInst in ipairs(staleEntries) do
						removeDropEntry(staleInst)
					end
				end)
			end
		end,
	})

	itemRangeSlider = itemEspMod:slider({ name = "Range", min = 10, max = 300, default = 100, suffix = "st" })
	itemColorOption = itemEspMod:color({ name = "Color", hue = 0.08, sat = 0.9, value = 1, opacity = 0.45 })
	itemFilterList = itemEspMod:list({
		name = "Items",
		default = { "emerald", "diamond", "iron" },
		placeholder = "Item id or name...",
	})
	shadowCoinsToggle = itemEspMod:toggle({ name = "Shadow Coins", default = true })
	showNameToggle = itemEspMod:toggle({ name = "Show Name", default = true })
	showAmountToggle = itemEspMod:toggle({ name = "Show Amount", default = true })
	showDistanceToggle = itemEspMod:toggle({ name = "Show Distance", default = false })

	-- PlayerBoxes wired via ToggleTenPlayerBoxes (max 10 BoxHandleAdornments)
	local playerBoxesMod
	local playerBoxColor
	local targetBoxColor
	local teamCheckToggle
	local playerRangeSlider
	local playerBoxPool = {}
	local colorRows

	playerBoxesMod = renderCategory:module("PlayerBoxes", {
		about = "Renders up to 10 pooled 3D player boxes using BoxHandleAdornment.",
		toggled = function(enabled)
			if runLoops and type(runLoops.UnbindFromRenderStep) == "function" then
				pcall(runLoops.UnbindFromRenderStep, runLoops, "PlayerBoxesESP")
			end
			espBoxesMod.ToggleTenPlayerBoxes(enabled, playerBoxPool, colorRows, slinky)
			if not enabled then
				return
			end

			playerBoxesMod:clean(function()
				if runLoops and type(runLoops.UnbindFromRenderStep) == "function" then
					pcall(runLoops.UnbindFromRenderStep, runLoops, "PlayerBoxesESP")
				end
				espBoxesMod.ToggleTenPlayerBoxes(false, playerBoxPool, colorRows, slinky)
			end)

			if runLoops and type(runLoops.BindToRenderStep) == "function" then
				runLoops:BindToRenderStep("PlayerBoxesESP", function()
					if not playerBoxesMod.enabled then
						return
					end
					local localRoot = entityLib and entityLib.character and entityLib.character.RootPart
					local origin = localRoot and localRoot.Position
					local normalColor, normalTrans = colorFromOption(playerBoxColor, Color3.fromRGB(240, 122, 31))
					local focusColor, focusTrans = colorFromOption(targetBoxColor, Color3.fromRGB(255, 65, 65))
					local activeTarget = targetInfo and safeRawGet(targetInfo, "Targets")

					local candidates = {}
					local entities = entityLib and entityLib.List or {}
					for _, entity in ipairs(entities) do
						if entity.RootPart and entity.RootPart.Parent and (entity.Health or 0) > 0 then
							if not teamCheckToggle.enabled or entity.Targetable ~= false then
								local dist = origin and (entity.RootPart.Position - origin).Magnitude or 0
								if dist <= playerRangeSlider.value then
									table.insert(candidates, { entity = entity, dist = dist })
								end
							end
						end
					end

					table.sort(candidates, function(left, right)
						return left.dist < right.dist
					end)

					for slot = 1, 10 do
						local box = playerBoxPool[slot]
						local chosen = candidates[slot]
						if box and chosen then
							local ent = chosen.entity
							local isFocus = type(activeTarget) == "table" and activeTarget[ent] ~= nil
							box.Adornee = ent.RootPart
							box.Color3 = isFocus and focusColor or normalColor
							box.Transparency = isFocus and focusTrans or normalTrans
							box.Visible = true
						elseif box then
							box.Adornee = nil
							box.Visible = false
						end
					end
				end)
			end
		end,
	})

	playerBoxColor = playerBoxesMod:color({ name = "Box Color", hue = 0.07, sat = 0.9, value = 0.95, opacity = 0.45, visible = false })
	targetBoxColor = playerBoxesMod:color({ name = "Target Color", hue = 0, sat = 0.95, value = 1, opacity = 0.35, visible = false })
	colorRows = { playerBoxColor.row, targetBoxColor.row }
	teamCheckToggle = playerBoxesMod:toggle({ name = "Team Check", default = true })
	playerRangeSlider = playerBoxesMod:slider({ name = "Range", min = 20, max = 500, default = 200, suffix = "st" })

	return {
		ItemESP = itemEspMod,
		PlayerBoxes = playerBoxesMod,
	}
end

local function WireRegionLock(runtime, modulesArg, cache)
	local resolvedRuntime, runtimeErr = resolveRuntime(runtime)
	if not resolvedRuntime then
		return nil, runtimeErr
	end
	local execCaps = resolvedRuntime.exec
	local hasTeleportQueue = (type(execCaps) == "table" and execCaps.Teleport == true)
		or type(queueonteleport) == "function"
		or type(queue_on_teleport) == "function"
		or (type(syn) == "table" and type(syn.queue_on_teleport) == "function")
	if not hasTeleportQueue then
		if type(execCaps) == "table" and type(execCaps.hide) == "function" then
			pcall(execCaps.hide, "RegionLock", "needs queue_on_teleport")
		end
		return nil, "queue_on_teleport unavailable"
	end

	local moduleCache = cache or {}
	local regionLockMod = resolveModule(modulesArg, "regionLock", moduleCache)
	if type(regionLockMod) ~= "table" or type(regionLockMod.SyncRegionLock) ~= "function" then
		return nil, "missing 24_region_lock.lua module"
	end

	local slinky = resolvedRuntime.slinky
	local utilityCategory = pickCategory(slinky.categories, "Utility", "World")
	if not utilityCategory then
		return nil, "missing Utility/World category"
	end

	local httpService = resolvedRuntime.httpService or HttpService
	local readyFlag = { value = false }
	local regionToggles = {}
	local regionLockModule
	local timeoutSlider
	local requeueToggle

	local function activeRegionList()
		local regions = {}
		for regionName, toggle in pairs(regionToggles) do
			if toggle.enabled then
				table.insert(regions, regionName)
			end
		end
		table.sort(regions)
		return regions
	end

	local function activeRegionText()
		local selected = activeRegionList()
		return (#selected > 0) and table.concat(selected, ", ") or "None"
	end

	local function flushRegionLockFile()
		if type(slinky.updateOverlay) == "function" then
			pcall(slinky.updateOverlay, slinky)
		end
		if not readyFlag.value or slinky.loaded ~= true or type(writefile) ~= "function" then
			return
		end
		if type(isfolder) == "function" and type(makefolder) == "function" then
			local okFolder, exists = pcall(isfolder, "pistonware")
			if okFolder and not exists then
				pcall(makefolder, "pistonware")
			end
		end
		local payload = {
			enabled = regionLockModule.enabled,
			timeout = timeoutSlider.value,
			requeue = requeueToggle.enabled,
			regions = activeRegionList(),
		}
		pcall(function()
			writefile("pistonware/regionlock.txt", httpService:JSONEncode(payload))
		end)
	end

	regionLockModule = utilityCategory:module("RegionLock", {
		about = "Persists preferred server region filters (NA / EU / SEA) for lobby dodge / requeue.",
		info = activeRegionText,
		toggled = function(enabled)
			local holdMap = type(shared) == "table" and rawget(shared, "PistonwareDodgeHold")
			if type(holdMap) == "table" and not enabled then
				-- shortcut: live server datacenter detection/teleport dodge lives in lobby bootstrap; disabling releases any pending region dodge hold
				holdMap.region = nil
			end
			flushRegionLockFile()
		end,
	})

	timeoutSlider = regionLockModule:slider({
		name = "Timeout",
		min = 0,
		max = 120,
		default = 30,
		suffix = "s",
		changed = flushRegionLockFile,
	})
	requeueToggle = regionLockModule:toggle({
		name = "Requeue",
		default = true,
		changed = flushRegionLockFile,
	})
	regionLockModule:divider("Regions")
	regionToggles.NA = regionLockModule:toggle({ name = "NA", default = true, changed = flushRegionLockFile })
	regionToggles.EU = regionLockModule:toggle({ name = "EU", default = true, changed = flushRegionLockFile })
	regionToggles.SEA = regionLockModule:toggle({ name = "SEA", label = "SEA / OCE", default = true, changed = flushRegionLockFile })

	task.spawn(regionLockMod.SyncRegionLock, {
		scriptState = slinky,
		regionAlias = REGION_ALIASES,
		regionToggles = regionToggles,
		timeoutSlider = timeoutSlider,
		requeueToggle = requeueToggle,
		enabledToggle = regionLockModule,
		readyFlag = readyFlag,
		flushRegionLockFile = flushRegionLockFile,
	})

	return regionLockModule
end

local function Wire(runtime, modulesArg)
	local resolvedRuntime, runtimeErr = resolveRuntime(runtime)
	if not resolvedRuntime then
		return nil, runtimeErr
	end

	local cache = {}
	local itemListAdapter, itemErr = WireItemList(resolvedRuntime, modulesArg, cache)
	local memoryFixer, memoryErr = WireMemoryFixer(resolvedRuntime, modulesArg, cache)
	local fpsBooster, fpsErr = WireFPSBooster(resolvedRuntime, modulesArg, cache)
	local autoBank, bankErr = WireAutoBank(resolvedRuntime, modulesArg, cache, itemListAdapter)
	local espBoxes, espErr = WireESPBoxes(resolvedRuntime, modulesArg, cache, itemListAdapter)
	local regionLock, regionErr = WireRegionLock(resolvedRuntime, modulesArg, cache)

	return {
		itemList = itemListAdapter,
		memoryFixer = memoryFixer,
		fpsBooster = fpsBooster,
		autoBank = autoBank,
		espBoxes = espBoxes,
		regionLock = regionLock,
		errors = {
			itemList = itemErr,
			memoryFixer = memoryErr,
			fpsBooster = fpsErr,
			autoBank = bankErr,
			espBoxes = espErr,
			regionLock = regionErr,
		},
	}
end

local function SelfCheck(modulesArg)
	local cache = {}
	local results = {}
	for key, _ in pairs(MODULE_FILENAMES) do
		results[key] = resolveModule(modulesArg, key, cache) ~= nil
	end
	local itemMod = cache.itemList
	local listOk = false
	if type(itemMod) == "table" then
		local built = BuildMergedList({ ItemMeta = {} }, itemMod)
		listOk = type(built) == "table" and #built > 0
	end
	results.itemListBuild = listOk
	return results
end

return {
	BuildMergedList = BuildMergedList,
	WireItemList = WireItemList,
	WireMemoryFixer = WireMemoryFixer,
	WireFPSBooster = WireFPSBooster,
	WireAutoBank = WireAutoBank,
	WireESPBoxes = WireESPBoxes,
	WireRegionLock = WireRegionLock,
	Wire = Wire,
	SelfCheck = SelfCheck,
}
