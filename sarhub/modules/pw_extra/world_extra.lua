-- Ported World / Inventory / Utility modules from Pistonware into Slinky UI.
-- Exposes: return { Init = function(ctx) ... end }

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local WorldExtra = {}

local function safeCall(fn, ...)
	if type(fn) ~= "function" then
		return false, nil
	end
	return pcall(fn, ...)
end

local function getCategory(slinky, name)
	if type(slinky) ~= "table" or type(slinky.categories) ~= "table" then
		return nil
	end
	return slinky.categories[name]
end

local function hasModule(slinky, name)
	return type(slinky) == "table" and type(slinky.modules) == "table" and slinky.modules[name] ~= nil
end

local function getLocalRoot(lplr, entitylib)
	if entitylib and entitylib.isAlive and entitylib.character and entitylib.character.RootPart then
		return entitylib.character.RootPart
	end
	local char = lplr and lplr.Character
	return char and (char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart) or nil
end

local function getLocalHumanoid(lplr, entitylib)
	if entitylib and entitylib.isAlive and entitylib.character and entitylib.character.Humanoid then
		return entitylib.character.Humanoid
	end
	local char = lplr and lplr.Character
	return char and char:FindFirstChildOfClass("Humanoid") or nil
end

local function getRemote(...)
	local parts = { ... }
	local ok, result = pcall(function()
		local node = ReplicatedStorage
		for _, part in ipairs(parts) do
			node = node:FindFirstChild(part)
			if not node then
				return nil
			end
		end
		return node
	end)
	return ok and result or nil
end

function WorldExtra.Init(ctx)
	if type(ctx) ~= "table" or type(ctx.slinky) ~= "table" then
		return
	end

	local slinky = ctx.slinky
	local RunLoops = ctx.RunLoops
	local entitylib = ctx.entitylib
	local bedwars = ctx.bedwars or {}
	local lplr = ctx.lplr or Players.LocalPlayer

	local worldCat = getCategory(slinky, "World")
	local invCat = getCategory(slinky, "Inventory")
	local utilCat = getCategory(slinky, "Utility")

	-- =========================================================================
	-- 1. FastBreak / BedNuker (World)
	-- =========================================================================
	if worldCat and not hasModule(slinky, "BedNuker") then
		local rangeSlider, speedSlider, bedOnlyToggle
		local lastBreak = 0
		local mod
		mod = worldCat:module("BedNuker", {
			about = "Breaks nearby enemy beds and blocks rapidly.",
			toggled = function(enabled)
				if not enabled then
					return
				end
				if RunLoops and RunLoops.BindToHeartbeat then
					local conn = RunLoops:BindToHeartbeat("PW_BedNuker", function()
						pcall(function()
							if not mod.enabled then
								return
							end
							local now = os.clock()
							local delaySec = math.max(0.05, 0.35 - (speedSlider.value * 0.03))
							if now - lastBreak < delaySec then
								return
							end
							local root = getLocalRoot(lplr, entitylib)
							if not root then
								return
							end
							local maxRange = rangeSlider.value
							local beds = CollectionService:GetTagged("bed")
							local targetPart
							local bestDist = maxRange
							for _, bed in ipairs(beds) do
								if bed:IsA("BasePart") and bed.Parent then
									local teamAttr = bed:GetAttribute("Team")
									local myTeam = lplr and lplr:GetAttribute("Team")
									if teamAttr == nil or myTeam == nil or teamAttr ~= myTeam then
										local d = (bed.Position - root.Position).Magnitude
										if d <= bestDist then
											bestDist = d
											targetPart = bed
										end
									end
								end
							end
							if not targetPart and not bedOnlyToggle.enabled then
								local map = Workspace:FindFirstChild("Map")
								local blocks = map and map:FindFirstChild("Blocks")
								if blocks then
									for _, b in ipairs(blocks:GetChildren()) do
										if b:IsA("BasePart") then
											local d = (b.Position - root.Position).Magnitude
											if d <= bestDist then
												bestDist = d
												targetPart = b
											end
										end
									end
								end
							end
							if targetPart then
								lastBreak = now
								if type(bedwars.BreakBlock) == "function" then
									pcall(bedwars.BreakBlock, targetPart)
								else
									local gridPos = Vector3.new(
										math.floor(targetPart.Position.X / 3 + 0.5),
										math.floor(targetPart.Position.Y / 3 + 0.5),
										math.floor(targetPart.Position.Z / 3 + 0.5)
									)
									local payload = {
										blockRef = { blockPosition = gridPos },
										hitPosition = targetPart.Position,
										hitNormal = Vector3.new(0, 1, 0),
									}
									local dmgClient = bedwars.ClientDamageBlock or bedwars.Client
									local sent = false
									if dmgClient and type(dmgClient.Get) == "function" then
										local okGet, remote = pcall(dmgClient.Get, dmgClient, "DamageBlock")
										if okGet and remote then
											if type(remote.CallServerAsync) == "function" then
												sent = pcall(remote.CallServerAsync, remote, payload)
											elseif type(remote.CallServer) == "function" then
												sent = pcall(remote.CallServer, remote, payload)
											end
										end
									end
									if not sent then
										local dmgRemote = getRemote("rbxts_include", "node_modules", "@easy-games", "block-engine", "node_modules", "@rbxts", "net", "out", "_NetManaged", "DamageBlock")
											or getRemote("rbxts_include", "node_modules", "@rbxts", "net", "out", "_NetManaged", "DamageBlock")
										if dmgRemote and dmgRemote:IsA("RemoteFunction") then
											pcall(dmgRemote.InvokeServer, dmgRemote, payload)
										end
									end
								end
							end
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
			end,
		})
		rangeSlider = mod:slider({ name = "Range", min = 4, max = 30, default = 20, suffix = "st" })
		speedSlider = mod:slider({ name = "Speed", min = 1, max = 10, default = 8 })
		bedOnlyToggle = mod:toggle({ name = "Bed Only", default = true })
	end

	-- =========================================================================
	-- 2. BedProtector (World)
	-- =========================================================================
	if worldCat and not hasModule(slinky, "BedProtector") then
		local rangeSlider, layerSlider
		local lastPlace = 0
		local mod
		mod = worldCat:module("BedProtector", {
			about = "Places defensive blocks around your team bed.",
			toggled = function(enabled)
				if not enabled then
					return
				end
				if RunLoops and RunLoops.BindToHeartbeat then
					local conn = RunLoops:BindToHeartbeat("PW_BedProtector", function()
						pcall(function()
							if not mod.enabled then
								return
							end
							local now = os.clock()
							if now - lastPlace < 0.25 then
								return
							end
							local root = getLocalRoot(lplr, entitylib)
							if not root then
								return
							end
							local myTeam = lplr and lplr:GetAttribute("Team")
							local myBed
							for _, bed in ipairs(CollectionService:GetTagged("bed")) do
								if bed:IsA("BasePart") and (myTeam == nil or bed:GetAttribute("Team") == myTeam) then
									myBed = bed
									break
								end
							end
							if not myBed or (myBed.Position - root.Position).Magnitude > rangeSlider.value then
								return
							end
							lastPlace = now
							if type(bedwars.PlaceBlock) == "function" then
								local offsets = {
									Vector3.new(3, 0, 0), Vector3.new(-3, 0, 0),
									Vector3.new(0, 0, 3), Vector3.new(0, 0, -3),
									Vector3.new(0, 3, 0),
								}
								for _, off in ipairs(offsets) do
									pcall(bedwars.PlaceBlock, myBed.Position + off * layerSlider.value)
								end
							end
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
			end,
		})
		rangeSlider = mod:slider({ name = "Range", min = 6, max = 30, default = 16, suffix = "st" })
		layerSlider = mod:slider({ name = "Layers", min = 1, max = 3, default = 1 })
	end

	-- =========================================================================
	-- 3. ChestSteal (World)
	-- =========================================================================
	if worldCat and not hasModule(slinky, "ChestSteal") then
		local rangeSlider, delaySlider
		local lastSteal = 0
		local mod
		mod = worldCat:module("ChestSteal", {
			about = "Automatically loots nearby chests.",
			toggled = function(enabled)
				if not enabled then
					return
				end
				if RunLoops and RunLoops.BindToHeartbeat then
					local conn = RunLoops:BindToHeartbeat("PW_ChestSteal", function()
						pcall(function()
							if not mod.enabled then
								return
							end
							local now = os.clock()
							if now - lastSteal < (delaySlider.value / 1000) then
								return
							end
							local root = getLocalRoot(lplr, entitylib)
							if not root then
								return
							end
							local chests = CollectionService:GetTagged("chest")
							for _, chest in ipairs(chests) do
								if chest:IsA("BasePart") and (chest.Position - root.Position).Magnitude <= rangeSlider.value then
									local inv = chest:FindFirstChild("ChestFolderValue")
									local folder = inv and inv.Value
									if folder then
										local client = bedwars and bedwars.Client
										if client and type(client.Get) == "function" then
											local okObs, obsRemote = pcall(client.Get, client, "SetObservedChest")
											if okObs and obsRemote and type(obsRemote.SendToServer) == "function" then
												pcall(obsRemote.SendToServer, obsRemote, folder)
											end
										end
										for _, item in ipairs(folder:GetChildren()) do
											lastSteal = now
											local taken = false
											if client and type(client.Get) == "function" then
												local okTake, takeNet = pcall(client.Get, client, "ChestGetItem")
												if okTake and takeNet and type(takeNet.CallServerAsync) == "function" then
													taken = pcall(takeNet.CallServerAsync, takeNet, folder, item)
												end
											end
											if not taken then
												local takeRemote = getRemote("rbxts_include", "node_modules", "@easy-games", "game-core", "out", "shared", "network", "InventoryTakeItem")
												if takeRemote and takeRemote:IsA("RemoteFunction") then
													pcall(takeRemote.InvokeServer, takeRemote, { chest = chest, item = item })
												end
											end
											return
										end
									end
								end
							end
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
			end,
		})
		rangeSlider = mod:slider({ name = "Range", min = 4, max = 25, default = 15, suffix = "st" })
		delaySlider = mod:slider({ name = "Delay", min = 20, max = 300, default = 80, suffix = "ms" })
	end

	-- =========================================================================
	-- 4. AutoTool (World)
	-- =========================================================================
	if worldCat and not hasModule(slinky, "AutoTool") then
		local mod
		mod = worldCat:module("AutoTool", {
			about = "Equips the best tool for the block you are breaking.",
			toggled = function(enabled)
				if not enabled then
					return
				end
				local conn = UserInputService.InputBegan:Connect(function(input, gp)
					if gp or not mod.enabled then
						return
					end
					if input.UserInputType == Enum.UserInputType.MouseButton1 then
						pcall(function()
							local hum = getLocalHumanoid(lplr, entitylib)
							local backpack = lplr and lplr:FindFirstChild("Backpack")
							if not hum or not backpack then
								return
							end
							for _, tool in ipairs(backpack:GetChildren()) do
								if tool:IsA("Tool") and (tool.Name:lower():find("pickaxe") or tool.Name:lower():find("axe") or tool.Name:lower():find("shears")) then
									hum:EquipTool(tool)
									break
								end
							end
						end)
					end
				end)
				mod:clean(conn)
			end,
		})
	end

	-- =========================================================================
	-- 5. TrapDisabler (World)
	-- =========================================================================
	if worldCat and not hasModule(slinky, "TrapDisabler") then
		local rangeSlider
		local mod
		mod = worldCat:module("TrapDisabler", {
			about = "Disables or removes nearby enemy traps.",
			toggled = function(enabled)
				if not enabled then
					return
				end
				if RunLoops and RunLoops.BindToHeartbeat then
					local conn = RunLoops:BindToHeartbeat("PW_TrapDisabler", function()
						pcall(function()
							if not mod.enabled then
								return
							end
							local root = getLocalRoot(lplr, entitylib)
							if not root then
								return
							end
							for _, trap in ipairs(CollectionService:GetTagged("trap")) do
								if trap:IsA("BasePart") and (trap.Position - root.Position).Magnitude <= rangeSlider.value then
									trap.CanTouch = false
								end
							end
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
			end,
		})
		rangeSlider = mod:slider({ name = "Range", min = 5, max = 30, default = 16, suffix = "st" })
	end

	-- =========================================================================
	-- 6. Anti-AFK (Utility)
	-- =========================================================================
	if utilCat and not hasModule(slinky, "Anti-AFK") then
		local mod
		mod = utilCat:module("Anti-AFK", {
			about = "Prevents Roblox from kicking you for inactivity.",
			toggled = function(enabled)
				if not enabled or not lplr then
					return
				end
				local conn = lplr.Idled:Connect(function()
					if not mod.enabled then
						return
					end
					pcall(function()
						VirtualUser:CaptureController()
						VirtualUser:ClickButton2(Vector2.new())
					end)
				end)
				mod:clean(conn)
			end,
		})
	end

	-- =========================================================================
	-- 7. PickupRange (World)
	-- =========================================================================
	if worldCat and not hasModule(slinky, "PickupRange") then
		local rangeSlider
		local mod
		mod = worldCat:module("PickupRange", {
			about = "Pulls nearby dropped items toward you.",
			toggled = function(enabled)
				if not enabled then
					return
				end
				if RunLoops and RunLoops.BindToHeartbeat then
					local conn = RunLoops:BindToHeartbeat("PW_PickupRange", function()
						pcall(function()
							if not mod.enabled then
								return
							end
							local root = getLocalRoot(lplr, entitylib)
							if not root then
								return
							end
							local drops = Workspace:FindFirstChild("ItemDrops")
							if not drops then
								return
							end
							for _, item in ipairs(drops:GetChildren()) do
								if item:IsA("BasePart") and (item.Position - root.Position).Magnitude <= rangeSlider.value then
									item.CFrame = root.CFrame
								end
							end
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
			end,
		})
		rangeSlider = mod:slider({ name = "Range", min = 5, max = 30, default = 18, suffix = "st" })
	end

	-- =========================================================================
	-- 8. AutoPlay (Utility)
	-- =========================================================================
	if utilCat and not hasModule(slinky, "AutoPlay") then
		local delaySlider
		local mod
		mod = utilCat:module("AutoPlay", {
			about = "Automatically queues into a new match when the game ends.",
			toggled = function(enabled)
				if not enabled then
					return
				end
				local lastQueue = 0
				if RunLoops and RunLoops.BindToHeartbeat then
					local conn = RunLoops:BindToHeartbeat("PW_AutoPlay", function()
						pcall(function()
							if not mod.enabled then
								return
							end
							local now = os.clock()
							if now - lastQueue < delaySlider.value then
								return
							end
							local matchState = ReplicatedStorage:GetAttribute("MatchState")
							if matchState == 2 or matchState == "Post" then
								lastQueue = now
								local queueRemote = getRemote("rbxts_include", "node_modules", "@easy-games", "lobby", "out", "shared", "network", "JoinQueue")
								if queueRemote and queueRemote:IsA("RemoteEvent") then
									pcall(function()
										queueRemote:FireServer({ queueType = "bedwars_to1" })
									end)
								end
							end
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
			end,
		})
		delaySlider = mod:slider({ name = "Delay", min = 1, max = 10, default = 3, suffix = "s" })
	end

	-- =========================================================================
	-- 9. AutoToxic (Utility)
	-- =========================================================================
	if utilCat and not hasModule(slinky, "AutoToxic") then
		local ggToggle
		local mod
		mod = utilCat:module("AutoToxic", {
			about = "Sends a message in chat when a match ends.",
			toggled = function(enabled)
				if not enabled then
					return
				end
				local sent = false
				if RunLoops and RunLoops.BindToHeartbeat then
					local conn = RunLoops:BindToHeartbeat("PW_AutoToxic", function()
						pcall(function()
							if not mod.enabled then
								return
							end
							local matchState = ReplicatedStorage:GetAttribute("MatchState")
							if (matchState == 2 or matchState == "Post") and not sent then
								sent = true
								local chatRemote = getRemote("DefaultChatSystemChatEvents", "SayMessageRequest")
								if chatRemote and chatRemote:IsA("RemoteEvent") then
									pcall(function()
										chatRemote:FireServer(ggToggle.enabled and "gg" or "ez", "All")
									end)
								end
							elseif matchState ~= 2 and matchState ~= "Post" then
								sent = false
							end
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
			end,
		})
		ggToggle = mod:toggle({ name = "Polite GG", default = true })
	end

	-- =========================================================================
	-- 10. StaffDetector (Utility)
	-- =========================================================================
	if utilCat and not hasModule(slinky, "StaffDetector") then
		local mod
		mod = utilCat:module("StaffDetector", {
			about = "Warns you if a staff member joins the server.",
			toggled = function(enabled)
				if not enabled then
					return
				end
				local function checkPlayer(plr)
					pcall(function()
						if not mod.enabled or not plr or plr == lplr then
							return
						end
						local role = plr:GetRoleInGroup(5774246)
						if role and role ~= "Guest" and role ~= "Member" then
							warn("[StaffDetector] Staff detected:", plr.Name, role)
						end
					end)
				end
				for _, plr in ipairs(Players:GetPlayers()) do
					checkPlayer(plr)
				end
				local conn = Players.PlayerAdded:Connect(checkPlayer)
				mod:clean(conn)
			end,
		})
	end

	-- =========================================================================
	-- 11. ArmorSwitch (Inventory)
	-- =========================================================================
	if invCat and not hasModule(slinky, "ArmorSwitch") then
		local mod
		mod = invCat:module("ArmorSwitch", {
			about = "Automatically equips the best armor in your inventory.",
			toggled = function(enabled)
				if not enabled then
					return
				end
				local lastCheck = 0
				if RunLoops and RunLoops.BindToHeartbeat then
					local conn = RunLoops:BindToHeartbeat("PW_ArmorSwitch", function()
						pcall(function()
							if not mod.enabled then
								return
							end
							local now = os.clock()
							if now - lastCheck < 0.75 then
								return
							end
							lastCheck = now
							if type(bedwars.EquipBestArmor) == "function" then
								pcall(bedwars.EquipBestArmor)
							end
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
			end,
		})
	end

	-- =========================================================================
	-- 12. AutoBuy (Inventory)
	-- =========================================================================
	if invCat and not hasModule(slinky, "AutoBuy") then
		local armorToggle, swordToggle
		local mod
		mod = invCat:module("AutoBuy", {
			about = "Automatically purchases upgrades and gear when near a shop.",
			toggled = function(enabled)
				if not enabled then
					return
				end
				local lastBuy = 0
				if RunLoops and RunLoops.BindToHeartbeat then
					local conn = RunLoops:BindToHeartbeat("PW_AutoBuy", function()
						pcall(function()
							if not mod.enabled then
								return
							end
							local now = os.clock()
							if now - lastBuy < 0.5 then
								return
							end
							lastBuy = now
							if type(bedwars.AutoBuy) == "function" then
								pcall(bedwars.AutoBuy, { armor = armorToggle.enabled, sword = swordToggle.enabled })
							else
								local client = bedwars and bedwars.Client
								local buyRemote
								if client and type(client.Get) == "function" then
									local okGet, r = pcall(client.Get, client, "BedwarsPurchaseItem")
									if okGet then buyRemote = r end
								end
								if not buyRemote then
									buyRemote = getRemote("rbxts_include", "node_modules", "@rbxts", "net", "out", "_NetManaged", "BedwarsPurchaseItem")
								end
								if buyRemote then
									local function tryBuy(itemType)
										local payload = { shopItem = { itemType = itemType } }
										if type(buyRemote.CallServerAsync) == "function" then
											pcall(buyRemote.CallServerAsync, buyRemote, payload)
										elseif type(buyRemote.CallServer) == "function" then
											pcall(buyRemote.CallServer, buyRemote, payload)
										elseif buyRemote.IsA and buyRemote:IsA("RemoteFunction") then
											pcall(buyRemote.InvokeServer, buyRemote, payload)
										end
									end
									if armorToggle.enabled then tryBuy("leather_chestplate") end
									if swordToggle.enabled then tryBuy("stone_sword") end
								end
							end
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
			end,
		})
		armorToggle = mod:toggle({ name = "Buy Armor", default = true })
		swordToggle = mod:toggle({ name = "Buy Sword", default = true })
	end

	-- =========================================================================
	-- 13. AutoConsume (Inventory)
	-- =========================================================================
	if invCat and not hasModule(slinky, "AutoConsume") then
		local hpSlider
		local mod
		mod = invCat:module("AutoConsume", {
			about = "Automatically consumes healing items when below health threshold.",
			toggled = function(enabled)
				if not enabled then
					return
				end
				local lastUse = 0
				if RunLoops and RunLoops.BindToHeartbeat then
					local conn = RunLoops:BindToHeartbeat("PW_AutoConsume", function()
						pcall(function()
							if not mod.enabled then
								return
							end
							local now = os.clock()
							if now - lastUse < 0.5 then
								return
							end
							local hum = getLocalHumanoid(lplr, entitylib)
							if not hum or hum.Health <= 0 or hum.Health > hpSlider.value then
								return
							end
							lastUse = now
							if type(bedwars.ConsumeHeal) == "function" then
								pcall(bedwars.ConsumeHeal)
							end
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
			end,
		})
		hpSlider = mod:slider({ name = "Health %", min = 10, max = 95, default = 60, suffix = "%" })
	end

	-- =========================================================================
	-- 14. AutoHotbar (Inventory)
	-- =========================================================================
	if invCat and not hasModule(slinky, "AutoHotbar") then
		local mod
		mod = invCat:module("AutoHotbar", {
			about = "Organizes your hotbar slots automatically.",
			toggled = function(enabled)
				if not enabled then
					return
				end
				local lastSort = 0
				if RunLoops and RunLoops.BindToHeartbeat then
					local conn = RunLoops:BindToHeartbeat("PW_AutoHotbar", function()
						pcall(function()
							if not mod.enabled then
								return
							end
							local now = os.clock()
							if now - lastSort < 1.0 then
								return
							end
							lastSort = now
							if type(bedwars.SortHotbar) == "function" then
								pcall(bedwars.SortHotbar)
							end
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
			end,
		})
	end

	-- =========================================================================
	-- 15. FastDrop (Inventory)
	-- =========================================================================
	if invCat and not hasModule(slinky, "FastDrop") then
		local mod
		mod = invCat:module("FastDrop", {
			about = "Drops held items rapidly while holding Q.",
			toggled = function(enabled)
				if not enabled then
					return
				end
				local lastDrop = 0
				if RunLoops and RunLoops.BindToHeartbeat then
					local conn = RunLoops:BindToHeartbeat("PW_FastDrop", function()
						pcall(function()
							if not mod.enabled or not UserInputService:IsKeyDown(Enum.KeyCode.Q) then
								return
							end
							local now = os.clock()
							if now - lastDrop < 0.05 then
								return
							end
							lastDrop = now
							local dropRemote = getRemote("rbxts_include", "node_modules", "@easy-games", "game-core", "out", "shared", "network", "DropItem")
							if dropRemote and dropRemote:IsA("RemoteEvent") then
								pcall(function()
									dropRemote:FireServer()
								end)
							end
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
			end,
		})
	end
end

return WorldExtra
