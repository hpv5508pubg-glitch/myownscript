-- Ported Pistonware List A Combat & Utility modules:
-- SilentAim, HitFix, TargetStrafe, SpinBot, Desync, Invisible, Blink,
-- Disabler, AnimDisabler, AntiRagdoll, AutoSuffocate, AutoVoidDrop, AutoGamble, Panic.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")

local function isAliveRoot(entitylib)
	if not (entitylib and entitylib.isAlive and entitylib.character) then
		return nil
	end
	local root = entitylib.character.RootPart
	local hum = entitylib.character.Humanoid
	if root and hum and hum.Health > 0 then
		return root, hum
	end
	return nil
end

local function isGuiOpen(bedwars, slinky)
	if slinky and slinky.menuOpen then
		return true
	end
	if bedwars and bedwars.AppController and bedwars.UILayers then
		local ok, open = pcall(function()
			return bedwars.AppController:isLayerOpen(bedwars.UILayers.MAIN)
		end)
		if ok and open then
			return true
		end
	end
	return false
end

local function getItem(store, name)
	local inv = store and store.inventory
	local items = inv and inv.inventory and inv.inventory.items
	if type(items) ~= "table" then
		return nil
	end
	for _, item in ipairs(items) do
		if item and item.itemType == name then
			return item
		end
	end
	return nil
end

local function getWool(store)
	local inv = store and store.inventory
	local items = inv and inv.inventory and inv.inventory.items
	if type(items) ~= "table" then
		return nil
	end
	for _, item in ipairs(items) do
		if item and type(item.itemType) == "string" and item.itemType:find("wool") then
			return item.itemType
		end
	end
	return nil
end

return {
	Init = function(ctx)
		local slinky = ctx.slinky
		if not (slinky and slinky.categories and slinky.modules) then
			return
		end
		local combat = slinky.categories.Combat
		local blatant = slinky.categories.Blatant or combat
		local utility = slinky.categories.Utility or blatant
		local entitylib = ctx.entitylib
		local bedwars = ctx.bedwars or {}
		local store = ctx.store or {}
		local remotes = ctx.remotes or {}
		local lplr = ctx.lplr or Players.LocalPlayer

		-- 1. SilentAim
		if combat and not slinky.modules.SilentAim then
			shared.__SarHub_SilentAim = shared.__SarHub_SilentAim or {
				active = false,
				targetPos = nil,
				origin = nil,
				source = nil,
			}
			local silentAim
			local modeOpt, methodOpt, rangeOpt, wallcheckOpt, autoFireOpt
			local oldNamecall, oldRay
			local generation = 0

			silentAim = combat:module("SilentAim", {
				about = "Redirects rays/aim toward the closest target in range.",
				toggled = function(on)
					generation += 1
					if on then
						local hasHooks = type(checkcaller) == "function" and type(getcallingscript) == "function"
						if hasHooks and methodOpt.value == "Ray" and type(hookfunction) == "function" then
							local okHook, prev = pcall(hookfunction, Ray.new, function(origin, direction)
								if checkcaller() then
									return oldRay(origin, direction)
								end
								if entitylib and isAliveRoot(entitylib) then
									local ent = entitylib["Entity" .. modeOpt.value]
										and entitylib["Entity" .. modeOpt.value]({
											Range = rangeOpt.value,
											Wallcheck = wallcheckOpt.enabled or nil,
											Part = "Head",
											Origin = origin,
											Players = true,
										})
									if ent and ent.Head then
										direction = (ent.Head.Position - origin).Unit * direction.Magnitude
									end
								end
								return oldRay(origin, direction)
							end)
							if okHook then
								oldRay = prev
							end
						elseif hasHooks and type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
							local okHook, prev = pcall(hookmetamethod, game, "__namecall", function(...)
								if getnamecallmethod() ~= methodOpt.value or checkcaller() then
									return oldNamecall(...)
								end
								local self, args = ..., { select(2, ...) }
								if self == Workspace and methodOpt.value == "Raycast" and typeof(args[1]) == "Vector3" and typeof(args[2]) == "Vector3" then
									local ent = entitylib and entitylib["Entity" .. modeOpt.value]
										and entitylib["Entity" .. modeOpt.value]({
											Range = rangeOpt.value,
											Wallcheck = wallcheckOpt.enabled or nil,
											Part = "Head",
											Origin = args[1],
											Players = true,
										})
									if ent and ent.Head then
										args[2] = (ent.Head.Position - args[1]).Unit * args[2].Magnitude
									end
								end
								return oldNamecall(self, unpack(args))
							end)
							if okHook then
								oldNamecall = prev
							end
						end

						local gen = generation
						task.spawn(function()
							while silentAim.enabled and generation == gen do
								if autoFireOpt.enabled and not isGuiOpen(bedwars, slinky) and entitylib and isAliveRoot(entitylib) then
									local cam = Workspace.CurrentCamera
									local origin = cam and cam.CFrame.Position or entitylib.character.RootPart.Position
									local fn = entitylib["Entity" .. modeOpt.value]
									local ent = fn and fn({
										Range = rangeOpt.value,
										Wallcheck = wallcheckOpt.enabled or nil,
										Part = "Head",
										Origin = origin,
										Players = true,
									})
									if ent and type(mouse1click) == "function" then
										pcall(mouse1click)
									end
								end
								task.wait(0.05)
							end
						end)
					else
						if shared.__SarHub_SilentAim then
							shared.__SarHub_SilentAim.active = false
							shared.__SarHub_SilentAim.targetPos = nil
							shared.__SarHub_SilentAim.origin = nil
						end
						if oldRay and type(hookfunction) == "function" then
							pcall(hookfunction, Ray.new, oldRay)
							oldRay = nil
						end
						if oldNamecall and type(hookmetamethod) == "function" then
							pcall(hookmetamethod, game, "__namecall", oldNamecall)
							oldNamecall = nil
						end
					end
				end,
			})
			modeOpt = silentAim:dropdown("Mode", { choices = { "Mouse", "Position" } })
			methodOpt = silentAim:dropdown("Method", { choices = { "Raycast", "Ray", "FindPartOnRayWithIgnoreList" } })
			rangeOpt = silentAim:slider("Range", { min = 10, max = 500, default = 120 })
			wallcheckOpt = silentAim:toggle("Wallcheck", { default = true })
			autoFireOpt = silentAim:toggle("AutoFire", { default = false })
		end

		-- 2. HitFix
		if combat and not slinky.modules.HitFix then
			local hitFix
			local unqueried = {}

			local function skipQuery(obj)
				if not (obj and obj:IsA("BasePart")) then
					return
				end
				if lplr and lplr.Character and obj:IsDescendantOf(lplr.Character) then
					return
				end
				if obj.CanQuery and not unqueried[obj] then
					unqueried[obj] = true
					pcall(function()
						obj.CanQuery = false
					end)
				end
			end

			local function restoreQuery()
				for obj in pairs(unqueried) do
					if obj and obj.Parent then
						pcall(function()
							obj.CanQuery = true
						end)
					end
				end
				table.clear(unqueried)
			end

			hitFix = combat:module("HitFix", {
				about = "Makes your sword hits land more reliably.",
				toggled = function(on)
					local swordCtrl = bedwars.SwordController
					if swordCtrl and type(swordCtrl.swingSwordAtMouse) == "function" and type(debug) == "table" and type(debug.setconstant) == "function" then
						local ok = pcall(function()
							debug.setconstant(swordCtrl.swingSwordAtMouse, 23, on and "raycast" or "Raycast")
							if bedwars.QueryUtil and type(debug.setupvalue) == "function" then
								debug.setupvalue(swordCtrl.swingSwordAtMouse, 4, on and bedwars.QueryUtil or Workspace)
							end
						end)
						if ok then
							return
						end
					end
					if not on then
						restoreQuery()
						return
					end
					hitFix:clean(Workspace.DescendantAdded:Connect(function(obj)
						if hitFix.enabled then
							skipQuery(obj)
						end
					end))
					for _, obj in ipairs(Workspace:GetDescendants()) do
						skipQuery(obj)
					end
				end,
			})
		end

		-- 3. TargetStrafe
		if blatant and not slinky.modules.TargetStrafe then
			local targetStrafe
			local searchRangeOpt, strafeRangeOpt, yFactorOpt, wallcheckOpt
			local rayCheck = RaycastParams.new()
			rayCheck.RespectCanCollide = true
			local ctrlModule, currentState

			targetStrafe = blatant:module("TargetStrafe", {
				about = "Circles around the nearest target while you move.",
				info = function()
					return strafeRangeOpt and tostring(strafeRangeOpt.value) or nil
				end,
				toggled = function(on)
					if on then
						if not ctrlModule then
							pcall(function()
								ctrlModule = require(lplr.PlayerScripts:WaitForChild("PlayerModule")).controls
							end)
						end
						local old = ctrlModule and ctrlModule.moveFunction
						if type(old) ~= "function" then
							ctrlModule = nil
							return
						end
						local state = { Active = true, Previous = old }
						currentState = state
						local ang, oldent = 0, nil
						state.Hook = function(self, vec, face)
							if not state.Active or not entitylib or not isAliveRoot(entitylib) then
								return old(self, vec, face)
							end
							local ent = not UserInputService:IsKeyDown(Enum.KeyCode.S) and entitylib.EntityPosition({
								Range = searchRangeOpt.value,
								Wallcheck = wallcheckOpt.enabled,
								Part = "RootPart",
								Players = true,
							})
							if ent and ent.RootPart then
								local root = entitylib.character.RootPart
								local targetPos = ent.RootPart.Position
								local localPos = root.Position
								rayCheck.FilterDescendantsInstances = { lplr.Character, Workspace.CurrentCamera, ent.Character }
								local flymod = slinky.modules.Fly
								if (flymod and flymod.enabled) or Workspace:Raycast(targetPos, Vector3.new(0, -70, 0), rayCheck) then
									if ent ~= oldent then
										ang = math.deg(select(2, CFrame.lookAt(targetPos, localPos):ToEulerAnglesYXZ()))
									end
									local yOff = math.abs(localPos.Y - targetPos.Y) * (yFactorOpt.value / 100)
									local entityPos = Vector3.new(targetPos.X, localPos.Y, targetPos.Z)
									local newPos = entityPos + (CFrame.Angles(0, math.rad(ang), 0).LookVector * math.max(1, strafeRangeOpt.value - yOff))
									local factor = 0
									if (localPos - newPos).Magnitude < 3 then
										factor = 8 - math.min((localPos - newPos).Magnitude, 3)
									end
									ang = (ang + 4 + factor) % 360
									oldent = ent
									local dir = (newPos - localPos)
									if dir.Magnitude > 0.01 then
										return old(self, dir.Unit * math.max(vec.Magnitude, 1), face)
									end
								end
							end
							return old(self, vec, face)
						end
						ctrlModule.moveFunction = state.Hook
						targetStrafe:clean(function()
							state.Active = false
							if ctrlModule and ctrlModule.moveFunction == state.Hook then
								ctrlModule.moveFunction = state.Previous
							end
							if currentState == state then
								currentState = nil
							end
						end)
					end
				end,
			})
			searchRangeOpt = targetStrafe:slider("Search Range", { min = 4, max = 30, default = 18 })
			strafeRangeOpt = targetStrafe:slider("Strafe Range", { min = 2, max = 18, default = 8 })
			yFactorOpt = targetStrafe:slider("Y Factor", { min = 0, max = 100, default = 25 })
			wallcheckOpt = targetStrafe:toggle("Wallcheck", { default = false })
		end

		-- 4. SpinBot
		if blatant and not slinky.modules.SpinBot then
			local spinBot
			local modeOpt, speedOpt, xOpt, yOpt, zOpt
			local angularVelocity

			spinBot = blatant:module("SpinBot", {
				about = "Makes your character spin around in circles.",
				toggled = function(on)
					if on then
						spinBot:clean(RunService.PreSimulation:Connect(function()
							local root, hum = isAliveRoot(entitylib)
							if not root then
								return
							end
							if modeOpt.value == "RotVelocity" then
								local orig = root.AssemblyAngularVelocity
								hum.AutoRotate = false
								root.AssemblyAngularVelocity = Vector3.new(
									xOpt.enabled and speedOpt.value or orig.X,
									yOpt.enabled and speedOpt.value or orig.Y,
									zOpt.enabled and speedOpt.value or orig.Z
								)
							elseif modeOpt.value == "CFrame" then
								local val = math.rad((tick() * (20 * speedOpt.value)) % 360)
								local x, y, z = root.CFrame:ToOrientation()
								root.CFrame = CFrame.new(root.Position) * CFrame.Angles(
									xOpt.enabled and val or x,
									yOpt.enabled and val or y,
									zOpt.enabled and val or z
								)
							elseif angularVelocity then
								angularVelocity.Parent = root
								angularVelocity.MaxTorque = Vector3.new(
									xOpt.enabled and math.huge or 0,
									yOpt.enabled and math.huge or 0,
									zOpt.enabled and math.huge or 0
								)
								angularVelocity.AngularVelocity = Vector3.new(speedOpt.value, speedOpt.value, speedOpt.value)
							end
						end))
					else
						local _, hum = isAliveRoot(entitylib)
						if hum and modeOpt.value == "RotVelocity" then
							hum.AutoRotate = true
						end
						if angularVelocity then
							angularVelocity.Parent = nil
						end
					end
				end,
			})
			modeOpt = spinBot:dropdown("Mode", {
				choices = { "CFrame", "RotVelocity", "BodyMover" },
				changed = function(val)
					if angularVelocity then
						angularVelocity:Destroy()
						angularVelocity = nil
					end
					if val == "BodyMover" then
						angularVelocity = Instance.new("BodyAngularVelocity")
					end
				end,
			})
			speedOpt = spinBot:slider("Speed", { min = 1, max = 100, default = 40 })
			xOpt = spinBot:toggle("Spin X", { default = false })
			yOpt = spinBot:toggle("Spin Y", { default = true })
			zOpt = spinBot:toggle("Spin Z", { default = false })
		end

		-- 5. Desync
		if blatant and not slinky.modules.Desync then
			local desync
			local hookFn
			local heldPos

			desync = blatant:module("Desync", {
				about = "Hides your real position from other players.",
				toggled = function(on)
					if on then
						if type(raknet) == "table" and type(raknet.add_send_hook) == "function" then
							hookFn = function(packet)
								if packet and packet.AsArray and packet.AsArray[1] == 0x1b and type(buffer) == "table" then
									local data = packet.AsBuffer
									buffer.writeu32(data, 1, 0xFFFFFFFF)
									packet:SetData(data)
								end
							end
							pcall(raknet.add_send_hook, hookFn)
						else
							local root = isAliveRoot(entitylib)
							heldPos = root and root.CFrame or nil
							desync:clean(RunService.PreSimulation:Connect(function()
								local r = isAliveRoot(entitylib)
								if r and heldPos then
									r.AssemblyLinearVelocity = Vector3.zero
								end
							end))
						end
					else
						if hookFn and type(raknet) == "table" and type(raknet.remove_send_hook) == "function" then
							pcall(raknet.remove_send_hook, hookFn)
						end
						hookFn = nil
						heldPos = nil
					end
				end,
			})
		end

		-- 6. Invisible
		if blatant and not slinky.modules.Invisible then
			local invisible
			local oldcf
			local animtrack
			local bindKey

			invisible = blatant:module("Invisible", {
				about = "Turns you invisible.",
				toggled = function(on)
					if on then
						local root, hum = isAliveRoot(entitylib)
						if hum then
							local animator = hum:FindFirstChildOfClass("Animator")
							if animator then
								local anim = Instance.new("Animation")
								anim.AnimationId = "rbxassetid://181526230"
								pcall(function()
									animtrack = animator:LoadAnimation(anim)
									animtrack.Priority = Enum.AnimationPriority.Action4
									animtrack:Play()
								end)
								anim:Destroy()
							end
						end
						bindKey = HttpService:GenerateGUID(true)
						RunService:BindToRenderStep(bindKey, 0, function()
							local r = isAliveRoot(entitylib)
							if r and oldcf then
								r.CFrame = oldcf
								if animtrack then
									pcall(function()
										animtrack:AdjustWeight(0.001)
									end)
								end
							end
						end)
						invisible:clean(function()
							if bindKey then
								pcall(RunService.UnbindFromRenderStep, RunService, bindKey)
								bindKey = nil
							end
						end)
						invisible:clean(RunService.Heartbeat:Connect(function()
							local r, h = isAliveRoot(entitylib)
							if r and h then
								local isR15 = h.RigType == Enum.HumanoidRigType.R15
								local cf = r.CFrame - Vector3.new(0, h.HipHeight + (r.Size.Y / 2) - 1, 0)
								oldcf = r.CFrame
								r.CFrame = cf * CFrame.Angles(math.rad(isR15 and 180 or 90), 0, 0)
								if animtrack then
									pcall(function()
										animtrack:AdjustWeight(100)
									end)
								end
							end
						end))
					else
						if animtrack then
							pcall(function()
								animtrack:Stop()
								animtrack:Destroy()
							end)
							animtrack = nil
						end
						local r = isAliveRoot(entitylib)
						if r and oldcf then
							r.CFrame = oldcf
						end
						oldcf = nil
					end
				end,
			})
		end

		-- 7. Blink
		if utility and not slinky.modules.Blink then
			local blink
			local typeOpt, autoSendOpt, sendThresholdOpt
			local generation = 0
			local oldphys, oldsend

			blink = utility:module("Blink", {
				about = "Freezes you in place for others, then jumps you ahead.",
				info = function()
					return typeOpt and (typeOpt.value == "All" and "All" or "Movement") or nil
				end,
				toggled = function(on)
					generation += 1
					if on then
						if type(setfflag) ~= "function" then
							return
						end
						local teleported = false
						if lplr then
							blink:clean(lplr.OnTeleport:Connect(function()
								pcall(setfflag, "PhysicsSenderMaxBandwidthBps", "38760")
								pcall(setfflag, "DataSenderRate", "60")
								teleported = true
							end))
						end
						local gen = generation
						task.spawn(function()
							while blink.enabled and not teleported and generation == gen do
								local physicsrate = "0"
								local senderrate = typeOpt.value == "All" and "-1" or "60"
								if autoSendOpt.enabled and tick() % (sendThresholdOpt.value + 0.1) > sendThresholdOpt.value then
									physicsrate, senderrate = "38760", "60"
								end
								if physicsrate ~= oldphys or senderrate ~= oldsend then
									pcall(setfflag, "PhysicsSenderMaxBandwidthBps", physicsrate)
									pcall(setfflag, "DataSenderRate", senderrate)
									oldphys, oldsend = physicsrate, senderrate
								end
								task.wait(0.03)
							end
						end)
					else
						if type(setfflag) == "function" then
							pcall(setfflag, "PhysicsSenderMaxBandwidthBps", "38760")
							pcall(setfflag, "DataSenderRate", "60")
						end
						oldphys, oldsend = nil, nil
					end
				end,
			})
			typeOpt = blink:dropdown("Type", { choices = { "Movement Only", "All" } })
			autoSendOpt = blink:toggle("Auto send", { default = false })
			sendThresholdOpt = blink:slider("Send threshold", { min = 0.05, max = 1, default = 0.3, decimal = 100 })
		end

		-- 8. Disabler
		if utility and not slinky.modules.Disabler then
			local disabler
			local function applyDisabler(char)
				local hum = char and (char.Humanoid or char:FindFirstChildOfClass("Humanoid"))
				if not hum then
					return
				end
				pcall(function()
					hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
					hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
				end)
			end
			disabler = utility:module("Disabler", {
				about = "Makes movement modules work more reliably.",
				toggled = function(on)
					if on then
						if entitylib and entitylib.Events and entitylib.Events.LocalAdded then
							disabler:clean(entitylib.Events.LocalAdded:Connect(applyDisabler))
						end
						if entitylib and entitylib.isAlive then
							applyDisabler(entitylib.character)
						end
					end
				end,
			})
		end

		-- 9. AnimDisabler
		if utility and not slinky.modules.AnimDisabler then
			local animDisabler
			local animChar, animHum, animator

			animDisabler = utility:module("AnimDisabler", {
				about = "Disables all your animations completely.",
				toggled = function(on)
					if on then
						animDisabler:clean(RunService.Heartbeat:Connect(function()
							local char = lplr and lplr.Character
							if not char then
								return
							end
							if char ~= animChar or not animator or animator.Parent ~= animHum or animHum.Parent ~= char then
								animChar, animHum, animator = char, nil, nil
								local hum = char:FindFirstChildOfClass("Humanoid")
								if not hum then
									return
								end
								animHum = hum
								animator = hum:FindFirstChildOfClass("Animator")
								if not animator then
									return
								end
							end
							for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
								track:Stop()
							end
						end))
					else
						animChar, animHum, animator = nil, nil, nil
						local char = lplr and lplr.Character
						local animate = char and char:FindFirstChild("Animate")
						if animate then
							pcall(function()
								animate.Disabled = true
								animate.Disabled = false
							end)
						end
					end
				end,
			})
		end

		-- 10. AntiRagdoll
		if utility and not slinky.modules.AntiRagdoll then
			local antiRagdoll
			antiRagdoll = utility:module("AntiRagdoll", {
				about = "Stops you from getting knocked into a ragdoll.",
				toggled = function(on)
					local _, hum = isAliveRoot(entitylib)
					if hum then
						pcall(hum.SetStateEnabled, hum, Enum.HumanoidStateType.FallingDown, not on)
					end
					if on and entitylib and entitylib.Events and entitylib.Events.LocalAdded then
						antiRagdoll:clean(entitylib.Events.LocalAdded:Connect(function(char)
							if char and char.Humanoid then
								pcall(char.Humanoid.SetStateEnabled, char.Humanoid, Enum.HumanoidStateType.FallingDown, false)
							end
						end))
					end
				end,
			})
		end

		-- 11. AutoSuffocate
		if utility and not slinky.modules.AutoSuffocate then
			local autoSuffocate
			local rangeOpt, limitItemOpt
			local targetResults = {}

			local function fixPosition(pos)
				if bedwars.BlockController and bedwars.BlockController.getBlockPosition then
					return bedwars.BlockController:getBlockPosition(pos) * 3
				end
				return Vector3.new(math.round(pos.X / 3) * 3, math.round(pos.Y / 3) * 3, math.round(pos.Z / 3) * 3)
			end

			autoSuffocate = utility:module("AutoSuffocate", {
				about = "Boxes in nearby players who are already half walled in.",
				toggled = function(on)
					if not on then
						return
					end
					task.spawn(function()
						while autoSuffocate.enabled do
							local hand = (store.selectedHand and store.selectedHand()) or store.hand
							local item = (hand and hand.toolType == "block" and hand.tool and hand.tool.Name)
								or (not limitItemOpt.enabled and getWool(store))
							if item and entitylib and entitylib.AllPosition and bedwars.placeBlock then
								local plrs = entitylib.AllPosition({
									Part = "RootPart",
									Range = rangeOpt.value,
									Players = true,
									Cache = true,
									Output = targetResults,
								})
								for _, ent in ipairs(plrs) do
									if ent.RootPart and ent.Head then
										local needPlaced = {}
										for _, norm in ipairs(Enum.NormalId:GetEnumItems()) do
											local side = Vector3.fromNormalId(norm)
											if side.Y == 0 then
												local bpos = fixPosition(ent.RootPart.Position + side * 2)
												table.insert(needPlaced, bpos)
											end
										end
										if #needPlaced > 0 then
											table.insert(needPlaced, fixPosition(ent.Head.Position))
											table.insert(needPlaced, fixPosition(ent.RootPart.Position - Vector3.new(0, 1, 0)))
											for _, pos in ipairs(needPlaced) do
												pcall(task.spawn, bedwars.placeBlock, pos, item)
												break
											end
										end
									end
								end
							end
							task.wait(0.09)
						end
					end)
				end,
			})
			rangeOpt = autoSuffocate:slider("Range", { min = 1, max = 20, default = 20 })
			limitItemOpt = autoSuffocate:toggle("Limit to Items", { default = true })
		end

		-- 12. AutoVoidDrop
		if utility and not slinky.modules.AutoVoidDrop then
			local autoVoidDrop
			local owlCheckOpt, autoResetOpt

			autoVoidDrop = utility:module("AutoVoidDrop", {
				about = "Drops your resources when you fall into the void.",
				toggled = function(on)
					if not on then
						return
					end
					task.spawn(function()
						while autoVoidDrop.enabled and store.matchState == 0 do
							task.wait(0.1)
						end
						if not autoVoidDrop.enabled then
							return
						end
						local lowestpoint = -80
						if type(store.blocks) == "table" then
							local minY = math.huge
							for _, v in pairs(store.blocks) do
								if v and v.Position and v.Size then
									local pt = (v.Position.Y - (v.Size.Y / 2)) - 50
									if pt < minY then
										minY = pt
									end
								end
							end
							if minY < math.huge then
								lowestpoint = minY
							end
						end
						while autoVoidDrop.enabled do
							local root = isAliveRoot(entitylib)
							if root and root.Position.Y < lowestpoint
								and ((lplr.Character and lplr.Character:GetAttribute("InflatedBalloons")) or 0) <= 0
								and not getItem(store, "balloon") then
								if not owlCheckOpt.enabled or not root:FindFirstChild("OwlLiftForce") then
									local dropped = false
									for _, name in ipairs({ "iron", "diamond", "emerald", "gold" }) do
										local item = getItem(store, name)
										if item and bedwars.Client and remotes.DropItem then
											dropped = true
											pcall(function()
												local res = bedwars.Client:Get(remotes.DropItem):CallServer({
													item = item.tool,
													amount = item.amount,
												})
												if res then
													res:SetAttribute("ClientDropTime", tick() + 100)
												end
											end)
										end
									end
									if dropped and autoResetOpt.enabled and bedwars.Client and remotes.ResetCharacter then
										pcall(function()
											bedwars.Client:Get(remotes.ResetCharacter):SendToServer()
										end)
									end
								end
							end
							task.wait(0.1)
						end
					end)
				end,
			})
			owlCheckOpt = autoVoidDrop:toggle("Owl check", { default = true })
			autoResetOpt = autoVoidDrop:toggle("Auto Reset", { default = true })
		end

		-- 13. AutoGamble
		if utility and not slinky.modules.AutoGamble then
			local autoGamble
			local tried = {}

			autoGamble = utility:module("AutoGamble", {
				about = "Opens your crates for you one at a time.",
				toggled = function(on)
					if not on then
						return
					end
					if bedwars.Client then
						pcall(function()
							local ns = bedwars.Client:GetNamespace("RewardCrate")
							if ns then
								autoGamble:clean(ns:Get("CrateOpened"):Connect(function(data)
									if data and data.openingPlayer == lplr then
										local itemType = data.reward and data.reward.itemType
										if slinky.notif then
											slinky:notif("AutoGamble", "Won " .. tostring(itemType or "unknown"), 5)
										end
									end
								end))
							end
						end)
					end
					task.spawn(function()
						while autoGamble.enabled do
							local altar = bedwars.CrateAltarController
							if altar and altar.activeCrates and not altar.activeCrates[1] then
								local crateMeta = bedwars.CrateMeta or {}
								for crateType in pairs(crateMeta) do
									if os.clock() - (tried[crateType] or -math.huge) >= 60 then
										tried[crateType] = os.clock()
										pcall(altar.pickCrate, altar, crateType, 1)
										task.wait(1.2)
										local crates = altar.activeCrates[1]
										if crates then
											for idx = #crates, 1, -1 do
												local c = crates[idx]
												local owner = c and c.attributes and c.attributes.owner
												if owner == nil or owner == (lplr and lplr.UserId) then
													pcall(altar.requestOpenCrate, altar, c.attributes.crateId, 1)
													break
												end
											end
										end
										break
									end
								end
							end
							task.wait(1)
						end
					end)
				end,
			})
		end

		-- 14. Panic
		if utility and not slinky.modules.Panic then
			utility:module("Panic", {
				about = "Turns off every module that is currently on.",
				toggled = function(on)
					if on then
						local list = slinky.eachModule and slinky:eachModule() or slinky.modules
						for _, v in pairs(list) do
							if v and v.enabled and v.flip then
								pcall(v.flip, v, true, true)
							end
						end
					end
				end,
			})
		end
	end,
}
