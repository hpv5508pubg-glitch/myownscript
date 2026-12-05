-- 1:1 từ dump_14: Healthbar [15395]/[7433], Highlight/Bed/LuckyBlock/Ore/Tesla/Beehive ESP [13717]/[2331]/[9662]/[9537]/[15572]/[4227], ItemESP [1175]/[11459]/[4879]/[5019]/[4112]/[4152]/[5731], GeneratorESP [11755]/[13193]/[9248]/[14280]/[12935]/[7970]/[6861]/[5795]/[1446]/[3116], Map Lighting/Fog/Atmosphere [12246]/[3655], HideName/KitHUD [5501]/[9728]/[4404]/[987]/[11096]/[15083]/[12893]/[10102]/[2584]/[13284]/[10227]/[12503]/[13819]/[4682]/[5108]/[3460], BedAlarm [2897]/[11534]/[10667]/[461], Kit Icons [3493]/[8991]/[7360]/[7629]/[7004]/[3855].

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local CollectionService = game:GetService("CollectionService")

-- ============================================================================
-- 1. Block Healthbar ([15395] + [7433])
-- ============================================================================

local function CleanupHealthbar7433(healthbarState)
	if not healthbarState then
		return
	end
	local cleanups = healthbarState.cleanups or {}
	healthbarState.cleanups = {}
	for _, cleanupFn in ipairs(cleanups) do
		pcall(cleanupFn)
	end
end

local function UpdateBlockHealthbar15395(selfBreaker, blockRef, blockHealth, maxHealth, blockDmg, blockInst, ctx)
	local state = ctx.healthbarState
	local bedwars = ctx.bedwars
	local uiRoot = ctx.uiRoot
	local tweenSvc = ctx.tweenService or TweenService
	local cleanupFn = ctx.cleanup or function()
		CleanupHealthbar7433(state)
	end
	local errHandler = ctx.onError or function(err)
		warn(err)
	end

	xpcall(function()
		local effectiveMax = (maxHealth and maxHealth > 0 and maxHealth)
			or blockInst:GetAttribute("MaxHealth")
			or blockInst:GetAttribute("Health")
			or blockHealth
			or 1
		if blockInst:GetAttribute("NoHealthbar") then
			return
		end

		local needCreate = (not state.part or not state.blockRef) or state.blockRef.blockPosition ~= blockRef.blockPosition
		if needCreate then
			cleanupFn()
			state.blockRef = blockRef
			state.progress = bedwars.Roact.createRef()

			local createEl = bedwars.Roact.createElement
			local initialRatio = math.clamp(blockHealth / effectiveMax, 0, 1)
			local isAlive = true

			local anchorPart = Instance.new("Part")
			anchorPart.Size = Vector3.one
			anchorPart.CFrame = CFrame.new(bedwars.BlockController:getWorldPosition(blockRef.blockPosition))
			anchorPart.Transparency = 1
			anchorPart.Anchored = true
			anchorPart.CanCollide = false
			anchorPart.Parent = Workspace
			state.part = anchorPart
			bedwars.QueryUtil:setQueryIgnored(anchorPart, true)

			local meta = bedwars.ItemMeta and bedwars.ItemMeta[blockInst.Name]
			local customName = ctx.resolveBlockName and ctx.resolveBlockName(blockInst)
			local displayTitle = customName or (meta and meta.displayName) or blockInst.Name

			state.title = bedwars.Roact.createRef()
			state.percent = bedwars.Roact.createRef()

			local accent = Color3.fromRGB(240, 122, 31)
			local barColor = state.colour and state.colour(initialRatio) or Color3.fromHSV(initialRatio * 0.33, 0.85, 0.95)
			local billboardTree = bedwars.Roact.mount(
				createEl("BillboardGui", {
					Size = UDim2.fromOffset(172, 48),
					StudsOffset = Vector3.new(0, 2.5, 0),
					Adornee = anchorPart,
					MaxDistance = 40,
					AlwaysOnTop = true,
					Enabled = not (ctx.isGuiHidden and ctx.isGuiHidden()),
				}, {
					createEl("Frame", {
						Size = UDim2.fromOffset(170, 46),
						Position = UDim2.fromOffset(1, 1),
						BackgroundColor3 = Color3.fromRGB(10, 10, 10):Lerp(accent, 0.1),
						BackgroundTransparency = 0.3,
						BorderSizePixel = 0,
					}, {
						createEl("UICorner", { CornerRadius = UDim.new(0, 8) }),
						createEl("UIStroke", {
							ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
							Color = accent,
							Thickness = 1,
							Transparency = 0.55,
						}),
						createEl("TextLabel", {
							[bedwars.Roact.Ref] = state.title,
							Size = UDim2.new(1, -72, 0, 16),
							Position = UDim2.fromOffset(12, 8),
							BackgroundTransparency = 1,
							Text = displayTitle,
							TextSize = 13,
							TextXAlignment = Enum.TextXAlignment.Left,
							TextTruncate = Enum.TextTruncate.AtEnd,
							TextColor3 = Color3.fromRGB(230, 230, 230),
							FontFace = uiRoot.libraries.fonts.face("SemiBold"),
						}),
						createEl("TextLabel", {
							[bedwars.Roact.Ref] = state.percent,
							AnchorPoint = Vector2.new(1, 0),
							Size = UDim2.fromOffset(44, 16),
							Position = UDim2.new(1, -12, 0, 8),
							BackgroundTransparency = 1,
							Text = math.floor(initialRatio * 100 + 0.5) .. "%",
							TextSize = 12,
							TextXAlignment = Enum.TextXAlignment.Right,
							TextColor3 = Color3.fromRGB(163, 161, 157),
							FontFace = uiRoot.libraries.fonts.face("Medium"),
						}),
						createEl("Frame", {
							Size = UDim2.new(1, -24, 0, 6),
							Position = UDim2.fromOffset(12, 30),
							BackgroundColor3 = Color3.fromRGB(64, 64, 64),
							BackgroundTransparency = 0.2,
							BorderSizePixel = 0,
						}, {
							createEl("UICorner", { CornerRadius = UDim.new(1, 0) }),
							createEl("Frame", {
								[bedwars.Roact.Ref] = state.progress,
								Size = UDim2.fromScale(initialRatio, 1),
								BackgroundColor3 = barColor,
								BorderSizePixel = 0,
							}, {
								createEl("UICorner", { CornerRadius = UDim.new(1, 0) }),
							}),
						}),
					}),
				}),
				anchorPart
			)

			local titleLbl = state.title:getValue()
			local pctLbl = state.percent:getValue()
			if titleLbl then
				uiRoot.libraries.fonts.track(titleLbl, "SemiBold")
			end
			if pctLbl then
				uiRoot.libraries.fonts.track(pctLbl, "Medium")
			end

			table.insert(state.cleanups, function()
				isAlive = false
				state.blockRef = nil
				bedwars.Roact.unmount(billboardTree)
				if state.part then
					state.part:Destroy()
				end
				state.part = nil
			end)

			bedwars.RuntimeLib.Promise.delay(5):andThen(function()
				if isAlive then
					cleanupFn()
				end
			end)
		end

		local nextRatio = math.clamp((blockHealth - blockDmg) / effectiveMax, 0, 1)
		local progressBar = state.progress and state.progress:getValue()
		if progressBar then
			local targetColor = state.colour and state.colour(nextRatio) or Color3.fromHSV(nextRatio * 0.33, 0.85, 0.95)
			tweenSvc:Create(progressBar, TweenInfo.new(0.3), {
				Size = UDim2.fromScale(nextRatio, 1),
				BackgroundColor3 = targetColor,
			}):Play()
		end

		local pctLbl = state.percent and state.percent:getValue()
		if pctLbl then
			pctLbl.Text = math.floor(nextRatio * 100 + 0.5) .. "%"
		end

		local titleLbl = state.title and state.title:getValue()
		local resolvedName = titleLbl and ctx.resolveBlockName and ctx.resolveBlockName(blockInst)
		if resolvedName and titleLbl.Text ~= resolvedName then
			titleLbl.Text = resolvedName
		end

		if nextRatio <= 0 then
			cleanupFn()
		end
	end, errHandler)
end

-- ============================================================================
-- 2. Highlight & Bed/LuckyBlock/Ore/Tesla/Beehive ESP ([13717], [2331], [9662], [9537], [15572], [4227])
-- ============================================================================

local function ResolveHighlightColor9537(colorToggle, customColor, uiPallet)
	local src = (colorToggle and colorToggle.enabled and customColor) or (uiPallet and uiPallet.accent) or uiPallet
	if type(src) ~= "table" or src.hue == nil or src.sat == nil or src.value == nil then
		return Color3.fromHSV(0.0556, 0.926, 0.953)
	end
	return Color3.fromHSV(src.hue, src.sat, src.value)
end

local function RecolorTargetHighlight9662(highlightState)
	local hl = highlightState and highlightState.Highlight
	if not hl then
		return
	end
	local col = highlightState.color()
	if hl.FillColor ~= col then
		hl.FillColor = col
		hl.OutlineColor = col
	end
end

local function ShowTargetHighlight2331(target, highlightState, getBlockTarget)
	local hl = highlightState and highlightState.Highlight
	if not hl then
		return
	end
	local resolved = target and getBlockTarget(target)
	local adornee = resolved and highlightState.resolve(resolved) or nil
	if hl.Adornee ~= adornee then
		hl.Adornee = adornee
	end
	highlightState.recolor()
end

local function ResolveIronOreModel15572(model, collectionService, oreDescriptors)
	local cs = collectionService or CollectionService
	if model.Name ~= "iron_ore_mesh_block" and not cs:HasTag(model, "iron_ore_mesh_block") then
		return nil
	end
	local seenAttr = false
	for _, desc in ipairs(oreDescriptors) do
		local val = tonumber(model:GetAttribute(desc.Attribute))
		if val then
			if val > 0 then
				return desc.Name
			end
			seenAttr = true
		end
	end
	if seenAttr then
		return nil
	end
	local bestIdx
	for _, child in model:GetDescendants() do
		if child.Name == "Nugget" and child:IsA("BasePart") then
			local col = child.Color
			for idx, desc in ipairs(oreDescriptors) do
				local refCol = desc.Color
				if (not bestIdx or idx < bestIdx)
					and math.abs(col.R - refCol.R) < 0.02
					and math.abs(col.G - refCol.G) < 0.02
					and math.abs(col.B - refCol.B) < 0.02 then
					bestIdx = idx
				end
			end
		end
	end
	return bestIdx and oreDescriptors[bestIdx].Name or nil
end

local function FindIronOreAncestor4227(inst, collectionService, isValidOre)
	local cs = collectionService or CollectionService
	local cursor = inst
	while cursor and cursor ~= Workspace do
		if cs:HasTag(cursor, "iron_ore_mesh_block") then
			if isValidOre(cursor) then
				return cursor
			end
			return nil, true
		end
		cursor = cursor.Parent
	end
	return nil
end

local function RunHighlightEsp13717(enabled, ctx)
	local mod = ctx.module
	if enabled ~= mod.enabled then
		return
	end
	ctx.runGenRef.value += 1
	local myGen = ctx.runGenRef.value
	local highlightState = ctx.highlightState
	local slinky = ctx.slinky

	if enabled then
		if highlightState.Highlight then
			pcall(function()
				highlightState.Highlight:Destroy()
			end)
			highlightState.Highlight = nil
		end

		local hl = Instance.new("Highlight")
		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		hl.FillTransparency = 0.65
		hl.OutlineTransparency = 0
		hl.FillColor = highlightState.color()
		hl.OutlineColor = hl.FillColor
		hl.Parent = ctx.highlightParent
		highlightState.Highlight = hl
		mod:clean(hl)
		if ctx.cleanupHook then
			mod:clean(ctx.cleanupHook)
		end

		if slinky.threadFix then
			setthreadidentity(8)
		end
		local scaledGui = slinky.gui:FindFirstChild("ScaledGui")
		local clickGui = scaledGui and scaledGui:FindFirstChild("ClickGui")
		if clickGui then
			local function syncGuiVisibility()
				if slinky.threadFix then
					setthreadidentity(8)
				end
				local visible = not clickGui.Visible
				hl.Enabled = visible
				local hbPart = ctx.healthbarState and ctx.healthbarState.part
				local bb = hbPart and hbPart:FindFirstChildWhichIsA("BillboardGui")
				if bb then
					bb.Enabled = visible
				end
			end
			syncGuiVisibility()
			local queued = false
			mod:clean(clickGui:GetPropertyChangedSignal("Visible"):Connect(function()
				if queued then
					return
				end
				queued = true
				task.defer(function()
					queued = false
					if mod.enabled and myGen == ctx.runGenRef.value then
						syncGuiVisibility()
					end
				end)
			end))
		end

		local beds = ctx.watchTag("bed", mod)
		local luckyBlocks = ctx.watchTag("LuckyBlock", mod)
		local ironOreBlocks = ctx.watchTag("iron_ore_mesh_block", mod, function(list, inst)
			if inst:IsA("BasePart") then
				table.insert(list, inst)
			end
		end)
		local teslaTraps = ctx.watchTag("tesla-trap", mod)
		local beehives = ctx.watchTag("beehive", mod)
		local oreBlocks, priorityBlocks = {}, {}
		ctx.priorityBlocksRef.value = priorityBlocks

		ctx.watchTag("block", mod, function(_, inst)
			local blockName = inst.Name
			if ctx.isOreBlockName(blockName) then
				table.insert(oreBlocks, inst)
			end
			if ctx.priorityListSetting and table.find(ctx.priorityListSetting.active, blockName) then
				table.insert(priorityBlocks, inst)
			end
		end, function(_, inst)
			local oreIdx = table.find(oreBlocks, inst)
			if oreIdx then
				table.remove(oreBlocks, oreIdx)
			end
			local prioIdx = table.find(priorityBlocks, inst)
			if prioIdx then
				table.remove(priorityBlocks, prioIdx)
			end
		end)

		mod:clean(function()
			table.clear(oreBlocks)
			table.clear(priorityBlocks)
		end)

		while true do
			task.wait(1 / ctx.rateSlider.value)
			if not mod.enabled or myGen ~= ctx.runGenRef.value then
				break
			end
			if ctx.entityLib.isAlive then
				local rootPos = ctx.entityLib.character.RootPart.Position
				local override = ctx.overrideTargetRef and ctx.overrideTargetRef.value
				if override then
					local bedInst = override.Bed
					if bedInst and bedInst.Parent and ctx.tryTarget(nil, rootPos, bedInst, true) then
						continue
					end
					highlightState.show(nil)
					continue
				end

				if ctx.refreshPriorityToggle and ctx.refreshPriorityToggle.enabled and ctx.refreshPriorityFn then
					ctx.refreshPriorityFn()
				end

				if (ctx.bedsToggle.enabled and ctx.tryTarget(beds, rootPos))
					or ctx.tryTarget(ctx.priorityBlocksRef.value, rootPos)
					or (ctx.teslaToggle.enabled and ctx.tryTarget(teslaTraps, rootPos))
					or (ctx.beehiveToggle.enabled and ctx.tryTarget(beehives, rootPos))
					or (ctx.oresToggle.enabled and ctx.tryTarget(oreBlocks, rootPos))
					or (ctx.luckyBlockToggle.enabled and ctx.tryTarget(luckyBlocks, rootPos))
					or (ctx.ironOreToggle.enabled and ctx.tryTarget(ironOreBlocks, rootPos)) then
					continue
				end
				highlightState.show(nil)
			end
			if not mod.enabled or myGen ~= ctx.runGenRef.value then
				break
			end
		end
	elseif highlightState.Highlight then
		highlightState.Highlight:Destroy()
		highlightState.Highlight = nil
	end
end

-- ============================================================================
-- 3. ItemESP Tag & Profile ([1175], [11459], [4879], [5019], [4112], [4152], [5731])
-- ============================================================================

local function CreateItemEspFolder4879(folderRef, uiRoot)
	local folder = Instance.new("Folder")
	folder.Name = "ItemESP"
	folder.Parent = uiRoot.gui
	folderRef.value = folder
	return folder
end

local function CreateItemTagLabel5019(bgTranspSlider, scaleSlider, uiRoot, folderRef)
	local label = Instance.new("TextLabel")
	label.AutomaticSize = Enum.AutomaticSize.XY
	label.Size = UDim2.new()
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.BackgroundColor3 = Color3.new()
	label.BackgroundTransparency = bgTranspSlider.value
	label.BorderSizePixel = 0
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextSize = 14 * scaleSlider.value
	uiRoot.libraries.fonts.track(label)
	label.RichText = true
	label.Visible = false

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingRight = UDim.new(0, 4)
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 3)
	pad.Parent = label

	label.Parent = folderRef.value
	return label
end

local function GetDropAmount4112(dropInst)
	local amount = tonumber(dropInst:GetAttribute("Amount"))
	return amount == nil and 1 or math.max(0, amount)
end

local function GetItemDropsFolder4152()
	return Workspace:FindFirstChild("ItemDrops")
end

local function WatchItemDropsAdded5731(child, connRef, onFound)
	if child.Name == "ItemDrops" then
		if connRef.value then
			connRef.value:Disconnect()
		end
		onFound(child)
	end
end

local function ApplyItemEspProfile11459(profile, oreDefaults, ctx)
	if type(profile) ~= "table"
		or profile.item_types ~= nil
		or profile.highlight_all_items ~= nil
		or (profile.allowed_items == nil and profile.resource_colors == nil) then
		return
	end

	local allowedItems, resourceColors = profile.allowed_items, profile.resource_colors
	local disablePerOre = resourceColors == false or (type(resourceColors) == "table" and resourceColors.__on == false)
	local usePerOre = not disablePerOre
	local perOreColors = {}

	for _, oreDef in ipairs(oreDefaults) do
		local rawColor = profile[ctx.colorlistHelper:optionKey(ctx.itemListSetting.name, oreDef.Key)]
		perOreColors[oreDef.Id] = ctx.readColor(rawColor) or oreDef.Color
	end

	local parsedMain = ctx.readColor(profile.color)
	if parsedMain and profile.color.rainbow ~= true then
		if math.round(parsedMain.R * 255) == 243
			and math.round(parsedMain.G * 255) == 93
			and math.round(parsedMain.B * 255) == 18 then
			ctx.mainColorSetting:set(Color3.fromRGB(255, 255, 255))
		end
	end

	local itemList = type(allowedItems) == "table" and (allowedItems.items == nil and allowedItems or allowedItems.active)
	if type(itemList) == "table" and #itemList > 0 then
		local itemMeta = ctx.bedwars.ItemMeta or {}
		local nameToId = {}
		for _, metaEntry in ctx.itemListLib.items() do
			local lowerName = metaEntry.Name:lower()
			nameToId[lowerName] = nameToId[lowerName] or metaEntry.Id
		end

		local mainColor = parsedMain or Color3.fromHSV(ctx.mainColorSetting.hue, ctx.mainColorSetting.sat, ctx.mainColorSetting.value)
		ctx.itemListSetting:clear()
		for _, rawName in ipairs(itemList) do
			local trimmed = tostring(rawName):lower():match("^%s*(.-)%s*$")
			local underscored = trimmed:gsub(" ", "_")
			local resolvedId = (itemMeta[trimmed] and trimmed) or (itemMeta[underscored] and underscored) or nameToId[trimmed]
			if resolvedId then
				ctx.itemListSetting:add(resolvedId, usePerOre and perOreColors[resolvedId] or mainColor)
			end
		end
		if ctx.resourceColorsToggle.enabled then
			ctx.resourceColorsToggle:flip()
		end
		return
	end

	ctx.itemListSetting:clear()
	if not disablePerOre then
		for _, oreDef in ipairs(oreDefaults) do
			ctx.itemListSetting:add(oreDef.Id, perOreColors[oreDef.Id])
		end
	end
	if not ctx.resourceColorsToggle.enabled then
		ctx.resourceColorsToggle:flip()
	end
end

local function StepItemEsp1175(ctx)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end

	local selfPos = ctx.entityLib.isAlive and ctx.entityLib.character.RootPart.Position
	local origin = selfPos or cam.CFrame.Position
	local maxRange = ctx.rangeSlider.value
	local useCustomList = ctx.useCustomListRef.value
	local fallbackToMain = useCustomList and ctx.fallbackColorToggle.enabled
	local showAmount = ctx.showAmountToggle.enabled
	local guiOpen = ctx.isGuiOpen()
	local camRight, camUp = cam.CFrame.RightVector, cam.CFrame.UpVector
	local hsvCache = ctx.hsvCache
	table.clear(hsvCache)

	for dropInst, entry in pairs(ctx.trackedDrops) do
		if not dropInst.Parent or not entry.Part.Parent then
			ctx.removeDrop(dropInst)
			continue
		end

		local dropPos = entry.Part.Position
		local hsvSrc, boxColor, boxTransparency = nil, nil, nil

		if entry.Coin then
			hsvSrc = ctx.coinColorRef.value
		elseif useCustomList then
			boxColor = ctx.itemListSetting:colorOf(entry.Id)
			if boxColor then
				boxTransparency = 0.55
			elseif fallbackToMain then
				hsvSrc = ctx.defaultColorRef.value
			end
		else
			hsvSrc = (ctx.resourceColorToggle.enabled and ctx.resourceColorMap[entry.Id]) or ctx.defaultColorRef.value
		end

		if hsvSrc then
			local cached = hsvCache[hsvSrc]
			if not cached then
				cached = { Color3.fromHSV(hsvSrc.hue, hsvSrc.sat, hsvSrc.value), 1 - hsvSrc.opacity }
				hsvCache[hsvSrc] = cached
			end
			boxColor, boxTransparency = cached[1], cached[2]
		end

		local dist = (origin - dropPos).Magnitude
		local boxShown = boxColor ~= nil and dropPos.Y > -200 and not entry.Banked and dist <= maxRange
		if entry.BoxShown ~= boxShown then
			entry.BoxShown = boxShown
			entry.Box.Visible = boxShown
		end
		if not boxShown then
			if entry.TagShown then
				entry.TagShown = false
				entry.Tag.Visible = false
			end
			continue
		end

		if entry.Color ~= boxColor then
			entry.Color = boxColor
			entry.Box.Color3 = boxColor
		end
		if entry.Fill ~= boxTransparency then
			entry.Fill = boxTransparency
			entry.Box.Transparency = boxTransparency
		end

		local amount = showAmount and entry.Count or 1
		local studs = (ctx.distanceToggle.enabled and (selfPos and math.floor(dist) or 0)) or false
		local showName = ctx.nameToggle.enabled
		if entry.Amount ~= amount or entry.Studs ~= studs or entry.Named ~= showName then
			entry.Amount = amount
			entry.Studs = studs
			entry.Named = showName
			local baseText = showName and (entry.Name .. (amount >= 2 and (" x" .. amount) or ""))
				or (amount >= 2 and tostring(amount) or "")
			local fullText = studs
				and ('<font color="rgb(85, 255, 85)">[</font>' .. studs .. '<font color="rgb(85, 255, 85)">]</font>' .. (baseText ~= "" and (" " .. baseText) or ""))
				or baseText
			entry.Text = fullText
			entry.Tag.Text = fullText
		end

		if entry.Text == "" or guiOpen then
			if entry.TagShown then
				entry.TagShown = false
				entry.Tag.Visible = false
			end
			continue
		end

		local screenPos, onScreen = cam:WorldToViewportPoint(dropPos + camRight * (entry.Side * 0.55) - camUp * (entry.Side * 0.3))
		if entry.TagShown ~= onScreen then
			entry.TagShown = onScreen
			entry.Tag.Visible = onScreen
		end
		if onScreen then
			local px, py = screenPos.X, screenPos.Y
			if entry.X ~= px or entry.Y ~= py then
				entry.X = px
				entry.Y = py
				entry.Tag.Position = UDim2.fromOffset(px, py)
			end
		end
	end
end

-- ============================================================================
-- 4. GeneratorESP ([11755], [13193], [9248], [14280], [12935], [7970], [6861], [5795], [1446], [3116])
-- ============================================================================

local function CreateGeneratorEspFolder3116(folderRef, uiRoot)
	local folder = Instance.new("Folder")
	folder.Name = "GeneratorESP"
	folder.Parent = uiRoot.gui
	folderRef.value = folder
	return folder
end

local function CreateGeneratorLabel7970(scaleSlider, uiRoot, folderRef)
	local label = Instance.new("TextLabel")
	label.AutomaticSize = Enum.AutomaticSize.XY
	label.Size = UDim2.new()
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeColor3 = Color3.new()
	label.TextStrokeTransparency = 0.25
	label.TextSize = 18 * scaleSlider.value
	uiRoot.libraries.fonts.track(label, "Bold")
	label.RichText = true
	label.Visible = false
	label.Parent = folderRef.value
	return label
end

local function FindGeneratorTimerLabel5795(genInst)
	local roactTree = genInst:FindFirstChild("RoactTree")
	local timerLbl = roactTree and (roactTree:FindFirstChild("Countdown", true) or roactTree:FindFirstChild("Timer", true))
	return (timerLbl and timerLbl:IsA("TextLabel")) and timerLbl or nil
end

local function GetGeneratorTimeLeft6861(genInst, entry, now, findTimerFn)
	local findFn = findTimerFn or FindGeneratorTimerLabel5795
	if not (entry.Timer and entry.Timer.Parent) and now >= entry.NextLookup then
		entry.Timer = findFn(genInst)
	end
	if entry.Timer and entry.Timer.Parent then
		local text = entry.Timer.Text
		return text:match("%[([%d%.]+)%]") or text:match("([%d%.]+)")
	end
	local cooldown = genInst:GetAttribute("Cooldown")
	if entry.LastDrop and type(cooldown) == "number" and cooldown > 0 then
		local remaining = math.ceil(cooldown - (now - entry.LastDrop))
		return remaining >= 0 and remaining or nil
	end
	return nil
end

local function OnGeneratorItemDrop1446(dropInst, resolvePartFn, trackedGenerators)
	local part = dropInst.Parent and resolvePartFn(dropInst)
	if not part then
		return
	end
	local dropPos = part.Position
	for _, entry in pairs(trackedGenerators) do
		local delta = dropPos - entry.Part.Position
		if Vector3.new(delta.X, 0, delta.Z).Magnitude <= 4 and math.abs(delta.Y) <= 8 then
			entry.LastDrop = os.clock()
		end
	end
end

local function ResolveGeneratorOre9248(genInst, oreNames, tagNearPosFn)
	for _, oreName in ipairs(oreNames) do
		if tagNearPosFn(oreName .. "_OreGenerator", genInst.Position or genInst) then
			return oreName
		end
	end
	for teamIdx = 1, 16 do
		if tagNearPosFn(teamIdx .. "_TeamOreGenerator", genInst.Position or genInst) then
			return "iron"
		end
	end
	local idAttr = tostring(genInst:GetAttribute("Id") or ""):lower()
	for _, oreName in ipairs(oreNames) do
		if idAttr:find(oreName, 1, true) then
			return oreName
		end
	end
	local trimmed = idAttr:gsub("[_%d]+$", "")
	return trimmed ~= "" and trimmed or nil
end

local function FindNearestOreGenerator11755(originPos, oreListSetting, getTaggedFn)
	local getTagged = getTaggedFn or function(tagName)
		return CollectionService:GetTagged(tagName)
	end
	local bestDist, bestPart = nil, nil
	for _, oreName in ipairs(oreListSetting.active) do
		for _, genInst in ipairs(getTagged(oreName .. "_OreGenerator")) do
			local part = genInst:IsA("BasePart") and genInst or genInst.PrimaryPart
			if part then
				local dist = (originPos - part.Position).Magnitude
				if not bestDist or dist < bestDist then
					bestDist, bestPart = dist, part
				end
			end
		end
	end
	return bestPart
end

local function AttachGeneratorLabel13193(genInst, entry, ctx)
	local ore = ctx.resolveGeneratorOre(genInst, entry.Part.Position)
	if not ore then
		return
	end
	entry.Ore = ore
	if not ctx.isOreEnabled(ore) then
		return
	end
	entry.Name = ore:sub(1, 1):upper() .. ore:sub(2) .. " Generator"
	entry.Tag = ctx.createGeneratorLabel()
	entry.Tag.TextColor3 = ctx.oreColors[ore] or Color3.new(1, 1, 1)
end

local function StepGeneratorEsp14280(ctx)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local now, guiOpen = os.clock(), ctx.isGuiOpen()
	for genInst, entry in pairs(ctx.trackedGenerators) do
		if not genInst.Parent then
			ctx.removeGenerator(genInst)
			continue
		end
		if not entry.Ore and now >= entry.NextLookup then
			ctx.attachGeneratorLabel(genInst, entry)
		end
		local tag = entry.Tag
		if tag then
			local screenPos, onScreen = cam:WorldToViewportPoint(entry.Part.Position + Vector3.new(0, 2, 0))
			local visible = onScreen and not guiOpen
			if entry.Shown ~= visible then
				entry.Shown = visible
				tag.Visible = visible
			end
			if visible then
				local level = genInst:GetAttribute("GeneratorLevel") or 0
				local timeLeft = ctx.getTimeLeft(genInst, entry, now)
				if entry.Text == nil or entry.Level ~= level or entry.Left ~= timeLeft then
					entry.Level = level
					entry.Left = timeLeft
					local labelText = entry.Name .. " | Tier " .. tostring(level)
					if timeLeft then
						labelText = labelText .. " | " .. timeLeft .. "s"
					end
					if entry.Text ~= labelText then
						entry.Text = labelText
						tag.Text = labelText
					end
				end
				local px, py = screenPos.X, screenPos.Y
				if entry.X ~= px or entry.Y ~= py then
					entry.X = px
					entry.Y = py
					tag.Position = UDim2.fromOffset(px, py)
				end
			end
		end
		if now >= entry.NextLookup then
			entry.NextLookup = now + 1
		end
	end
end

local function ToggleGeneratorEsp12935(enabled, ctx)
	local cs = ctx.collectionService or CollectionService
	local rs = ctx.runService
	if enabled then
		for _, genInst in cs:GetTagged("Generator") do
			ctx.onAdded(genInst)
		end
		ctx.module:clean(cs:GetInstanceAddedSignal("Generator"):Connect(ctx.onAdded))
		ctx.module:clean(cs:GetInstanceRemovedSignal("Generator"):Connect(ctx.onRemoved))
		ctx.module:clean(cs:GetInstanceAddedSignal("ItemDrop"):Connect(ctx.onItemDrop))
		ctx.module:clean(rs.RenderStepped:Connect(function()
			pcall(ctx.step)
		end))
	else
		for genInst in pairs(ctx.trackedGenerators) do
			ctx.onRemoved(genInst)
		end
	end
end

-- ============================================================================
-- 5. Map Lighting / Fog / Atmosphere ([12246] + [3655])
-- ============================================================================

local function RestoreVisualProperties3655(savedProps)
	for _, record in ipairs(savedProps) do
		local inst = record.instance
		if inst and inst.Parent then
			pcall(function()
				if record.property == "Transparency" or record.property == "TransparencyNS" then
					inst.Transparency = record.original
				elseif record.property == "CastShadow" then
					inst.CastShadow = record.original
				elseif record.property == "Visible" then
					inst.Visible = record.original
				elseif record.property == "Enabled" then
					inst.Enabled = record.original
				end
			end)
		end
	end
	table.clear(savedProps)
end

local function ApplyFpsBoostEnvironment12246(ctx)
	ctx.restoreAll()
	ctx.generationRef.value += 1
	local myGen = ctx.generationRef.value
	local lightingSvc = ctx.lightingService or Lighting
	local setProp = ctx.setProp

	ctx.mapRef.value = Workspace:FindFirstChild("Map")
	if ctx.clearReflectanceToggle and ctx.clearReflectanceToggle.enabled then
		setProp(lightingSvc, "EnvironmentSpecularScale", 0)
	end

	if ctx.lightingFogToggle and ctx.lightingFogToggle.enabled then
		setProp(lightingSvc, "GlobalShadows", false)
		setProp(lightingSvc, "Brightness", 1)
		setProp(lightingSvc, "FogEnd", 100000)
		setProp(lightingSvc, "EnvironmentDiffuseScale", 0)
		setProp(lightingSvc, "EnvironmentSpecularScale", 0)

		ctx.shadowsConnRef.value = lightingSvc:GetPropertyChangedSignal("GlobalShadows"):Connect(function()
			if ctx.generationRef.value == myGen and ctx.masterToggle.enabled and lightingSvc.GlobalShadows then
				pcall(ctx.rawSetProp, lightingSvc, "GlobalShadows", false)
			end
		end)

		for _, child in lightingSvc:GetChildren() do
			if child:IsA("PostEffect") then
				setProp(child, "Enabled", false)
			elseif child:IsA("Atmosphere") then
				setProp(child, "Density", 0)
				setProp(child, "Glare", 0)
				setProp(child, "Haze", 0)
			end
		end

		local terrain = Workspace:FindFirstChildOfClass("Terrain")
		if terrain then
			setProp(terrain, "WaterWaveSize", 0)
			setProp(terrain, "WaterWaveSpeed", 0)
			setProp(terrain, "WaterReflectance", 0)
			setProp(terrain, "Decoration", false)
			local clouds = terrain:FindFirstChildOfClass("Clouds")
			if clouds then
				setProp(clouds, "Cover", 0)
				setProp(clouds, "Density", 0)
			end
		end
	end

	if ctx.renderQualityToggle and ctx.renderQualityToggle.enabled then
		local ok, renderSettings = pcall(function()
			local rootSettings = type(settings) == "function" and settings() or settings
			return rootSettings and rootSettings.Rendering or nil
		end)
		if ok and typeof(renderSettings) == "Instance" then
			ctx.renderSettingsRef.value = renderSettings
			setProp(renderSettings, "QualityLevel", Enum.QualityLevel.Level01)
			setProp(renderSettings, "EditQualityLevel", Enum.QualityLevel.Level01)
			pcall(function()
				setProp(renderSettings, "MeshPartDetailLevel", Enum.MeshPartDetailLevel.Level04)
			end)
		elseif not ctx.warnedRenderCapRef.value then
			ctx.warnedRenderCapRef.value = true
			ctx.notify("FpsBoostPlus", "Your executor does not let scripts change the render quality.", 5, "warning")
		end
	end

	task.spawn(function()
		local stack = { Workspace }
		local sliceStart = os.clock()
		while #stack > 0 do
			if ctx.generationRef.value ~= myGen or not ctx.masterToggle.enabled then
				return
			end
			local node = table.remove(stack)
			for _, child in node:GetChildren() do
				ctx.processVisualInstance(child)
				if not child:IsA("FaceInstance") then
					table.insert(stack, child)
				end
			end
			if os.clock() - sliceStart >= 0.002 then
				task.wait()
				sliceStart = os.clock()
			end
		end
	end)

	local watchA = ctx.descendantWatchA and ctx.descendantWatchA.enabled
	local watchB = ctx.descendantWatchB and ctx.descendantWatchB.enabled
	if watchA or watchB then
		ctx.descendantConnRef.value = Workspace.DescendantAdded:Connect(function(inst)
			if ctx.generationRef.value == myGen and ctx.masterToggle.enabled then
				ctx.processVisualInstance(inst)
			end
		end)
	end
end

-- ============================================================================
-- 6. HideName, TabList & KitHUD ([5501], [9728], [4404], [987], [11096], [15083], [12893], [10102], [2584], [13284], [10227], [12503], [13819], [4682], [5108], [3460])
-- ============================================================================

local function BumpHideNameVersion5501(genv)
	local nextVer = (tonumber(genv.PistonwareHideNameVersion) or 0) + 1
	genv.PistonwareHideNameVersion = nextVer
	pcall(function()
		shared.PistonwareHideNameVersion = nextVer
	end)
end

local function SetHideNameGlobals9728(hideNameFn, hideThumbFn, genv, bumpVersionFn)
	genv.PistonwareHideName = hideNameFn
	genv.PistonwareHideThumb = hideThumbFn
	pcall(function()
		shared.PistonwareHideName = hideNameFn
		shared.PistonwareHideThumb = hideThumbFn
	end)
	bumpVersionFn()
end

local function IsUiNameTagAllowed987(inst, uiRoot, ignoreCache)
	local nameTagsFolder = inst:FindFirstAncestor("NameTags")
	local folderParent = nameTagsFolder and nameTagsFolder.Parent
	if folderParent and nameTagsFolder:IsA("Folder") then
		if folderParent == uiRoot.gui or folderParent.Name == "ScaledGui" then
			return true
		end
	end
	if ignoreCache[inst] == false then
		return false
	end
	local scaledGui = inst:FindFirstAncestor("ScaledGui")
	if not scaledGui then
		ignoreCache[inst] = false
		return false
	end
	if inst:FindFirstAncestor("Target InfoOverlay")
		or inst:FindFirstAncestor("TargetInfoContainer") then
		ignoreCache[inst] = false
		return false
	end
	local customChildren = inst:FindFirstAncestor("CustomChildren")
	if customChildren and customChildren:FindFirstChild("HealthBKG", true) then
		ignoreCache[inst] = false
		return false
	end
	local notifications = inst:FindFirstAncestor("Notifications")
	if notifications and notifications:IsA("Folder") and notifications.Parent == scaledGui then
		ignoreCache[inst] = false
		return false
	end
	return true
end

local function IsTextWidget15083(inst)
	return inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox")
end

local function RewriteTextLabel11096(root, extra, originalTexts, transformFn)
	local function applyToNode(node)
		if not node:IsA("TextLabel") then
			return
		end
		if originalTexts[node] == nil then
			originalTexts[node] = node.Text
		end
		local updated = transformFn(originalTexts[node], extra)
		if node.Text ~= updated then
			node.Text = updated
		end
	end
	applyToNode(root)
	for _, desc in root:GetDescendants() do
		applyToNode(desc)
	end
end

local function MatchesPlayerIdentity10102(plr, needle, bedwars)
	if plr.Name == needle or plr.DisplayName == needle or plr:GetAttribute("DisguiseDisplayName") == needle then
		return true
	end
	local streamerName
	pcall(function()
		streamerName = bedwars.StreamerModeController:getDisplayName(plr)
	end)
	return streamerName == needle
end

local function ResolvePlayerFromRender12893(imageStr, nameStr, playersService, decodeUserIdFn, matchesIdentityFn)
	local players = playersService or Players
	local rawId = imageStr and imageStr:match("id=(%d+)")
	if rawId then
		local decoded = decodeUserIdFn(tonumber(rawId))
		return players:GetPlayerByUserId(decoded)
	end
	if nameStr and nameStr ~= "" then
		for _, plr in players:GetPlayers() do
			if matchesIdentityFn(plr, nameStr) then
				return plr
			end
		end
	end
	return nil
end

local function ApplyPlayerNameLabel2584(row, applyFn)
	local bar = row and row:FindFirstChild("TextBackgroundBar")
	local nameLbl = (bar and bar:FindFirstChild("PlayerName")) or (row and row:FindFirstChild("PlayerName", true))
	return applyFn(nameLbl)
end

local function GetTabListGui13284(localPlayer)
	local targetPlr = localPlayer or Players.LocalPlayer
	local playerGui = targetPlr and targetPlr:FindFirstChild("PlayerGui")
	return playerGui and playerGui:FindFirstChild("TabListScreenGui")
end

local function ShowPlayerKitImages10227(getTabListFn)
	local tabList = getTabListFn()
	if not tabList then
		return
	end
	for _, desc in tabList:GetDescendants() do
		if desc.Name == "PlayerKitImage" and (desc:IsA("ImageLabel") or desc:IsA("ImageButton")) and not desc.Visible then
			desc.Visible = true
		end
	end
end

local function HidePlayerKitImage12503(inst)
	if inst.Name == "PlayerKitImage" and (inst:IsA("ImageLabel") or inst:IsA("ImageButton")) and inst.Visible then
		inst.Visible = false
	end
end

local function RefreshTabListLevels13819(ctx)
	local hideImages = ctx.hideKitImageToggle and ctx.hideKitImageToggle.enabled
	local fakeLevel = (ctx.levelInput and ctx.levelInput.value) or ""
	if not hideImages and fakeLevel == "" then
		return
	end
	local tabList = ctx.getTabList()
	if not tabList then
		return
	end
	for _, desc in tabList:GetDescendants() do
		if hideImages then
			HidePlayerKitImage12503(desc)
		end
		if fakeLevel ~= "" and desc.Name == "PlayerLevel" then
			ctx.rewriteLevelLabel(desc, fakeLevel)
		end
	end
end

local function ApplyKitHudElement4682(inst, ctx)
	if not ctx.module.enabled then
		return
	end
	if ctx.hideKitImageToggle and ctx.hideKitImageToggle.enabled then
		ctx.hideKitImage(inst)
	end
	if ctx.levelInput and ctx.levelInput.value ~= "" and inst.Name == "PlayerLevel" then
		ctx.rewriteLevelLabel(inst, ctx.levelInput.value)
	end
end

local function ToggleStreamerDisguise3460(plr, disguised, playersService, savedDisguiseRef)
	local players = playersService or Players
	if not (plr and plr:IsDescendantOf(players)) then
		return
	end
	local storeMap = savedDisguiseRef.value
	if disguised then
		local prev = storeMap[plr]
		if prev then
			plr:SetAttribute("DisguiseDisplayName", prev.DisplayName)
			plr:SetAttribute("DisguiseUsername", prev.Username)
		end
	else
		storeMap[plr] = {
			DisplayName = plr:GetAttribute("DisguiseDisplayName"),
			Username = plr:GetAttribute("DisguiseUsername"),
		}
		plr:SetAttribute("DisguiseDisplayName", plr.DisplayName)
		plr:SetAttribute("DisguiseUsername", plr.Name)
	end
	plr:SetAttribute("StreamerModeDisguise", disguised)
end

local function WatchPlayerRow5108(row, watchedRows, modRef, refreshRowFn)
	if watchedRows[row] then
		return
	end
	watchedRows[row] = true
	local function triggerRefresh()
		refreshRowFn(row)
	end
	local nameLbl = row:FindFirstChild("PlayerName", true)
	if nameLbl then
		modRef.value:clean(nameLbl:GetPropertyChangedSignal("Text"):Connect(triggerRefresh))
	end
	local renderImg = row:FindFirstChild("PlayerRender", true)
	if renderImg and (renderImg:IsA("ImageLabel") or renderImg:IsA("ImageButton")) then
		modRef.value:clean(renderImg:GetPropertyChangedSignal("Image"):Connect(triggerRefresh))
	end
	modRef.value:clean(row.ChildAdded:Connect(function(child)
		if child.Name == "KitImage" then
			triggerRefresh()
		end
	end))
	modRef.value:clean(row.ChildRemoved:Connect(function(child)
		if child.Name == "KitImage" then
			triggerRefresh()
		end
	end))
end

local function ToggleHideNameAndKitHud4404(enabled, ctx)
	local players = ctx.playersService or Players
	local localPlayer = ctx.localPlayer or Players.LocalPlayer
	local mod = ctx.module

	if enabled then
		ctx.resetKitState()
		ctx.setHideNameGlobals(ctx.hideNameFn, ctx.hideThumbFn)
		ctx.applyInitialDisguise()
		mod:clean(ctx.disconnectConns)

		local tabList = ctx.getTabList()
		local playerGui = localPlayer and localPlayer:FindFirstChild("PlayerGui")
		ctx.scanContainer(tabList)
		ctx.scanContainer(playerGui)
		ctx.scanContainer(Workspace)
		ctx.scanContainer(ctx.uiRoot.gui)

		if tabList then
			table.insert(ctx.conns, tabList.DescendantAdded:Connect(ctx.onDescendant))
		end
		if playerGui then
			table.insert(ctx.conns, playerGui.DescendantAdded:Connect(ctx.onDescendant))
			table.insert(ctx.conns, playerGui.DescendantAdded:Connect(function(desc)
				local descName = desc.Name
				if descName == "PlayerKitImage" or descName == "PlayerLevel" then
					ctx.tabListNodesRef.value[desc] = true
					ctx.refreshTabList()
				end
			end))
		end
		table.insert(ctx.conns, Workspace.DescendantAdded:Connect(ctx.onDescendant))
		if ctx.uiRoot.gui then
			table.insert(ctx.conns, ctx.uiRoot.gui.DescendantAdded:Connect(ctx.onDescendant))
		end
		table.insert(ctx.conns, players.PlayerAdded:Connect(function()
			ctx.resetKitState()
			ctx.onPlayerChanged()
		end))
		table.insert(ctx.conns, players.PlayerRemoving:Connect(function(plr)
			ctx.onPlayerRemoving(plr)
			ctx.resetKitState()
			ctx.onPlayerChanged()
			task.defer(ctx.onPlayerChanged)
			task.delay(0.25, function()
				if mod.enabled then
					ctx.onPlayerChanged()
				end
			end)
		end))
		mod:clean(ctx.cleanupDisguises)
		ctx.syncInitialKits()
	else
		ctx.setHideNameGlobals(nil, nil)
		ctx.disconnectConns()
		ctx.cleanupDisguises()
		ctx.restoreTextLabels()
		table.clear(ctx.watchedRows)
		ctx.restoreTabList()
		ctx.restoreKitImages()
		ctx.restorePreviousKits()
		table.clear(ctx.rowMap)
		table.clear(ctx.pendingMap)
		table.clear(ctx.levelCache)
	end
end

-- ============================================================================
-- 7. Kit Icons & PreviousKits ([3493], [8991], [7360], [7629], [7004], [3855])
-- ============================================================================

local function GetLocalActiveKits7629(localPlayer, store)
	local kits = {}
	local attr = localPlayer and localPlayer:GetAttribute("PlayingAsKits")
	local raw = type(attr) == "string" and attr or (store and store.equippedKit) or ""
	for _, kitName in ipairs(raw:split(",")) do
		if kitName ~= "" and kitName ~= "none" then
			table.insert(kits, kitName)
		end
	end
	return kits
end

local function PlayerHasKit7004(plr, kitId)
	local attr = plr and plr:GetAttribute("PlayingAsKits")
	if type(attr) ~= "string" or attr == "" then
		return false
	end
	for _, entry in ipairs(tostring(attr):split(",")) do
		if entry == kitId then
			return true
		end
	end
	return false
end

local function GetPlayerPrimaryKit3855(plr)
	local attr = plr and plr:GetAttribute("PlayingAsKits")
	if type(attr) == "string" and attr ~= "" then
		for _, entry in ipairs(tostring(attr):split(",")) do
			if entry ~= "" then
				return entry
			end
		end
	end
	return (plr and plr:GetAttribute("PlayingAsKit")) or "none"
end

local function BuildPreviousKitsStrip3493(row, kits, ctx)
	local strip = Instance.new("Frame")
	strip.Name = "PistonwarePreviousKits"
	strip.AnchorPoint = Vector2.new(0.5, 1)
	strip.Position = UDim2.new(0.5, 0, 0.8, -2)
	strip.BackgroundColor3 = ctx.stripBgColor
	strip.BackgroundTransparency = 0.25
	strip.BorderSizePixel = 0
	strip.ZIndex = 3
	strip.Visible = not ctx.isGuiHidden()

	local stripCorner = Instance.new("UICorner")
	stripCorner.CornerRadius = UDim.new(0, 4)
	stripCorner.Parent = strip

	local stripStroke = Instance.new("UIStroke")
	stripStroke.Color = ctx.stripStrokeColor
	stripStroke.Thickness = 1
	stripStroke.Parent = strip

	local stripPad = Instance.new("UIPadding")
	stripPad.PaddingTop = UDim.new(0, ctx.padPx)
	stripPad.PaddingBottom = UDim.new(0, ctx.padPx)
	stripPad.PaddingLeft = UDim.new(0, ctx.padPx)
	stripPad.PaddingRight = UDim.new(0, ctx.padPx)
	stripPad.Parent = strip

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Horizontal
	listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	listLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, ctx.gapPx)
	listLayout.Parent = strip

	for idx, kitId in pairs(kits) do
		local kitMeta = ctx.bedwars.BedwarsKitMeta[kitId] or ctx.bedwars.BedwarsKitMeta.none
		local tile = Instance.new("Frame")
		tile.Name = "Kit" .. idx
		tile.LayoutOrder = idx
		tile.BackgroundColor3 = ctx.tileBgColor
		tile.BackgroundTransparency = 0.1
		tile.BorderSizePixel = 0
		tile.ZIndex = 4
		tile.Parent = strip

		local tileCorner = Instance.new("UICorner")
		tileCorner.CornerRadius = UDim.new(0, 3)
		tileCorner.Parent = tile

		local tileStroke = Instance.new("UIStroke")
		tileStroke.Color = (idx == 1) and ctx.primaryStrokeColor or ctx.secondaryStrokeColor
		tileStroke.Thickness = 1
		tileStroke.Parent = tile

		local icon = Instance.new("ImageLabel")
		icon.Name = "Kit"
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Size = UDim2.fromScale(0.86, 0.86)
		icon.BackgroundTransparency = 1
		icon.Image = (kitMeta and kitMeta.renderImage) or ""
		icon.ImageTransparency = (kitId == "none") and 0.6 or 0
		icon.ScaleType = Enum.ScaleType.Fit
		icon.ZIndex = 5
		icon.Parent = tile

		local orderLbl = Instance.new("TextLabel")
		orderLbl.Name = "Order"
		orderLbl.Position = UDim2.fromOffset(1, 1)
		orderLbl.Size = UDim2.fromScale(0.42, 0.42)
		orderLbl.BackgroundColor3 = ctx.stripBgColor
		orderLbl.BackgroundTransparency = 0.15
		orderLbl.BorderSizePixel = 0
		orderLbl.Font = Enum.Font.Code
		orderLbl.Text = tostring(idx)
		orderLbl.TextColor3 = ctx.primaryStrokeColor
		orderLbl.TextScaled = true
		orderLbl.ZIndex = 6
		orderLbl.Parent = tile

		local orderCorner = Instance.new("UICorner")
		orderCorner.CornerRadius = UDim.new(0, 2)
		orderCorner.Parent = orderLbl
	end

	ctx.resizeStrip(row, strip, #kits)
	strip.Parent = row
	ctx.stripMap[strip] = true
	ctx.modRef.value:clean(strip)

	local sizeConn = row:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if strip.Parent then
			ctx.resizeStrip(row, strip, #kits)
		end
	end)
	ctx.modRef.value:clean(sizeConn)
	strip.Destroying:Connect(function()
		sizeConn:Disconnect()
	end)

	return strip
end

local function UpdatePreviousKitsBadge7360(row, targetPlayer, extraArg, ctx)
	local existing = row:FindFirstChild("PistonwarePreviousKits")
	local enabled = ctx.previousKitsToggle.value and ctx.previousKitsToggle.value.enabled
	if not (enabled and targetPlayer) or targetPlayer == ctx.localPlayer then
		if existing then
			existing:Destroy()
		end
		ctx.rowUserCache[row] = nil
		ctx.pendingTokens[row] = nil
		return
	end
	if ctx.rowUserCache[row] == targetPlayer.UserId then
		return
	end
	if existing then
		existing:Destroy()
	end
	ctx.rowUserCache[row] = targetPlayer.UserId
	local token = {}
	ctx.pendingTokens[row] = token

	task.spawn(function()
		local kits = ctx.fetchPreviousKits(targetPlayer, extraArg)
		if ctx.pendingTokens[row] ~= token then
			return
		end
		if not kits then
			ctx.rowUserCache[row] = nil
			ctx.pendingTokens[row] = nil
			return
		end
		if #kits == 0 or not (ctx.parentToggle.value and ctx.parentToggle.value.enabled) or not enabled or not row.Parent then
			return
		end
		if ctx.slinky.threadFix then
			setthreadidentity(8)
		end
		local stale = row:FindFirstChild("PistonwarePreviousKits")
		if stale then
			stale:Destroy()
		end
		ctx.buildPreviousKitsStrip(row, kits)
	end)
end

local function UpdateRowKitIcon8991(row, explicitPlayer, hideFlag, ctx)
	if not row then
		return
	end
	local playerRender = row:FindFirstChild("PlayerRender", true)
	local rowName = ctx.getRowNameText(row)
	local resolvedPlayer = explicitPlayer or ctx.resolvePlayer(ctx.getRenderImage(playerRender), rowName)
	if not explicitPlayer and resolvedPlayer and rowName ~= "" and not ctx.matchesPlayer(resolvedPlayer, rowName) then
		resolvedPlayer = ctx.resolvePlayer(nil, rowName)
	end

	local kitImg = row:FindFirstChild("PistonwareKitImage")
	local isSameTeam
	if hideFlag == nil then
		local myTeam = ctx.localPlayer:GetAttribute("Team")
		isSameTeam = resolvedPlayer ~= nil and myTeam ~= nil and resolvedPlayer:GetAttribute("Team") == myTeam
	else
		isSameTeam = hideFlag
	end

	ctx.watchPlayerRow(row, resolvedPlayer, not isSameTeam)
	if not resolvedPlayer or isSameTeam or row:FindFirstChild("KitImage") then
		if kitImg then
			ctx.cleanupKitIcon(kitImg)
			kitImg:Destroy()
		end
		return
	end

	local kitMeta = ctx.getPlayerKitMeta(resolvedPlayer)
	if not kitImg then
		kitImg = Instance.new("ImageLabel", row)
		kitImg.BackgroundTransparency = 1
		kitImg.AnchorPoint = Vector2.new(1, 0.5)
		kitImg.Position = UDim2.fromScale(1.05, 0.5)
		kitImg.Name = "PistonwareKitImage"
		kitImg.Size = UDim2.fromScale(1.5, 1.5)
		kitImg.ZIndex = 1
		kitImg.ImageTransparency = 0.4
		kitImg.SliceCenter = Rect.new(0, 0, 0, 0)
		kitImg.SliceScale = 1
		kitImg.ScaleType = Enum.ScaleType.Crop
		kitImg.Visible = not ctx.isGuiHidden()
		ctx.modRef.value:clean(kitImg)

		local aspect = Instance.new("UIAspectRatioConstraint", kitImg)
		aspect.Name = "1"
		aspect.AspectRatio = 1
		aspect.AspectType = Enum.AspectType.FitWithinMaxSize
		aspect.DominantAxis = Enum.DominantAxis.Width
	end

	local renderImage = kitMeta.renderImage
	if kitImg.Image ~= renderImage then
		kitImg.Image = renderImage
		kitImg.Position = UDim2.fromScale(1.05, 0.1)
		local tweenSvc = ctx.tweenService or TweenService
		tweenSvc:Create(kitImg, TweenInfo.new(0.2, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
			Position = UDim2.fromScale(1.05, 0.5),
		}):Play()
	end
	ctx.updatePreviousKits(kitImg, resolvedPlayer)
end

-- ============================================================================
-- 8. BedAlarm ([2897], [11534], [10667], [461])
-- ============================================================================

local function GetBedAlarmController461(bedwars)
	local ok, ctrl = pcall(function()
		return bedwars.BedAlarmController
	end)
	if ok and type(ctrl) == "table" and type(ctrl.triggerBedAlarmModel) == "function" then
		return ctrl
	end
	return nil
end

local function GetBedAlarmState2897(controller, teamId, activeAlarmRef)
	if not controller then
		return nil
	end
	local modelMap, triggerMaidMap = controller.bedAlarmModelMap, controller.bedAlarmTriggerMaidMap
	local maid = type(triggerMaidMap) == "table" and triggerMaidMap[teamId] or nil
	if maid ~= nil then
		if activeAlarmRef and activeAlarmRef.value and activeAlarmRef.value.Maid == maid then
			return nil
		end
		return "going"
	end
	if type(modelMap) == "table" and modelMap[teamId] ~= nil then
		return "armed"
	end
	return nil
end

local function TriggerBedAlarm11534(bedPart, controller, teamId, ctx)
	local now = os.clock()
	if not ctx.alarmToggle.enabled or now < ctx.cooldownUntilRef.value then
		return
	end
	local duration = ctx.durationSec or 5
	ctx.cooldownUntilRef.value = now + duration
	local payload = { teamId = teamId, bedPosition = bedPart.Position }
	ctx.markBedPosition(payload.bedPosition)

	if controller then
		local notified = pcall(controller.notifyTeamOfIntruder, controller, payload)
		if pcall(controller.triggerBedAlarmModel, controller, payload) and type(controller.bedAlarmTriggerMaidMap) == "table" then
			ctx.activeAlarmRef.value = {
				Controller = controller,
				TeamId = teamId,
				Maid = controller.bedAlarmTriggerMaidMap[teamId],
			}
		end
		if not notified then
			ctx.notify("BedAlarm", "An intruder is near your bed!", duration)
		end
	else
		ctx.notify("BedAlarm", "An intruder is near your bed!", duration)
	end
end

local function HighlightBedIntruder10667(targetPlayer, controller, ctx)
	if not (ctx.highlightToggle.enabled and targetPlayer.Character) then
		return
	end
	local activeHighlights = ctx.activeHighlights
	local existing = activeHighlights[targetPlayer]
	if existing and existing.Active() then
		return
	end

	local entry
	local highlightMap = controller and controller.highlightMap
	if controller and type(controller.addIntruderPlayerHighlight) == "function" and type(highlightMap) == "table" then
		if highlightMap[targetPlayer.UserId] ~= nil then
			return
		end
		if not pcall(controller.addIntruderPlayerHighlight, controller, targetPlayer) then
			return
		end
		local nativeMaid = highlightMap[targetPlayer.UserId]
		if nativeMaid == nil then
			return
		end
		local cleaned = false
		entry = {
			Active = function()
				return if cleaned then false else (highlightMap[targetPlayer.UserId] ~= nil)
			end,
			Clean = function()
				if cleaned then
					return
				end
				cleaned = true
				local currentMaid = highlightMap[targetPlayer.UserId]
				pcall(function()
					nativeMaid:DoCleaning()
				end)
				if currentMaid ~= nativeMaid then
					highlightMap[targetPlayer.UserId] = currentMaid
				end
			end,
		}
	else
		local hl = Instance.new("Highlight")
		hl.FillTransparency = 0.7
		hl.OutlineTransparency = 0
		hl.FillColor = Color3.fromRGB(204, 28, 28)
		hl.OutlineColor = Color3.fromRGB(194, 33, 33)
		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		hl.Parent = targetPlayer.Character

		local diedConn
		entry = {
			Active = function()
				return hl.Parent ~= nil
			end,
			Clean = function()
				if diedConn then
					diedConn:Disconnect()
				end
				pcall(function()
					hl:Destroy()
				end)
			end,
		}
		local hum = targetPlayer.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			diedConn = hum.Died:Once(function()
				entry.Clean()
			end)
		end
	end

	activeHighlights[targetPlayer] = entry
	task.delay(ctx.durationSec or 5, function()
		if activeHighlights[targetPlayer] == entry then
			activeHighlights[targetPlayer] = nil
		end
		entry.Clean()
	end)
end

return {
	-- Healthbar
	CleanupHealthbar = CleanupHealthbar7433,
	UpdateBlockHealthbar = UpdateBlockHealthbar15395,
	-- Highlight / Bed / LuckyBlock / Ore / Tesla / Beehive ESP
	ResolveHighlightColor = ResolveHighlightColor9537,
	RecolorTargetHighlight = RecolorTargetHighlight9662,
	ShowTargetHighlight = ShowTargetHighlight2331,
	ResolveIronOreModel = ResolveIronOreModel15572,
	FindIronOreAncestor = FindIronOreAncestor4227,
	RunHighlightEsp = RunHighlightEsp13717,
	-- ItemESP
	CreateItemEspFolder = CreateItemEspFolder4879,
	CreateItemTagLabel = CreateItemTagLabel5019,
	GetDropAmount = GetDropAmount4112,
	GetItemDropsFolder = GetItemDropsFolder4152,
	WatchItemDropsAdded = WatchItemDropsAdded5731,
	ApplyItemEspProfile = ApplyItemEspProfile11459,
	StepItemEsp = StepItemEsp1175,
	-- GeneratorESP
	CreateGeneratorEspFolder = CreateGeneratorEspFolder3116,
	CreateGeneratorLabel = CreateGeneratorLabel7970,
	FindGeneratorTimerLabel = FindGeneratorTimerLabel5795,
	GetGeneratorTimeLeft = GetGeneratorTimeLeft6861,
	OnGeneratorItemDrop = OnGeneratorItemDrop1446,
	ResolveGeneratorOre = ResolveGeneratorOre9248,
	FindNearestOreGenerator = FindNearestOreGenerator11755,
	AttachGeneratorLabel = AttachGeneratorLabel13193,
	StepGeneratorEsp = StepGeneratorEsp14280,
	ToggleGeneratorEsp = ToggleGeneratorEsp12935,
	-- Map Lighting / Fog / Atmosphere
	RestoreVisualProperties = RestoreVisualProperties3655,
	ApplyFpsBoostEnvironment = ApplyFpsBoostEnvironment12246,
	-- HideName / TabList / KitHUD
	BumpHideNameVersion = BumpHideNameVersion5501,
	SetHideNameGlobals = SetHideNameGlobals9728,
	IsUiNameTagAllowed = IsUiNameTagAllowed987,
	IsTextWidget = IsTextWidget15083,
	RewriteTextLabel = RewriteTextLabel11096,
	MatchesPlayerIdentity = MatchesPlayerIdentity10102,
	ResolvePlayerFromRender = ResolvePlayerFromRender12893,
	ApplyPlayerNameLabel = ApplyPlayerNameLabel2584,
	GetTabListGui = GetTabListGui13284,
	ShowPlayerKitImages = ShowPlayerKitImages10227,
	HidePlayerKitImage = HidePlayerKitImage12503,
	RefreshTabListLevels = RefreshTabListLevels13819,
	ApplyKitHudElement = ApplyKitHudElement4682,
	ToggleStreamerDisguise = ToggleStreamerDisguise3460,
	WatchPlayerRow = WatchPlayerRow5108,
	ToggleHideNameAndKitHud = ToggleHideNameAndKitHud4404,
	-- Kit Icons & PreviousKits
	GetLocalActiveKits = GetLocalActiveKits7629,
	PlayerHasKit = PlayerHasKit7004,
	GetPlayerPrimaryKit = GetPlayerPrimaryKit3855,
	BuildPreviousKitsStrip = BuildPreviousKitsStrip3493,
	UpdatePreviousKitsBadge = UpdatePreviousKitsBadge7360,
	UpdateRowKitIcon = UpdateRowKitIcon8991,
	-- BedAlarm
	GetBedAlarmController = GetBedAlarmController461,
	GetBedAlarmState = GetBedAlarmState2897,
	TriggerBedAlarm = TriggerBedAlarm11534,
	HighlightBedIntruder = HighlightBedIntruder10667,
}
