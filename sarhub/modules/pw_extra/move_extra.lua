-- Ported Pistonware Blatant/Movement modules: Fly, Speed, NoSlowdown,
-- AntiFall, SafeWalk, Timer, Spider, Phase, HighJump, LongJump.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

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

return {
	Init = function(ctx)
		local slinky = ctx.slinky
		if not (slinky and slinky.categories and slinky.modules) then
			return
		end
		local blatant = slinky.categories.Blatant
		local world = slinky.categories.World or blatant
		if not blatant then return end
		local entitylib = ctx.entitylib
		local bedwars = ctx.bedwars or {}
		local lplr = Players.LocalPlayer

		-- 1. Fly
		if not slinky.modules["Fly"] then
			local fly, speedSlider, verticalSlider, modeDropdown
			local origGravity
			fly = blatant:module("Fly", {
				info = function()
					return speedSlider and tostring(speedSlider.value) or nil
				end,
				toggled = function(on)
					if not on then
						if origGravity then
							Workspace.Gravity = origGravity
							origGravity = nil
						end
						return
					end
					origGravity = Workspace.Gravity
					fly:clean(function()
						if origGravity then
							Workspace.Gravity = origGravity
							origGravity = nil
						end
					end)
					fly:clean(RunService.Heartbeat:Connect(function(dt)
						local root, hum = isAliveRoot(entitylib)
						if not (root and hum) then return end
						local spd = speedSlider and speedSlider.value or 23
						local vSpd = verticalSlider and verticalSlider.value or 20
						local moveDir = hum.MoveDirection
						local vy = 0
						if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
							vy = vSpd
						elseif UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then
							vy = -vSpd
						end
						if modeDropdown and modeDropdown.value == "CFrame" then
							Workspace.Gravity = 0
							root.AssemblyLinearVelocity = Vector3.zero
							root.CFrame = root.CFrame + (moveDir * spd * dt) + Vector3.new(0, vy * dt, 0)
						else
							root.AssemblyLinearVelocity = Vector3.new(moveDir.X * spd, vy, moveDir.Z * spd)
						end
					end))
				end,
				about = "Lets you fly through the air.",
			})
			modeDropdown = fly:dropdown("Mode", { choices = { "Velocity", "CFrame" } })
			speedSlider = fly:slider("Speed", { min = 1, max = 100, default = 23 })
			verticalSlider = fly:slider("Vertical Speed", { min = 1, max = 100, default = 20 })
		end

		-- 2. Speed
		if not slinky.modules["Speed"] then
			local speed, speedSlider, modeDropdown, autoJump
			speed = blatant:module("Speed", {
				info = function()
					return speedSlider and tostring(speedSlider.value) or nil
				end,
				toggled = function(on)
					if not on then return end
					speed:clean(RunService.Heartbeat:Connect(function(dt)
						local root, hum = isAliveRoot(entitylib)
						if not (root and hum) then return end
						local moveDir = hum.MoveDirection
						if moveDir.Magnitude <= 0.01 then return end
						local spd = speedSlider and speedSlider.value or 23
						if modeDropdown and modeDropdown.value == "CFrame" then
							root.CFrame = root.CFrame + (moveDir * math.max(0, spd - hum.WalkSpeed) * dt)
						else
							local vel = root.AssemblyLinearVelocity
							root.AssemblyLinearVelocity = Vector3.new(moveDir.X * spd, vel.Y, moveDir.Z * spd)
						end
						if autoJump and autoJump.enabled and hum.FloorMaterial ~= Enum.Material.Air then
							hum:ChangeState(Enum.HumanoidStateType.Jumping)
						end
					end))
				end,
				about = "Increases your movement speed.",
			})
			modeDropdown = speed:dropdown("Mode", { choices = { "Velocity", "CFrame" } })
			speedSlider = speed:slider("Speed", { min = 16, max = 100, default = 23 })
			autoJump = speed:toggle("AutoJump")
		end

		-- 3. NoSlowdown
		if not slinky.modules["NoSlowdown"] then
			local noSlow, oldSetSpeed
			noSlow = blatant:module("NoSlowdown", {
				toggled = function(on)
					local sc = bedwars.SprintController
					if sc and sc.setSpeed then
						if on then
							oldSetSpeed = oldSetSpeed or sc.setSpeed
							sc.setSpeed = function(self, val, ...)
								if type(val) == "number" and val < 14 then
									val = 14
								end
								return oldSetSpeed(self, val, ...)
							end
						elseif oldSetSpeed then
							sc.setSpeed = oldSetSpeed
						end
					end
					if on then
						noSlow:clean(RunService.Heartbeat:Connect(function()
							local _, hum = isAliveRoot(entitylib)
							if hum and hum.WalkSpeed < 16 then
								hum.WalkSpeed = 16
							end
						end))
					end
				end,
				about = "Prevents items and actions from slowing you down.",
			})
		end

		-- 4. AntiFall
		if not slinky.modules["AntiFall"] then
			local antiFall, modeDropdown, voidY
			local antiFallPart
			local function removePart()
				if antiFallPart then
					pcall(function() antiFallPart:Destroy() end)
					antiFallPart = nil
				end
			end
			antiFall = blatant:module("AntiFall", {
				toggled = function(on)
					if not on then
						removePart()
						return
					end
					antiFall:clean(removePart)
					antiFall:clean(RunService.Heartbeat:Connect(function()
						local root = isAliveRoot(entitylib)
						if not root then return end
						local yLimit = voidY and voidY.value or -20
						if modeDropdown and modeDropdown.value == "Collide" then
							if not antiFallPart then
								local p = Instance.new("Part")
								p.Name = "PW_AntiFall"
								p.Anchored = true
								p.CanCollide = true
								p.Transparency = 0.7
								p.Material = Enum.Material.Neon
								p.Size = Vector3.new(2048, 1, 2048)
								p.Position = Vector3.new(0, yLimit, 0)
								p.Parent = Workspace
								antiFallPart = p
							end
						elseif root.Position.Y <= yLimit then
							root.AssemblyLinearVelocity = Vector3.new(root.AssemblyLinearVelocity.X, 100, root.AssemblyLinearVelocity.Z)
						end
					end))
				end,
				about = "Prevents you from falling into the void.",
			})
			modeDropdown = antiFall:dropdown("Mode", { choices = { "Velocity", "Collide" } })
			voidY = antiFall:slider("Void Y", { min = -100, max = 50, default = -20 })
		end

		-- 5. SafeWalk
		if world and not slinky.modules["SafeWalk"] then
			local safeWalk
			local rayParams = RaycastParams.new()
			rayParams.RespectCanCollide = true
			safeWalk = world:module("SafeWalk", {
				toggled = function(on)
					if not on then return end
					safeWalk:clean(RunService.Heartbeat:Connect(function()
						local root, hum = isAliveRoot(entitylib)
						if not (root and hum) or hum.FloorMaterial == Enum.Material.Air then return end
						local moveDir = hum.MoveDirection
						if moveDir.Magnitude <= 0.01 then return end
						if lplr and lplr.Character then
							rayParams.FilterDescendantsInstances = { lplr.Character }
						end
						local nextPos = root.Position + moveDir * 2.5
						local ray = Workspace:Raycast(nextPos, Vector3.new(0, -6, 0), rayParams)
						if not ray then
							root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
						end
					end))
				end,
				about = "Stops you from walking off ledges.",
			})
		end

		-- 6. Timer
		if not slinky.modules["Timer"] then
			local timerMod, speedSlider
			timerMod = blatant:module("Timer", {
				info = function()
					return speedSlider and tostring(speedSlider.value) .. "x" or nil
				end,
				toggled = function(on)
					if not on then
						pcall(function() Workspace.Gravity = 196.2 end)
						return
					end
					timerMod:clean(function()
						pcall(function() Workspace.Gravity = 196.2 end)
					end)
					timerMod:clean(RunService.Heartbeat:Connect(function(dt)
						local root, hum = isAliveRoot(entitylib)
						if not (root and hum) then return end
						local mult = speedSlider and speedSlider.value or 1.5
						if mult > 1 and hum.MoveDirection.Magnitude > 0.01 then
							root.CFrame = root.CFrame + hum.MoveDirection * (hum.WalkSpeed * (mult - 1) * dt)
						end
					end))
				end,
				about = "Speeds up your game movement tick.",
			})
			speedSlider = timerMod:slider("Speed", { min = 1, max = 5, default = 1.5, decimal = 10 })
		end

		-- 7. Spider
		if not slinky.modules["Spider"] then
			local spider, climbSpeed
			local rayParams = RaycastParams.new()
			rayParams.RespectCanCollide = true
			spider = blatant:module("Spider", {
				toggled = function(on)
					if not on then return end
					spider:clean(RunService.Heartbeat:Connect(function()
						local root, hum = isAliveRoot(entitylib)
						if not (root and hum) or hum.MoveDirection.Magnitude <= 0.01 then return end
						if lplr and lplr.Character then
							rayParams.FilterDescendantsInstances = { lplr.Character }
						end
						local ray = Workspace:Raycast(root.Position, hum.MoveDirection * 2.5, rayParams)
						if ray then
							local spd = climbSpeed and climbSpeed.value or 30
							root.AssemblyLinearVelocity = Vector3.new(root.AssemblyLinearVelocity.X, spd, root.AssemblyLinearVelocity.Z)
						end
					end))
				end,
				about = "Lets you climb up walls.",
			})
			climbSpeed = spider:slider("Climb Speed", { min = 10, max = 60, default = 30 })
		end

		-- 8. Phase
		if not slinky.modules["Phase"] then
			local phase
			phase = blatant:module("Phase", {
				toggled = function(on)
					local function setCollide(state)
						local char = lplr and lplr.Character
						if not char then return end
						for _, part in ipairs(char:GetDescendants()) do
							if part:IsA("BasePart") then
								part.CanCollide = state
							end
						end
					end
					if not on then
						pcall(setCollide, true)
						return
					end
					phase:clean(function()
						pcall(setCollide, true)
					end)
					phase:clean(RunService.Stepped:Connect(function()
						pcall(setCollide, false)
					end))
				end,
				about = "Lets you walk through walls.",
			})
		end

		-- 9. HighJump
		if not slinky.modules["HighJump"] then
			local highJump, jumpPower
			highJump = blatant:module("HighJump", {
				toggled = function(on)
					if not on then return end
					local root = isAliveRoot(entitylib)
					if root then
						local power = jumpPower and jumpPower.value or 80
						root.AssemblyLinearVelocity = Vector3.new(root.AssemblyLinearVelocity.X, power, root.AssemblyLinearVelocity.Z)
					end
					if highJump.enabled then
						highJump:flip(false)
					end
				end,
				about = "Launches you high into the air.",
			})
			jumpPower = highJump:slider("Power", { min = 30, max = 200, default = 80 })
		end

		-- 10. LongJump
		if not slinky.modules["LongJump"] then
			local longJump, boostSpeed, boostHeight
			longJump = blatant:module("LongJump", {
				toggled = function(on)
					if not on then return end
					local root = isAliveRoot(entitylib)
					if root then
						local spd = boostSpeed and boostSpeed.value or 50
						local h = boostHeight and boostHeight.value or 35
						local look = root.CFrame.LookVector
						root.AssemblyLinearVelocity = Vector3.new(look.X * spd, h, look.Z * spd)
					end
					if longJump.enabled then
						longJump:flip(false)
					end
				end,
				about = "Launches you forward.",
			})
			boostSpeed = longJump:slider("Speed", { min = 20, max = 120, default = 50 })
			boostHeight = longJump:slider("Height", { min = 10, max = 80, default = 35 })
		end
	end,
}
