-- SarHub TargetInfo overlay module (dark-navy + electric-blue card with Armor, Kit, Shield & Follow Target).
-- Exposes: return { Init = function(ctx) ... end }

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local TargetInfoMod = {}

local NPC_AVATARS = {
	["Gather Bot"] = "rbxassetid://96983212157323",
	["Dimmy-X1"] = "rbxassetid://95795219989835",
	["Target Dummy"] = "rbxassetid://95634870785506",
	["Diamond Defender"] = "rbxassetid://75043926242046",
	["Emerald Defender"] = "rbxassetid://101240038604060",
	["Enlightened Defender"] = "rbxassetid://138026083286690",
	["Headhunt Skull"] = "rbxassetid://124040322194445",
	["Voidware Bot"] = "rbxassetid://109622127856677",
	["Bee"] = "rbxassetid://88746323274718",
}
local NPC_AVATAR_LIST = {
	"Gather Bot",
	"Dimmy-X1",
	"Target Dummy",
	"Diamond Defender",
	"Emerald Defender",
	"Enlightened Defender",
	"Headhunt Skull",
	"Voidware Bot",
	"Bee",
}

local FALLBACK_ARMOR_ICONS = {
	leather_helmet = "rbxassetid://129974147461663",
	leather_chestplate = "rbxassetid://138751265673270",
	leather_boots = "rbxassetid://80015141025247",
	iron_helmet = "rbxassetid://114032128714513",
	iron_chestplate = "rbxassetid://134111794629739",
	iron_boots = "rbxassetid://106266680447247",
	diamond_helmet = "rbxassetid://135699099448203",
	diamond_chestplate = "rbxassetid://121914389575985",
	diamond_boots = "rbxassetid://139656467450408",
	emerald_helmet = "rbxassetid://85842840607138",
	emerald_chestplate = "rbxassetid://119376292287483",
	emerald_boots = "rbxassetid://82496949681938",
	void_helmet = "rbxassetid://85323601353329",
	void_chestplate = "rbxassetid://135856544548622",
	void_boots = "rbxassetid://109279353739216",
	warrior_helmet = "rbxassetid://94441132405234",
	warrior_chestplate = "rbxassetid://113459313915296",
	warrior_boots = "rbxassetid://133410921677510",
	juggernaut_helmet = "rbxassetid://130050219975860",
	juggernaut_chestplate = "rbxassetid://136795466621219",
	juggernaut_boots = "rbxassetid://116144140974461",
	barbarian_helmet = "rbxassetid://132809891064276",
	double_rainbow_boots = "rbxassetid://106001840473383",
	jump_boots = "rbxassetid://81301685115333",
}

local function nowFor(expire, clockNow)
	if expire > 1e8 and type(tick) == "function" then
		return tick()
	end
	return clockNow or os.clock()
end

local function easeOutQuart(x)
	x = math.clamp(x, 0, 1)
	return 1 - (1 - x) ^ 4
end

local function fadeFromRest(rest, alpha)
	return 1 - (1 - rest) * alpha
end

local function healthColor(percent)
	if percent > 0.5 then
		return Color3.fromRGB(72, 220, 130)
	elseif percent >= 0.2 then
		return Color3.fromRGB(250, 200, 75)
	end
	return Color3.fromRGB(240, 82, 82)
end

local function normalizeAssetUri(raw)
	if type(raw) ~= "string" then
		return nil
	end
	local trimmed = raw:match("^%s*(.-)%s*$")
	if trimmed == "" then
		return nil
	end
	if trimmed:match("^rbxassetid://%d+$") or trimmed:match("^rbxthumb://") then
		return trimmed
	end
	if trimmed:match("^%d+$") then
		return "rbxassetid://" .. trimmed
	end
	return nil
end

local function matchNpcAssetByName(name)
	local lower = type(name) == "string" and name:lower() or ""
	if lower == "" then
		return nil
	end
	if lower:find("enlightened") then
		return NPC_AVATARS["Enlightened Defender"]
	elseif lower:find("emerald") and (lower:find("dummy") or lower:find("defender") or lower:find("guard")) then
		return NPC_AVATARS["Emerald Defender"]
	elseif lower:find("diamond") and (lower:find("dummy") or lower:find("defender") or lower:find("guard")) then
		return NPC_AVATARS["Diamond Defender"]
	elseif lower:find("dummy") or (lower:find("iron") and lower:find("defender")) then
		return NPC_AVATARS["Target Dummy"]
	elseif lower:find("dimmy") then
		return NPC_AVATARS["Dimmy-X1"]
	elseif lower:find("emmy") or lower:find("gather") then
		return NPC_AVATARS["Gather Bot"]
	elseif lower:find("bee") then
		return NPC_AVATARS["Bee"]
	elseif lower:find("void") or lower:find("bot") then
		return NPC_AVATARS["Voidware Bot"]
	elseif lower:find("titan") or lower:find("guardian") or lower:find("boss") or lower:find("dragon") or lower:find("golem") or lower:find("yeti") then
		return NPC_AVATARS["Headhunt Skull"]
	end
	return nil
end

local function getShieldBonus(character, humanoid)
	local bonus = 0
	for _, holderObj in ipairs({ character, humanoid }) do
		if holderObj and typeof(holderObj) == "Instance" and type(holderObj.GetAttributes) == "function" then
			local ok, attrs = pcall(function()
				return holderObj:GetAttributes()
			end)
			if ok and type(attrs) == "table" then
				for attrName, val in pairs(attrs) do
					if type(val) == "number" and val > 0 and type(attrName) == "string" and attrName:lower():find("shield") then
						bonus = bonus + val
					end
				end
			end
		end
	end
	return bonus
end

local function resolveTargetData(entity)
	if not entity then
		return nil
	end

	local player = nil
	local character = nil
	local humanoid = nil
	local root = nil
	local head = nil

	if typeof(entity) == "Instance" then
		if entity:IsA("Player") then
			player = entity
			character = entity.Character
		elseif entity:IsA("Model") then
			character = entity
			player = Players:GetPlayerFromCharacter(entity)
		end
	elseif type(entity) == "table" then
		player = entity.Player
		character = entity.Character or entity.Model
		humanoid = entity.Humanoid
		root = entity.RootPart or entity.PrimaryPart
		head = entity.Head
	end

	if character and typeof(character) == "Instance" then
		humanoid = humanoid or character:FindFirstChildOfClass("Humanoid")
		root = root or character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
		head = head or character:FindFirstChild("Head")
	end

	if not humanoid then
		return nil
	end

	local name = "Target"
	local displayName = "Target"
	local userId = nil
	if player then
		name = player.Name
		displayName = player.DisplayName or player.Name
		userId = player.UserId
	elseif character then
		name = character.Name
		displayName = character.Name
	end

	local baseHealth = tonumber(humanoid.Health) or 0
	local maxHealth = math.max(tonumber(humanoid.MaxHealth) or 100, 1)
	local shield = baseHealth > 0 and getShieldBonus(character, humanoid) or 0
	local hipHeight = (type(entity) == "table" and tonumber(entity.HipHeight)) or tonumber(humanoid.HipHeight) or 2

	return {
		player = player,
		character = character,
		humanoid = humanoid,
		root = root,
		head = head,
		hipHeight = hipHeight,
		name = name,
		displayName = displayName,
		userId = userId,
		baseHealth = baseHealth,
		shield = shield,
		health = baseHealth + shield,
		maxHealth = maxHealth,
	}
end

local function isSameTeamPlayer(player, viewer)
	if not (player and viewer) or player == viewer then
		return false
	end
	if player.Team and viewer.Team and player.Team == viewer.Team then
		return true
	end
	if player.TeamColor and viewer.TeamColor and player.TeamColor == viewer.TeamColor then
		local tName = player.Team and player.Team.Name or ""
		if tName ~= "" then
			return true
		end
	end
	return false
end

local function resolveItemImage(bedwars, itemType)
	if type(itemType) ~= "string" or itemType == "" or itemType == "empty" then
		return ""
	end
	if type(bedwars) == "table" then
		if type(bedwars.getIcon) == "function" then
			local ok, img = pcall(bedwars.getIcon, { itemType = itemType }, true)
			if ok and type(img) == "string" and img ~= "" then
				return img
			end
		end
		if type(bedwars.ItemMeta) == "table" and type(bedwars.ItemMeta[itemType]) == "table" then
			local img = bedwars.ItemMeta[itemType].image
			if type(img) == "string" and img ~= "" then
				return img
			end
		end
	end
	return FALLBACK_ARMOR_ICONS[itemType] or ""
end

local function extractArmorIcons(bedwars, data)
	local icons = { "", "", "" }
	if not data then
		return icons, false
	end
	local char = data.character
	if char and typeof(char) == "Instance" then
		for slot = 0, 2 do
			local link = char:FindFirstChild("ArmorInvItem_" .. slot)
			local val = link and link.Value
			local itemType = nil
			if typeof(val) == "Instance" then
				itemType = (type(val.GetAttribute) == "function" and val:GetAttribute("ItemType")) or val.Name
			elseif type(val) == "table" then
				itemType = val.itemType or val.Name
			elseif type(val) == "string" then
				itemType = val
			end
			if itemType then
				icons[slot + 1] = resolveItemImage(bedwars, itemType)
			end
		end
	end

	if data.player and icons[1] == "" and icons[2] == "" and icons[3] == "" and type(bedwars) == "table" and type(bedwars.getInventory) == "function" then
		local ok, inv = pcall(bedwars.getInventory, data.player)
		local armor = ok and type(inv) == "table" and inv.armor or nil
		if type(armor) == "table" then
			for slot = 1, 3 do
				local entry = armor[slot] or armor[slot + 3]
				local itemType = type(entry) == "table" and entry.itemType or (typeof(entry) == "Instance" and entry.Name) or nil
				if itemType then
					icons[slot] = resolveItemImage(bedwars, itemType)
				end
			end
		end
	end

	local hasAny = (icons[1] ~= "" or icons[2] ~= "" or icons[3] ~= "")
	return icons, hasAny
end

local function extractPlayerKits(bedwars, player)
	if not player or typeof(player) ~= "Instance" or type(player.GetAttribute) ~= "function" then
		return {}
	end
	local raw = player:GetAttribute("PlayingAsKits")
	if type(raw) ~= "string" or raw == "" then
		raw = player:GetAttribute("PlayingAsKit")
	end
	if type(raw) ~= "string" or raw == "" or raw == "none" then
		return {}
	end
	local kitMeta = type(bedwars) == "table" and bedwars.BedwarsKitMeta or nil
	local out = {}
	for part in string.gmatch(raw, "[^,]+") do
		local id = part:match("^%s*(.-)%s*$")
		if id ~= "" and id ~= "none" then
			local meta = type(kitMeta) == "table" and kitMeta[id] or nil
			local niceName = (meta and type(meta.name) == "string" and meta.name ~= "" and meta.name)
				or (id:gsub("_", " "):gsub("^%l", string.upper))
			table.insert(out, {
				id = id,
				name = niceName,
				image = (meta and type(meta.renderImage) == "string" and meta.renderImage) or "",
			})
			if #out >= 2 then
				break
			end
		end
	end
	return out
end

local function retireDuplicateBuiltinOverlay(slinky, ctx)
	local vape = (ctx and ctx.vape) or (slinky and slinky._vape) or (shared and shared.vape)
	if type(vape) ~= "table" then
		return
	end
	local cats = vape.Categories
	local existing = type(cats) == "table" and cats["Target Info"] or nil
	if type(existing) == "table" then
		pcall(function()
			if existing.Button and existing.Button.Enabled and type(existing.Button.Toggle) == "function" then
				existing.Button:Toggle()
			end
			if existing.Button and typeof(existing.Button.Object) == "Instance" then
				existing.Button.Object:Destroy()
			end
			if typeof(existing.Object) == "Instance" then
				existing.Object:Destroy()
			end
			if type(existing.Destroy) == "function" then
				existing:Destroy()
			end
		end)
		cats["Target Info"] = nil
	end
	if vape.Overlays and type(vape.Overlays.Options) == "table" then
		local opt = vape.Overlays.Options["Target Info"]
		if opt and typeof(opt.Object) == "Instance" then
			pcall(function() opt.Object:Destroy() end)
		end
		vape.Overlays.Options["Target Info"] = nil
	end
	local oldTi = vape.Libraries and vape.Libraries.targetinfo
	if type(oldTi) == "table" and typeof(oldTi.Object) == "Instance" then
		pcall(function() oldTi.Object.Visible = false end)
	end
end

function TargetInfoMod.Init(ctx)
	if type(ctx) ~= "table" or type(ctx.slinky) ~= "table" then
		return
	end

	local slinky = ctx.slinky
	local renderCat = slinky.categories and slinky.categories.Render
	if not renderCat then
		return
	end
	if slinky.modules and slinky.modules.TargetInfo and slinky.modules.TargetInfo._isSarHubUnified then
		return
	end

	retireDuplicateBuiltinOverlay(slinky, ctx)

	local CARD = {
		Window = Color3.fromRGB(13, 18, 30),
		Border = Color3.fromRGB(56, 139, 255),
		Name = Color3.fromRGB(238, 244, 255),
		Muted = Color3.fromRGB(145, 160, 185),
		Tile = Color3.fromRGB(20, 28, 46),
		BarTrack = Color3.fromRGB(24, 34, 56),
		Trail = Color3.fromRGB(255, 170, 40),
		Damage = Color3.fromRGB(235, 55, 55),
	}
	local WIDTH, HEIGHT_FULL, HEIGHT_COMPACT, AVATAR, PAD = 300, 84, 64, 46, 10
	local left = PAD + AVATAR + 10
	local slotSize = 20

	local renderConn = nil
	local targetinfo = type(ctx.targetinfo) == "table" and ctx.targetinfo or {}
	local overlay

	local function onToggleOverlay(on)
		if overlay and overlay._raw and not overlay._raw.Pinned then
			if type(overlay._raw.Pin) == "function" then
				pcall(overlay._raw.Pin, overlay._raw)
			else
				overlay._raw.Pinned = true
			end
		end
		if overlay and overlay._raw and type(overlay._raw.Update) == "function" then
			pcall(overlay._raw.Update, overlay._raw)
		end
		if on then
			if not renderConn then
				renderConn = RunService.RenderStepped:Connect(function(dt)
					targetinfo:Update(dt)
				end)
				if overlay and type(overlay.clean) == "function" then
					overlay:clean(renderConn)
				end
			end
			targetinfo:Update(0)
		else
			if renderConn then
				renderConn:Disconnect()
				renderConn = nil
			end
			targetinfo:Reset()
		end
	end

	overlay = slinky:overlay("Target Info", {
		about = "Shows who you are fighting, health, armor and kit.",
		categorySize = WIDTH,
		height = HEIGHT_FULL,
		registerModule = true,
		moduleKey = "TargetInfo",
		toggled = onToggleOverlay,
	})
	overlay._isSarHubUnified = true

	-- Fallback ONLY if UI runtime has no option builders on overlay (minimal headless harness)
	local uiHost = overlay
	if type(overlay.toggle) ~= "function" then
		uiHost = renderCat:module("TargetInfo", {
			about = "Target Info overlay card (dark-navy + electric-blue).",
			default = false,
			toggled = function(on)
				if overlay.switch then overlay.switch.enabled = on end
				onToggleOverlay(on)
			end,
		})
	end

	local parentFrame = overlay.frame or (slinky.gui)
	local holder = Instance.new("Frame")
	holder.Name = "TargetInfoCard"
	holder.BackgroundColor3 = CARD.Window
	holder.BackgroundTransparency = 0.15
	holder.BorderSizePixel = 0
	holder.Size = UDim2.fromOffset(WIDTH, HEIGHT_FULL)
	holder.Visible = false
	holder.Parent = parentFrame

	local holderScale = Instance.new("UIScale")
	holderScale.Scale = 1
	holderScale.Parent = holder

	local holderCorner = Instance.new("UICorner")
	holderCorner.CornerRadius = UDim.new(0, 14)
	holderCorner.Parent = holder

	local stroke = Instance.new("UIStroke")
	stroke.Color = CARD.Border
	stroke.Thickness = 1.2
	stroke.Transparency = 0.25
	stroke.Parent = holder

	local tint = Instance.new("Frame")
	tint.Name = "DamageTint"
	tint.BackgroundColor3 = CARD.Damage
	tint.BackgroundTransparency = 1
	tint.BorderSizePixel = 0
	tint.Size = UDim2.fromScale(1, 1)
	tint.ZIndex = 4
	tint.Parent = holder
	local tintCorner = Instance.new("UICorner")
	tintCorner.CornerRadius = UDim.new(0, 14)
	tintCorner.Parent = tint

	local headshot = Instance.new("ImageLabel")
	headshot.Name = "Avatar"
	headshot.BackgroundColor3 = CARD.Tile
	headshot.BorderSizePixel = 0
	headshot.Image = "rbxthumb://type=AvatarHeadShot&id=1&w=150&h=150"
	headshot.Position = UDim2.fromOffset(PAD, 9)
	headshot.Size = UDim2.fromOffset(AVATAR, AVATAR)
	headshot.Parent = holder
	local avatarCorner = Instance.new("UICorner")
	avatarCorner.CornerRadius = UDim.new(0, 8)
	avatarCorner.Parent = headshot
	local ring = Instance.new("UIStroke")
	ring.Color = healthColor(1)
	ring.Thickness = 2
	ring.Transparency = 0
	ring.Parent = headshot

	local title = Instance.new("TextLabel")
	title.Name = "Name"
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(left, 8)
	title.Size = UDim2.new(1, -(left + PAD + 52), 0, 18)
	title.Font = Enum.Font.GothamBold
	title.Text = "No target"
	title.TextSize = 14
	title.TextColor3 = CARD.Name
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Parent = holder

	local distanceLabel = Instance.new("TextLabel")
	distanceLabel.Name = "Distance"
	distanceLabel.BackgroundTransparency = 1
	distanceLabel.AnchorPoint = Vector2.new(1, 0)
	distanceLabel.Position = UDim2.new(1, -PAD, 0, 8)
	distanceLabel.Size = UDim2.fromOffset(48, 18)
	distanceLabel.Font = Enum.Font.GothamMedium
	distanceLabel.Text = ""
	distanceLabel.TextSize = 12
	distanceLabel.TextColor3 = CARD.Muted
	distanceLabel.TextXAlignment = Enum.TextXAlignment.Right
	distanceLabel.Parent = holder

	local healthText = Instance.new("TextLabel")
	healthText.Name = "Health"
	healthText.BackgroundTransparency = 1
	healthText.Position = UDim2.fromOffset(left, 27)
	healthText.Size = UDim2.new(1, -(left + PAD), 0, 15)
	healthText.Font = Enum.Font.GothamBold
	healthText.Text = "100 / 100"
	healthText.TextSize = 12
	healthText.TextColor3 = healthColor(1)
	healthText.TextXAlignment = Enum.TextXAlignment.Left
	healthText.Parent = holder

	local barFrame = Instance.new("Frame")
	barFrame.Name = "HealthBar"
	barFrame.BackgroundColor3 = CARD.BarTrack
	barFrame.BorderSizePixel = 0
	barFrame.ClipsDescendants = true
	barFrame.Position = UDim2.fromOffset(left, 45)
	barFrame.Size = UDim2.new(1, -(left + PAD), 0, 7)
	barFrame.Parent = holder
	local barCorner = Instance.new("UICorner")
	barCorner.CornerRadius = UDim.new(1, 0)
	barCorner.Parent = barFrame

	-- Voidware-style trailing orange/amber bar sitting behind main HP fill
	local trail = Instance.new("Frame")
	trail.Name = "DamageTrail"
	trail.BackgroundColor3 = CARD.Trail
	trail.BorderSizePixel = 0
	trail.Size = UDim2.fromScale(1, 1)
	trail.ZIndex = 1
	trail.Parent = barFrame
	local trailCorner = Instance.new("UICorner")
	trailCorner.CornerRadius = UDim.new(1, 0)
	trailCorner.Parent = trail

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = healthColor(1)
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(1, 1)
	fill.ZIndex = 2
	fill.Parent = barFrame
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = fill

	-- Bottom Loadout Row: 3 Armor slots (left) + Kit pill (right, hidden for NPCs)
	local gearRow = Instance.new("Frame")
	gearRow.Name = "GearRow"
	gearRow.BackgroundTransparency = 1
	gearRow.Position = UDim2.fromOffset(left, 57)
	gearRow.Size = UDim2.new(1, -(left + PAD), 0, slotSize)
	gearRow.Visible = true
	gearRow.Parent = holder

	local armorSlots = {}
	local armorStrokes = {}
	for i = 1, 3 do
		local slotBg = Instance.new("Frame")
		slotBg.Name = "ArmorSlot" .. i
		slotBg.BackgroundColor3 = CARD.Tile
		slotBg.BackgroundTransparency = 0.15
		slotBg.BorderSizePixel = 0
		slotBg.Position = UDim2.fromOffset((i - 1) * (slotSize + 4), 0)
		slotBg.Size = UDim2.fromOffset(slotSize, slotSize)
		slotBg.Parent = gearRow
		local sc = Instance.new("UICorner")
		sc.CornerRadius = UDim.new(0, 5)
		sc.Parent = slotBg
		local st = Instance.new("UIStroke")
		st.Color = CARD.Border
		st.Thickness = 1
		st.Transparency = 0.72
		st.Parent = slotBg

		local img = Instance.new("ImageLabel")
		img.Name = "Icon"
		img.BackgroundTransparency = 1
		img.Position = UDim2.fromOffset(2, 2)
		img.Size = UDim2.fromOffset(slotSize - 4, slotSize - 4)
		img.ScaleType = Enum.ScaleType.Fit
		img.Image = ""
		img.Visible = false
		img.Parent = slotBg
		armorSlots[i] = { frame = slotBg, icon = img }
		armorStrokes[i] = st
	end

	local kitPill = Instance.new("Frame")
	kitPill.Name = "KitPill"
	kitPill.BackgroundColor3 = CARD.Tile
	kitPill.BackgroundTransparency = 0.15
	kitPill.BorderSizePixel = 0
	kitPill.Position = UDim2.fromOffset(76, 0)
	kitPill.Size = UDim2.new(1, -76, 0, slotSize)
	kitPill.Visible = false
	kitPill.Parent = gearRow
	local kitCorner = Instance.new("UICorner")
	kitCorner.CornerRadius = UDim.new(0, 5)
	kitCorner.Parent = kitPill
	local kitStroke = Instance.new("UIStroke")
	kitStroke.Color = CARD.Border
	kitStroke.Thickness = 1
	kitStroke.Transparency = 0.65
	kitStroke.Parent = kitPill

	local kitIcons = {}
	for i = 1, 2 do
		local kImg = Instance.new("ImageLabel")
		kImg.Name = "KitIcon" .. i
		kImg.BackgroundTransparency = 1
		kImg.Position = UDim2.fromOffset(3 + (i - 1) * 17, 2)
		kImg.Size = UDim2.fromOffset(16, 16)
		kImg.ScaleType = Enum.ScaleType.Fit
		kImg.Image = ""
		kImg.Visible = false
		kImg.Parent = kitPill
		kitIcons[i] = kImg
	end

	local kitLabel = Instance.new("TextLabel")
	kitLabel.Name = "KitName"
	kitLabel.BackgroundTransparency = 1
	kitLabel.Position = UDim2.fromOffset(22, 0)
	kitLabel.Size = UDim2.new(1, -26, 1, 0)
	kitLabel.Font = Enum.Font.GothamMedium
	kitLabel.Text = ""
	kitLabel.TextSize = 11
	kitLabel.TextColor3 = CARD.Name
	kitLabel.TextXAlignment = Enum.TextXAlignment.Left
	kitLabel.TextTruncate = Enum.TextTruncate.AtEnd
	kitLabel.Parent = kitPill

	local ignoreTeam = true
	local ignoreFriendly = true
	local followTarget = false
	local showArmorAndKit = true
	local useDisplayName = true
	local useDamageTint = true
	local showWhenNoTarget = false
	local bgTransparency = 0.15
	local avatarShape = "Rounded"
	local autoNpcAsset = true
	local selectedNpcAvatar = NPC_AVATARS["Gather Bot"]
	local customNpcAsset = ""
	local aimRange = 300
	local aimFov = 15
	local hitLinger = 1.5
	local targetsFilter = nil

	local lastTarget = nil
	local lastHealth = nil
	local hurtAlpha = 0
	local showAlpha = 0
	local followAway = false
	local fillPctCurrent = 1
	local trailPctCurrent = 1
	local trailHoldUntil = 0
	local activeFillTween = nil
	local activeTrailTween = nil
	local dyingTarget = nil
	local dyingConsumedTarget = nil
	local dyingUntil = 0
	local lastClock = os.clock()

	local hpMem = setmetatable({}, { __mode = "k" })
	local aimedAt = setmetatable({}, { __mode = "k" })
	local selfHitTargets = setmetatable({}, { __mode = "k" })
	local recentProjAt = 0
	local recentProjTarget = nil
	local recentProjOrigin = nil
	local recentProjDir = nil

	local rayParams = RaycastParams and RaycastParams.new and RaycastParams.new() or nil
	if rayParams then
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
	end

	targetinfo.Targets = type(targetinfo.Targets) == "table" and targetinfo.Targets or {}
	targetinfo.Object = holder
	targetinfo.Health = 0
	targetinfo.MaxHealth = 0

	local function cancelTween(t)
		if t then
			pcall(function() t:Cancel() end)
		end
	end

	local function applyAvatarShape()
		if avatarShape == "Circle" then
			avatarCorner.CornerRadius = UDim.new(1, 0)
		else
			avatarCorner.CornerRadius = UDim.new(0, 8)
		end
	end

	local function resolveAvatar(data)
		if data and data.userId and data.userId > 0 then
			return string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", data.userId)
		end
		local custom = normalizeAssetUri(customNpcAsset)
		if custom then
			return custom
		end
		if autoNpcAsset and data then
			local matched = matchNpcAssetByName(data.displayName) or matchNpcAssetByName(data.name)
			if matched then
				return matched
			end
		end
		return selectedNpcAvatar
	end

	local function resolveEntityLib()
		local lib = ctx.entitylib or ctx.entities
		if type(lib) == "table" then return lib end
		local vape = ctx.vape or (shared and shared.vape)
		return vape and vape.Libraries and vape.Libraries.entity or nil
	end

	local function isMenuOpen()
		if type(slinky.isMenuOpen) == "function" then
			return slinky:isMenuOpen()
		end
		local vape = ctx.vape or slinky._vape or (shared and shared.vape)
		return (vape and vape.ClickGuiOpen == true) or slinky.menuOpen == true
	end

	local function isAllowedTarget(e, viewer)
		if not e then return false end
		local d = resolveTargetData(e)
		if not d then return false end
		local isPlayer = (d.player ~= nil)
		if isPlayer and viewer and d.player == viewer then
			return false
		end
		if targetsFilter then
			if isPlayer and targetsFilter.players and targetsFilter.players.enabled == false then
				return false
			end
			if (not isPlayer) and targetsFilter.npcs and targetsFilter.npcs.enabled == false then
				return false
			end
		end
		if isPlayer and ignoreTeam then
			if isSameTeamPlayer(d.player, viewer) then
				return false
			end
			if type(e) == "table" and e.Targetable == false then
				return false
			end
		end
		if (not isPlayer) and ignoreFriendly then
			if type(e) == "table" and e.Targetable == false then
				return false
			end
			local lib = resolveEntityLib()
			if d.character and lib and type(lib.isFriendlyNpc) == "function" and lib.isFriendlyNpc(d.character, viewer) then
				return false
			end
		end
		return true
	end

	local function buildCandidateList(viewer)
		local out = {}
		local seenChars = {}
		local lib = resolveEntityLib()
		if type(lib) == "table" and type(lib.List) == "table" then
			for _, e in ipairs(lib.List) do
				local char = type(e) == "table" and (e.Character or e.Model) or (typeof(e) == "Instance" and e)
				if char then seenChars[char] = true end
				table.insert(out, e)
			end
		end
		if not ignoreTeam then
			for _, plr in ipairs(Players:GetPlayers()) do
				if plr ~= viewer and plr.Character and not seenChars[plr.Character] then
					seenChars[plr.Character] = true
					table.insert(out, {
						Player = plr,
						Character = plr.Character,
						Humanoid = plr.Character:FindFirstChildOfClass("Humanoid"),
						RootPart = plr.Character:FindFirstChild("HumanoidRootPart") or plr.Character.PrimaryPart,
						Targetable = true,
					})
				end
			end
		end
		return out
	end

	local function resolveActiveModuleLock(viewer)
		local kaTarget = (ctx.store and ctx.store.KillauraTarget) or ctx.KillauraTarget
		if kaTarget and isAllowedTarget(kaTarget, viewer) then
			local d = resolveTargetData(kaTarget)
			if d and d.baseHealth > 0 then
				return kaTarget
			end
		end
		local sa = shared and shared.__SarHub_SilentAim
		if type(sa) == "table" and sa.active and sa.targetEntity and isAllowedTarget(sa.targetEntity, viewer) then
			local d = resolveTargetData(sa.targetEntity)
			if d and d.baseHealth > 0 then
				return sa.targetEntity
			end
		end
		return nil
	end

	local function isLocalCombatLikely(e, viewer, now)
		if aimedAt[e] and (now - aimedAt[e]) <= 2.5 then
			return true
		end
		local sa = shared and shared.__SarHub_SilentAim
		if type(sa) == "table" and tonumber(sa.lastRedirectAt) and sa.lastRedirectAt > recentProjAt then
			recentProjAt = sa.lastRedirectAt
			recentProjTarget = sa.targetEntity
			recentProjOrigin = sa.origin
			if sa.origin and sa.targetPos and (sa.targetPos - sa.origin).Magnitude > 0.01 then
				recentProjDir = (sa.targetPos - sa.origin).Unit
			else
				recentProjDir = nil
			end
		end
		if (now - recentProjAt) <= 4.0 then
			if e == recentProjTarget then
				return true
			end
			local d = resolveTargetData(e)
			if recentProjOrigin and recentProjDir and d and d.root then
				local to = d.root.Position - recentProjOrigin
				if to.Magnitude > 0.01 then
					local dot = recentProjDir:Dot(to.Unit)
					if dot >= 0.88 then
						return true
					end
				end
			end
		end
		local bedwars = ctx.bedwars
		local sc = type(bedwars) == "table" and rawget(bedwars, "SwordController") or nil
		local swungRecently = sc and type(sc.lastSwing) == "number" and (now - sc.lastSwing) <= 0.85
		if swungRecently then
			local lchar = viewer and viewer.Character
			local lroot = lchar and (lchar:FindFirstChild("HumanoidRootPart") or lchar.PrimaryPart)
			local d = resolveTargetData(e)
			if lroot and d and d.root and (lroot.Position - d.root.Position).Magnitude <= 24 then
				return true
			end
		end
		return false
	end

	local function paintCardAlphas(alpha, hurt)
		local eased = easeOutQuart(alpha)
		holderScale.Scale = 0.90 + 0.10 * eased
		holder.BackgroundTransparency = fadeFromRest(bgTransparency, eased)
		stroke.Transparency = fadeFromRest(0.25, eased)
		tint.BackgroundTransparency = 1 - (0.45 * easeOutQuart(hurt) * eased)

		local subAlpha = easeOutQuart(math.clamp((alpha - 0.08) / 0.92, 0, 1))
		headshot.BackgroundTransparency = fadeFromRest(0.1, subAlpha)
		headshot.ImageTransparency = fadeFromRest(0, subAlpha)
		ring.Transparency = fadeFromRest(0, subAlpha)

		title.TextTransparency = fadeFromRest(0, subAlpha)
		distanceLabel.TextTransparency = fadeFromRest(0, subAlpha)
		healthText.TextTransparency = fadeFromRest(0, subAlpha)

		local barAlpha = easeOutQuart(math.clamp((alpha - 0.15) / 0.85, 0, 1))
		barFrame.BackgroundTransparency = fadeFromRest(0.08, barAlpha)
		trail.BackgroundTransparency = fadeFromRest(0, barAlpha)
		fill.BackgroundTransparency = fadeFromRest(0, barAlpha)

		for i = 1, 3 do
			armorSlots[i].frame.BackgroundTransparency = fadeFromRest(0.15, subAlpha)
			armorSlots[i].icon.ImageTransparency = fadeFromRest(0, subAlpha)
			armorStrokes[i].Transparency = fadeFromRest(0.72, subAlpha)
		end
		kitPill.BackgroundTransparency = fadeFromRest(0.15, subAlpha)
		kitStroke.Transparency = fadeFromRest(0.65, subAlpha)
		kitLabel.TextTransparency = fadeFromRest(0, subAlpha)
		for i = 1, 2 do
			kitIcons[i].ImageTransparency = fadeFromRest(0, subAlpha)
		end
	end

	local function applyHealthVisual(health, maxHealth, switched, now)
		local pct = maxHealth > 0 and math.clamp(health / maxHealth, 0, 1) or 0
		local col = healthColor(pct)
		healthText.TextColor3 = col
		healthText.Text = string.format("%d / %d", math.floor(health + 0.5), math.floor(maxHealth + 0.5))
		ring.Color = col

		cancelTween(activeFillTween)
		activeFillTween = nil

		if switched then
			cancelTween(activeTrailTween)
			activeTrailTween = nil
			fillPctCurrent = pct
			trailPctCurrent = pct
			trailHoldUntil = 0
			fill.Size = UDim2.fromScale(pct, 1)
			fill.BackgroundColor3 = col
			trail.Size = UDim2.fromScale(pct, 1)
			return
		end

		if pct < fillPctCurrent - 0.003 then
			if trailPctCurrent < fillPctCurrent then
				trailPctCurrent = fillPctCurrent
				trail.Size = UDim2.fromScale(trailPctCurrent, 1)
			end
			trailHoldUntil = now + 0.12
		elseif pct > trailPctCurrent then
			trailPctCurrent = pct
			trail.Size = UDim2.fromScale(trailPctCurrent, 1)
		end
		fillPctCurrent = pct

		if TweenService and TweenService.Create then
			activeFillTween = TweenService:Create(
				fill,
				TweenInfo.new(0.13, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = UDim2.fromScale(pct, 1), BackgroundColor3 = col }
			)
			activeFillTween:Play()
		else
			fill.Size = UDim2.fromScale(pct, 1)
			fill.BackgroundColor3 = col
		end
	end

	local function stepTrailBar(now)
		if trailPctCurrent > fillPctCurrent + 0.002 and now >= trailHoldUntil then
			cancelTween(activeTrailTween)
			if TweenService and TweenService.Create then
				activeTrailTween = TweenService:Create(
					trail,
					TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Size = UDim2.fromScale(fillPctCurrent, 1) }
				)
				activeTrailTween:Play()
			else
				trail.Size = UDim2.fromScale(fillPctCurrent, 1)
			end
			trailPctCurrent = fillPctCurrent
		end
	end

	local function updateGearDisplay(armorIcons, kits, isPlayer, forceShowRow)
		if not showArmorAndKit then
			gearRow.Visible = false
			holder.Size = UDim2.fromOffset(WIDTH, HEIGHT_COMPACT)
			return
		end

		local hasArmor = false
		for i = 1, 3 do
			local img = armorIcons and armorIcons[i] or ""
			if type(img) == "string" and img ~= "" then
				armorSlots[i].icon.Image = img
				armorSlots[i].icon.Visible = true
				armorSlots[i].frame.Visible = true
				hasArmor = true
			else
				armorSlots[i].icon.Image = ""
				armorSlots[i].icon.Visible = false
				armorSlots[i].frame.Visible = forceShowRow or isPlayer
			end
		end

		if isPlayer then
			local hasKit = type(kits) == "table" and #kits > 0
			kitPill.Visible = true
			local iconCount = 0
			if hasKit then
				local names = {}
				for i = 1, 2 do
					local entry = kits[i]
					if entry then
						table.insert(names, entry.name)
						if entry.image ~= "" then
							iconCount = iconCount + 1
							kitIcons[iconCount].Image = entry.image
							kitIcons[iconCount].Visible = true
						end
					end
				end
				for j = iconCount + 1, 2 do
					kitIcons[j].Visible = false
				end
				local textOffset = 4 + (iconCount > 0 and (iconCount * 17 + 3) or 0)
				kitLabel.Position = UDim2.fromOffset(textOffset, 0)
				kitLabel.Size = UDim2.new(1, -(textOffset + 4), 1, 0)
				kitLabel.Text = table.concat(names, " + ")
			else
				for j = 1, 2 do kitIcons[j].Visible = false end
				kitLabel.Position = UDim2.fromOffset(6, 0)
				kitLabel.Size = UDim2.new(1, -10, 1, 0)
				kitLabel.Text = "No Kit"
			end
		else
			-- NPC: skip kit completely
			kitPill.Visible = false
			for j = 1, 2 do kitIcons[j].Visible = false end
		end

		local showBottomRow = forceShowRow or isPlayer or hasArmor
		gearRow.Visible = showBottomRow
		holder.Size = UDim2.fromOffset(WIDTH, showBottomRow and HEIGHT_FULL or HEIGHT_COMPACT)
	end

	local function computeFollowPosition(data)
		if not (data and followTarget and not isMenuOpen()) then
			return nil
		end
		local root = data.root
		local cam = Workspace and Workspace.CurrentCamera
		if not (root and cam and cam.WorldToViewportPoint) then
			return false
		end
		local headPos = (data.head and data.head.Parent and data.head.Position)
			or (root.Position + Vector3.new(0, data.hipHeight + 1.4, 0))
		local shoulderPos = headPos + cam.CFrame.RightVector * 2.2
		local project = (slinky.gui and slinky.gui.IgnoreGuiInset) and cam.WorldToViewportPoint or cam.WorldToScreenPoint
		local pHead, onScreen = project(cam, headPos)
		if not onScreen then
			return false
		end
		local pShoulder = project(cam, shoulderPos)
		return Vector2.new(pShoulder.X, pHead.Y)
	end

	local function applyCardPosition(followVec)
		local pFrame = holder.Parent
		local absSize = holder.AbsoluteSize
		if not (followVec and typeof(followVec) == "Vector2" and pFrame and typeof(pFrame) == "Instance" and absSize.X > 0) then
			if followAway and showAlpha > 0 and followVec == false then
				return
			end
			followAway = false
			local originPos = UDim2.new()
			if holder.Position ~= originPos then
				holder.Position = originPos
			end
			return
		end
		followAway = true
		local scale = math.max(absSize.X / WIDTH, 0.25)
		local screen = (slinky.gui and slinky.gui.AbsoluteSize) or Vector2.new(1920, 1080)
		local x = math.clamp(followVec.X + 10 * scale, 6, math.max(screen.X - absSize.X - 6, 6))
		local y = math.clamp(followVec.Y - absSize.Y * 0.5, 6, math.max(screen.Y - absSize.Y - 6, 6))
		local parentAbs = pFrame.AbsolutePosition or Vector2.zero
		local relX = math.floor((x - parentAbs.X) / scale + 0.5)
		local relY = math.floor((y - parentAbs.Y) / scale + 0.5)
		local nextPos = UDim2.fromOffset(relX, relY)
		if holder.Position ~= nextPos then
			holder.Position = nextPos
		end
	end

	function targetinfo:Reset()
		table.clear(self.Targets)
		table.clear(aimedAt)
		table.clear(selfHitTargets)
		self.Health = 0
		self.MaxHealth = 0
		lastTarget = nil
		lastHealth = nil
		dyingTarget = nil
		dyingConsumedTarget = nil
		hurtAlpha = 0
		showAlpha = 0
		followAway = false
		holder.Position = UDim2.new()
		paintCardAlphas(0, 0)
		holder.Visible = false
	end

	function targetinfo:Update(dt)
		local now = os.clock()
		dt = type(dt) == "number" and math.clamp(dt, 0, 0.1) or math.clamp(now - lastClock, 0, 0.1)
		lastClock = now

		local viewer = ctx.lplr or Players.LocalPlayer
		local lchar = viewer and viewer.Character
		local cam = Workspace and Workspace.CurrentCamera
		local origin = cam and cam.CFrame.Position
		local look = cam and cam.CFrame.LookVector
		local allowThroughWalls = targetsFilter and targetsFilter.walls and targetsFilter.walls.enabled == true
		local candidates = buildCandidateList(viewer)

		-- 1. Scan Crosshair Raycast / Tight FOV Aim + Detect self-inflicted HP drops
		local aimedEntity = nil
		local bestAng = math.huge
		if cam and origin and look and rayParams and Workspace.Raycast then
			rayParams.FilterDescendantsInstances = lchar and { lchar, cam } or { cam }
			local hitRes = Workspace:Raycast(origin, look * aimRange, rayParams)
			if hitRes and hitRes.Instance then
				for _, e in ipairs(candidates) do
					local char = e.Character or e.Model
					if char and hitRes.Instance:IsDescendantOf(char) and isAllowedTarget(e, viewer) then
						local d = resolveTargetData(e)
						if d and d.baseHealth > 0 then
							aimedEntity = e
							break
						end
					end
				end
			end
		end

		for _, e in ipairs(candidates) do
			local d = isAllowedTarget(e, viewer) and resolveTargetData(e) or nil
			if d then
				local prev = hpMem[d.humanoid]
				hpMem[d.humanoid] = d.health
				if d.baseHealth > 0 and prev and d.health < prev - 0.01 then
					if isLocalCombatLikely(e, viewer, now) then
						selfHitTargets[e] = now + hitLinger
					end
				end

				if not aimedEntity and d.baseHealth > 0 and cam and origin and look then
					local aimPart = d.head or d.root
					if aimPart then
						local to = aimPart.Position - origin
						local dist = to.Magnitude
						if dist > 0 and dist <= aimRange then
							local ang = math.deg(math.acos(math.clamp(look:Dot(to.Unit), -1, 1)))
							if ang <= (aimFov * 0.5) and ang < bestAng then
								local visible = true
								if not allowThroughWalls and rayParams and Workspace.Raycast then
									rayParams.FilterDescendantsInstances = lchar and { lchar, d.character, cam } or { d.character, cam }
									local wallHit = Workspace:Raycast(origin, to, rayParams)
									if wallHit and wallHit.Instance and wallHit.Instance.CanCollide and (wallHit.Instance.Transparency or 0) < 0.9 then
										visible = false
									end
								end
								if visible then
									aimedEntity = e
									bestAng = ang
								end
							end
						end
					end
				end
			end
		end

		if aimedEntity then
			aimedAt[aimedEntity] = now
			if resolveTargetData(aimedEntity).player ~= nil then
				self.Targets[aimedEntity] = math.max(tonumber(self.Targets[aimedEntity]) or 0, now + hitLinger)
			end
		end

		-- 2. Select highest-priority target:
		-- Tier 3: Active KillAura / ProjectileAimbot Lock
		-- Tier 2: Target hit by local player (selfHitTargets / combat module Targets)
		-- Tier 1: Direct Crosshair Aim (NPC = current frame only; Player = hitLinger after release)
		local bestEntity = resolveActiveModuleLock(viewer)

		if not bestEntity then
			local bestHitScore = -math.huge
			for ent, exp in pairs(selfHitTargets) do
				if type(exp) ~= "number" or exp < now or not isAllowedTarget(ent, viewer) then
					selfHitTargets[ent] = nil
				else
					local d = resolveTargetData(ent)
					if d and d.baseHealth > 0 and exp > bestHitScore then
						bestHitScore = exp
						bestEntity = ent
					end
				end
			end
			for ent, exp in pairs(self.Targets) do
				if type(exp) ~= "number" or exp < nowFor(exp, now) or not isAllowedTarget(ent, viewer) then
					self.Targets[ent] = nil
				else
					local d = resolveTargetData(ent)
					if d and d.baseHealth > 0 then
						local rem = math.clamp(exp - nowFor(exp, now), 0, hitLinger)
						local normExp = now + rem
						if normExp > bestHitScore then
							bestHitScore = normExp
							bestEntity = ent
						end
					else
						self.Targets[ent] = nil
					end
				end
			end
		end

		if not bestEntity and aimedEntity then
			bestEntity = aimedEntity
		end

		-- Handle dead target drain animation (<= 0.16s bar drop, then immediate clear)
		if not bestEntity and lastTarget and lastTarget ~= dyingConsumedTarget then
			local ld = resolveTargetData(lastTarget)
			if ld and ld.baseHealth <= 0 and dyingTarget ~= lastTarget then
				dyingTarget = lastTarget
				dyingUntil = now + 0.16
			end
		end
		if not bestEntity and dyingTarget then
			if now < dyingUntil then
				bestEntity = dyingTarget
			else
				self.Targets[dyingTarget] = nil
				selfHitTargets[dyingTarget] = nil
				dyingConsumedTarget = dyingTarget
				dyingTarget = nil
			end
		elseif bestEntity and bestEntity ~= dyingTarget then
			dyingTarget = nil
			dyingConsumedTarget = nil
		end

		local data = bestEntity and resolveTargetData(bestEntity) or nil
		local menuOpen = isMenuOpen()
		local previewMode = (not data) and (showWhenNoTarget or menuOpen)

		local followPos = data and computeFollowPosition(data) or nil
		local wantedShow = (data ~= nil and followPos ~= false) or previewMode
		local targetAlpha = wantedShow and 1 or 0
		if showAlpha ~= targetAlpha then
			if targetAlpha > showAlpha then
				showAlpha = math.min(showAlpha + dt / 0.18, 1)
			else
				showAlpha = math.max(showAlpha - dt / 0.15, 0)
			end
		end

		if not wantedShow and showAlpha <= 0 then
			holder.Visible = false
			self.Health = 0
			self.MaxHealth = 0
			lastTarget = nil
			lastHealth = nil
			hurtAlpha = 0
			applyCardPosition(nil)
			return
		end

		holder.Visible = true
		applyAvatarShape()

		if previewMode and not data then
			title.Text = "Target Preview"
			distanceLabel.Text = "12m"
			headshot.Image = "rbxthumb://type=AvatarHeadShot&id=1&w=150&h=150"
			local previewArmor = {
				FALLBACK_ARMOR_ICONS.diamond_helmet,
				FALLBACK_ARMOR_ICONS.iron_chestplate,
				FALLBACK_ARMOR_ICONS.iron_boots,
			}
			local switched = (lastTarget ~= "PREVIEW")
			applyHealthVisual(85, 100, switched, now)
			stepTrailBar(now)
			updateGearDisplay(previewArmor, { { id = "barbarian", name = "Barbarian", image = "" } }, true, true)
			hurtAlpha = 0
			paintCardAlphas(showAlpha, 0)
			applyCardPosition(nil)
			lastTarget = "PREVIEW"
			lastHealth = 85
			return
		end

		if data then
			title.Text = useDisplayName and data.displayName or data.name
			local lroot = lchar and (lchar:FindFirstChild("HumanoidRootPart") or lchar.PrimaryPart)
			if lroot and data.root then
				local dist = (lroot.Position - data.root.Position).Magnitude
				distanceLabel.Text = string.format("%dm", math.floor(dist + 0.5))
			else
				distanceLabel.Text = ""
			end

			headshot.Image = resolveAvatar(data)

			local switched = (lastTarget ~= bestEntity)
			if useDamageTint and not switched and lastHealth and data.health < lastHealth - 0.01 then
				hurtAlpha = 1
			elseif switched then
				hurtAlpha = 0
			end
			if hurtAlpha > 0 then
				hurtAlpha = math.max(0, hurtAlpha - dt / 0.42)
			end

			local shownHealth = (data.baseHealth <= 0) and 0 or data.health
			applyHealthVisual(shownHealth, data.maxHealth, switched, now)
			stepTrailBar(now)

			local armorIcons = extractArmorIcons(ctx.bedwars, data)
			local kits = data.player and extractPlayerKits(ctx.bedwars, data.player) or {}
			updateGearDisplay(armorIcons, kits, data.player ~= nil, false)

			self.Health = shownHealth
			self.MaxHealth = data.maxHealth
			lastTarget = bestEntity
			lastHealth = shownHealth
		end

		paintCardAlphas(showAlpha, hurtAlpha)
		applyCardPosition(followPos)
	end

	ctx.targetinfo = targetinfo
	slinky.libraries = slinky.libraries or {}
	slinky.libraries.targetinfo = targetinfo
	local vape = ctx.vape or slinky._vape or (shared and shared.vape)
	if type(vape) == "table" and type(vape.Libraries) == "table" then
		vape.Libraries.targetinfo = targetinfo
	end

	targetsFilter = uiHost:targets({
		players = true,
		npcs = true,
		walls = false,
	})

	uiHost:toggle("Ignore Team", {
		default = true,
		toggled = function(on)
			ignoreTeam = on
			if overlay.enabled then targetinfo:Update(0) end
		end,
	})

	uiHost:toggle("Ignore Friendly", {
		default = true,
		toggled = function(on)
			ignoreFriendly = on
			if overlay.enabled then targetinfo:Update(0) end
		end,
	})

	uiHost:toggle("Follow Target", {
		default = false,
		about = "Pins the card beside the active target in 3D view.",
		toggled = function(on)
			followTarget = on
			if not on then
				followAway = false
				holder.Position = UDim2.new()
			end
		end,
	})

	uiHost:toggle("Armor & Kit", {
		default = true,
		toggled = function(on)
			showArmorAndKit = on
			if overlay.enabled then targetinfo:Update(0) end
		end,
	})

	uiHost:toggle("Use Displayname", {
		default = true,
		toggled = function(on)
			useDisplayName = on
		end,
	})

	uiHost:toggle("Damage Tint", {
		default = true,
		toggled = function(on)
			useDamageTint = on
		end,
	})

	uiHost:toggle("Show when no target", {
		default = false,
		toggled = function(on)
			showWhenNoTarget = on
			if overlay.enabled then targetinfo:Update(0) end
		end,
	})

	uiHost:slider("Background Transparency", {
		min = 0,
		max = 1,
		default = 0.15,
		step = 0.05,
		changed = function(val)
			bgTransparency = val
			paintCardAlphas(showAlpha > 0 and showAlpha or 1, hurtAlpha)
		end,
	})

	if type(uiHost.dropdown) == "function" then
		uiHost:dropdown("Avatar Shape", {
			choices = { "Rounded", "Circle" },
			default = "Rounded",
			changed = function(val)
				avatarShape = val or "Rounded"
				applyAvatarShape()
			end,
		})
	end

	uiHost:toggle("Auto NPC Asset", {
		default = true,
		about = "Automatically matches NPC type to BedWars/PW/VW unit assets.",
		toggled = function(on)
			autoNpcAsset = on
		end,
	})

	if type(uiHost.dropdown) == "function" then
		uiHost:dropdown("NPC Avatar", {
			choices = NPC_AVATAR_LIST,
			default = "Gather Bot",
			changed = function(val)
				selectedNpcAvatar = NPC_AVATARS[val] or NPC_AVATARS["Gather Bot"]
			end,
		})
	end

	if type(uiHost.textbox) == "function" then
		uiHost:textbox("Custom NPC Asset", {
			placeholder = "rbxassetid://... (overrides NPC avatar)",
			changed = function(val)
				customNpcAsset = tostring(val or "")
			end,
		})
	end

	uiHost:slider("Aim range", {
		min = 30,
		max = 300,
		default = 300,
		step = 5,
		changed = function(val) aimRange = val end,
	})

	uiHost:slider("Aim FOV", {
		min = 5,
		max = 60,
		default = 15,
		step = 1,
		changed = function(val) aimFov = val end,
	})

	uiHost:slider("Hit linger", {
		min = 1.0,
		max = 2.0,
		default = 1.5,
		step = 0.1,
		changed = function(val) hitLinger = val end,
	})
end

return TargetInfoMod
