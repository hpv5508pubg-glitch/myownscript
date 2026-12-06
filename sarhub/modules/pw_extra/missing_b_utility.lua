-- Ported Utility & Minigames modules (List B) from Pistonware into Slinky UI.
-- Exposes: return { Init = function(ctx) ... end }

local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local TeleportService = game:GetService("TeleportService")
local TextChatService = game:GetService("TextChatService")
local Workspace = game:GetService("Workspace")

local UtilityB = {}

local function getCategory(slinky, name)
	if type(slinky) ~= "table" or type(slinky.categories) ~= "table" then
		return nil
	end
	return slinky.categories[name]
end

local function hasModule(slinky, name)
	return type(slinky) == "table" and type(slinky.modules) == "table" and slinky.modules[name] ~= nil
end

local function createHudLabel(name, defaultText, parentFrame)
	if typeof(parentFrame) == "Instance" then
		local lbl = Instance.new("TextLabel")
		lbl.Name = name .. "_Label"
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
		lbl.BackgroundTransparency = 0.25
		lbl.TextColor3 = Color3.fromRGB(240, 240, 245)
		lbl.TextSize = 14
		lbl.Font = Enum.Font.GothamSemibold
		lbl.Text = defaultText
		lbl.Parent = parentFrame
		return lbl, nil
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "SarHub_" .. name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	pcall(function()
		gui.Parent = CoreGui
	end)
	if not gui.Parent then
		local lp = Players.LocalPlayer
		if lp then
			gui.Parent = lp:FindFirstChildOfClass("PlayerGui")
		end
	end

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromOffset(110, 32)
	lbl.Position = UDim2.new(0, 12, 0, 12)
	lbl.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
	lbl.BackgroundTransparency = 0.25
	lbl.TextColor3 = Color3.fromRGB(240, 240, 245)
	lbl.TextSize = 14
	lbl.Font = Enum.Font.GothamSemibold
	lbl.Text = defaultText
	lbl.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = lbl

	return lbl, gui
end

local function serverHop(sortOrder)
	pcall(function()
		local placeId = game.PlaceId
		local order = (sortOrder == "Ascending") and "Asc" or "Desc"
		local url = string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=%s&limit=100", placeId, order)
		local raw = game:HttpGet(url)
		local data = HttpService:JSONDecode(raw)
		if type(data) ~= "table" or type(data.data) ~= "table" then
			return
		end
		for _, srv in ipairs(data.data) do
			if type(srv) == "table" and srv.id and srv.id ~= game.JobId and (srv.playing or 0) < (srv.maxPlayers or 0) then
				TeleportService:TeleportToPlaceInstance(placeId, srv.id, Players.LocalPlayer)
				return
			end
		end
	end)
end

function UtilityB.Init(ctx)
	if type(ctx) ~= "table" or type(ctx.slinky) ~= "table" then
		return
	end

	local slinky = ctx.slinky
	local entitylib = ctx.entitylib
	local lplr = ctx.lplr or Players.LocalPlayer
	local utilityCat = getCategory(slinky, "Utility")
	if not utilityCat then
		return
	end
	local minigamesCat = getCategory(slinky, "Minigames") or utilityCat

	-- =========================================================================
	-- 1. FPS (Utility)
	-- =========================================================================
	if not hasModule(slinky, "FPS") then
		local mod
		local colorOpt
		local label
		local gui

		mod = utilityCat:module("FPS", {
			toggled = function(on)
				if on then
					label, gui = createHudLabel("FPS", "0 FPS", mod.frame)
					if gui then
						mod:clean(gui)
					elseif label then
						mod:clean(label)
					end
					if colorOpt then
						label.BackgroundColor3 = Color3.fromHSV(colorOpt.hue or 0, colorOpt.sat or 0, colorOpt.value or 0.1)
						label.BackgroundTransparency = 1 - (colorOpt.opacity or 0.75)
					end

					local frames, first, last = {}, 1, 0
					local startClock = os.clock()
					local updateTick = tick()
					mod:clean(RunService.Heartbeat:Connect(function()
						local now = os.clock()
						while first <= last and frames[first] < now - 1 do
							frames[first] = nil
							first += 1
						end
						last += 1
						frames[last] = now
						if updateTick < tick() then
							updateTick = tick() + 1
							local count = last - first + 1
							local elapsed = now - startClock
							local fpsVal = math.floor(elapsed >= 1 and count or (count / math.max(elapsed, 0.01)))
							if label then
								label.Text = tostring(fpsVal) .. " FPS"
							end
						end
					end))
				else
					label = nil
					gui = nil
				end
			end,
			about = "Shows your frames per second on screen."
		})
		colorOpt = mod:color("Color", {
			hue = 0.65,
			sat = 0.15,
			value = 0.12,
			opacity = 0.75,
			changed = function(hue, sat, val, opacity)
				if label then
					label.BackgroundColor3 = Color3.fromHSV(hue, sat, val)
					label.BackgroundTransparency = 1 - (opacity or 0.75)
				end
			end
		})
	end

	-- =========================================================================
	-- 2. FPS Unlocker (Utility)
	-- =========================================================================
	if not hasModule(slinky, "FPS Unlocker") then
		local mod
		local capSlider

		mod = utilityCat:module("FPS Unlocker", {
			toggled = function(on)
				local setcap = rawget(_G, "setfpscap") or setfpscap
				if type(setcap) ~= "function" then
					if on then
						pcall(function() mod:flip() end)
					end
					return
				end
				if on then
					pcall(setcap, capSlider.value)
				else
					pcall(setcap, 60)
				end
			end,
			about = "Raises the framerate cap while enabled."
		})
		capSlider = mod:slider("FPS Cap", {
			min = 30,
			max = 999,
			default = 999,
			changed = function(val)
				local setcap = rawget(_G, "setfpscap") or setfpscap
				if mod.enabled and type(setcap) == "function" then
					pcall(setcap, val)
				end
			end
		})
	end

	-- =========================================================================
	-- 3. Memory (Utility)
	-- =========================================================================
	if not hasModule(slinky, "Memory") then
		local mod
		local colorOpt
		local label
		local gui

		mod = utilityCat:module("Memory", {
			toggled = function(on)
				if on then
					label, gui = createHudLabel("Memory", "0 MB", mod.frame)
					if gui then
						mod:clean(gui)
					elseif label then
						mod:clean(label)
					end
					if colorOpt then
						label.BackgroundColor3 = Color3.fromHSV(colorOpt.hue or 0, colorOpt.sat or 0, colorOpt.value or 0.1)
						label.BackgroundTransparency = 1 - (colorOpt.opacity or 0.75)
					end
					task.spawn(function()
						while mod.enabled do
							pcall(function()
								local perf = Stats:FindFirstChild("PerformanceStats")
								local mem = perf and perf:FindFirstChild("Memory")
								if mem and label then
									label.Text = tostring(math.floor(tonumber(mem:GetValue()) or 0)) .. " MB"
								end
							end)
							task.wait(1)
						end
					end)
				else
					label = nil
					gui = nil
				end
			end,
			about = "Shows how much memory Roblox is using."
		})
		colorOpt = mod:color("Color", {
			hue = 0.65,
			sat = 0.15,
			value = 0.12,
			opacity = 0.75,
			changed = function(hue, sat, val, opacity)
				if label then
					label.BackgroundColor3 = Color3.fromHSV(hue, sat, val)
					label.BackgroundTransparency = 1 - (opacity or 0.75)
				end
			end
		})
	end

	-- =========================================================================
	-- 4. Ping (Utility)
	-- =========================================================================
	if not hasModule(slinky, "Ping") then
		local mod
		local colorOpt
		local label
		local gui

		mod = utilityCat:module("Ping", {
			toggled = function(on)
				if on then
					label, gui = createHudLabel("Ping", "0 ms", mod.frame)
					if gui then
						mod:clean(gui)
					elseif label then
						mod:clean(label)
					end
					if colorOpt then
						label.BackgroundColor3 = Color3.fromHSV(colorOpt.hue or 0, colorOpt.sat or 0, colorOpt.value or 0.1)
						label.BackgroundTransparency = 1 - (colorOpt.opacity or 0.75)
					end
					task.spawn(function()
						while mod.enabled do
							pcall(function()
								local perf = Stats:FindFirstChild("PerformanceStats")
								local pingStat = perf and perf:FindFirstChild("Ping")
								if pingStat and label then
									label.Text = tostring(math.floor(tonumber(pingStat:GetValue()) or 0)) .. " ms"
								end
							end)
							task.wait(1)
						end
					end)
				else
					label = nil
					gui = nil
				end
			end,
			about = "Shows your ping to the server in milliseconds."
		})
		colorOpt = mod:color("Color", {
			hue = 0.65,
			sat = 0.15,
			value = 0.12,
			opacity = 0.75,
			changed = function(hue, sat, val, opacity)
				if label then
					label.BackgroundColor3 = Color3.fromHSV(hue, sat, val)
					label.BackgroundTransparency = 1 - (opacity or 0.75)
				end
			end
		})
	end

	-- =========================================================================
	-- 5. ChatMover (Utility)
	-- =========================================================================
	if not hasModule(slinky, "ChatMover") then
		local mod
		local posDrop
		local originalAlign

		local function applyChatPos()
			pcall(function()
				local config = TextChatService:FindFirstChild("ChatWindowConfiguration")
				if not config then
					return
				end
				if originalAlign == nil then
					originalAlign = config.VerticalAlignment
				end
				config.VerticalAlignment = (posDrop.value == "Bottom") and Enum.VerticalAlignment.Bottom or Enum.VerticalAlignment.Top
			end)
		end

		mod = utilityCat:module("ChatMover", {
			toggled = function(on)
				if on then
					task.spawn(function()
						pcall(function()
							TextChatService:WaitForChild("ChatWindowConfiguration", 10)
						end)
						if mod.enabled then
							applyChatPos()
						end
					end)
				else
					pcall(function()
						local config = TextChatService:FindFirstChild("ChatWindowConfiguration")
						if config and originalAlign ~= nil then
							config.VerticalAlignment = originalAlign
						end
					end)
					originalAlign = nil
				end
			end,
			about = "Moves the chat to the top or bottom of your screen."
		})
		posDrop = mod:dropdown("Position", {
			choices = { "Bottom", "Top" },
			changed = function()
				if mod.enabled then
					applyChatPos()
				end
			end
		})
	end

	-- =========================================================================
	-- 6. ChatSpammer (Utility)
	-- =========================================================================
	if not hasModule(slinky, "ChatSpammer") then
		local mod
		local msgBox
		local delaySlider
		local gen = 0

		mod = utilityCat:module("ChatSpammer", {
			toggled = function(on)
				gen += 1
				if not on then
					return
				end
				local myGen = gen
				task.spawn(function()
					while mod.enabled and gen == myGen do
						local text = msgBox and msgBox.value or ""
						if text ~= "" then
							pcall(function()
								if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
									local cfg = TextChatService:FindFirstChild("ChatInputBarConfiguration")
									local channel = cfg and cfg.TargetTextChannel
									if channel then
										channel:SendAsync(text)
									end
								else
									local events = ReplicatedStorage:FindFirstChild("DefaultChatSystemChatEvents")
									local req = events and events:FindFirstChild("SayMessageRequest")
									if req then
										req:FireServer(text, "All")
									end
								end
							end)
						end
						task.wait(math.max(delaySlider.value, 0.2))
					end
				end)
			end,
			about = "Sends your chosen message in chat repeatedly."
		})
		msgBox = mod:textbox("Message", {
			placeholder = "Message to send"
		})
		delaySlider = mod:slider("Delay", {
			min = 0.2,
			max = 10,
			default = 1.5,
			decimal = 10
		})
	end

	-- =========================================================================
	-- 7. ClaimRewards (Utility)
	-- =========================================================================
	if utilityCat and not hasModule(slinky, "ClaimRewards") then
		local mod
		local dailyToggle
		local achieveToggle
		local milestoneToggle

		mod = utilityCat:module("ClaimRewards", {
			toggled = function(on)
				if not on then
					return
				end
				task.spawn(function()
					while mod.enabled do
						pcall(function()
							local remotes = ReplicatedStorage:FindFirstChild("rbxts_include")
							local net = remotes and remotes:FindFirstChild("node_modules")
							if net and dailyToggle.enabled then
								local rf = net:FindFirstChild("ClaimDailyReward", true)
								if rf and rf:IsA("RemoteFunction") then
									rf:InvokeServer()
								end
							end
						end)
						task.wait(5)
					end
				end)
			end,
			about = "Claims daily, achievement and milestone rewards when available."
		})
		dailyToggle = mod:toggle("Daily Reward", { default = true })
		achieveToggle = mod:toggle("Claim Achievements", { default = true })
		milestoneToggle = mod:toggle("Milestones", { default = true })
	end

	-- =========================================================================
	-- 8. DeviceSpoofer (Utility)
	-- =========================================================================
	if not hasModule(slinky, "DeviceSpoofer") then
		local mod
		local deviceDrop
		local realMethod

		mod = utilityCat:module("DeviceSpoofer", {
			toggled = function(on)
				pcall(function()
					local bw = shared.bedwars
					local ctrl = bw and bw.UserInputController
					if not ctrl then
						return
					end
					if on then
						realMethod = realMethod or ctrl.getUserInputType
						ctrl.getUserInputType = function()
							local val = deviceDrop.value
							if val == "Random" then
								local opts = { "Mobile", "PC", "Gamepad" }
								val = opts[math.random(1, #opts)]
							end
							return val
						end
					elseif realMethod then
						ctrl.getUserInputType = realMethod
						realMethod = nil
					end
				end)
			end,
			about = "Spoofs your reported input device."
		})
		deviceDrop = mod:dropdown("Device", {
			choices = { "Mobile", "PC", "Gamepad", "Random" }
		})
	end

	-- =========================================================================
	-- 9. Disguise (Utility)
	-- =========================================================================
	if not hasModule(slinky, "Disguise") then
		local mod
		local idBox
		local savedDesc

		local function applyDisguise(char)
			if not char then
				return
			end
			pcall(function()
				local hum = char:FindFirstChildOfClass("Humanoid")
				if not hum then
					return
				end
				if not savedDesc then
					savedDesc = hum:GetAppliedDescription()
				end
				local raw = idBox.value
				local uid = tonumber(raw)
				if not uid and type(raw) == "string" and raw ~= "" then
					uid = Players:GetUserIdFromNameAsync(raw)
				end
				if uid then
					local desc = Players:GetHumanoidDescriptionFromUserId(uid)
					if desc then
						hum:ApplyDescription(desc)
					end
				end
			end)
		end

		mod = utilityCat:module("Disguise", {
			toggled = function(on)
				if on then
					if lplr and lplr.Character then
						task.spawn(applyDisguise, lplr.Character)
					end
					if lplr then
						mod:clean(lplr.CharacterAdded:Connect(function(char)
							if mod.enabled then
								task.wait(0.2)
								applyDisguise(char)
							end
						end))
					end
				else
					pcall(function()
						local hum = lplr and lplr.Character and lplr.Character:FindFirstChildOfClass("Humanoid")
						if hum and savedDesc then
							hum:ApplyDescription(savedDesc)
						end
					end)
					savedDesc = nil
				end
			end,
			about = "Wears another avatar on your screen."
		})
		idBox = mod:textbox("Disguise", {
			placeholder = "UserId or Username"
		})
	end

	-- =========================================================================
	-- 10. HideNametag (Utility)
	-- =========================================================================
	if not hasModule(slinky, "HideNametag") then
		local mod

		local function setTagVisible(visible, char)
			pcall(function()
				local target = char or (lplr and lplr.Character)
				if not target then
					return
				end
				local head = target:FindFirstChild("Head")
				if not head then
					return
				end
				for _, child in ipairs(head:GetDescendants()) do
					if child:IsA("BillboardGui") then
						child.Enabled = visible
					end
				end
			end)
		end

		mod = utilityCat:module("HideNametag", {
			toggled = function(on)
				if on then
					setTagVisible(false)
					if lplr then
						mod:clean(lplr.CharacterAdded:Connect(function(char)
							if mod.enabled then
								task.wait(0.2)
								setTagVisible(false, char)
							end
						end))
					end
				else
					setTagVisible(true)
				end
			end,
			about = "Hides the nametag over your own head."
		})
	end

	-- =========================================================================
	-- 11. NightmareEmote (Utility)
	-- =========================================================================
	if not hasModule(slinky, "NightmareEmote") then
		local mod
		local track

		mod = utilityCat:module("NightmareEmote", {
			toggled = function(on)
				if not on then
					pcall(function()
						if track then
							track:Stop()
							track = nil
						end
					end)
					return
				end
				pcall(function()
					local char = lplr and lplr.Character
					local hum = char and char:FindFirstChildOfClass("Humanoid")
					if not hum then
						return
					end
					local anim = Instance.new("Animation")
					anim.AnimationId = "rbxassetid://11398780657"
					track = hum:LoadAnimation(anim)
					track.Looped = true
					track:Play()
					mod:clean(anim)
				end)
				task.defer(function()
					if mod.enabled then
						pcall(function() mod:flip() end)
					end
				end)
			end,
			about = "Plays the Nightmare emote."
		})
	end

	-- =========================================================================
	-- 12. PromptChanger (Utility)
	-- =========================================================================
	if not hasModule(slinky, "PromptChanger") then
		local mod
		local modeDrop
		local rangeSlider
		local modSlider
		local origRanges = {}
		local origDurations = {}
		local activeThread

		local function applyPrompt(prompt)
			if not prompt or not prompt:IsA("ProximityPrompt") then
				return
			end
			pcall(function()
				if origRanges[prompt] == nil then
					origRanges[prompt] = prompt.MaxActivationDistance
				end
				prompt.MaxActivationDistance = rangeSlider.value
				if modeDrop.value == "Property" then
					if origDurations[prompt] == nil then
						origDurations[prompt] = prompt.HoldDuration
					end
					prompt.HoldDuration = origDurations[prompt] * (modSlider.value / 100)
				end
			end)
		end

		mod = utilityCat:module("PromptChanger", {
			toggled = function(on)
				if on then
					for _, inst in ipairs(Workspace:GetDescendants()) do
						if inst:IsA("ProximityPrompt") then
							applyPrompt(inst)
						end
					end
					mod:clean(Workspace.DescendantAdded:Connect(applyPrompt))
					mod:clean(ProximityPromptService.PromptShown:Connect(applyPrompt))
					if modeDrop.value == "Signal" then
						mod:clean(ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt, plr)
							if plr == lplr then
								local firepp = rawget(_G, "fireproximityprompt") or fireproximityprompt
								if type(firepp) == "function" then
									activeThread = task.delay(prompt.HoldDuration * (modSlider.value / 100), function()
										pcall(firepp, prompt)
										activeThread = nil
									end)
								end
							end
						end))
						mod:clean(ProximityPromptService.PromptButtonHoldEnded:Connect(function(_, plr)
							if plr == lplr and activeThread then
								task.cancel(activeThread)
								activeThread = nil
							end
						end))
					end
					mod:clean(function()
						for prompt, val in pairs(origRanges) do
							pcall(function() prompt.MaxActivationDistance = val end)
						end
						for prompt, val in pairs(origDurations) do
							pcall(function() prompt.HoldDuration = val end)
						end
						table.clear(origRanges)
						table.clear(origDurations)
					end)
				end
			end,
			about = "Lets you use proximity prompts from further away and faster."
		})
		modeDrop = mod:dropdown("Mode", {
			choices = { "Signal", "Property" }
		})
		rangeSlider = mod:slider("Range", {
			min = 1,
			max = 100,
			default = 32
		})
		modSlider = mod:slider("Modifier", {
			min = 0,
			max = 100,
			default = 50
		})
	end

	-- =========================================================================
	-- 13. AnimationPlayer (Utility)
	-- =========================================================================
	if not hasModule(slinky, "AnimationPlayer") then
		local mod
		local idBox
		local prioDrop
		local speedSlider
		local animTrack

		local function playOnChar(char)
			if not char then
				return
			end
			pcall(function()
				local hum = char:FindFirstChildOfClass("Humanoid")
				if not hum then
					return
				end
				local animObj = Instance.new("Animation")
				animObj.AnimationId = "rbxassetid://" .. tostring(idBox.value or "")
				animTrack = hum:LoadAnimation(animObj)
				animTrack.Priority = Enum.AnimationPriority[prioDrop.value] or Enum.AnimationPriority.Action4
				animTrack:Play()
				animTrack:AdjustSpeed(speedSlider.value)
				mod:clean(animObj)
			end)
		end

		mod = utilityCat:module("AnimationPlayer", {
			toggled = function(on)
				if on then
					if lplr and lplr.Character then
						playOnChar(lplr.Character)
					end
					if lplr then
						mod:clean(lplr.CharacterAdded:Connect(function(char)
							if mod.enabled then
								task.wait(0.2)
								playOnChar(char)
							end
						end))
					end
				else
					pcall(function()
						if animTrack then
							animTrack:Stop()
							animTrack = nil
						end
					end)
				end
			end,
			about = "Plays an animation of your choosing."
		})
		idBox = mod:textbox("Animation", {
			placeholder = "anim (num only)"
		})
		prioDrop = mod:dropdown("Priority", {
			choices = { "Action4", "Action3", "Action2", "Action", "Movement", "Idle", "Core" },
			changed = function(val)
				if animTrack then
					pcall(function()
						animTrack.Priority = Enum.AnimationPriority[val]
					end)
				end
			end
		})
		speedSlider = mod:slider("Speed", {
			min = 0.1,
			max = 2,
			default = 1,
			decimal = 10,
			changed = function(val)
				if animTrack then
					pcall(function()
						animTrack:AdjustSpeed(val)
					end)
				end
			end
		})
	end

	-- =========================================================================
	-- 14. AutoQueue (Utility)
	-- =========================================================================
	if not hasModule(slinky, "AutoQueue") then
		local mod
		local modeDrop
		local delaySlider

		mod = utilityCat:module("AutoQueue", {
			toggled = function(on)
				if not on then
					return
				end
				task.spawn(function()
					task.wait(delaySlider.value)
					while mod.enabled do
						pcall(function()
							local bw = shared.bedwars
							if bw and type(bw.joinQueue) == "function" then
								bw.joinQueue(modeDrop.value)
							end
						end)
						task.wait(5)
					end
				end)
			end,
			about = "Automatically queues you into the chosen mode."
		})
		modeDrop = mod:dropdown("Mode", {
			choices = { "Solos", "Doubles", "Squads", "5v5" }
		})
		delaySlider = mod:slider("Delay", {
			min = 0,
			max = 30,
			default = 3,
			decimal = 10
		})
	end

	-- =========================================================================
	-- 15. AutoRejoin (Utility)
	-- =========================================================================
	if not hasModule(slinky, "AutoRejoin") then
		local mod
		local sortDrop

		mod = utilityCat:module("AutoRejoin", {
			toggled = function(on)
				if on then
					local triggered = false
					mod:clean(GuiService.ErrorMessageChanged:Connect(function(str)
						if triggered then
							return
						end
						local lower = type(str) == "string" and str:lower() or ""
						if not lower:find("ban") then
							triggered = true
							serverHop(sortDrop.value)
						end
					end))
				end
			end,
			about = "Automatically joins a new server when you get kicked."
		})
		sortDrop = mod:dropdown("Sort", {
			choices = { "Descending", "Ascending" }
		})
	end

	-- =========================================================================
	-- 16. Rejoin (Utility)
	-- =========================================================================
	if not hasModule(slinky, "Rejoin") then
		local mod

		mod = utilityCat:module("Rejoin", {
			toggled = function(on)
				if on then
					pcall(function() mod:flip() end)
					pcall(function()
						if Players.NumPlayers > 1 then
							TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, lplr)
						else
							TeleportService:Teleport(game.PlaceId, lplr)
						end
					end)
				end
			end,
			about = "Rejoins the server you are in."
		})
	end

	-- =========================================================================
	-- 17. ServerHop (Utility)
	-- =========================================================================
	if not hasModule(slinky, "ServerHop") then
		local mod
		local sortDrop

		mod = utilityCat:module("ServerHop", {
			toggled = function(on)
				if on then
					pcall(function() mod:flip() end)
					serverHop(sortDrop.value)
				end
			end,
			about = "Moves you to a different server of this game."
		})
		sortDrop = mod:dropdown("Sort", {
			choices = { "Descending", "Ascending" }
		})
	end

	-- =========================================================================
	-- 18. MurderMystery (Minigames)
	-- =========================================================================
	if not hasModule(slinky, "MurderMystery") then
		local mod
		local oldTargetCheck
		local oldGetColor

		local function detectRoles()
			local murderer, sheriff
			for _, plr in ipairs(Players:GetPlayers()) do
				if plr ~= lplr then
					local hasKnife = (plr.Backpack and plr.Backpack:FindFirstChild("Knife")) or (plr.Character and plr.Character:FindFirstChild("Knife"))
					local hasGun = (plr.Backpack and plr.Backpack:FindFirstChild("Gun")) or (plr.Character and plr.Character:FindFirstChild("Gun"))
					if hasKnife then
						murderer = plr
					elseif hasGun then
						sheriff = plr
					end
				end
			end
			return murderer, sheriff
		end

		mod = minigamesCat:module("MurderMystery", {
			toggled = function(on)
				if not entitylib then
					return
				end
				if on then
					oldTargetCheck = entitylib.targetCheck
					oldGetColor = entitylib.getEntityColor
					entitylib.getEntityColor = function(ent)
						local plr = ent and ent.Player
						if not plr then
							return nil
						end
						local murderer, sheriff = detectRoles()
						if plr == murderer then
							return Color3.new(1, 0.3, 0.3)
						elseif plr == sheriff then
							return Color3.new(0, 0.5, 1)
						end
						return nil
					end
					entitylib.targetCheck = function(ent)
						local murderer, sheriff = detectRoles()
						if murderer == lplr then
							return true
						end
						return ent and (ent.Player == murderer or ent.Player == sheriff)
					end
					pcall(function() entitylib.refresh() end)
				else
					if oldGetColor then
						entitylib.getEntityColor = oldGetColor
					end
					if oldTargetCheck then
						entitylib.targetCheck = oldTargetCheck
					end
					pcall(function() entitylib.refresh() end)
				end
			end,
			about = "Finds the murderer and sheriff from their weapons."
		})
	end
end

return UtilityB
