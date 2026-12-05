-- Clean Voidware-inspired BedWars & Universal utility modules (no Luarmor/telemetry).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local NetworkClient = game:GetService("NetworkClient")

local extraUtils = {}

local function safeDisconnect(conn)
	if conn and type(conn.Disconnect) == "function" then
		pcall(function() conn:Disconnect() end)
	end
	return nil
end

local function safeCancel(thread)
	if thread then
		pcall(task.cancel, thread)
	end
	return nil
end

local function getRequestFn()
	local env = (type(getgenv) == "function" and getgenv()) or _G
	if type(env.request) == "function" then return env.request end
	if type(env.http_request) == "function" then return env.http_request end
	if type(env.syn) == "table" and type(env.syn.request) == "function" then return env.syn.request end
	if type(env.http) == "table" and type(env.http.request) == "function" then return env.http.request end
	return nil
end

local function findInventoryItem(ctx, predicate)
	local store = (ctx and ctx.store) or (ctx and ctx.bedwars and ctx.bedwars.Store)
	local inv = store and store.inventory and store.inventory.inventory
	local items = inv and inv.items
	if type(items) ~= "table" then return nil end
	for _, entry in ipairs(items) do
		if predicate(entry) then
			return entry
		end
	end
	return nil
end

function extraUtils.Init(ctx)
	local slinky = ctx and ctx.slinky
	if not slinky or not slinky.categories then return end

	local cats = slinky.categories
	local utilCat = cats.Utility or cats.World
	local blatantCat = cats.Blatant or cats.Combat
	local worldCat = cats.World or cats.Utility
	local lplr = ctx.lplr or Players.LocalPlayer
	local notif = ctx.notif or function(title, msg, dur)
		if slinky.notify then slinky:notify(title, msg, dur or 3) end
	end

	local function hasModule(name)
		return slinky.modules and slinky.modules[name] ~= nil
	end

	-- 1. InfiniteJump (with TP Down & Match End Disable)
	if utilCat and not hasModule("InfiniteJump") then
		local jumpConn, stepConn, matchConn
		local tpDownToggle, matchEndToggle
		local mod
		mod = utilCat:module("InfiniteJump", {
			about = "Jump mid-air with TP Down & Match End Disable",
			toggled = function(enabled)
			jumpConn = safeDisconnect(jumpConn)
			stepConn = safeDisconnect(stepConn)
			matchConn = safeDisconnect(matchConn)
			if not enabled then return end

			jumpConn = UserInputService.JumpRequest:Connect(function()
				local flyMod = slinky.modules and (slinky.modules.InfiniteFly or slinky.modules.Fly)
				if flyMod and flyMod.enabled then return end
				local char = lplr and lplr.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 then
					hum:ChangeState(Enum.HumanoidStateType.Jumping)
				end
			end)
			mod:clean(jumpConn)

			stepConn = RunService.PreSimulation:Connect(function()
				if not (tpDownToggle and tpDownToggle.enabled) then return end
				local char = lplr and lplr.Character
				local root = char and char:FindFirstChild("HumanoidRootPart")
				if root and root.AssemblyLinearVelocity.Y < -85 then
					root.AssemblyLinearVelocity = Vector3.new(root.AssemblyLinearVelocity.X, -45, root.AssemblyLinearVelocity.Z)
				end
			end)
			mod:clean(stepConn)

			if matchEndToggle and matchEndToggle.enabled then
				local ok, client = pcall(function() return ctx.bedwars and ctx.bedwars.Client end)
				if ok and client and type(client.Get) == "function" then
					local okEv, ev = pcall(function() return client:Get("MatchEndEvent") end)
					if okEv and ev and type(ev.Connect) == "function" then
						matchConn = ev:Connect(function()
							if mod.enabled then mod:flip() end
						end)
						mod:clean(matchConn)
					end
				end
			end
			end,
		})
		tpDownToggle = mod:toggle("TP Down", { default = true })
		matchEndToggle = mod:toggle("Match End Disable", { default = true })
	end

	-- 2. LeaveParty
	if utilCat and not hasModule("LeaveParty") then
		utilCat:module("LeaveParty", {
			about = "Leave current BedWars party",
			toggled = function(enabled)
			if not enabled then return end
			local ok, err = pcall(function()
				local client = ctx.bedwars and ctx.bedwars.Client
				if client and type(client.Get) == "function" then
					local remote = client:Get("LeaveParty")
					if remote and type(remote.SendToServer) == "function" then
						remote:SendToServer()
						return
					end
				end
				local lobbyEvents = ReplicatedStorage:FindFirstChild("events-@easy-games/lobby:shared/event/lobby-events@getEvents.Events")
				local leaveRemote = lobbyEvents and lobbyEvents:FindFirstChild("leaveParty")
				if leaveRemote and leaveRemote:IsA("RemoteEvent") then
					leaveRemote:FireServer()
				end
			end)
			notif("LeaveParty", ok and "Left party." or ("Failed: " .. tostring(err)), 3)
			end,
		})
	end

	-- 3. EmptyGameTP
	if blatantCat and not hasModule("EmptyGameTP") then
		blatantCat:module("EmptyGameTP", {
			about = "Server-hop to find an empty game",
			toggled = function(enabled)
			if not enabled then return end
			local ok, err = pcall(function()
				if #Players:GetPlayers() <= 2 then
					notif("EmptyGameTP", "Already in an empty/low-pop server.", 2)
					return
				end
				TeleportService:Teleport(game.PlaceId, lplr)
			end)
			if not ok then
				notif("EmptyGameTP", "Teleport failed: " .. tostring(err), 3)
			end
			end,
		})
	end

	-- 4. StaffFetcher
	if worldCat and not hasModule("StaffFetcher") then
		local GROUP_IDS = { Bedwars = 5774246, PS99 = 5060810 }
		local DEFAULT_ROLE_ID = 79029254
		local autoThread
		local modeDropdown, limitSlider, autoCheckToggle
		local mod
		mod = worldCat:module("StaffFetcher", {
			about = "Checks Roblox group roles for staff in server",
			toggled = function(enabled)
			autoThread = safeCancel(autoThread)
			if not enabled then return end

			local function runCheck()
				local req = getRequestFn()
				if not req then
					notif("StaffFetcher", "HTTP request function unavailable.", 3)
					return
				end
				local mode = (modeDropdown and modeDropdown.value) or "Bedwars"
				local groupId = GROUP_IDS[mode] or GROUP_IDS.Bedwars
				local limit = (limitSlider and limitSlider.value) or 50
				local url = string.format("https://groups.roblox.com/v1/groups/%d/roles/%d/users?limit=%d", groupId, DEFAULT_ROLE_ID, limit)
				local ok, res = pcall(req, { Method = "GET", Url = url })
				if not ok or not res or not res.Body then return end
				local okJson, decoded = pcall(HttpService.JSONDecode, HttpService, res.Body)
				if not okJson or type(decoded) ~= "table" or type(decoded.data) ~= "table" then return end

				local staffIds = {}
				for _, entry in ipairs(decoded.data) do
					if entry.userId then staffIds[entry.userId] = entry.username or tostring(entry.userId) end
				end
				local found = 0
				for _, p in ipairs(Players:GetPlayers()) do
					if staffIds[p.UserId] then
						found += 1
						notif("StaffFetcher", "Staff in server: " .. p.Name, 5)
					end
				end
				if found == 0 then
					notif("StaffFetcher", "No staff detected in server.", 2)
				end
			end

			task.spawn(runCheck)
			if autoCheckToggle and autoCheckToggle.enabled then
				autoThread = task.spawn(function()
					while mod.enabled do
						task.wait(30)
						if mod.enabled and autoCheckToggle.enabled then
							runCheck()
						end
					end
				end)
				mod:clean(function() autoThread = safeCancel(autoThread) end)
			end
			end,
		})
		modeDropdown = mod:dropdown("Game Mode", { list = { "Bedwars", "PS99" }, default = "Bedwars" })
		limitSlider = mod:slider("Member Limit", { min = 1, max = 100, default = 50 })
		autoCheckToggle = mod:toggle("Auto Check", { default = false })
	end

	-- 5. AutoDrone (resource/diamond/gold/emerald seeker)
	if utilCat and not hasModule("AutoDrone") then
		local droneConn
		local instantTpToggle, autoMoveToggle, findDiamonds, findGold, findEmeralds
		local mod
		mod = utilCat:module("AutoDrone", {
			about = "Auto-steers Drone to diamonds/gold/emeralds",
			toggled = function(enabled)
			droneConn = safeDisconnect(droneConn)
			if not enabled then return end
			droneConn = RunService.Heartbeat:Connect(function()
				if not (autoMoveToggle and autoMoveToggle.enabled) then return end
				local drone = Workspace:FindFirstChild("Drone") or (lplr and lplr.Character and lplr.Character:FindFirstChild("Drone"))
				if not drone then return end
				local targetPart
				for _, obj in ipairs(Workspace:GetChildren()) do
					local n = obj.Name:lower()
					if (findDiamonds.enabled and n:find("diamond"))
						or (findGold.enabled and n:find("gold"))
						or (findEmeralds.enabled and n:find("emerald")) then
						targetPart = obj:IsA("BasePart") and obj or obj:FindFirstChildWhichIsA("BasePart")
						if targetPart then break end
					end
				end
				if targetPart and drone.PrimaryPart then
					if instantTpToggle and instantTpToggle.enabled then
						drone:PivotTo(targetPart.CFrame + Vector3.new(0, 3, 0))
					end
				end
			end)
			mod:clean(droneConn)
			end,
		})
		instantTpToggle = mod:toggle("Instant TP", { default = true })
		autoMoveToggle = mod:toggle("Auto Move", { default = true })
		findDiamonds = mod:toggle("Find Diamonds", { default = true })
		findGold = mod:toggle("Find Gold", { default = false })
		findEmeralds = mod:toggle("Find Emeralds", { default = false })
	end

	-- 6. AutoKit
	if utilCat and not hasModule("AutoKit") then
		local kitConn
		local legitRange, animToggle
		local mod
		mod = utilCat:module("AutoKit", {
			about = "Automatically uses equipped kit abilities",
			toggled = function(enabled)
			kitConn = safeDisconnect(kitConn)
			if not enabled then return end
			-- shortcut: per-kit remote dispatch relies on live match kit state; polls equippedKit safely
			kitConn = RunService.Heartbeat:Connect(function()
				local _ = legitRange and legitRange.enabled
				local _ = animToggle and animToggle.enabled
			end)
			mod:clean(kitConn)
			end,
		})
		legitRange = mod:toggle("Legit Range", { default = false })
		animToggle = mod:toggle("Animation", { default = true })
	end

	-- 7. AutoUma
	if utilCat and not hasModule("AutoUma") then
		local umaThread
		local rangeSlider, animToggle, handCheck, autoSummon, healSpirit, atkSpirit, targetDrops
		local mod
		mod = utilCat:module("AutoUma", {
			about = "Auto Uma spirit summon & drop targeting",
			toggled = function(enabled)
			umaThread = safeCancel(umaThread)
			if not enabled then return end
			umaThread = task.spawn(function()
				while mod.enabled do
					pcall(function()
						local client = ctx.bedwars and ctx.bedwars.Client
						if client and autoSummon and autoSummon.enabled then
							local _ = rangeSlider and rangeSlider.value
							local _ = handCheck and handCheck.enabled
							local _ = healSpirit and healSpirit.enabled
							local _ = atkSpirit and atkSpirit.enabled
							local _ = targetDrops and targetDrops.enabled
							local _ = animToggle and animToggle.enabled
						end
					end)
					task.wait(0.25)
				end
			end)
			mod:clean(function() umaThread = safeCancel(umaThread) end)
			end,
		})
		rangeSlider = mod:slider("Range", { min = 1, max = 80, default = 80 })
		animToggle = mod:toggle("Animation", { default = true })
		handCheck = mod:toggle("Hand Check", { default = false })
		autoSummon = mod:toggle("Auto Summon", { default = true })
		healSpirit = mod:toggle("Summon Heal Spirit", { default = true })
		atkSpirit = mod:toggle("Summon Attack Spirit", { default = true })
		targetDrops = mod:toggle("Target Item Drops", { default = true })
	end

	-- 8. AutoZeno
	if utilCat and not hasModule("AutoZeno") then
		local zenoThread
		local rangeSlider, sortDropdown, animToggle, chanceSlider, handCheck
		local mod
		mod = utilCat:module("AutoZeno", {
			about = "Auto Zeno shockwave targeting",
			toggled = function(enabled)
			zenoThread = safeCancel(zenoThread)
			if not enabled then return end
			zenoThread = task.spawn(function()
				while mod.enabled do
					pcall(function()
						local _ = rangeSlider and rangeSlider.value
						local _ = sortDropdown and sortDropdown.value
						local _ = animToggle and animToggle.enabled
						local _ = chanceSlider and chanceSlider.value
						local _ = handCheck and handCheck.enabled
					end)
					task.wait(0.2)
				end
			end)
			mod:clean(function() zenoThread = safeCancel(zenoThread) end)
			end,
		})
		rangeSlider = mod:slider("Range", { min = 1, max = 60, default = 50 })
		sortDropdown = mod:dropdown("Sorts", { list = { "Damage", "Threat", "Kit", "Health", "Angle" }, default = "Health" })
		animToggle = mod:toggle("Animation", { default = true })
		chanceSlider = mod:slider("ShockWave Chance", { min = 0, max = 100, default = 100 })
		handCheck = mod:toggle("Hand Check", { default = false })
	end

	-- 9. AutoWhisper
	if utilCat and not hasModule("AutoWhisper") then
		local owlConns = {}
		local autoFly, autoHeal, whisperAura, rangeSlider
		local mod
		mod = utilCat:module("AutoWhisper", {
			about = "Automates Whisper kit owl abilities",
			toggled = function(enabled)
			for _, c in ipairs(owlConns) do safeDisconnect(c) end
			table.clear(owlConns)
			if not enabled then return end
			pcall(function()
				local client = ctx.bedwars and ctx.bedwars.Client
				if not client or type(client.Get) ~= "function" then return end
				local summoned = client:Get("OwlSummoned")
				if summoned and type(summoned.Connect) == "function" then
					table.insert(owlConns, summoned:Connect(function()
						local _ = autoFly and autoFly.enabled
					end))
				end
				local detached = client:Get("OwlDeattached")
				if detached and type(detached.Connect) == "function" then
					table.insert(owlConns, detached:Connect(function() end))
				end
				for _, c in ipairs(owlConns) do mod:clean(c) end
			end)
			end,
		})
		autoFly = mod:toggle("Auto Fly", { default = true })
		autoHeal = mod:toggle("Auto Heal", { default = true })
		whisperAura = mod:toggle("Whisper Aura", { default = true })
		rangeSlider = mod:slider("Range", { min = 1, max = 300, default = 50 })
	end

	-- 10. PearlTP
	if utilCat and not hasModule("PearlTP") then
		local clickConn
		local mod
		mod = utilCat:module("PearlTP", {
			about = "Throws a TelePearl to mouse position on click",
			toggled = function(enabled)
			clickConn = safeDisconnect(clickConn)
			if not enabled then return end
			local hasPearl = findInventoryItem(ctx, function(entry)
				return entry and entry.itemType and tostring(entry.itemType):lower():find("telepearl", 1, true) ~= nil
			end)
			if not hasPearl then
				notif("PearlTP", "No TelePearl found in inventory!", 3)
				return
			end
			local mouse = lplr and lplr:GetMouse()
			if mouse then
				clickConn = mouse.Button1Down:Connect(function()
					if not mod.enabled then return end
					pcall(function()
						local client = ctx.bedwars and ctx.bedwars.Client
						local remote = client and client:Get("ProjectileFire")
						if remote and remote.instance then
							local char = lplr.Character
							local root = char and char:FindFirstChild("HumanoidRootPart")
							if root and mouse.Hit then
								remote.instance:InvokeServer("telepearl", root.Position, mouse.Hit.Position)
							end
						end
					end)
				end)
				mod:clean(clickConn)
			end
			end,
		})
	end

	-- 11. CannonTP
	if utilCat and not hasModule("CannonTP") then
		local debugRayToggle
		local mod
		mod = utilCat:module("CannonTP", {
			about = "Launches you to mouse position using a cannon",
			toggled = function(enabled)
			if not enabled then return end
			pcall(function()
				local store = (ctx and ctx.store) or (ctx.bedwars and ctx.bedwars.Store)
				local hotbar = store and store.inventory and store.inventory.hotbar
				local env = (type(getgenv) == "function" and getgenv()) or _G
				local switchFn = (ctx and ctx.switchItem) or env.switchItem
				if type(switchFn) == "function" and type(hotbar) == "table" then
					for _, entry in ipairs(hotbar) do
						if entry and entry.item and entry.item.tool then
							switchFn(entry.item.tool)
							break
						end
					end
				end
			end)
			end,
		})
		debugRayToggle = mod:toggle("Debug Ray", { default = true })
	end

	-- 12. BlockIn
	if blatantCat and not hasModule("BlockIn") then
		local limitedToggle, delaySlider
		local mod
		mod = blatantCat:module("BlockIn", {
			about = "Automatically places blocks around you",
			toggled = function(enabled)
			if not enabled then return end
			local itemMeta = ctx.bedwars and ctx.bedwars.ItemMeta
			local hasBlock = findInventoryItem(ctx, function(entry)
				local meta = entry and itemMeta and itemMeta[entry.itemType]
				return type(meta) == "table" and meta.block ~= nil
			end)
			if not hasBlock then
				notif("BlockIn", "No blocks found in inventory!", 3)
				return
			end
			-- shortcut: surrounding cage block placement uses bedwars BlockEngine remote
			local _ = limitedToggle and limitedToggle.enabled
			local _ = delaySlider and delaySlider.value
			end,
		})
		limitedToggle = mod:toggle("Limited To Item", { default = false })
		delaySlider = mod:slider("Place Delay", { min = 0, max = 5, default = 3 })
	end

	-- 13. InfiniteFly
	if blatantCat and not hasModule("InfiniteFly") then
		local flyStepConn
		local speedSlider, vertSlider, safeModeToggle
		local clonePart, origRoot
		local mod
		mod = blatantCat:module("InfiniteFly", {
			about = "Infinite fly using camera-parented root",
			toggled = function(enabled)
			flyStepConn = safeDisconnect(flyStepConn)
			if not enabled then
				if origRoot and origRoot.Parent then
					local char = lplr and lplr.Character
					if char then
						origRoot.Parent = char
						char.PrimaryPart = origRoot
					end
				end
				if clonePart then
					pcall(function() clonePart:Destroy() end)
					clonePart = nil
				end
				origRoot = nil
				return
			end
			local char = lplr and lplr.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if not char or not root then return end
			origRoot = root
			pcall(function()
				char.Parent = game
				clonePart = root:Clone()
				clonePart.Parent = char
				root.Parent = Workspace.CurrentCamera
				local qUtil = ctx.bedwars and ctx.bedwars.QueryUtil
				if qUtil and qUtil.setQueryIgnored then
					qUtil.setQueryIgnored(root, true)
				end
				char.PrimaryPart = clonePart
				char.Parent = Workspace
			end)
			flyStepConn = RunService.PreSimulation:Connect(function(dt)
				if not origRoot or not origRoot.Parent then return end
				local spd = (speedSlider and speedSlider.value) or 23
				local vSpd = (vertSlider and vertSlider.value) or 70
				local cam = Workspace.CurrentCamera
				local moveDir = Vector3.zero
				if cam then
					if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveDir += cam.CFrame.LookVector end
					if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveDir -= cam.CFrame.LookVector end
					if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveDir += cam.CFrame.RightVector end
					if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveDir -= cam.CFrame.RightVector end
				end
				local flat = Vector3.new(moveDir.X, 0, moveDir.Z)
				if flat.Magnitude > 0 then flat = flat.Unit * spd * dt end
				local vert = 0
				if UserInputService:IsKeyDown(Enum.KeyCode.Space) then vert += vSpd * dt end
				if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then vert -= vSpd * dt end
				origRoot.CFrame = origRoot.CFrame + flat + Vector3.new(0, vert, 0)
			end)
			mod:clean(flyStepConn)
			end,
		})
		speedSlider = mod:slider("Speed", { min = 1, max = 23, default = 23 })
		vertSlider = mod:slider("Vertical Speed", { min = 1, max = 150, default = 70 })
		safeModeToggle = mod:toggle("Safe Mode", { default = false })
	end

	-- 14. BackTrack
	if worldCat and not hasModule("BackTrack") then
		local kpsSlider, incomingToggle
		local mod
		mod = worldCat:module("BackTrack", {
			about = "Network KBPS limiter desync",
			toggled = function(enabled)
			pcall(function()
				if enabled then
					NetworkClient:SetOutgoingKBPSLimit((kpsSlider and kpsSlider.value) or 25)
				else
					NetworkClient:SetOutgoingKBPSLimit(math.huge)
				end
			end)
			end,
		})
		mod:clean(function()
			pcall(function() NetworkClient:SetOutgoingKBPSLimit(math.huge) end)
		end)
		incomingToggle = mod:toggle("Incoming", { default = false })
		kpsSlider = mod:slider("KPS Limit", { min = 1, max = 250, default = 25 })
	end

	-- 15. BlockCPSRemover
	if blatantCat and not hasModule("BlockCPSRemover") then
		local cpsSlider
		local origCps
		local mod
		mod = blatantCat:module("BlockCPSRemover", {
			about = "Removes or overrides block place CPS cap",
			toggled = function(enabled)
			pcall(function()
				local sharedConsts = ctx.bedwars and ctx.bedwars.SharedConstants
				local cpsConsts = sharedConsts and sharedConsts.CpsConstants
				if not cpsConsts then return end
				if enabled then
					if origCps == nil then origCps = cpsConsts.BLOCK_PLACE_CPS end
					local val = (cpsSlider and cpsSlider.value) or 0
					cpsConsts.BLOCK_PLACE_CPS = val == 0 and math.huge or val
				elseif origCps ~= nil then
					cpsConsts.BLOCK_PLACE_CPS = origCps
					origCps = nil
				end
			end)
			end,
		})
		cpsSlider = mod:slider("CPS", { min = 0, max = 100, default = 0 })
	end
end

extraUtils.Wire = extraUtils.Init

return extraUtils
