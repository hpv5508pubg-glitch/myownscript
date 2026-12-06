-- 1:1 từ dump_14 [10493] + [2079]: SkinChanger (đổi skin vũ khí/công cụ, viewmodel & Kaida Dragon Claw) và ArmorChanger (Armor Trim, Color, Effect & Tier).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local TIER_PREFIXES = { "wooden_", "wood_", "stone_", "iron_", "diamond_", "emerald_" }

local IGNORED_SKIN_ITEMS = {
	miner_pickaxe = true,
	spirit_dagger = true,
	spirit_dagger_left = true,
}

local SKIP_KIT_GROUP_LOOKUP = {
	axe = true,
	infernal_shield = true,
}

local SPECIAL_ITEM_KIT = {
	feather_bow = "triple_shot",
	flower_bow = "flower_bee",
	flower_crossbow = "flower_bee",
	flower_headhunter = "flower_bee",
	ice_sword = "ice_queen",
	life_bow = "nazar",
	life_crossbow = "nazar",
	life_headhunter = "nazar",
	light_sword = "lumen",
}

local DIRECT_KIT_ALIAS = {
	frost_crystal = "frost_hammer_kit",
	frosty_hammer = "frost_hammer_kit",
	noctium_blade = "void_knight",
}

local GROUP_LABEL_OVERRIDES = {
	tinker_weapon = "chainsaw",
}

local ARMOR_SLOT_NAMES = {
	[0] = "helmet",
	[1] = "chestplate",
	[2] = "boots",
}

local function stripTierAndSide(itemName)
	local baseName = itemName
	for _, prefix in ipairs(TIER_PREFIXES) do
		if baseName:sub(1, #prefix) == prefix then
			baseName = baseName:sub(#prefix + 1)
			break
		end
	end
	return (baseName:gsub("_left$", ""):gsub("_right$", ""):gsub("_%d+$", ""))
end

local function compareLengthThenAlpha(leftStr, rightStr)
	if #leftStr ~= #rightStr then
		return #leftStr < #rightStr
	end
	return leftStr < rightStr
end

local function toDisplayName(rawName)
	return (rawName:gsub("_", " "):gsub("%a+", function(word)
		return word:sub(1, 1):upper() .. word:sub(2)
	end))
end

local function toTitleCase(rawName)
	return (tostring(rawName):gsub("_", " "):gsub("%a+", function(word)
		return word:sub(1, 1):upper() .. word:sub(2):lower()
	end))
end

local function InitSkinChanger10493(ctx)
	local bedwars = ctx and ctx.bedwars
	local replicatedStorage = (ctx and ctx.replicatedStorage) or ReplicatedStorage
	local localPlayer = (ctx and ctx.lplr) or Players.LocalPlayer
	local store = ctx and ctx.store
	local slinky = ctx and ctx.slinky
	local slinkyEvents = ctx and ctx.slinkyEvents
	local exec = ctx and ctx.exec
	if not (bedwars and slinky and slinky.categories and slinky.categories.Render) then
		return nil
	end

	local skinChangerMod
	local groupDropdowns = {}
	local skinByGroupItem = {}
	local labelToTagByGroup = {}
	local groupKeys = {}
	local itemsByGroup = {}
	local kitItemToKit = nil
	local groupLabelCache = {}

	local function isSkinnableItem(itemType)
		if IGNORED_SKIN_ITEMS[itemType] then
			return false
		end
		local meta = bedwars.ItemMeta and bedwars.ItemMeta[itemType]
		if not meta then
			return true
		end
		return meta.armor == nil and meta.block == nil
	end

	local function buildKitItemLookup()
		kitItemToKit = {}
		local kitMetaTable = bedwars.BedwarsKitMeta or {}
		for kitId, kitEntry in pairs(kitMetaTable) do
			if type(kitId) == "string" and type(kitEntry) == "table" and type(kitEntry.kitItems) == "table" then
				for _, kitItem in pairs(kitEntry.kitItems) do
					local itemType = type(kitItem) == "table" and kitItem.itemType
					if type(itemType) == "string" and kitItemToKit[itemType] == nil then
						kitItemToKit[itemType] = kitId
					end
				end
			end
		end
	end

	local function findKitForGroup(groupKey)
		if not kitItemToKit then
			buildKitItemLookup()
		end
		for _, itemType in ipairs(itemsByGroup[groupKey] or {}) do
			local kitId = kitItemToKit[itemType]
			if kitId then
				return kitId
			end
		end
		return nil
	end

	local function resolveGroupDisplayName(groupKey)
		local kitMetaTable = bedwars.BedwarsKitMeta
		local aliasKitId = DIRECT_KIT_ALIAS[groupKey]
		local aliasEntry = aliasKitId and kitMetaTable and kitMetaTable[aliasKitId]
		local aliasName = aliasEntry and type(aliasEntry.name) == "string" and aliasEntry.name
		if aliasName then
			return aliasName:gsub("%s*%b()", "") .. " " .. toDisplayName(groupKey)
		end

		local bestKitId, bestKitName = nil, nil
		for kitId, kitEntry in pairs(kitMetaTable or {}) do
			if type(kitId) == "string" and type(kitEntry) == "table" and type(kitEntry.name) == "string" then
				if groupKey == kitId or groupKey:sub(1, #kitId + 1) == kitId .. "_" then
					if not bestKitId or #kitId > #bestKitId then
						bestKitId = kitId
						bestKitName = kitEntry.name
					end
				end
			end
		end

		if not bestKitId then
			local specialKitId = SPECIAL_ITEM_KIT[groupKey]
			local specialEntry = specialKitId and kitMetaTable and kitMetaTable[specialKitId]
			local specialName = specialEntry and type(specialEntry.name) == "string" and specialEntry.name
			if specialName then
				local suffix = groupKey:match("^[^_]+_(.+)$")
				return specialName:gsub("%s*%b()", "") .. (suffix and (" " .. toDisplayName(suffix)) or "")
			end
		end

		if not bestKitId and not SKIP_KIT_GROUP_LOOKUP[groupKey] then
			local foundKitId = findKitForGroup(groupKey)
			local foundEntry = foundKitId and kitMetaTable and kitMetaTable[foundKitId]
			local foundName = foundEntry and type(foundEntry.name) == "string" and foundEntry.name
			if foundName then
				local cleanKitName = foundName:gsub("%s*%b()", "")
				local cleanGroup = toDisplayName(groupKey)
				return cleanGroup == cleanKitName and cleanKitName or (cleanKitName .. " " .. cleanGroup)
			end
		end

		if not bestKitId then
			return toDisplayName(groupKey)
		end

		local cleanBestName = bestKitName:gsub("%s*%b()", "")
		local rawSuffix = groupKey == bestKitId and groupKey or groupKey:sub(#bestKitId + 2)
		local suffixLabel = toDisplayName(GROUP_LABEL_OVERRIDES[groupKey] or rawSuffix)
		if suffixLabel == cleanBestName then
			return cleanBestName
		end
		return cleanBestName .. " " .. suffixLabel
	end

	local function getGroupLabel(groupKey)
		local cached = groupLabelCache[groupKey]
		if cached == nil then
			cached = resolveGroupDisplayName(groupKey)
			groupLabelCache[groupKey] = cached
		end
		return cached
	end

	local function collectSkins()
		local skinTypes = bedwars.ItemSkinType
		local getSkinMeta = bedwars.getItemSkinMeta
		if not skinTypes or not getSkinMeta then
			return false
		end

		for _, skinId in pairs(skinTypes) do
			local ok, meta = pcall(getSkinMeta, skinId)
			local itemType = ok and meta and meta.itemType
			if itemType and meta.skinTag and isSkinnableItem(itemType) then
				local group = stripTierAndSide(itemType)
				local tag = tostring(meta.skinTag)
				skinByGroupItem[group] = skinByGroupItem[group] or {}
				skinByGroupItem[group][tag] = skinByGroupItem[group][tag] or {}
				skinByGroupItem[group][tag][itemType] = skinId

				itemsByGroup[group] = itemsByGroup[group] or {}
				if not table.find(itemsByGroup[group], itemType) then
					table.insert(itemsByGroup[group], itemType)
				end

				labelToTagByGroup[group] = labelToTagByGroup[group] or {}
				labelToTagByGroup[group][toDisplayName(tag)] = tag
			end
		end

		for group in pairs(skinByGroupItem) do
			table.insert(groupKeys, group)
			table.sort(itemsByGroup[group])
		end
		table.sort(groupKeys, function(leftGroup, rightGroup)
			return compareLengthThenAlpha(getGroupLabel(leftGroup), getGroupLabel(rightGroup))
		end)
		return #groupKeys > 0
	end

	local function getSelectedSkin(itemName)
		if not (skinChangerMod and skinChangerMod.enabled) then
			return nil
		end
		local group = stripTierAndSide(itemName)
		local dropdown = groupDropdowns[group]
		if not dropdown then
			return nil
		end
		local tagMap = labelToTagByGroup[group]
		local tag = tagMap and tagMap[dropdown.value]
		if not tag then
			return nil
		end
		local itemMap = skinByGroupItem[group] and skinByGroupItem[group][tag]
		return itemMap and itemMap[itemName]
	end

	local emptyAttrSentinel = {}
	local savedAttrByInstance = setmetatable({}, { __mode = "k" })

	local function setToolSkinAttribute(tool, skinId)
		if skinId then
			local prevAttr = tool:GetAttribute("ItemSkin")
			if savedAttrByInstance[tool] == nil then
				savedAttrByInstance[tool] = (prevAttr == nil or prevAttr == "") and emptyAttrSentinel or prevAttr
			end
			if prevAttr ~= skinId then
				tool:SetAttribute("ItemSkin", skinId)
			end
		elseif savedAttrByInstance[tool] ~= nil then
			local origAttr = savedAttrByInstance[tool]
			tool:SetAttribute("ItemSkin", origAttr ~= emptyAttrSentinel and origAttr or nil)
			savedAttrByInstance[tool] = nil
		end
	end

	local function safeSetToolSkinAttribute(tool, skinId)
		if typeof(tool) ~= "Instance" then
			return
		end
		pcall(setToolSkinAttribute, tool, skinId)
	end

	local function restoreAllToolAttributes()
		for tool, origAttr in pairs(savedAttrByInstance) do
			pcall(function()
				tool:SetAttribute("ItemSkin", origAttr ~= emptyAttrSentinel and origAttr or nil)
			end)
			savedAttrByInstance[tool] = nil
		end
	end

	local itemsFolder = replicatedStorage:FindFirstChild("Items")
	local savedHandleByContainer = {}
	local charWatchConns = {}
	local vmWatchConns = {}
	local appliedSkinByContainer = setmetatable({}, { __mode = "k" })

	local function findAttachment(root, attachmentName)
		for _, child in root:GetChildren() do
			if child:IsA("Attachment") and child.Name == attachmentName then
				return child
			end
			if not child:IsA("Accoutrement") and not child:IsA("Tool") then
				local nested = findAttachment(child, attachmentName)
				if nested then
					return nested
				end
			end
		end
		return nil
	end

	local function reweldHandle(ownerRoot, handle)
		if not ownerRoot then
			return
		end
		for _, desc in ownerRoot:GetDescendants() do
			if desc:IsA("Weld") and desc.Name == "AccessoryAttachment" then
				if desc.Part0 == handle or desc.Part1 == handle then
					desc:Destroy()
				end
			end
		end
		for _, child in handle:GetChildren() do
			if child:IsA("Attachment") then
				local targetAtt = findAttachment(ownerRoot, child.Name)
				if targetAtt then
					local weld = Instance.new("Weld")
					weld.Name = "AccessoryAttachment"
					weld.Part0 = targetAtt.Parent
					weld.Part1 = child.Parent
					weld.C0 = targetAtt.CFrame
					weld.C1 = child.CFrame
					weld.Parent = targetAtt.Parent
					break
				end
			end
		end
	end

	local function convertWeldConstraints(handle)
		for _, desc in handle:GetDescendants() do
			if desc:IsA("WeldConstraint") then
				local part0, part1 = desc.Part0, desc.Part1
				if part0 and part1 then
					local primaryPart, secondaryPart
					if part1 == handle then
						primaryPart, secondaryPart = part1, part0
					else
						primaryPart, secondaryPart = part0, part1
					end
					local weld = Instance.new("Weld")
					weld.Name = desc.Name
					weld.Part0 = primaryPart
					weld.Part1 = secondaryPart
					weld.C0 = primaryPart.CFrame:ToObjectSpace(secondaryPart.CFrame)
					weld.Parent = primaryPart
				end
				desc:Destroy()
			end
		end
	end

	local function swapHandle(container, templateHandle, ownerRoot, skinId, scale)
		if not (container and container.Parent and templateHandle) then
			return
		end
		if appliedSkinByContainer[container] == skinId and container:FindFirstChild("Handle") then
			return
		end

		if savedHandleByContainer[container] then
			local oldClone = container:FindFirstChild("Handle")
			if oldClone then
				oldClone:Destroy()
			end
		else
			local origHandle = container:FindFirstChild("Handle")
			if not origHandle then
				return
			end
			savedHandleByContainer[container] = { handle = origHandle, container = ownerRoot }
			origHandle.Parent = nil
		end

		local clonedHandle = templateHandle:Clone()
		clonedHandle.Name = "Handle"
		convertWeldConstraints(clonedHandle)

		if scale and scale ~= 1 then
			local tempModel = Instance.new("Model")
			clonedHandle.Parent = tempModel
			tempModel.PrimaryPart = clonedHandle
			pcall(tempModel.ScaleTo, tempModel, scale)
			clonedHandle.Parent = nil
			tempModel:Destroy()
		end

		for _, desc in clonedHandle:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.CanCollide = false
				if scale and bedwars.QueryUtil then
					pcall(bedwars.QueryUtil.setQueryIgnored, bedwars.QueryUtil, desc, true)
				end
			end
		end
		clonedHandle.CanCollide = false
		if scale and bedwars.QueryUtil then
			pcall(bedwars.QueryUtil.setQueryIgnored, bedwars.QueryUtil, clonedHandle, true)
		end

		clonedHandle.Parent = container
		reweldHandle(ownerRoot, clonedHandle)
		appliedSkinByContainer[container] = skinId
	end

	local function restoreHandle(container)
		local saved = savedHandleByContainer[container]
		appliedSkinByContainer[container] = nil
		if not saved then
			return
		end
		savedHandleByContainer[container] = nil
		if not container.Parent then
			return
		end
		local activeHandle = container:FindFirstChild("Handle")
		if activeHandle then
			activeHandle:Destroy()
		end
		saved.handle.Parent = container
		reweldHandle(saved.container, saved.handle)
	end

	local function restoreAllHandles()
		local containers = {}
		for container in pairs(savedHandleByContainer) do
			table.insert(containers, container)
		end
		for _, container in ipairs(containers) do
			pcall(restoreHandle, container)
		end
	end

	local function applyCharacterContainerSkin(container)
		if not (container and container.Parent) then
			return
		end
		local skinId = getSelectedSkin(container.Name)
		if not skinId then
			restoreHandle(container)
			return
		end
		itemsFolder = itemsFolder or replicatedStorage:FindFirstChild("Items")
		local skinItem = itemsFolder and itemsFolder:FindFirstChild(skinId)
		local templateHandle = skinItem and skinItem:FindFirstChild("Handle")
		if not templateHandle then
			return
		end
		swapHandle(container, templateHandle, container.Parent, skinId)
	end

	local function isManagedContainer(inst)
		return (inst:IsA("Accessory") or inst:IsA("Tool")) and groupDropdowns[stripTierAndSide(inst.Name)] ~= nil
	end

	local function applyCharacterSkins()
		local char = localPlayer and localPlayer.Character
		if not char then
			return
		end
		for _, child in char:GetChildren() do
			if savedHandleByContainer[child] or isManagedContainer(child) then
				task.spawn(applyCharacterContainerSkin, child)
			end
		end
	end

	local function disconnectCharWatch()
		for key, conn in pairs(charWatchConns) do
			if typeof(conn) == "RBXScriptConnection" then
				conn:Disconnect()
			end
			charWatchConns[key] = nil
		end
	end

	local function watchCharacter(char)
		disconnectCharWatch()
		if not char then
			return
		end
		charWatchConns.added = char.ChildAdded:Connect(function(child)
			if isManagedContainer(child) then
				task.defer(applyCharacterContainerSkin, child)
			end
		end)
		charWatchConns.removed = char.ChildRemoved:Connect(function(child)
			savedHandleByContainer[child] = nil
			appliedSkinByContainer[child] = nil
		end)
	end

	local function applyViewmodelAccessorySkin(accessory)
		if not (accessory and accessory.Parent) then
			return
		end
		local skinId = getSelectedSkin(accessory.Name)
		if not skinId then
			return
		end
		if accessory:GetAttribute("ItemSkin") ~= skinId then
			itemsFolder = itemsFolder or replicatedStorage:FindFirstChild("Items")
		local skinItem = itemsFolder and itemsFolder:FindFirstChild(skinId)
			local templateHandle = skinItem and skinItem:FindFirstChild("Handle")
			if templateHandle then
				local meta = bedwars.ItemMeta and bedwars.ItemMeta[accessory.Name]
				local fp = meta and meta.firstPerson
				swapHandle(accessory, templateHandle, accessory.Parent, skinId, (fp and fp.scale) or 1)
			end
			return
		end
		local handle = accessory:FindFirstChild("Handle")
		if handle then
			convertWeldConstraints(handle)
		end
	end

	local function disconnectViewmodelWatch()
		for key, conn in pairs(vmWatchConns) do
			if typeof(conn) == "RBXScriptConnection" then
				conn:Disconnect()
			end
			vmWatchConns[key] = nil
		end
	end

	local function watchViewmodel()
		local cam = Workspace:FindFirstChild("Camera")
		local viewmodel = cam and cam:FindFirstChild("Viewmodel")
		if not viewmodel then
			return
		end
		if vmWatchConns.added and vmWatchConns.model == viewmodel then
			return
		end
		disconnectViewmodelWatch()
		vmWatchConns.model = viewmodel
		vmWatchConns.added = viewmodel.ChildAdded:Connect(function(child)
			if child:IsA("Accessory") then
				task.defer(applyViewmodelAccessorySkin, child)
			end
		end)
		vmWatchConns.removed = viewmodel.ChildRemoved:Connect(function(child)
			savedHandleByContainer[child] = nil
			appliedSkinByContainer[child] = nil
		end)
		for _, child in viewmodel:GetChildren() do
			if child:IsA("Accessory") then
				task.spawn(applyViewmodelAccessorySkin, child)
			end
		end
	end

	local vmStoreHook = nil

	local function patchStoreStateForSkin(state)
		local invSection = state and state.Inventory
		local observed = invSection and invSection.observedInventory
		local inv = observed and observed.inventory
		local hand = inv and inv.hand
		local skinId = hand and hand.itemType and getSelectedSkin(hand.itemType)
		if not skinId or hand.itemSkin == skinId then
			return state
		end

		local clonedHand = table.clone(hand)
		clonedHand.itemSkin = skinId
		local clonedInv = table.clone(inv)
		clonedInv.hand = clonedHand
		local clonedObserved = table.clone(observed)
		clonedObserved.inventory = clonedInv
		local clonedInvSection = table.clone(invSection)
		clonedInvSection.observedInventory = clonedObserved
		local clonedState = table.clone(state)
		clonedState.Inventory = clonedInvSection
		return clonedState
	end

	local function hookInventoryViewmodel()
		if vmStoreHook then
			return
		end
		local ctrl = bedwars.InventoryViewmodelController
		local origHandleStore = ctrl and ctrl.handleStore
		if type(origHandleStore) ~= "function" then
			return
		end
		vmStoreHook = { controller = ctrl, own = rawget(ctrl, "handleStore") }
		ctrl.handleStore = function(selfCtrl, state, ...)
			local ok, patched = pcall(patchStoreStateForSkin, state)
			return origHandleStore(selfCtrl, ok and patched or state, ...)
		end
	end

	local function unhookInventoryViewmodel()
		local hook = vmStoreHook
		vmStoreHook = nil
		if hook then
			hook.controller.handleStore = hook.own
		end
	end

	local function getHeldGroup()
		local inv = store and store.inventory and store.inventory.inventory
		local hand = inv and inv.hand
		return hand and hand.itemType and stripTierAndSide(hand.itemType) or nil
	end

	local function hasActiveSkinForHeld()
		local group = getHeldGroup()
		local dropdown = group and groupDropdowns[group]
		return dropdown ~= nil and dropdown.value ~= "None"
	end

	local function refreshViewmodel()
		pcall(function()
			bedwars.InventoryViewmodelController:handleStore(bedwars.Store:getState())
		end)
	end

	local kaidaClawDropdown
	local kaidaClaws = {}
	local kaidaClawNames = {}
	local savedKaidaOverride = nil

	local function getKaidaAssetsFolder()
		local assets = replicatedStorage:FindFirstChild("Assets")
		local misc = assets and assets:FindFirstChild("Misc")
		return misc and misc:FindFirstChild("Kaida")
	end

	local function collectKaidaClaws()
		local kaidaFolder = getKaidaAssetsFolder()
		local defaultClaw = kaidaFolder and kaidaFolder:FindFirstChild("Summoner_DragonClaw")
		if not defaultClaw then
			return false
		end
		kaidaClaws.Default = defaultClaw
		local kitSkinMeta = bedwars.BedwarsKitSkinMeta or {}
		for skinKey, skinEntry in pairs(kitSkinMeta) do
			if type(skinEntry) == "table" and type(skinEntry.kaida) == "table" then
				local clawAsset = skinEntry.kaida.dragon_claw
				local displayName = type(skinEntry.name) == "string" and skinEntry.name or skinKey
				if typeof(clawAsset) == "Instance" and kaidaClaws[displayName] == nil then
					kaidaClaws[displayName] = clawAsset
				end
			end
		end
		for name in pairs(kaidaClaws) do
			table.insert(kaidaClawNames, name)
		end
		table.sort(kaidaClawNames)
		return #kaidaClawNames > 1
	end

	local function getCurrentKitSkin()
		local char = localPlayer and localPlayer.Character
		local attrSkin = char and char:GetAttribute("KitSkin")
		if type(attrSkin) == "string" and attrSkin ~= "" then
			return attrSkin
		end
		local kitSkins = bedwars.BedwarsKitSkin
		return kitSkins and kitSkins.DEFAULT
	end

	local function restoreKaidaClaw()
		local prev = savedKaidaOverride
		savedKaidaOverride = nil
		if not prev then
			return
		end
		if prev.hadTable then
			prev.entry.kaida.dragon_claw = prev.was
		else
			prev.entry.kaida = nil
		end
	end

	local function applyKaidaClaw()
		local chosen = skinChangerMod and skinChangerMod.enabled and kaidaClawDropdown and kaidaClaws[kaidaClawDropdown.value]
		restoreKaidaClaw()
		if not chosen then
			return
		end
		local kitSkinMeta = bedwars.BedwarsKitSkinMeta
		local curKitSkin = getCurrentKitSkin()
		local entry = curKitSkin and kitSkinMeta and kitSkinMeta[curKitSkin]
		if type(entry) ~= "table" then
			return
		end
		local hadTable = type(entry.kaida) == "table"
		savedKaidaOverride = {
			entry = entry,
			hadTable = hadTable,
			was = hadTable and entry.kaida.dragon_claw or nil,
		}
		if not hadTable then
			entry.kaida = {}
		end
		entry.kaida.dragon_claw = chosen
	end

	local function refreshAll()
		local inv = store and store.inventory and store.inventory.inventory
		if not inv then
			return
		end
		for _, item in pairs(inv.items or {}) do
			if item.itemType then
				safeSetToolSkinAttribute(item.tool, getSelectedSkin(item.itemType))
			end
		end
		local hand = inv.hand
		if hand and hand.itemType then
			safeSetToolSkinAttribute(hand.tool, getSelectedSkin(hand.itemType))
		end
		if skinChangerMod and skinChangerMod.enabled then
			pcall(watchViewmodel)
		end
		pcall(applyCharacterSkins)
		pcall(applyKaidaClaw)
	end

	local hasSkins = collectSkins()
	skinChangerMod = slinky.categories.Render:module("SkinChanger", {
		toggled = function(enabled)
			if enabled then
				hookInventoryViewmodel()
				skinChangerMod:clean(unhookInventoryViewmodel)
				if slinkyEvents and slinkyEvents.InventoryChanged then
					skinChangerMod:clean(slinkyEvents.InventoryChanged.Event:Connect(refreshAll))
				end
				if localPlayer then
					skinChangerMod:clean(localPlayer.CharacterAdded:Connect(function(char)
						watchCharacter(char)
						refreshAll()
					end))
					watchCharacter(localPlayer.Character)
				end
				skinChangerMod:clean(disconnectCharWatch)
				skinChangerMod:clean(disconnectViewmodelWatch)
			else
				unhookInventoryViewmodel()
				disconnectCharWatch()
				disconnectViewmodelWatch()
				restoreAllToolAttributes()
				restoreAllHandles()
				restoreKaidaClaw()
			end
			refreshAll()
			if hasActiveSkinForHeld() then
				refreshViewmodel()
			end
		end,
		about = "Puts the item skins you pick on the items you hold.\nOne choice per item type, plus the Kaida claw. Sounds included.",
	})

	local hasKaida = collectKaidaClaws()
	local entries = {}
	if hasSkins then
		for _, group in ipairs(groupKeys) do
			table.insert(entries, { label = getGroupLabel(group), group = group })
		end
	end
	if hasKaida then
		table.insert(entries, { label = "Kaida Claw", claw = true })
	end
	table.sort(entries, function(leftEntry, rightEntry)
		return compareLengthThenAlpha(leftEntry.label, rightEntry.label)
	end)

	for _, entry in ipairs(entries) do
		if entry.claw then
			table.insert(kaidaClawNames, 1, "None")
			kaidaClawDropdown = skinChangerMod:dropdown(entry.label, {
				choices = kaidaClawNames,
				default = "None",
				visible = not (exec and exec.skip and exec.skip("SkinChanger/Kaida Claw")),
				changed = function()
					applyKaidaClaw()
				end,
			})
		else
			local choices = {}
			for label in pairs(labelToTagByGroup[entry.group]) do
				table.insert(choices, label)
			end
			table.sort(choices)
			table.insert(choices, 1, "None")
			groupDropdowns[entry.group] = skinChangerMod:dropdown(entry.label, {
				choices = choices,
				default = "None",
				changed = function()
					if skinChangerMod.enabled then
						refreshAll()
						if getHeldGroup() == entry.group then
							refreshViewmodel()
						end
					end
				end,
			})
		end
	end

	return {
		module = skinChangerMod,
		refresh = refreshAll,
		getSelectedSkin = getSelectedSkin,
		setToolSkinAttribute = safeSetToolSkinAttribute,
		restoreAll = function()
			unhookInventoryViewmodel()
			disconnectCharWatch()
			disconnectViewmodelWatch()
			restoreAllToolAttributes()
			restoreAllHandles()
			restoreKaidaClaw()
		end,
	}
end

local function InitArmorChanger2079(ctx)
	local exec = ctx and ctx.exec
	if exec and exec.skip and exec.skip("ArmorChanger") then
		return nil
	end

	local replicatedStorage = (ctx and ctx.replicatedStorage) or ReplicatedStorage
	local requireFn = (ctx and ctx.requireFn) or require
	local store = ctx and ctx.store
	local bedwars = ctx and ctx.bedwars
	local localPlayer = (ctx and ctx.lplr) or Players.LocalPlayer
	local slinky = ctx and ctx.slinky
	if not (bedwars and slinky and slinky.categories and slinky.categories.Render) then
		return nil
	end

	local trimOk, trimData = pcall(function()
		local trimFolder = replicatedStorage.TS["armor-trim"]
		local trimTypeMod = requireFn(trimFolder["armor-trim-type"])
		local trimMetaMod = requireFn(trimFolder["armor-trim-meta"])
		local trimRankMod = requireFn(trimFolder["armor-trim-rank"])
		return {
			Type = trimTypeMod.ArmorTrimType,
			PackMeta = trimMetaMod.ArmorTrimPackTypeMeta,
			Meta = trimMetaMod.ArmorTrimMeta,
			RankMeta = trimRankMod.ArmorTrimEffectRankMeta,
			Color = requireFn(trimFolder["armor-trim-colors"]).ArmorTrimColor,
			ColorMeta = requireFn(trimFolder["armor-trim-color-meta"]).ArmorTrimColorMeta,
			EffectType = requireFn(trimFolder["armor-trim-effect-type"]).ArmorTrimEffectType,
			EffectMeta = requireFn(trimFolder["armor-trim-effect-meta"]).ArmorTrimEffectMeta,
			Util = requireFn(trimFolder["armor-trim-util"]).ArmorTrimUtil,
			Accessory = requireFn(replicatedStorage.TS.util["accessory-util"]).AccessoryUtil,
		}
	end)

	if not (trimOk and trimData and trimData.Type and trimData.Util and trimData.Util.createArmorTrims) then
		return nil
	end

	local armorChangerMod, trimDropdown, colorDropdown, effectDropdown, tierSlider, emptySlotsToggle, effectsOnlyToggle, packDropdown
	local spawnedInstances = {}

	local trimNames, colorNames, effectNames, packNames = {}, {}, {}, { "All" }
	local trimByName, colorByName, effectByName, packByTrimName = {}, {}, {}, {}

	for _, trimType in pairs(trimData.Type) do
		local meta = trimData.Meta and trimData.Meta[trimType]
		local label = (meta and meta.name) or toTitleCase(trimType)
		if trimByName[label] == nil then
			trimByName[label] = trimType
			packByTrimName[label] = meta and meta.packType
			table.insert(trimNames, label)
		end
	end
	table.sort(trimNames)

	for colorKey, colorType in pairs(trimData.Color) do
		local label = toTitleCase(colorKey)
		if colorByName[label] == nil then
			colorByName[label] = colorType
			table.insert(colorNames, label)
		end
	end
	table.sort(colorNames)

	for _, effectType in pairs(trimData.EffectType) do
		local meta = trimData.EffectMeta and trimData.EffectMeta[effectType]
		local label = (meta and meta.name) or toTitleCase(effectType)
		if effectByName[label] == nil then
			effectByName[label] = effectType
			table.insert(effectNames, label)
		end
	end
	table.sort(effectNames)

	for _, packEntry in pairs(trimData.PackMeta or {}) do
		if packEntry.displayName and not table.find(packNames, packEntry.displayName) then
			table.insert(packNames, packEntry.displayName)
		end
	end

	local function getFilteredTrims()
		local chosenPack = (packDropdown and packDropdown.value) or "All"
		if chosenPack == "All" then
			return trimNames
		end
		local filtered = {}
		for _, label in ipairs(trimNames) do
			local packType = packByTrimName[label]
			local packMeta = packType ~= nil and trimData.PackMeta and trimData.PackMeta[packType]
			if packMeta and packMeta.displayName == chosenPack then
				table.insert(filtered, label)
			end
		end
		return #filtered > 0 and filtered or trimNames
	end

	local function getEquippedArmorSlots()
		local equipped = {}
		local armorItems = (store and store.inventory and store.inventory.inventory and store.inventory.inventory.armor) or {}
		for _, item in pairs(armorItems) do
			local meta = typeof(item) == "table" and bedwars.ItemMeta and bedwars.ItemMeta[item.itemType]
			local slotName = meta and meta.armor and ARMOR_SLOT_NAMES[meta.armor.slot]
			if slotName then
				equipped[slotName] = true
			end
		end
		return equipped
	end

	local function clearTrimInstances()
		for _, inst in ipairs(spawnedInstances) do
			if inst.Parent then
				inst:Destroy()
			end
		end
		table.clear(spawnedInstances)
	end

	local function applyArmorTrim()
		clearTrimInstances()
		local char = localPlayer and localPlayer.Character
		if not (armorChangerMod and armorChangerMod.enabled and char) then
			return
		end

		local trimType = trimByName[trimDropdown.value]
		local trimColor = colorByName[colorDropdown.value]
		local effectType = effectByName[effectDropdown.value]
		if not (trimType and trimColor and effectType) then
			return
		end

		local existingDescendants = {}
		for _, desc in char:GetDescendants() do
			existingDescendants[desc] = true
		end

		local tierRank = tierSlider.value - 1
		local trimController = bedwars.ArmorTrimController
		if trimController then
			pcall(function()
				trimController:attachArmorTrimEffects(char, trimType, trimColor, tierRank, effectType)
			end)
		end

		if not effectsOnlyToggle.enabled then
			local colorMeta = trimData.ColorMeta and trimData.ColorMeta[trimColor]
			local dyeColor = (colorMeta and colorMeta.color) or Color3.new(1, 1, 1)
			local equippedSlots = getEquippedArmorSlots()
			for _, accessory in pairs(trimData.Util.createArmorTrims(trimType, dyeColor, tierRank)) do
				local matchedSlot = nil
				for slotName in pairs(equippedSlots) do
					if table.find(accessory.Name:split("_"), slotName) then
						matchedSlot = slotName
						break
					end
				end
				if matchedSlot or emptySlotsToggle.enabled then
					pcall(function()
						trimData.Accessory:addAccessory(char, accessory)
					end)
				else
					accessory:Destroy()
				end
			end
			pcall(function()
				bedwars.WeldTable:weldCharacterAccessories(char)
			end)
		end

		for _, desc in char:GetDescendants() do
			if not existingDescendants[desc] then
				table.insert(spawnedInstances, desc)
			end
		end
	end

	local function reapplyIfEnabled()
		if armorChangerMod and armorChangerMod.enabled then
			applyArmorTrim()
		end
	end

	armorChangerMod = slinky.categories.Render:module("ArmorChanger", {
		toggled = function(enabled)
			if enabled and localPlayer then
				armorChangerMod:clean(localPlayer.CharacterAdded:Connect(function()
					task.wait(1)
					applyArmorTrim()
				end))
				armorChangerMod:clean(clearTrimInstances)
			end
			applyArmorTrim()
		end,
		about = "Changes the trim, color and effect of your armor.",
	})

	packDropdown = armorChangerMod:dropdown("Pack", {
		choices = packNames,
		default = "All",
		changed = function()
			if trimDropdown then
				trimDropdown:setChoices(getFilteredTrims())
			end
			reapplyIfEnabled()
		end,
		about = "Narrows the trim list to one of the locker packs.",
	})
	trimDropdown = armorChangerMod:dropdown("Trim", {
		choices = trimNames,
		changed = reapplyIfEnabled,
		about = "Which trim pattern goes on the armor.",
	})
	colorDropdown = armorChangerMod:dropdown("Color", {
		choices = colorNames,
		changed = reapplyIfEnabled,
		about = "What colour the trim is dyed.",
	})
	effectDropdown = armorChangerMod:dropdown("Effect", {
		choices = effectNames,
		changed = reapplyIfEnabled,
		about = "The particles riding along with the trim.",
	})
	tierSlider = armorChangerMod:slider("Tier", {
		min = 1,
		max = 7,
		default = 7,
		changed = reapplyIfEnabled,
		suffix = function(val)
			local rank = trimData.RankMeta and trimData.RankMeta[val - 1]
			return (rank and rank.tier and toTitleCase(rank.tier)) or ""
		end,
		about = "How far the effect is levelled up. The top tiers are the showy ones.",
	})
	emptySlotsToggle = armorChangerMod:toggle("Empty slots", {
		changed = reapplyIfEnabled,
		about = "Wears the trim pieces for armor you do not actually have on.",
	})
	effectsOnlyToggle = armorChangerMod:toggle("Effects only", {
		changed = reapplyIfEnabled,
		about = "Keeps the particles and leaves the trim pattern off your armor.",
	})

	return {
		module = armorChangerMod,
		apply = applyArmorTrim,
		clear = clearTrimInstances,
	}
end

return {
	InitSkinChanger = InitSkinChanger10493,
	InitArmorChanger = InitArmorChanger2079,
}
