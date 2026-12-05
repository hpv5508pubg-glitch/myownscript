-- SarHub TargetInfo overlay module (dark-navy + electric-blue style).
-- Exposes: return { Init = function(ctx) ... end }

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local TargetInfoMod = {}

local function nowFor(expire)
	if expire > 1e8 and type(tick) == "function" then
		return tick()
	end
	return os.clock()
end

local function healthColor(percent)
	if percent > 0.5 then
		return Color3.fromRGB(72, 220, 130)
	elseif percent >= 0.2 then
		return Color3.fromRGB(250, 200, 75)
	end
	return Color3.fromRGB(240, 82, 82)
end

local function resolveTargetData(entity)
	if not entity then
		return nil
	end

	local player = nil
	local character = nil
	local humanoid = nil
	local root = nil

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
	end

	if character and typeof(character) == "Instance" then
		humanoid = humanoid or character:FindFirstChildOfClass("Humanoid")
		root = root or character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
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

	return {
		player = player,
		character = character,
		humanoid = humanoid,
		root = root,
		name = name,
		displayName = displayName,
		userId = userId,
		health = tonumber(humanoid.Health) or 0,
		maxHealth = math.max(tonumber(humanoid.MaxHealth) or 100, 1),
	}
end

function TargetInfoMod.Init(ctx)
	if type(ctx) ~= "table" or type(ctx.slinky) ~= "table" then
		return
	end

	local slinky = ctx.slinky
	local renderCat = slinky.categories and slinky.categories.Render
	if not renderCat or (slinky.modules and slinky.modules.TargetInfo) then
		return
	end

	local CARD = {
		Window = Color3.fromRGB(13, 18, 30),
		Border = Color3.fromRGB(56, 139, 255),
		Name = Color3.fromRGB(238, 244, 255),
		Muted = Color3.fromRGB(145, 160, 185),
		Tile = Color3.fromRGB(20, 28, 46),
		BarTrack = Color3.fromRGB(24, 34, 56),
		Damage = Color3.fromRGB(235, 55, 55),
	}
	local WIDTH, HEIGHT, AVATAR, PAD = 280, 64, 44, 10
	local left = PAD + AVATAR + 10

	local overlay = slinky:overlay("Target Info", {
		about = "Shows who you are fighting and their health.",
		categorySize = WIDTH,
		height = HEIGHT,
	})

	local holder = Instance.new("Frame")
	holder.Name = "TargetInfoCard"
	holder.BackgroundColor3 = CARD.Window
	holder.BackgroundTransparency = 0.15
	holder.BorderSizePixel = 0
	holder.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	holder.Visible = false
	holder.Parent = overlay.frame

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
	tint.ZIndex = 2
	tint.Parent = holder
	local tintCorner = Instance.new("UICorner")
	tintCorner.CornerRadius = UDim.new(0, 14)
	tintCorner.Parent = tint

	local headshot = Instance.new("ImageLabel")
	headshot.Name = "Avatar"
	headshot.BackgroundColor3 = CARD.Tile
	headshot.BorderSizePixel = 0
	headshot.Image = "rbxthumb://type=AvatarHeadShot&id=1&w=150&h=150"
	headshot.Position = UDim2.fromOffset(PAD, (HEIGHT - AVATAR) / 2)
	headshot.Size = UDim2.fromOffset(AVATAR, AVATAR)
	headshot.Parent = holder
	local avatarCorner = Instance.new("UICorner")
	avatarCorner.CornerRadius = UDim.new(1, 0)
	avatarCorner.Parent = headshot
	local ring = Instance.new("UIStroke")
	ring.Color = healthColor(1)
	ring.Thickness = 2
	ring.Transparency = 0
	ring.Parent = headshot

	local npcBadge = Instance.new("TextLabel")
	npcBadge.Name = "NpcFallback"
	npcBadge.BackgroundTransparency = 1
	npcBadge.Size = UDim2.fromScale(1, 1)
	npcBadge.Font = Enum.Font.GothamBold
	npcBadge.Text = "NPC"
	npcBadge.TextSize = 12
	npcBadge.TextColor3 = CARD.Border
	npcBadge.Visible = false
	npcBadge.Parent = headshot

	local title = Instance.new("TextLabel")
	title.Name = "Name"
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(left, 8)
	title.Size = UDim2.new(1, -(left + PAD + 52), 0, 20)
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
	distanceLabel.Size = UDim2.fromOffset(48, 20)
	distanceLabel.Font = Enum.Font.GothamMedium
	distanceLabel.Text = ""
	distanceLabel.TextSize = 12
	distanceLabel.TextColor3 = CARD.Muted
	distanceLabel.TextXAlignment = Enum.TextXAlignment.Right
	distanceLabel.Parent = holder

	local healthText = Instance.new("TextLabel")
	healthText.Name = "Health"
	healthText.BackgroundTransparency = 1
	healthText.Position = UDim2.fromOffset(left, 28)
	healthText.Size = UDim2.new(1, -(left + PAD), 0, 16)
	healthText.Font = Enum.Font.GothamBold
	healthText.Text = "20 / 20"
	healthText.TextSize = 12
	healthText.TextColor3 = healthColor(1)
	healthText.TextXAlignment = Enum.TextXAlignment.Left
	healthText.Parent = holder

	local barFrame = Instance.new("Frame")
	barFrame.Name = "HealthBar"
	barFrame.BackgroundColor3 = CARD.BarTrack
	barFrame.BorderSizePixel = 0
	barFrame.Position = UDim2.fromOffset(left, 49)
	barFrame.Size = UDim2.new(1, -(left + PAD), 0, 6)
	barFrame.Parent = holder
	local barCorner = Instance.new("UICorner")
	barCorner.CornerRadius = UDim.new(1, 0)
	barCorner.Parent = barFrame

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = healthColor(1)
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(1, 1)
	fill.Parent = barFrame
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = fill

	local useDisplayName = true
	local useDamageTint = true
	local showWhenNoTarget = false
	local bgTransparency = 0.15
	local lastTarget = nil
	local lastHealth = nil
	local hurtAlpha = 0
	local activeTween = nil

	local targetinfo = type(ctx.targetinfo) == "table" and ctx.targetinfo or {}
	targetinfo.Targets = type(targetinfo.Targets) == "table" and targetinfo.Targets or {}
	targetinfo.Object = holder
	targetinfo.Health = 0
	targetinfo.MaxHealth = 0

	local function applyHealthVisual(health, maxHealth, animate)
		local pct = maxHealth > 0 and math.clamp(health / maxHealth, 0, 1) or 0
		local col = healthColor(pct)
		healthText.TextColor3 = col
		healthText.Text = string.format("%d / %d", math.floor(health + 0.5), math.floor(maxHealth + 0.5))
		ring.Color = col

		if activeTween then
			pcall(function() activeTween:Cancel() end)
			activeTween = nil
		end

		if animate and TweenService and TweenService.Create then
			local info = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			activeTween = TweenService:Create(fill, info, {
				Size = UDim2.fromScale(pct, 1),
				BackgroundColor3 = col,
			})
			activeTween:Play()
		else
			fill.Size = UDim2.fromScale(pct, 1)
			fill.BackgroundColor3 = col
		end
	end

	function targetinfo:Reset()
		table.clear(self.Targets)
		self.Health = 0
		self.MaxHealth = 0
		lastTarget = nil
		lastHealth = nil
		hurtAlpha = 0
		tint.BackgroundTransparency = 1
		if not showWhenNoTarget then
			holder.Visible = false
		else
			holder.Visible = true
			title.Text = "No target"
			distanceLabel.Text = ""
			npcBadge.Visible = false
			headshot.Image = "rbxthumb://type=AvatarHeadShot&id=1&w=150&h=150"
			applyHealthVisual(20, 20, false)
		end
	end

	function targetinfo:Update(dt)
		dt = tonumber(dt) or 0.016
		local bestEntity = nil
		local bestExpire = -math.huge

		for entity, expire in pairs(self.Targets) do
			if type(expire) ~= "number" or expire < nowFor(expire) then
				self.Targets[entity] = nil
			elseif expire > bestExpire then
				bestExpire = expire
				bestEntity = entity
			end
		end

		local data = bestEntity and resolveTargetData(bestEntity) or nil
		if not data then
			if showWhenNoTarget then
				holder.Visible = true
				title.Text = "Target Preview"
				distanceLabel.Text = "12m"
				npcBadge.Visible = false
				headshot.Image = "rbxthumb://type=AvatarHeadShot&id=1&w=150&h=150"
				applyHealthVisual(75, 100, false)
			else
				holder.Visible = false
			end
			self.Health = 0
			self.MaxHealth = 0
			lastTarget = nil
			lastHealth = nil
			return
		end

		holder.Visible = true
		holder.BackgroundTransparency = bgTransparency
		title.Text = useDisplayName and data.displayName or data.name

		local lplr = ctx.lplr or Players.LocalPlayer
		local lchar = lplr and lplr.Character
		local lroot = lchar and (lchar:FindFirstChild("HumanoidRootPart") or lchar.PrimaryPart)
		if lroot and data.root then
			local dist = (lroot.Position - data.root.Position).Magnitude
			distanceLabel.Text = string.format("%dm", math.floor(dist + 0.5))
		else
			distanceLabel.Text = ""
		end

		if data.userId then
			npcBadge.Visible = false
			headshot.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", data.userId)
		else
			headshot.Image = ""
			npcBadge.Visible = true
		end

		if useDamageTint and lastTarget == bestEntity and lastHealth and data.health < lastHealth then
			hurtAlpha = 1
		end
		if hurtAlpha > 0 then
			hurtAlpha = math.max(0, hurtAlpha - dt * 2.5)
			tint.BackgroundTransparency = 1 - (0.45 * hurtAlpha)
		else
			tint.BackgroundTransparency = 1
		end

		local animate = (lastTarget == bestEntity)
		self.Health = data.health
		self.MaxHealth = data.maxHealth
		lastTarget = bestEntity
		lastHealth = data.health
		applyHealthVisual(data.health, data.maxHealth, animate)
	end

	ctx.targetinfo = targetinfo
	slinky.libraries = slinky.libraries or {}
	slinky.libraries.targetinfo = targetinfo

	local renderConn = nil
	local mod
	mod = renderCat:module("TargetInfo", {
		about = "Target Info overlay card (dark-navy + electric-blue).",
		default = false,
		toggled = function(on)
			overlay.switch.enabled = on
			if on then
				if not renderConn then
					renderConn = RunService.RenderStepped:Connect(function(dt)
						targetinfo:Update(dt)
					end)
					overlay:clean(renderConn)
				end
				targetinfo:Update(0)
			else
				if renderConn then
					renderConn:Disconnect()
					renderConn = nil
				end
				targetinfo:Reset()
			end
		end,
	})

	mod:toggle("Use Displayname", {
		default = true,
		toggled = function(on)
			useDisplayName = on
		end,
	})

	mod:toggle("Damage Tint", {
		default = true,
		toggled = function(on)
			useDamageTint = on
		end,
	})

	mod:toggle("Show when no target", {
		default = false,
		toggled = function(on)
			showWhenNoTarget = on
			if mod.enabled then
				targetinfo:Update(0)
			end
		end,
	})

	mod:slider("Background Transparency", {
		min = 0,
		max = 1,
		default = 0.15,
		step = 0.05,
		changed = function(val)
			bgTransparency = val
			holder.BackgroundTransparency = val
		end,
	})
end

return TargetInfoMod
