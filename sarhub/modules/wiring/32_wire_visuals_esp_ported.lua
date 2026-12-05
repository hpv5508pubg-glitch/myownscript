-- Adapter layer wiring runtimeCtx (shared.bedwars) + slinky UI categories into:
-- 28_skin_armor_changer.lua and 29_esp_health_nametags.lua.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local VisualsEspPortedWiring = {}

local MODULE_SPECS = {
	skinArmorChanger = { "skinArmorChanger", "SkinArmorChanger", "28_skin_armor_changer" },
	espHealthNametags = { "espHealthNametags", "EspHealthNametags", "29_esp_health_nametags" },
	fpsBooster = { "fpsBooster", "FPSBooster", "13_fps_booster" },
	espBoxes = { "espBoxes", "ESPBoxes", "23_esp_boxes" },
	itemList = { "itemList", "ItemList", "25_item_list" },
}

local ORE_BLOCK_NAMES = {
	iron_ore = true,
	diamond_ore = true,
	emerald_ore = true,
	gold_ore = true,
	coal_ore = true,
	copper_ore = true,
}

local ORE_GENERATOR_NAMES = { "iron", "diamond", "emerald" }

local GENERATOR_ORE_COLORS = {
	iron = Color3.fromRGB(215, 215, 215),
	diamond = Color3.fromRGB(95, 225, 255),
	emerald = Color3.fromRGB(85, 240, 125),
}

local ITEM_ESP_ORE_DEFAULTS = {
	{ Id = "iron", Key = "iron", Color = Color3.fromRGB(220, 220, 220) },
	{ Id = "diamond", Key = "diamond", Color = Color3.fromRGB(95, 225, 255) },
	{ Id = "emerald", Key = "emerald", Color = Color3.fromRGB(85, 240, 125) },
}

local IRON_ORE_DESCRIPTORS = {
	{ Name = "iron", Attribute = "Iron", Color = Color3.fromRGB(206, 206, 206) },
	{ Name = "diamond", Attribute = "Diamond", Color = Color3.fromRGB(108, 216, 214) },
	{ Name = "emerald", Attribute = "Emerald", Color = Color3.fromRGB(74, 190, 108) },
	{ Name = "gold", Attribute = "Gold", Color = Color3.fromRGB(238, 202, 82) },
}

local function resolveModuleTable(modulesOverride, runtimeCtx, aliases)
	local containers = {
		modulesOverride,
		runtimeCtx and runtimeCtx.modules,
		shared and shared.PistonwareModules,
	}
	for _, container in ipairs(containers) do
		if type(container) == "table" then
			for _, alias in ipairs(aliases) do
				if type(container[alias]) == "table" then
					return container[alias]
				end
			end
		end
	end
	if type(isfile) == "function" and type(readfile) == "function" and type(loadstring) == "function" then
		for _, dir in ipairs({ "pistonware_clean/", "pistonware/", "" }) do
			for _, alias in ipairs(aliases) do
				local path = dir .. alias .. ".lua"
				local existsOk, exists = pcall(isfile, path)
				if existsOk and exists then
					local readOk, source = pcall(readfile, path)
					if readOk and type(source) == "string" then
						local chunk = loadstring(source, "@" .. path)
						if type(chunk) == "function" then
							local runOk, result = pcall(chunk)
							if runOk and type(result) == "table" then
								return result
							end
						end
					end
				end
			end
		end
	end
	return nil
end

local function isGuiHidden(slinky)
	if not slinky then
		return false
	end
	if slinky.menuOpen ~= nil then
		return slinky.menuOpen == true
	end
	if slinky.threadFix then
		pcall(setthreadidentity, 8)
	end
	local ok, visible = pcall(function()
		return slinky.gui.ScaledGui.ClickGui.Visible
	end)
	return ok and visible == true
end

local function makeNotifyFn(runtimeCtx, slinky)
	if type(runtimeCtx.notif) == "function" then
		return runtimeCtx.notif
	end
	return function(title, body, duration, kind)
		if slinky and type(slinky.notify) == "function" then
			pcall(slinky.notify, slinky, title, body, duration or 5, kind)
		end
	end
end

local function resolvePartFromTarget(inst)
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

local function createCollectionWatcher(runtimeCtx)
	if type(runtimeCtx.collection) == "function" then
		return runtimeCtx.collection
	end
	return function(tags, moduleObj, customAdd, customRemove)
		local tagList = typeof(tags) == "table" and tags or { tags }
		local objects, conns = {}, {}
		for _, tagName in ipairs(tagList) do
			table.insert(conns, CollectionService:GetInstanceAddedSignal(tagName):Connect(function(inst)
				if customAdd then
					customAdd(objects, inst, tagName)
					return
				end
				table.insert(objects, inst)
			end))
			table.insert(conns, CollectionService:GetInstanceRemovedSignal(tagName):Connect(function(inst)
				if customRemove then
					customRemove(objects, inst, tagName)
					return
				end
				local idx = table.find(objects, inst)
				if idx then
					table.remove(objects, idx)
				end
			end))
			for _, inst in ipairs(CollectionService:GetTagged(tagName)) do
				if customAdd then
					customAdd(objects, inst, tagName)
				else
					table.insert(objects, inst)
				end
			end
		end
		local function cleanup(selfList)
			for _, conn in ipairs(conns) do
				conn:Disconnect()
			end
			table.clear(conns)
			table.clear(objects)
			if type(selfList) == "table" then
				table.clear(selfList)
			end
		end
		if moduleObj and type(moduleObj.clean) == "function" then
			moduleObj:clean(cleanup)
		end
		return objects, cleanup
	end
end

local function pickCategory(categories, primaryName, fallbackName)
	return (categories and (categories[primaryName] or categories[fallbackName])) or nil
end

local function WireSkinArmor(runtimeCtx, skinArmorMod)
	local ctx = {
		bedwars = runtimeCtx.bedwars,
		replicatedStorage = runtimeCtx.replicatedStorage or ReplicatedStorage,
		requireFn = runtimeCtx.requireFn or require,
		lplr = runtimeCtx.lplr or Players.LocalPlayer,
		store = runtimeCtx.store,
		slinky = runtimeCtx.slinky,
		slinkyEvents = runtimeCtx.slinkyEvents,
		exec = runtimeCtx.exec,
	}
	return {
		skinChanger = skinArmorMod.InitSkinChanger(ctx),
		armorChanger = skinArmorMod.InitArmorChanger(ctx),
	}
end

local function WireHealthbarAndHighlightEsp(runtimeCtx, espMod)
	local slinky = runtimeCtx.slinky
	local bedwars = runtimeCtx.bedwars
	local renderCategory = pickCategory(slinky.categories, "Render", "World")
	if not renderCategory then
		return nil
	end

	local libPallet = slinky.libraries and slinky.libraries.uipallet
	local uiPallet = (type(libPallet) == "table" and libPallet.accent) and libPallet
		or (type(runtimeCtx.uipallet) == "table" and runtimeCtx.uipallet.accent and runtimeCtx.uipallet)
		or {
			accent = slinky.accent or { hue = 0.0556, sat = 0.926, value = 0.953 },
		}
	local watchTag = createCollectionWatcher(runtimeCtx)
	local healthbarState = {
		cleanups = {},
		colour = function(ratio)
			return Color3.fromHSV(math.clamp(ratio, 0, 1) * 0.33, 0.89, 0.75)
		end,
	}

	local healthbarCtx = {
		healthbarState = healthbarState,
		bedwars = bedwars,
		uiRoot = slinky,
		tweenService = runtimeCtx.tweenService or TweenService,
		isGuiHidden = function()
			return isGuiHidden(slinky)
		end,
		resolveBlockName = function(blockInst)
			if not blockInst then
				return nil
			end
			local meta = bedwars and bedwars.ItemMeta and bedwars.ItemMeta[blockInst.Name]
			return (meta and meta.displayName) or blockInst.Name
		end,
	}

	local healthbarHookMod = renderCategory:module("BlockHealthbar", {
		toggled = function(enabled)
			local breaker = bedwars and bedwars.BlockBreaker
			if not breaker then
				return
			end
			if enabled then
				local originalUpdate = rawget(breaker, "updateHealthbar") or breaker.updateHealthbar
				breaker.updateHealthbar = function(selfBreaker, blockRef, blockHealth, maxHealth, blockDmg, blockInst)
					espMod.UpdateBlockHealthbar(selfBreaker, blockRef, blockHealth, maxHealth, blockDmg, blockInst, healthbarCtx)
				end
				healthbarHookMod:clean(function()
					breaker.updateHealthbar = originalUpdate
					espMod.CleanupHealthbar(healthbarState)
				end)
			else
				espMod.CleanupHealthbar(healthbarState)
			end
		end,
		about = "Draws a styled Roact healthbar above damaged BedWars blocks.",
	})

	local highlightMod
	local customColorToggle, customColorOption
	local bedsToggle, teslaToggle, beehiveToggle, oresToggle, luckyBlockToggle, ironOreToggle
	local refreshPriorityToggle, rateSlider, priorityListSetting
	local runGenRef = { value = 0 }
	local priorityBlocksRef = { value = {} }
	local overrideTargetRef = { value = nil }

	local highlightFolder = Instance.new("Folder")
	highlightFolder.Name = "TargetHighlightESP"
	highlightFolder.Parent = slinky.gui or runtimeCtx.coreGui

	local highlightState
	highlightState = {
		Highlight = nil,
		color = function()
			return espMod.ResolveHighlightColor(customColorToggle, customColorOption, uiPallet)
		end,
		resolve = resolvePartFromTarget,
		recolor = function()
			espMod.RecolorTargetHighlight(highlightState)
		end,
		show = function(target)
			espMod.ShowTargetHighlight(target, highlightState, function(candidate)
				return espMod.FindIronOreAncestor(candidate, CollectionService, function(oreInst)
					return espMod.ResolveIronOreModel(oreInst, CollectionService, IRON_ORE_DESCRIPTORS) ~= nil
				end) or candidate
			end)
		end,
	}

	local function defaultHighlightNearest(candidates, originPos, singleTarget)
		local chosen, bestDist = nil, 45
		if singleTarget then
			local part = resolvePartFromTarget(singleTarget)
			if part and (part.Position - originPos).Magnitude <= bestDist then
				chosen = singleTarget
			end
		elseif type(candidates) == "table" then
			for _, inst in ipairs(candidates) do
				local part = resolvePartFromTarget(inst)
				if part and part.Parent then
					local dist = (part.Position - originPos).Magnitude
					if dist <= bestDist then
						bestDist = dist
						chosen = inst
					end
				end
			end
		end
		if chosen then
			highlightState.show(chosen)
			return true
		end
		return false
	end

	local highlightCtx = {
		module = nil,
		runGenRef = runGenRef,
		highlightState = highlightState,
		highlightParent = highlightFolder,
		slinky = slinky,
		healthbarState = healthbarState,
		watchTag = watchTag,
		priorityBlocksRef = priorityBlocksRef,
		isOreBlockName = function(blockName)
			return ORE_BLOCK_NAMES[blockName] == true
		end,
		priorityListSetting = nil,
		rateSlider = nil,
		entityLib = runtimeCtx.entitylib,
		overrideTargetRef = overrideTargetRef,
		-- shortcut: visual highlight mode picks nearest target when combat break-block dispatcher is not injected via runtimeCtx
		tryTarget = runtimeCtx.tryBreakOrHighlight or defaultHighlightNearest,
		refreshPriorityToggle = nil,
		refreshPriorityFn = runtimeCtx.refreshPriorityBlocks,
		bedsToggle = nil,
		teslaToggle = nil,
		beehiveToggle = nil,
		oresToggle = nil,
		luckyBlockToggle = nil,
		ironOreToggle = nil,
	}

	highlightMod = renderCategory:module("TargetHighlightESP", {
		toggled = function(enabled)
			espMod.RunHighlightEsp(enabled, highlightCtx)
		end,
		about = "Highlights priority beds, ores, lucky blocks, tesla traps, and beehives.",
	})
	highlightCtx.module = highlightMod

	rateSlider = highlightMod:slider("Scan Rate", { min = 2, max = 30, default = 10, suffix = "Hz" })
	customColorToggle = highlightMod:toggle("Custom Color", {
		default = false,
		changed = function()
			highlightState.recolor()
		end,
	})
	customColorOption = highlightMod:color("Highlight Color", {
		hue = 0.08,
		sat = 0.9,
		value = 1,
		changed = function()
			highlightState.recolor()
		end,
		sub = true,
	})
	bedsToggle = highlightMod:toggle("Beds", { default = true })
	teslaToggle = highlightMod:toggle("Tesla Traps", { default = true })
	beehiveToggle = highlightMod:toggle("Beehives", { default = true })
	oresToggle = highlightMod:toggle("Ores", { default = true })
	luckyBlockToggle = highlightMod:toggle("Lucky Blocks", { default = true })
	ironOreToggle = highlightMod:toggle("Iron Ore Nodes", { default = false })
	refreshPriorityToggle = highlightMod:toggle("Refresh Priority", { default = false })
	priorityListSetting = highlightMod:list("Priority Blocks", { default = {}, placeholder = "Block id..." })

	highlightCtx.rateSlider = rateSlider
	highlightCtx.bedsToggle = bedsToggle
	highlightCtx.teslaToggle = teslaToggle
	highlightCtx.beehiveToggle = beehiveToggle
	highlightCtx.oresToggle = oresToggle
	highlightCtx.luckyBlockToggle = luckyBlockToggle
	highlightCtx.ironOreToggle = ironOreToggle
	highlightCtx.refreshPriorityToggle = refreshPriorityToggle
	highlightCtx.priorityListSetting = priorityListSetting

	return {
		healthbarModule = healthbarHookMod,
		highlightModule = highlightMod,
		updateHealthbar = function(blockRef, blockHealth, maxHealth, blockDmg, blockInst)
			espMod.UpdateBlockHealthbar(bedwars and bedwars.BlockBreaker, blockRef, blockHealth, maxHealth, blockDmg, blockInst, healthbarCtx)
		end,
		cleanupHealthbar = function()
			espMod.CleanupHealthbar(healthbarState)
		end,
	}
end

local function WireItemEspTags(runtimeCtx, espMod, espBoxesMod, itemListMod)
	local slinky = runtimeCtx.slinky
	local bedwars = runtimeCtx.bedwars
	local renderCategory = pickCategory(slinky.categories, "Render", "World")
	if not renderCategory then
		return nil
	end

	local runLoops = runtimeCtx.RunLoops
	local folderRef = { value = nil }
	local dropsConnRef = { value = nil }
	local trackedDrops = {}
	local hsvCache = {}
	local resourceColorMap = {}
	local useCustomListRef = { value = false }
	local coinColorRef = { value = { hue = 0.78, sat = 0.75, value = 1, opacity = 0.55 } }
	local defaultColorRef = { value = { hue = 0.08, sat = 0.9, value = 1, opacity = 0.55 } }

	for _, oreDef in ipairs(ITEM_ESP_ORE_DEFAULTS) do
		local hue, sat, val = oreDef.Color:ToHSV()
		resourceColorMap[oreDef.Id] = { hue = hue, sat = sat, value = val, opacity = 0.55 }
	end

	local itemEspMod
	local rangeSlider, scaleSlider, bgTranspSlider
	local mainColorOption, coinColorOption
	local itemListSetting, resourceColorsToggle, fallbackColorToggle, showNameToggle, showAmountToggle, showDistanceToggle

	local function createBox(part)
		if espBoxesMod and type(espBoxesMod.CreateItemBox) == "function" then
			return espBoxesMod.CreateItemBox(part, folderRef.value)
		end
		local sz = part.Size
		local dim = math.clamp(math.max(sz.X, sz.Y, sz.Z) * 1.15, 1, 2.5)
		local box = Instance.new("BoxHandleAdornment")
		box.Name = "ItemBox"
		box.AlwaysOnTop = true
		box.ZIndex = 0
		box.Size = Vector3.new(dim, dim, dim)
		box.Adornee = part
		box.Visible = false
		box.Parent = folderRef.value
		return box, dim
	end

	local function removeDrop(dropInst)
		local entry = trackedDrops[dropInst]
		if not entry then
			return
		end
		trackedDrops[dropInst] = nil
		pcall(function()
			entry.Box:Destroy()
		end)
		pcall(function()
			entry.Tag:Destroy()
		end)
	end

	local function addDrop(dropInst, isCoin)
		if not (itemEspMod and itemEspMod.enabled and folderRef.value) or trackedDrops[dropInst] then
			return
		end
		local part = resolvePartFromTarget(dropInst)
		if not part then
			return
		end
		local itemId = isCoin and "shadow_coin" or tostring(dropInst:GetAttribute("ItemType") or dropInst.Name)
		local meta = bedwars and bedwars.ItemMeta and bedwars.ItemMeta[itemId]
		local box, side = createBox(part)
		local tag = espMod.CreateItemTagLabel(bgTranspSlider, scaleSlider, slinky, folderRef)
		trackedDrops[dropInst] = {
			Id = itemId,
			Name = (meta and meta.displayName) or itemId,
			Part = part,
			Box = box,
			Side = side,
			Tag = tag,
			Count = espMod.GetDropAmount(dropInst),
			Coin = isCoin == true,
			Banked = false,
		}
	end

	local function bindDropsFolder(dropsFolder)
		if not dropsFolder then
			return
		end
		for _, child in ipairs(dropsFolder:GetChildren()) do
			addDrop(child, false)
		end
		itemEspMod:clean(dropsFolder.ChildAdded:Connect(function(child)
			addDrop(child, false)
		end))
		itemEspMod:clean(dropsFolder.ChildRemoved:Connect(removeDrop))
	end

	local stepCtx
	itemEspMod = renderCategory:module("ItemESPTags", {
		toggled = function(enabled)
			if runLoops and type(runLoops.UnbindFromRenderStep) == "function" then
				pcall(runLoops.UnbindFromRenderStep, runLoops, "ItemESPTagsPorted")
			end
			for dropInst in pairs(trackedDrops) do
				removeDrop(dropInst)
			end
			if dropsConnRef.value then
				pcall(function()
					dropsConnRef.value:Disconnect()
				end)
				dropsConnRef.value = nil
			end
			if folderRef.value then
				pcall(function()
					folderRef.value:Destroy()
				end)
				folderRef.value = nil
			end
			if not enabled then
				return
			end

			espMod.CreateItemEspFolder(folderRef, slinky)
			local existingDrops = espMod.GetItemDropsFolder()
			if existingDrops then
				bindDropsFolder(existingDrops)
			else
				dropsConnRef.value = Workspace.ChildAdded:Connect(function(child)
					espMod.WatchItemDropsAdded(child, dropsConnRef, bindDropsFolder)
				end)
			end

			itemEspMod:clean(CollectionService:GetInstanceAddedSignal("shadow_coin"):Connect(function(inst)
				addDrop(inst, true)
			end))
			itemEspMod:clean(CollectionService:GetInstanceRemovedSignal("shadow_coin"):Connect(removeDrop))
			for _, coinInst in ipairs(CollectionService:GetTagged("shadow_coin")) do
				addDrop(coinInst, true)
			end

			if runLoops and type(runLoops.BindToRenderStep) == "function" then
				runLoops:BindToRenderStep("ItemESPTagsPorted", function()
					if itemEspMod.enabled then
						espMod.StepItemEsp(stepCtx)
					end
				end)
			end
		end,
		about = "Renders 3D drop boxes and distance/amount rich-text tags for dropped items.",
	})

	rangeSlider = itemEspMod:slider("Range", { min = 15, max = 300, default = 120, suffix = "st" })
	scaleSlider = itemEspMod:slider("Scale", { min = 0.5, max = 2, default = 1, decimal = 10 })
	bgTranspSlider = itemEspMod:slider("Tag Opacity", { min = 0, max = 1, default = 0.35, decimal = 10 })
	mainColorOption = itemEspMod:color("Color", {
		hue = defaultColorRef.value.hue,
		sat = defaultColorRef.value.sat,
		value = defaultColorRef.value.value,
		opacity = defaultColorRef.value.opacity,
		changed = function(hue, sat, val, opacity)
			defaultColorRef.value = { hue = hue, sat = sat, value = val, opacity = opacity }
		end,
	})
	coinColorOption = itemEspMod:color("Shadow Coin Color", {
		hue = coinColorRef.value.hue,
		sat = coinColorRef.value.sat,
		value = coinColorRef.value.value,
		opacity = coinColorRef.value.opacity,
		changed = function(hue, sat, val, opacity)
			coinColorRef.value = { hue = hue, sat = sat, value = val, opacity = opacity }
		end,
	})
	resourceColorsToggle = itemEspMod:toggle("Resource Colors", { default = true })
	fallbackColorToggle = itemEspMod:toggle("Fallback Color", { default = true })
	showNameToggle = itemEspMod:toggle("Show Name", { default = true })
	showAmountToggle = itemEspMod:toggle("Show Amount", { default = true })
	showDistanceToggle = itemEspMod:toggle("Show Distance", { default = true })

	if type(itemEspMod.itemList) == "function" then
		itemListSetting = itemEspMod:itemList("Allowed Items", {
			items = function()
				if itemListMod and type(itemListMod.Build) == "function" then
					return itemListMod.Build(bedwars)
				end
				return {}
			end,
			changed = function(component)
				useCustomListRef.value = #(component.items or {}) > 0
			end,
		})
	else
		itemListSetting = {
			name = "Allowed Items",
			items = {},
			colors = {},
			colorOf = function(self, id)
				return self.colors[id]
			end,
			clear = function(self)
				table.clear(self.items)
				table.clear(self.colors)
			end,
			add = function(self, id, col)
				table.insert(self.items, id)
				self.colors[id] = col
			end,
		}
	end

	stepCtx = {
		entityLib = runtimeCtx.entitylib,
		rangeSlider = rangeSlider,
		useCustomListRef = useCustomListRef,
		fallbackColorToggle = fallbackColorToggle,
		showAmountToggle = showAmountToggle,
		isGuiOpen = function()
			return isGuiHidden(slinky)
		end,
		hsvCache = hsvCache,
		trackedDrops = trackedDrops,
		removeDrop = removeDrop,
		coinColorRef = coinColorRef,
		itemListSetting = itemListSetting,
		defaultColorRef = defaultColorRef,
		resourceColorToggle = resourceColorsToggle,
		resourceColorMap = resourceColorMap,
		distanceToggle = showDistanceToggle,
		nameToggle = showNameToggle,
	}

	return {
		module = itemEspMod,
		applyProfile = function(profile)
			espMod.ApplyItemEspProfile(profile, ITEM_ESP_ORE_DEFAULTS, {
				colorlistHelper = {
					optionKey = function(_, optName, key)
						return tostring(optName) .. "_" .. tostring(key)
					end,
				},
				itemListSetting = itemListSetting,
				readColor = function(raw)
					if typeof(raw) == "Color3" then
						return raw
					end
					if type(raw) == "table" and type(raw.hue) == "number" then
						return Color3.fromHSV(raw.hue, raw.sat or 1, raw.value or 1)
					end
					return nil
				end,
				mainColorSetting = setmetatable({
					set = function(_, colorVal, satVal, valNum, opacityNum)
						if typeof(colorVal) == "Color3" then
							local hue, sat, val = colorVal:ToHSV()
							mainColorOption:set(hue, sat, val)
						else
							mainColorOption:set(colorVal, satVal, valNum, opacityNum)
						end
					end,
				}, { __index = mainColorOption }),
				bedwars = bedwars or {},
				itemListLib = {
					items = function()
						if itemListMod and type(itemListMod.Build) == "function" then
							return ipairs(itemListMod.Build(bedwars))
						end
						return ipairs({})
					end,
				},
				resourceColorsToggle = resourceColorsToggle,
			})
		end,
	}
end

local function WireGeneratorEsp(runtimeCtx, espMod)
	local slinky = runtimeCtx.slinky
	local renderCategory = pickCategory(slinky.categories, "Render", "World")
	if not renderCategory then
		return nil
	end

	local folderRef = { value = nil }
	local trackedGenerators = {}
	local genEspMod, scaleSlider, ironToggle, diamondToggle, emeraldToggle
	local stepCtx

	local function isOreEnabled(ore)
		if ore == "iron" then
			return ironToggle.enabled
		elseif ore == "diamond" then
			return diamondToggle.enabled
		elseif ore == "emerald" then
			return emeraldToggle.enabled
		end
		return false
	end

	local function resolveGeneratorOre(genInst, pos)
		return espMod.ResolveGeneratorOre(genInst, ORE_GENERATOR_NAMES, function(tagName, _)
			for _, tagged in ipairs(CollectionService:GetTagged(tagName)) do
				local taggedPart = resolvePartFromTarget(tagged)
				if tagged == genInst or (taggedPart and (taggedPart.Position - pos).Magnitude <= 4) then
					return true
				end
			end
			return false
		end)
	end

	local function attachLabel(genInst, entry)
		espMod.AttachGeneratorLabel(genInst, entry, {
			resolveGeneratorOre = resolveGeneratorOre,
			isOreEnabled = isOreEnabled,
			createGeneratorLabel = function()
				return espMod.CreateGeneratorLabel(scaleSlider, slinky, folderRef)
			end,
			oreColors = GENERATOR_ORE_COLORS,
		})
	end

	local function onAdded(genInst)
		if trackedGenerators[genInst] then
			return
		end
		local part = resolvePartFromTarget(genInst)
		if not part then
			return
		end
		local entry = {
			Part = part,
			NextLookup = 0,
		}
		trackedGenerators[genInst] = entry
		attachLabel(genInst, entry)
	end

	local function onRemoved(genInst)
		local entry = trackedGenerators[genInst]
		if not entry then
			return
		end
		trackedGenerators[genInst] = nil
		if entry.Tag then
			pcall(function()
				entry.Tag:Destroy()
			end)
		end
	end

	local toggleCtx
	genEspMod = renderCategory:module("GeneratorESP", {
		toggled = function(enabled)
			if folderRef.value then
				pcall(function()
					folderRef.value:Destroy()
				end)
				folderRef.value = nil
			end
			if enabled then
				espMod.CreateGeneratorEspFolder(folderRef, slinky)
			end
			espMod.ToggleGeneratorEsp(enabled, toggleCtx)
		end,
		about = "Displays ore generator tiers and spawn countdown timers.",
	})

	scaleSlider = genEspMod:slider("Scale", { min = 0.5, max = 2, default = 1, decimal = 10 })
	ironToggle = genEspMod:toggle("Iron", { default = true })
	diamondToggle = genEspMod:toggle("Diamond", { default = true })
	emeraldToggle = genEspMod:toggle("Emerald", { default = true })

	stepCtx = {
		isGuiOpen = function()
			return isGuiHidden(slinky)
		end,
		trackedGenerators = trackedGenerators,
		removeGenerator = onRemoved,
		attachGeneratorLabel = attachLabel,
		getTimeLeft = function(genInst, entry, now)
			return espMod.GetGeneratorTimeLeft(genInst, entry, now, espMod.FindGeneratorTimerLabel)
		end,
	}

	toggleCtx = {
		module = genEspMod,
		collectionService = CollectionService,
		runService = runtimeCtx.runService or RunService,
		trackedGenerators = trackedGenerators,
		onAdded = onAdded,
		onRemoved = onRemoved,
		onItemDrop = function(dropInst)
			espMod.OnGeneratorItemDrop(dropInst, resolvePartFromTarget, trackedGenerators)
		end,
		step = function()
			espMod.StepGeneratorEsp(stepCtx)
		end,
	}

	return {
		module = genEspMod,
		findNearestGenerator = function(originPos)
			local activeOres = {}
			if ironToggle.enabled then
				table.insert(activeOres, "iron")
			end
			if diamondToggle.enabled then
				table.insert(activeOres, "diamond")
			end
			if emeraldToggle.enabled then
				table.insert(activeOres, "emerald")
			end
			return espMod.FindNearestOreGenerator(originPos, { active = activeOres })
		end,
	}
end

local function WireMapLighting(runtimeCtx, espMod, fpsBoosterMod)
	local slinky = runtimeCtx.slinky
	local renderCategory = pickCategory(slinky.categories, "Render", "Utility")
	if not renderCategory then
		return nil
	end

	local notifyFn = makeNotifyFn(runtimeCtx, slinky)
	local savedVisualProps = {}
	local savedExtendedProps = {}
	local generationRef = { value = 0 }
	local mapRef = { value = nil }
	local shadowsConnRef = { value = nil }
	local renderSettingsRef = { value = nil }
	local warnedRenderCapRef = { value = false }
	local descendantConnRef = { value = nil }

	local visualPropsSet = {
		Transparency = true,
		CastShadow = true,
		Visible = true,
		Enabled = true,
		TransparencyNS = true,
	}

	local function rawSetProp(inst, prop, value)
		inst[prop] = value
	end

	local function setProp(inst, prop, value)
		if typeof(inst) ~= "Instance" then
			return
		end
		local readOk, orig = pcall(function()
			return inst[prop]
		end)
		if not readOk or orig == value then
			return
		end
		if visualPropsSet[prop] then
			table.insert(savedVisualProps, { instance = inst, property = prop, original = orig })
		else
			table.insert(savedExtendedProps, { instance = inst, property = prop, original = orig })
		end
		pcall(rawSetProp, inst, prop, value)
	end

	local function restoreAll()
		if shadowsConnRef.value then
			pcall(function()
				shadowsConnRef.value:Disconnect()
			end)
			shadowsConnRef.value = nil
		end
		if descendantConnRef.value then
			pcall(function()
				descendantConnRef.value:Disconnect()
			end)
			descendantConnRef.value = nil
		end
		espMod.RestoreVisualProperties(savedVisualProps)
		for idx = #savedExtendedProps, 1, -1 do
			local rec = savedExtendedProps[idx]
			if rec.instance and rec.instance.Parent then
				pcall(rawSetProp, rec.instance, rec.property, rec.original)
			end
		end
		table.clear(savedExtendedProps)
	end

	local fpsPlusMod
	local lightingFogToggle, clearReflectanceToggle, renderQualityToggle
	local simplifyMapToggle, stripTexturesToggle, hideEffectsToggle
	local envCtx

	local function processVisualInstance(inst)
		if fpsBoosterMod and type(fpsBoosterMod.ProcessVisualInstance) == "function" then
			local visualCtx = {
				classify = function(candidate)
					if candidate:IsA("ParticleEmitter") or candidate:IsA("Trail") or candidate:IsA("Beam")
						or candidate:IsA("Fire") or candidate:IsA("Smoke") or candidate:IsA("Sparkles")
						or candidate:IsA("Light") or candidate:IsA("Explosion") then
						return "effect"
					elseif candidate:IsA("BasePart") then
						return "part"
					elseif candidate:IsA("Decal") or candidate:IsA("Texture") then
						return "face"
					end
					return nil
				end,
				isAllowedKind = function()
					return true
				end,
				masterToggle = fpsPlusMod,
				isIgnoredByDefault = function()
					return false
				end,
				hideEffectsToggle = hideEffectsToggle,
				hideLightsToggle = hideEffectsToggle,
				hideExplosionsToggle = hideEffectsToggle,
				hideCustomPartToggle = { enabled = false },
				isCustomPart = function()
					return false
				end,
				stripTexturesToggle = stripTexturesToggle,
				stripAllToggle = { enabled = false },
				isProtectedTexture = function()
					return false
				end,
				simplifyMapToggle = simplifyMapToggle,
				potatoModeToggle = { enabled = false },
				hideAccessoryToggle = { enabled = false },
				clearReflectanceToggle = clearReflectanceToggle,
				mapContainer = mapRef.value,
				setProp = setProp,
			}
			pcall(fpsBoosterMod.ProcessVisualInstance, inst, visualCtx)
			return
		end
		if simplifyMapToggle.enabled and inst:IsA("BasePart") then
			setProp(inst, "CastShadow", false)
		end
	end

	local function reapply()
		if fpsPlusMod and fpsPlusMod.enabled then
			espMod.ApplyFpsBoostEnvironment(envCtx)
		end
	end

	fpsPlusMod = renderCategory:module("FpsBoostPlus", {
		toggled = function(enabled)
			if enabled then
				espMod.ApplyFpsBoostEnvironment(envCtx)
			else
				generationRef.value += 1
				restoreAll()
			end
		end,
		about = "Removes shadows, fog, atmosphere haze, terrain water effects, and boosts FPS.",
	})

	lightingFogToggle = fpsPlusMod:toggle("Lighting & Fog", { default = true, changed = reapply })
	clearReflectanceToggle = fpsPlusMod:toggle("Clear Reflectance", { default = true, changed = reapply })
	renderQualityToggle = fpsPlusMod:toggle("Low Render Quality", { default = false, changed = reapply })
	simplifyMapToggle = fpsPlusMod:toggle("Simplify Map", { default = true, changed = reapply })
	stripTexturesToggle = fpsPlusMod:toggle("Strip Textures", { default = false, changed = reapply })
	hideEffectsToggle = fpsPlusMod:toggle("Hide Effects", { default = true, changed = reapply })

	envCtx = {
		restoreAll = restoreAll,
		generationRef = generationRef,
		mapRef = mapRef,
		lightingService = runtimeCtx.lightingService or Lighting,
		setProp = setProp,
		rawSetProp = rawSetProp,
		clearReflectanceToggle = clearReflectanceToggle,
		lightingFogToggle = lightingFogToggle,
		masterToggle = fpsPlusMod,
		shadowsConnRef = shadowsConnRef,
		renderQualityToggle = renderQualityToggle,
		renderSettingsRef = renderSettingsRef,
		warnedRenderCapRef = warnedRenderCapRef,
		notify = notifyFn,
		processVisualInstance = processVisualInstance,
		descendantWatchA = simplifyMapToggle,
		descendantWatchB = stripTexturesToggle,
		descendantConnRef = descendantConnRef,
	}

	return fpsPlusMod
end

local function WireHideNameAndKitHud(runtimeCtx, espMod)
	local slinky = runtimeCtx.slinky
	local utilityCategory = pickCategory(slinky.categories, "Utility", "Render")
	if not utilityCategory then
		return nil
	end

	local bedwars = runtimeCtx.bedwars
	local playersSvc = runtimeCtx.playersService or Players
	local localPlayer = runtimeCtx.lplr or Players.LocalPlayer
	local genv = runtimeCtx.genv or (getgenv and getgenv()) or _G

	local hideMod
	local fakeNameBox, fakeLevelBox, hideThumbsToggle, hideKitImageToggle, enemyKitsToggle, prevKitsToggle
	local conns = {}
	local watchedRows = {}
	local originalTexts = setmetatable({}, { __mode = "k" })
	local ignoreCache = setmetatable({}, { __mode = "k" })
	local tabListNodesRef = { value = setmetatable({}, { __mode = "k" }) }
	local savedDisguiseRef = { value = setmetatable({}, { __mode = "k" }) }
	local modRef = { value = nil }
	local prevKitsToggleRef = { value = nil }
	local rowMap = {}
	local pendingMap = {}
	local levelCache = {}
	local stripMap = setmetatable({}, { __mode = "k" })

	local function hideNameFn(text)
		local replacement = (fakeNameBox and fakeNameBox.value ~= "" and fakeNameBox.value) or "Player"
		local nextText = tostring(text)
		if localPlayer and localPlayer.Name ~= "" then
			nextText = nextText:gsub(localPlayer.Name:gsub("(%W)", "%%%1"), replacement)
		end
		if localPlayer and localPlayer.DisplayName ~= "" and localPlayer.DisplayName ~= localPlayer.Name then
			nextText = nextText:gsub(localPlayer.DisplayName:gsub("(%W)", "%%%1"), replacement)
		end
		return nextText
	end

	local function hideThumbFn()
		return hideThumbsToggle and hideThumbsToggle.enabled or false
	end

	local function getTabList()
		return espMod.GetTabListGui(localPlayer)
	end

	local function rewriteTextWidget(inst)
		if not espMod.IsTextWidget(inst) or not espMod.IsUiNameTagAllowed(inst, slinky, ignoreCache) then
			return
		end
		if originalTexts[inst] == nil then
			originalTexts[inst] = inst.Text
		end
		local updated = hideNameFn(originalTexts[inst])
		if inst.Text ~= updated then
			inst.Text = updated
		end
	end

	local function refreshRow(row)
		if not (enemyKitsToggle and enemyKitsToggle.enabled) then
			return
		end
		espMod.UpdateRowKitIcon(row, nil, nil, {
			localPlayer = localPlayer,
			modRef = modRef,
			tweenService = runtimeCtx.tweenService or TweenService,
			isGuiHidden = function()
				return isGuiHidden(slinky)
			end,
			getRowNameText = function(targetRow)
				return espMod.ApplyPlayerNameLabel(targetRow, function(lbl)
					return lbl and lbl.Text or ""
				end)
			end,
			getRenderImage = function(renderObj)
				return renderObj and (renderObj:IsA("ImageLabel") or renderObj:IsA("ImageButton")) and renderObj.Image or nil
			end,
			resolvePlayer = function(imgStr, nameStr)
				return espMod.ResolvePlayerFromRender(imgStr, nameStr, playersSvc, function(numId)
					return numId
				end, function(plr, needle)
					return espMod.MatchesPlayerIdentity(plr, needle, bedwars)
				end)
			end,
			matchesPlayer = function(plr, needle)
				return espMod.MatchesPlayerIdentity(plr, needle, bedwars)
			end,
			watchPlayerRow = function(targetRow)
				espMod.WatchPlayerRow(targetRow, watchedRows, modRef, refreshRow)
			end,
			cleanupKitIcon = function() end,
			getPlayerKitMeta = function(plr)
				local kitId = espMod.GetPlayerPrimaryKit(plr)
				return (bedwars and bedwars.BedwarsKitMeta and (bedwars.BedwarsKitMeta[kitId] or bedwars.BedwarsKitMeta.none)) or { renderImage = "" }
			end,
			updatePreviousKits = function(kitImg, resolvedPlayer)
				espMod.UpdatePreviousKitsBadge(kitImg, resolvedPlayer, nil, {
					previousKitsToggle = prevKitsToggleRef,
					parentToggle = modRef,
					localPlayer = localPlayer,
					rowUserCache = rowMap,
					pendingTokens = pendingMap,
					slinky = slinky,
					-- shortcut: match history remote is not exposed in dump_12 shared.bedwars; returns nil unless runtimeCtx.fetchPreviousKits is supplied
					fetchPreviousKits = runtimeCtx.fetchPreviousKits or function()
						return nil
					end,
					buildPreviousKitsStrip = function(targetRow, kits)
						return espMod.BuildPreviousKitsStrip(targetRow, kits, {
							stripBgColor = Color3.fromRGB(16, 16, 20),
							stripStrokeColor = Color3.fromRGB(240, 122, 31),
							tileBgColor = Color3.fromRGB(26, 26, 32),
							primaryStrokeColor = Color3.fromRGB(240, 122, 31),
							secondaryStrokeColor = Color3.fromRGB(70, 70, 80),
							padPx = 3,
							gapPx = 3,
							bedwars = bedwars or { BedwarsKitMeta = { none = { renderImage = "" } } },
							isGuiHidden = function()
								return isGuiHidden(slinky)
							end,
							resizeStrip = function(parentRow, strip, count)
								local cell = math.clamp(math.floor(parentRow.AbsoluteSize.Y * 0.65), 14, 24)
								strip.Size = UDim2.fromOffset(count * (cell + 3) + 3, cell + 6)
								for _, child in ipairs(strip:GetChildren()) do
									if child:IsA("Frame") then
										child.Size = UDim2.fromOffset(cell, cell)
									end
								end
							end,
							stripMap = stripMap,
							modRef = modRef,
						})
					end,
				})
			end,
		})
	end

	local function refreshAllTabList()
		espMod.RefreshTabListLevels({
			hideKitImageToggle = hideKitImageToggle,
			levelInput = fakeLevelBox,
			getTabList = getTabList,
			rewriteLevelLabel = function(lbl, lvlText)
				espMod.RewriteTextLabel(lbl, lvlText, originalTexts, function(_, newLvl)
					return tostring(newLvl)
				end)
			end,
		})
	end

	local toggleCtx
	hideMod = utilityCategory:module("NameHider", {
		tab = "Visual",
		toggled = function(enabled)
			espMod.ToggleHideNameAndKitHud(enabled, toggleCtx)
		end,
		about = "Hides your name, level, and thumbnails while optionally showing enemy kit icons.",
	})
	modRef.value = hideMod

	fakeNameBox = hideMod:textbox("Fake Name", {
		default = "Player",
		placeholder = "Alias...",
		changed = function()
			if hideMod.enabled then
				espMod.BumpHideNameVersion(genv)
			end
		end,
	})
	fakeLevelBox = hideMod:textbox("Fake Level", {
		default = "",
		placeholder = "e.g. 99",
		changed = function()
			if hideMod.enabled then
				refreshAllTabList()
			end
		end,
	})
	hideThumbsToggle = hideMod:toggle("Hide Thumbnails", { default = false })
	hideKitImageToggle = hideMod:toggle("Hide Kit Icons", { default = false, changed = refreshAllTabList })
	enemyKitsToggle = hideMod:toggle("Show Enemy Kits", { default = true })
	prevKitsToggle = hideMod:toggle("Show Previous Kits", { default = false })
	prevKitsToggleRef.value = prevKitsToggle

	toggleCtx = {
		module = hideMod,
		playersService = playersSvc,
		localPlayer = localPlayer,
		uiRoot = slinky,
		conns = conns,
		watchedRows = watchedRows,
		tabListNodesRef = tabListNodesRef,
		rowMap = rowMap,
		pendingMap = pendingMap,
		levelCache = levelCache,
		hideNameFn = hideNameFn,
		hideThumbFn = hideThumbFn,
		getTabList = getTabList,
		resetKitState = function()
			table.clear(ignoreCache)
		end,
		setHideNameGlobals = function(nameFn, thumbFn)
			espMod.SetHideNameGlobals(nameFn, thumbFn, genv, function()
				espMod.BumpHideNameVersion(genv)
			end)
		end,
		applyInitialDisguise = function()
			espMod.ToggleStreamerDisguise(localPlayer, true, playersSvc, savedDisguiseRef)
		end,
		disconnectConns = function()
			for _, conn in ipairs(conns) do
				pcall(function()
					conn:Disconnect()
				end)
			end
			table.clear(conns)
		end,
		scanContainer = function(container)
			if not container then
				return
			end
			for _, desc in ipairs(container:GetDescendants()) do
				rewriteTextWidget(desc)
				if desc.Name == "PlayerRender" and desc.Parent then
					refreshRow(desc.Parent)
				end
			end
		end,
		onDescendant = function(inst)
			rewriteTextWidget(inst)
			espMod.ApplyKitHudElement(inst, {
				module = hideMod,
				hideKitImageToggle = hideKitImageToggle,
				hideKitImage = espMod.HidePlayerKitImage,
				levelInput = fakeLevelBox,
				rewriteLevelLabel = function(lbl, lvlText)
					espMod.RewriteTextLabel(lbl, lvlText, originalTexts, function(_, newLvl)
						return tostring(newLvl)
					end)
				end,
			})
			if inst.Name == "PlayerRender" and inst.Parent then
				refreshRow(inst.Parent)
			end
		end,
		onPlayerChanged = refreshAllTabList,
		onPlayerRemoving = function(plr)
			savedDisguiseRef.value[plr] = nil
		end,
		refreshTabList = refreshAllTabList,
		cleanupDisguises = function()
			espMod.ToggleStreamerDisguise(localPlayer, false, playersSvc, savedDisguiseRef)
		end,
		syncInitialKits = refreshAllTabList,
		restoreTextLabels = function()
			for lbl, orig in pairs(originalTexts) do
				if lbl and lbl.Parent then
					pcall(function()
						lbl.Text = orig
					end)
				end
			end
			table.clear(originalTexts)
		end,
		restoreTabList = function()
			espMod.ShowPlayerKitImages(getTabList)
		end,
		restoreKitImages = function()
			for strip in pairs(stripMap) do
				if strip and strip.Parent then
					pcall(function()
						strip:Destroy()
					end)
				end
			end
			table.clear(stripMap)
		end,
		restorePreviousKits = function()
			table.clear(rowMap)
			table.clear(pendingMap)
		end,
	}

	return {
		module = hideMod,
		getLocalActiveKits = function()
			return espMod.GetLocalActiveKits(localPlayer, runtimeCtx.store)
		end,
		playerHasKit = espMod.PlayerHasKit,
	}
end

local function WireBedAlarm(runtimeCtx, espMod)
	local slinky = runtimeCtx.slinky
	local utilityCategory = pickCategory(slinky.categories, "Utility", "World")
	if not utilityCategory then
		return nil
	end

	local bedwars = runtimeCtx.bedwars
	local runLoops = runtimeCtx.RunLoops
	local entityLib = runtimeCtx.entitylib
	local localPlayer = runtimeCtx.lplr or Players.LocalPlayer
	local notifyFn = makeNotifyFn(runtimeCtx, slinky)

	local bedAlarmMod, rangeSlider, cooldownSlider, alarmToggle, highlightToggle
	local cooldownUntilRef = { value = 0 }
	local activeAlarmRef = { value = nil }
	local activeHighlights = {}
	local lastBedPosition = nil

	local function getOwnBed()
		local myTeam = localPlayer and localPlayer:GetAttribute("Team")
		if myTeam == nil then
			return nil, nil
		end
		for _, bedPart in ipairs(CollectionService:GetTagged("bed")) do
			if bedPart:IsA("BasePart") and bedPart:IsDescendantOf(Workspace) then
				if tostring(bedPart:GetAttribute("TeamId")) == tostring(myTeam)
					or bedPart:GetAttribute("Team" .. tostring(myTeam) .. "NoBreak") ~= nil then
					return bedPart, myTeam
				end
			end
		end
		return nil, myTeam
	end

	bedAlarmMod = utilityCategory:module("BedAlarm", {
		toggled = function(enabled)
			if runLoops and type(runLoops.UnbindFromHeartbeat) == "function" then
				pcall(runLoops.UnbindFromHeartbeat, runLoops, "BedAlarmPorted")
			end
			for _, entry in pairs(activeHighlights) do
				pcall(entry.Clean)
			end
			table.clear(activeHighlights)
			if not enabled then
				return
			end

			if runLoops and type(runLoops.BindToHeartbeat) == "function" then
				runLoops:BindToHeartbeat("BedAlarmPorted", function()
					if not (bedAlarmMod.enabled and entityLib and entityLib.List) then
						return
					end
					local bedPart, teamId = getOwnBed()
					if not bedPart then
						return
					end
					local controller = espMod.GetBedAlarmController(bedwars)
					local alarmState = espMod.GetBedAlarmState(controller, teamId, activeAlarmRef)
					local maxDist = rangeSlider.value
					for _, ent in pairs(entityLib.List) do
						if ent.Player and ent.Targetable and ent.RootPart then
							if (ent.RootPart.Position - bedPart.Position).Magnitude <= maxDist then
								if alarmState ~= "going" then
									espMod.TriggerBedAlarm(bedPart, controller, teamId, {
										alarmToggle = alarmToggle,
										cooldownUntilRef = cooldownUntilRef,
										durationSec = cooldownSlider.value,
										markBedPosition = function(pos)
											lastBedPosition = pos
										end,
										activeAlarmRef = activeAlarmRef,
										notify = notifyFn,
									})
								end
								espMod.HighlightBedIntruder(ent.Player, controller, {
									highlightToggle = highlightToggle,
									activeHighlights = activeHighlights,
									durationSec = cooldownSlider.value,
								})
							end
						end
					end
				end)
			end
		end,
		about = "Alerts you and highlights enemies approaching your team bed.",
	})

	rangeSlider = bedAlarmMod:slider("Range", { min = 10, max = 80, default = 32, suffix = "st" })
	cooldownSlider = bedAlarmMod:slider("Cooldown", { min = 2, max = 15, default = 5, suffix = "s" })
	alarmToggle = bedAlarmMod:toggle("Alarm Alert", { default = true })
	highlightToggle = bedAlarmMod:toggle("Highlight Intruder", { default = true })

	return {
		module = bedAlarmMod,
		getLastBedPosition = function()
			return lastBedPosition
		end,
	}
end

function VisualsEspPortedWiring.Init(runtimeCtx, modulesOverride)
	if type(runtimeCtx) ~= "table" then
		error("[32_wire_visuals_esp_ported] runtimeCtx (shared.bedwars) is required", 2)
	end
	if type(runtimeCtx.slinky) ~= "table" or type(runtimeCtx.slinky.categories) ~= "table" then
		error("[32_wire_visuals_esp_ported] runtimeCtx.slinky.categories is required", 2)
	end

	local skinArmorMod = resolveModuleTable(modulesOverride, runtimeCtx, MODULE_SPECS.skinArmorChanger)
	if type(skinArmorMod) ~= "table"
		or type(skinArmorMod.InitSkinChanger) ~= "function"
		or type(skinArmorMod.InitArmorChanger) ~= "function" then
		error("[32_wire_visuals_esp_ported] 28_skin_armor_changer.lua module is required", 2)
	end

	local espMod = resolveModuleTable(modulesOverride, runtimeCtx, MODULE_SPECS.espHealthNametags)
	if type(espMod) ~= "table"
		or type(espMod.UpdateBlockHealthbar) ~= "function"
		or type(espMod.RunHighlightEsp) ~= "function"
		or type(espMod.StepItemEsp) ~= "function"
		or type(espMod.ToggleGeneratorEsp) ~= "function"
		or type(espMod.ApplyFpsBoostEnvironment) ~= "function"
		or type(espMod.ToggleHideNameAndKitHud) ~= "function"
		or type(espMod.TriggerBedAlarm) ~= "function" then
		error("[32_wire_visuals_esp_ported] 29_esp_health_nametags.lua module is required", 2)
	end

	local fpsBoosterMod = resolveModuleTable(modulesOverride, runtimeCtx, MODULE_SPECS.fpsBooster)
	local espBoxesMod = resolveModuleTable(modulesOverride, runtimeCtx, MODULE_SPECS.espBoxes)
	local itemListMod = resolveModuleTable(modulesOverride, runtimeCtx, MODULE_SPECS.itemList)

	return {
		skinArmor = WireSkinArmor(runtimeCtx, skinArmorMod),
		healthAndHighlight = WireHealthbarAndHighlightEsp(runtimeCtx, espMod),
		itemEspTags = WireItemEspTags(runtimeCtx, espMod, espBoxesMod, itemListMod),
		generatorEsp = WireGeneratorEsp(runtimeCtx, espMod),
		mapLighting = WireMapLighting(runtimeCtx, espMod, fpsBoosterMod),
		hideNameKitHud = WireHideNameAndKitHud(runtimeCtx, espMod),
		bedAlarm = WireBedAlarm(runtimeCtx, espMod),
	}
end

VisualsEspPortedWiring.WireSkinArmor = WireSkinArmor
VisualsEspPortedWiring.WireHealthbarAndHighlightEsp = WireHealthbarAndHighlightEsp
VisualsEspPortedWiring.WireItemEspTags = WireItemEspTags
VisualsEspPortedWiring.WireGeneratorEsp = WireGeneratorEsp
VisualsEspPortedWiring.WireMapLighting = WireMapLighting
VisualsEspPortedWiring.WireHideNameAndKitHud = WireHideNameAndKitHud
VisualsEspPortedWiring.WireBedAlarm = WireBedAlarm

if shared and shared.PistonwareAuthenticated and type(shared.bedwars) == "table" and type(shared.slinky) == "table"
	and not shared.PistonwareVisualsEspPortedWired then
	if type(shared.PistonwareModules) == "table" then
		local ok, wired = pcall(VisualsEspPortedWiring.Init, shared.bedwars, shared.PistonwareModules)
		if ok then
			shared.PistonwareVisualsEspPortedWired = wired
		end
	end
end

return VisualsEspPortedWiring
