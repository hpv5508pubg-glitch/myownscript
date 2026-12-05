-- Ported Pistonware List A Movement & Utility modules:
-- TestFly, Jesus, Swim, Gravity, Parkour, Freecam,
-- MouseTP, MissileTP, RavenTP, AutoBalloon, AutoCobalt, AutoZephyr.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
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

return {
	Init = function(ctx)
		local slinky = ctx.slinky
		if not (slinky and slinky.categories and slinky.modules) then
			return
		end
		local blatant = slinky.categories.Blatant or slinky.categories.Combat
		local utility = slinky.categories.Utility or blatant
		local entitylib = ctx.entitylib
		local bedwars = ctx.bedwars or {}
		local store = ctx.store or {}
		local remotes = ctx.remotes or {}
		local lplr = ctx.lplr or Players.LocalPlayer

		-- 1. TestFly
		if blatant and not slinky.modules.TestFly then
			local testFly
			local modeOpt, speedOpt, vertOpt
			local up, down = 0, 0

			testFly = blatant:module("TestFly", {
				about = "Lets you fly using experimental flight modes.",
				info = function()
					return modeOpt and modeOpt.value or nil
				end,
				toggled = function(on)
					if not on then
						up, down = 0, 0
						return
					end
					testFly:clean(UserInputService.InputBegan:Connect(function(input)
						if UserInputService:GetFocusedTextBox() then
							return
						end
						if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
							up = 1
						elseif input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.ButtonL2 then
							down = -1
						end
					end))
					testFly:clean(UserInputService.InputEnded:Connect(function(input)
						if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
							up = 0
						elseif input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.ButtonL2 then
							down = 0
						end
					end))
					testFly:clean(RunService.PreSimulation:Connect(function(dt)
						local root, hum = isAliveRoot(entitylib)
						if not root then
							return
						end
						local moveDir = hum.MoveDirection * speedOpt.value
						local vy = (up + down) * vertOpt.value
						if modeOpt.value == "Bounce" and vy == 0 then
							vy = math.sin(tick() * 14) * 18
						elseif modeOpt.value == "Jump" and up > 0 then
							hum.Jump = true
						end
						root.AssemblyLinearVelocity = Vector3.new(moveDir.X, vy, moveDir.Z)
						if modeOpt.value == "Vertical" then
							root.CFrame = root.CFrame + Vector3.new(0, vy * dt, 0)
						end
					end))
				end,
			})
			modeOpt = testFly:dropdown("Mode", { choices = { "Heatseeker", "Bounce", "Vertical", "Jump" } })
			speedOpt = testFly:slider("Speed", { min = 10, max = 120, default = 24 })
			vertOpt = testFly:slider("Vertical Speed", { min = 10, max = 100, default = 30 })
		end

		-- 2. Jesus
		if blatant and not slinky.modules.Jesus then
			local jesus
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Include

			jesus = blatant:module("Jesus", {
				about = "Lets you walk on water as if it were solid ground.",
				toggled = function(on)
					if not on then
						return
					end
					local terrain = Workspace:FindFirstChildWhichIsA("Terrain")
					if not terrain then
						return
					end
					params.FilterDescendantsInstances = { terrain }
					local platform = Instance.new("Part")
					platform.CanQuery = false
					platform.Anchored = true
					platform.Size = Vector3.one
					platform.Transparency = 1
					platform.Parent = Workspace.CurrentCamera or Workspace
					jesus:clean(platform)
					jesus:clean(RunService.PreSimulation:Connect(function()
						local root, hum = isAliveRoot(entitylib)
						if not root then
							return
						end
						local dist = (root.Size.Y / 2) + hum.HipHeight + math.abs(root.AssemblyLinearVelocity.Y * 0.032)
						local ray = Workspace:Raycast(root.Position, Vector3.new(0, -dist, 0), params)
						if ray and ray.Material == Enum.Material.Water then
							platform.CFrame = CFrame.new(ray.Position)
						else
							platform.CFrame = CFrame.new(10000, 10000, 10000)
						end
					end))
				end,
			})
		end

		-- 3. Swim
		if blatant and not slinky.modules.Swim then
			local swim
			local lastpos = Region3.new(Vector3.zero, Vector3.zero)

			swim = blatant:module("Swim", {
				about = "Lets you swim through the air as if it were water.",
				toggled = function(on)
					local terrain = Workspace:FindFirstChildWhichIsA("Terrain")
					if not terrain then
						return
					end
					if on then
						swim:clean(RunService.PreSimulation:Connect(function()
							local root, hum = isAliveRoot(entitylib)
							if not root then
								return
							end
							local moving = hum.MoveDirection ~= Vector3.zero
							local space = UserInputService:IsKeyDown(Enum.KeyCode.Space)
							local factor = (moving or space) and Vector3.new(6, 6, 6) or Vector3.new(2, 1, 2)
							local pos = root.Position - Vector3.new(0, 1, 0)
							local newpos = Region3.new(pos - factor, pos + factor):ExpandToGrid(4)
							pcall(terrain.ReplaceMaterial, terrain, lastpos, 4, Enum.Material.Water, Enum.Material.Air)
							pcall(terrain.FillRegion, terrain, newpos, 4, Enum.Material.Water)
							lastpos = newpos
						end))
					elseif lastpos then
						pcall(terrain.ReplaceMaterial, terrain, lastpos, 4, Enum.Material.Water, Enum.Material.Air)
					end
				end,
			})
		end

		-- 4. Gravity
		if utility and not slinky.modules.Gravity then
			local gravity
			local modeOpt, amountOpt
			local changed, oldGrav = false, nil

			gravity = utility:module("Gravity", {
				about = "Lowers gravity so you fall more slowly.",
				info = function()
					return amountOpt and tostring(amountOpt.value) or nil
				end,
				toggled = function(on)
					if on then
						if modeOpt.value == "Workspace" then
							oldGrav = Workspace.Gravity
							Workspace.Gravity = amountOpt.value
							gravity:clean(Workspace:GetPropertyChangedSignal("Gravity"):Connect(function()
								if changed then
									return
								end
								changed = true
								oldGrav = Workspace.Gravity
								Workspace.Gravity = amountOpt.value
								changed = false
							end))
						else
							gravity:clean(RunService.PreSimulation:Connect(function(dt)
								local root, hum = isAliveRoot(entitylib)
								if root and hum.FloorMaterial == Enum.Material.Air then
									local delta = Vector3.new(0, dt * (Workspace.Gravity - amountOpt.value), 0)
									if modeOpt.value == "Impulse" then
										root:ApplyImpulse(delta * root.AssemblyMass)
									else
										root.AssemblyLinearVelocity += delta
									end
								end
							end))
						end
					elseif oldGrav then
						Workspace.Gravity = oldGrav
						oldGrav = nil
					end
				end,
			})
			modeOpt = gravity:dropdown("Mode", { choices = { "Workspace", "Velocity", "Impulse" } })
			amountOpt = gravity:slider("Gravity", {
				min = 0,
				max = 192,
				default = 60,
				changed = function(val)
					if gravity.enabled and modeOpt.value == "Workspace" then
						changed = true
						Workspace.Gravity = val
						changed = false
					end
				end,
			})
		end

		-- 5. Parkour
		if utility and not slinky.modules.Parkour then
			local parkour
			parkour = utility:module("Parkour", {
				about = "Jumps for you automatically as you run off an edge.",
				toggled = function(on)
					if not on then
						return
					end
					local oldfloor
					parkour:clean(RunService.RenderStepped:Connect(function()
						local _, hum = isAliveRoot(entitylib)
						if hum then
							local mat = hum.FloorMaterial
							if mat == Enum.Material.Air and oldfloor and oldfloor ~= Enum.Material.Air then
								hum.Jump = true
							end
							oldfloor = mat
						end
					end))
				end,
			})
		end

		-- 6. Freecam
		if utility and not slinky.modules.Freecam then
			local freecam
			local speedOpt
			local randomKey = HttpService:GenerateGUID(false)
			local camModule, oldGetSubject

			freecam = utility:module("Freecam", {
				about = "Detaches your camera so you can fly around freely.",
				toggled = function(on)
					if not on then
						if camModule and camModule.activeCameraController and oldGetSubject then
							camModule.activeCameraController.GetSubjectPosition = oldGetSubject
						end
						oldGetSubject = nil
						camModule = nil
						return
					end
					local ok, cameras = pcall(function()
						return require(lplr.PlayerScripts:WaitForChild("PlayerModule")):GetCameras()
					end)
					camModule = ok and type(cameras) == "table" and cameras or nil
					local camPos
					local cam = Workspace.CurrentCamera
					if camModule and camModule.activeCameraController then
						oldGetSubject = camModule.activeCameraController.GetSubjectPosition
						camPos = oldGetSubject(camModule.activeCameraController) or (cam and cam.CFrame.Position) or Vector3.zero
						camModule.activeCameraController.GetSubjectPosition = function()
							return camPos
						end
					else
						camPos = cam and cam.CFrame.Position or Vector3.zero
						local bindKey = "Freecam" .. randomKey
						RunService:BindToRenderStep(bindKey, Enum.RenderPriority.Camera.Value + 1, function()
							local c = Workspace.CurrentCamera
							if c then
								local placed = CFrame.lookAlong(camPos, c.CFrame.LookVector)
								c.CFrame = placed
								c.Focus = placed
							end
						end)
						freecam:clean(function()
							pcall(RunService.UnbindFromRenderStep, RunService, bindKey)
						end)
					end

					freecam:clean(RunService.PreSimulation:Connect(function(dt)
						if UserInputService:GetFocusedTextBox() then
							return
						end
						local c = Workspace.CurrentCamera
						if not c then
							return
						end
						local fwd = (UserInputService:IsKeyDown(Enum.KeyCode.W) and -1 or 0) + (UserInputService:IsKeyDown(Enum.KeyCode.S) and 1 or 0)
						local side = (UserInputService:IsKeyDown(Enum.KeyCode.A) and -1 or 0) + (UserInputService:IsKeyDown(Enum.KeyCode.D) and 1 or 0)
						local up = (UserInputService:IsKeyDown(Enum.KeyCode.Q) and -1 or 0) + (UserInputService:IsKeyDown(Enum.KeyCode.E) and 1 or 0)
						local mult = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) and 0.25 or 1
						camPos = (CFrame.lookAlong(camPos, c.CFrame.LookVector) * CFrame.new(Vector3.new(side, up, fwd) * (speedOpt.value * dt * mult))).Position
					end))

					pcall(function()
						ContextActionService:BindActionAtPriority(
							"FreecamKeyboard" .. randomKey,
							function()
								return Enum.ContextActionResult.Sink
							end,
							false,
							Enum.ContextActionPriority.High.Value,
							Enum.KeyCode.W,
							Enum.KeyCode.A,
							Enum.KeyCode.S,
							Enum.KeyCode.D,
							Enum.KeyCode.Q,
							Enum.KeyCode.E
						)
					end)
					freecam:clean(function()
						pcall(ContextActionService.UnbindAction, ContextActionService, "FreecamKeyboard" .. randomKey)
					end)
				end,
			})
			speedOpt = freecam:slider("Speed", { min = 10, max = 200, default = 60 })
		end

		-- 7. MouseTP
		if blatant and not slinky.modules.MouseTP then
			local mouseTP
			local modeOpt, moveOpt, lengthOpt, delayOpt
			local rayCheck = RaycastParams.new()
			rayCheck.FilterType = Enum.RaycastFilterType.Exclude

			mouseTP = blatant:module("MouseTP", {
				about = "Teleports you to the spot or player you point at.",
				toggled = function(on)
					if not on then
						return
					end
					local position
					if modeOpt.value == "Mouse" and lplr then
						local mouse = lplr:GetMouse()
						local unit = mouse and mouse.UnitRay
						if unit then
							rayCheck.FilterDescendantsInstances = { lplr.Character, Workspace.CurrentCamera }
							local hit = Workspace:Raycast(unit.Origin, unit.Direction * 10000, rayCheck)
							local _, hum = isAliveRoot(entitylib)
							position = hit and (hit.Position + Vector3.new(0, (hum and hum.HipHeight) or 2, 0))
						end
					elseif entitylib and entitylib.EntityMouse then
						local ent = entitylib.EntityMouse({ Range = math.huge, Part = "RootPart", Players = true })
						position = ent and ent.RootPart and ent.RootPart.Position
					end

					if not position then
						if mouseTP.flip then
							mouseTP:flip()
						end
						return
					end

					if moveOpt.value ~= "Lerp" then
						if mouseTP.flip then
							mouseTP:flip()
						end
						local root = isAliveRoot(entitylib)
						if root then
							root.CFrame = CFrame.lookAlong(position, root.CFrame.LookVector)
						end
					else
						mouseTP:clean(RunService.Heartbeat:Connect(function()
							local root = isAliveRoot(entitylib)
							if root then
								root.AssemblyLinearVelocity = Vector3.zero
							end
						end))
						task.spawn(function()
							while mouseTP.enabled do
								local root = isAliveRoot(entitylib)
								if root then
									local diff = position - root.Position
									if diff.Magnitude < 3 then
										if mouseTP.flip then
											mouseTP:flip()
										end
										break
									end
									root.CFrame = root.CFrame + (diff.Unit * math.min(diff.Magnitude, lengthOpt.value))
								else
									if mouseTP.flip then
										mouseTP:flip()
									end
									break
								end
								task.wait(delayOpt.value)
							end
						end)
					end
				end,
			})
			modeOpt = mouseTP:dropdown("Mode", { choices = { "Mouse", "Player" } })
			moveOpt = mouseTP:dropdown("Movement", { choices = { "CFrame", "Lerp" } })
			lengthOpt = mouseTP:slider("Length", { min = 1, max = 50, default = 12 })
			delayOpt = mouseTP:slider("Delay", { min = 0.01, max = 0.5, default = 0.05, decimal = 100 })
		end

		-- 8. MissileTP
		if blatant and not slinky.modules.MissileTP then
			local missileTP
			missileTP = blatant:module("MissileTP", {
				about = "Sends a missile at the player nearest your mouse.",
				toggled = function(on)
					if not on then
						return
					end
					if missileTP.flip then
						missileTP:flip(nil, true)
					end
					local plr = entitylib and entitylib.EntityMouse and entitylib.EntityMouse({
						Range = 1000,
						Players = true,
						Part = "RootPart",
					})
					if getItem(store, "guided_missile") and plr and plr.RootPart and bedwars.GuidedProjectileController and bedwars.RuntimeLib then
						task.spawn(function()
							local ok, projectile = pcall(function()
								return bedwars.RuntimeLib.await(bedwars.GuidedProjectileController.fireGuidedProjectile:CallServerAsync("guided_missile"))
							end)
							if ok and projectile and projectile.model then
								local model = projectile.model
								if not model.PrimaryPart then
									model:GetPropertyChangedSignal("PrimaryPart"):Wait()
								end
								if model.PrimaryPart then
									local bf = Instance.new("BodyForce")
									bf.Force = Vector3.new(0, model.PrimaryPart.AssemblyMass * Workspace.Gravity, 0)
									bf.Name = "AntiGravity"
									bf.Parent = model.PrimaryPart
									while model and model.Parent and plr.RootPart do
										local cam = Workspace.CurrentCamera
										local look = cam and cam.CFrame.LookVector or Vector3.zAxis
										pcall(model.SetPrimaryPartCFrame, model, CFrame.lookAlong(plr.RootPart.Position, look))
										task.wait(0.1)
									end
								end
							end
						end)
					end
				end,
			})
		end

		-- 9. RavenTP
		if blatant and not slinky.modules.RavenTP then
			local ravenTP
			ravenTP = blatant:module("RavenTP", {
				about = "Sends a raven at the player nearest your mouse.",
				toggled = function(on)
					if not on then
						return
					end
					if ravenTP.flip then
						ravenTP:flip(nil, true)
					end
					local plr = entitylib and entitylib.EntityMouse and entitylib.EntityMouse({
						Range = 1000,
						Players = true,
						Part = "RootPart",
					})
					if getItem(store, "raven") and plr and bedwars.Client and remotes.SpawnRaven then
						pcall(function()
							bedwars.Client:Get(remotes.SpawnRaven):CallServerAsync():andThen(function(projectile)
								if projectile and projectile.PrimaryPart then
									local bf = Instance.new("BodyForce")
									bf.Force = Vector3.new(0, projectile.PrimaryPart.AssemblyMass * Workspace.Gravity, 0)
									bf.Parent = projectile.PrimaryPart
									task.spawn(function()
										for _ = 1, 20 do
											if plr.RootPart and projectile and projectile.Parent then
												local cam = Workspace.CurrentCamera
												local look = cam and cam.CFrame.LookVector or Vector3.zAxis
												pcall(projectile.SetPrimaryPartCFrame, projectile, CFrame.lookAlong(plr.RootPart.Position, look))
											end
											task.wait(0.05)
										end
									end)
									task.wait(0.3)
									if bedwars.RavenController and bedwars.RavenController.detonateRaven then
										pcall(bedwars.RavenController.detonateRaven, bedwars.RavenController)
									end
								end
							end)
						end)
					end
				end,
			})
		end

		-- 10. AutoBalloon
		if utility and not slinky.modules.AutoBalloon then
			local autoBalloon
			autoBalloon = utility:module("AutoBalloon", {
				about = "Inflates balloons to save you when you fall off the map.",
				toggled = function(on)
					if not on then
						return
					end
					task.spawn(function()
						while autoBalloon.enabled and store.matchState == 0 do
							task.wait(0.1)
						end
						if not autoBalloon.enabled then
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
						while autoBalloon.enabled do
							local root = isAliveRoot(entitylib)
							if root and root.Position.Y < lowestpoint
								and ((lplr.Character and lplr.Character:GetAttribute("InflatedBalloons")) or 0) < 3
								and getItem(store, "balloon")
								and bedwars.BalloonController and bedwars.BalloonController.inflateBalloon then
								for _ = 1, 3 do
									pcall(bedwars.BalloonController.inflateBalloon, bedwars.BalloonController)
								end
							end
							task.wait(0.1)
						end
					end)
				end,
			})
		end

		-- 11. AutoCobalt
		if utility and not slinky.modules.AutoCobalt then
			local autoCobalt
			local rangeOpt
			local GAME_REACH, SERVER_REACH = 6, 14.4
			local boxes = {}
			local loopId = 0

			local function dropBox(id, effects)
				local box = boxes[id]
				if not box then
					return
				end
				boxes[id] = nil
				if effects and type(effects.batteryIds) == "table" and effects.batteryIds[box] == id then
					effects.batteryIds[box] = nil
				end
				pcall(box.Destroy, box)
			end

			local function clearBoxes()
				local effects = bedwars.BatteryEffectsController
				for id in pairs(boxes) do
					dropBox(id, effects)
				end
			end

			autoCobalt = utility:module("AutoCobalt", {
				about = "Picks up Cobalt batteries from further away.",
				toggled = function(on)
					if not on then
						clearBoxes()
						return
					end
					autoCobalt:clean(clearBoxes)
					loopId += 1
					local thisLoop = loopId
					task.spawn(function()
						while autoCobalt.enabled and loopId == thisLoop do
							local controller = bedwars.BatteryController
							local effects = bedwars.BatteryEffectsController
							local char = lplr and lplr.Character
							local reach = math.min(rangeOpt.value, SERVER_REACH)
							if controller and controller.localLogicActivate == true and effects
								and type(effects.liveBatteries) == "table" and type(effects.batteryIds) == "table"
								and char and char.PrimaryPart and reach > GAME_REACH then
								local point = char:GetPivot().Position
								local now = Workspace:GetServerTimeNow()
								local size = Vector3.one * ((reach - GAME_REACH) * 2)
								for id, info in pairs(effects.liveBatteries) do
									local pos = info and info.position
									if typeof(pos) == "Vector3" and (info.activateTime or 0) < now and (pos - point).Magnitude <= reach then
										local box = boxes[id]
										if not box or not box.Parent then
											box = Instance.new("Part")
											box.Name = "Hitbox"
											box.Anchored = true
											box.CanCollide = false
											box.CanTouch = false
											box.CanQuery = true
											box.CastShadow = false
											box.Transparency = 1
											box.Size = size
											box.CFrame = CFrame.new(pos)
											box:SetAttribute("gamecore_GameQueryIgnore", true)
											box.Parent = Workspace.CurrentCamera or Workspace
											boxes[id] = box
											effects.batteryIds[box] = id
										end
									else
										dropBox(id, effects)
									end
								end
								RunService.Heartbeat:Wait()
							else
								if next(boxes) then
									clearBoxes()
								end
								task.wait(0.5)
							end
						end
					end)
				end,
			})
			rangeOpt = autoCobalt:slider("Range", { min = 7, max = 14.4, default = 14.4, decimal = 10 })
		end

		-- 12. AutoZephyr
		if utility and not slinky.modules.AutoZephyr then
			local autoZephyr
			local leadTimeOpt
			local nextAttempt = 0

			autoZephyr = utility:module("AutoZephyr", {
				about = "Uses Zephyr air jumps to keep you in the air longer.",
				toggled = function(on)
					if not on then
						return
					end
					autoZephyr:clean(RunService.Heartbeat:Connect(function()
						local _, hum = isAliveRoot(entitylib)
						if not hum or hum:GetState() ~= Enum.HumanoidStateType.Freefall then
							return
						end
						local tpDown = slinky.modules.TPDown
						if not (tpDown and tpDown.enabled) then
							return
						end
						local now = tick()
						if now < nextAttempt then
							return
						end
						nextAttempt = now + 0.26
						if type(firesignal) == "function" then
							pcall(firesignal, UserInputService.JumpRequest)
						elseif bedwars.Client then
							local sent = pcall(function()
								bedwars.Client:Get("NotifyAirJump"):SendToServer()
							end)
							if sent then
								hum:ChangeState(Enum.HumanoidStateType.Jumping)
							end
						end
					end))
				end,
			})
			leadTimeOpt = autoZephyr:slider("Lead Time", { min = 0.05, max = 1, default = 0.2, decimal = 100 })
		end
	end,
}
