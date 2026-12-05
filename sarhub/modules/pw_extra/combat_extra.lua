-- Ported Pistonware Combat modules: AimAssist, NoClickDelay, Reach, Sprint,
-- TriggerBot, Velocity, HitBoxes, KeepSprint, AutoClicker.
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

return {
	Init = function(ctx)
		local slinky = ctx.slinky
		if not (slinky and slinky.categories and slinky.modules) then
			return
		end
		local combat = slinky.categories.Combat
		local blatant = slinky.categories.Blatant or combat
		local entitylib = ctx.entitylib
		local bedwars = ctx.bedwars or {}
		local store = ctx.store or {}
		local lplr = Players.LocalPlayer

		-- 1. AimAssist
		if combat and not slinky.modules["AimAssist"] then
			local aimAssist, aimSpeedRange, shake, distanceSlider, angleSlider, clickAim, strafeIncrease, firstPersonOnly
			local shakeApplied = CFrame.identity
			local rand = Random.new()

			aimAssist = combat:module("AimAssist", {
				info = function()
					if not aimSpeedRange then return nil end
					local low, high = aimSpeedRange.minvalue, aimSpeedRange.maxvalue
					return low == high and tostring(low) or (low .. "-" .. high)
				end,
				toggled = function(on)
					if not on then
						shakeApplied = CFrame.identity
						return
					end
					aimAssist:clean(RunService.Heartbeat:Connect(function(dt)
						local localRoot = isAliveRoot(entitylib)
						if not localRoot then return end
						local cam = Workspace.CurrentCamera
						if not cam then return end
						if firstPersonOnly and firstPersonOnly.enabled then
							local dist = (cam.CFrame.Position - cam.Focus.Position).Magnitude
							if dist > 1.5 then return end
						end
						if clickAim and clickAim.enabled then
							local toolType = store.hand and store.hand.toolType
							if toolType == "sword" and bedwars.SwordController and bedwars.SwordController.lastSwing then
								if (tick() - bedwars.SwordController.lastSwing) >= 0.4 then return end
							elseif not (UserInputService.TouchEnabled or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)) then
								return
							end
						end

						local maxDist = distanceSlider and distanceSlider.value or 30
						local halfFov = math.rad(angleSlider and angleSlider.value or 70) / 2
						local localFacing = localRoot.CFrame.LookVector * Vector3.new(1, 0, 1)
						local bestEnt, bestDist = nil, maxDist

						for _, ent in ipairs(entitylib.List or {}) do
							if ent and ent.Targetable and ent.RootPart and ent.Humanoid and ent.Humanoid.Health > 0 then
								local delta = ent.RootPart.Position - localRoot.Position
								local mag = delta.Magnitude
								if mag > 0.01 and mag <= bestDist then
									local flat = (delta * Vector3.new(1, 0, 1))
									if flat.Magnitude > 0.01 then
										local angle = math.acos(math.clamp(localFacing:Dot(flat.Unit), -1, 1))
										if angle < halfFov then
											bestDist = mag
											bestEnt = ent
										end
									end
								end
							end
						end

						if bestEnt then
							local low = aimSpeedRange and aimSpeedRange.minvalue or 6
							local high = aimSpeedRange and aimSpeedRange.maxvalue or 6
							local speed = low + (high - low) * rand:NextNumber()
							if strafeIncrease and strafeIncrease.enabled and (UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.D)) then
								speed += 10
							end
							local base = cam.CFrame * shakeApplied:Inverse()
							local aimed = base:Lerp(CFrame.lookAt(base.Position, bestEnt.RootPart.Position), math.clamp(speed * dt, 0, 1))
							local shakePct = (shake and shake.value or 0) / 100
							if shakePct > 0 then
								local rad = math.rad(5 * shakePct)
								shakeApplied = CFrame.Angles(rand:NextNumber(-rad, rad), rand:NextNumber(-rad, rad), 0)
							else
								shakeApplied = CFrame.identity
							end
							cam.CFrame = aimed * shakeApplied
						end
					end))
				end,
				about = "Pulls your aim towards nearby enemies.",
			})
			aimSpeedRange = aimAssist:range("Aim Speed", { label = "Horizontal speed", min = 1, max = 20, defaultMin = 6, defaultMax = 6 })
			shake = aimAssist:slider("Shake", { label = "Randomization", min = 0, max = 100, default = 0, suffix = "%" })
			distanceSlider = aimAssist:slider("Distance", { label = "Range", min = 1, max = 30, default = 30 })
			angleSlider = aimAssist:slider("Max angle", { label = "FOV", min = 1, max = 360, default = 70 })
			clickAim = aimAssist:toggle("Click Aim", { label = "Mouse pressed", default = true })
			strafeIncrease = aimAssist:toggle("Strafe increase")
			firstPersonOnly = aimAssist:toggle("First Person Only")
		end

		-- 2. NoClickDelay
		if combat and not slinky.modules["NoClickDelay"] then
			local oldClickCheck
			combat:module("NoClickDelay", {
				label = "No Hit Delay",
				toggled = function(on)
					if not bedwars.SwordController then return end
					if on then
						oldClickCheck = oldClickCheck or bedwars.SwordController.isClickingTooFast
						bedwars.SwordController.isClickingTooFast = function(self)
							self.lastSwing = tick()
							return false
						end
					elseif oldClickCheck then
						bedwars.SwordController.isClickingTooFast = oldClickCheck
					end
				end,
				about = "Lets you swing your sword as fast as you click.",
			})
		end

		-- 3. Reach
		if combat and not slinky.modules["Reach"] then
			local reach, amount, originalSwordReach
			reach = combat:module("Reach", {
				info = function()
					return amount and tostring(amount.value) or nil
				end,
				toggled = function(on)
					if not bedwars.CombatConstant then return end
					if on then
						originalSwordReach = originalSwordReach or bedwars.CombatConstant.RAYCAST_SWORD_CHARACTER_DISTANCE
						bedwars.CombatConstant.RAYCAST_SWORD_CHARACTER_DISTANCE = (amount and amount.value or 16) + 2
					else
						bedwars.CombatConstant.RAYCAST_SWORD_CHARACTER_DISTANCE = originalSwordReach or 14.4
					end
				end,
				about = "Lets you hit enemies from further away.",
			})
			amount = reach:slider("Range", {
				label = "Distance",
				min = 0,
				max = 18,
				default = 16,
				changed = function(val)
					if reach.enabled and bedwars.CombatConstant then
						bedwars.CombatConstant.RAYCAST_SWORD_CHARACTER_DISTANCE = val + 2
					end
				end,
			})
		end

		-- 4. Sprint
		if combat and not slinky.modules["Sprint"] then
			local sprint, oldStop
			sprint = combat:module("Sprint", {
				tab = "Move",
				toggled = function(on)
					local sc = bedwars.SprintController
					if not sc then return end
					if on then
						oldStop = oldStop or sc.stopSprinting
						sc.stopSprinting = function(...)
							local call = oldStop(...)
							pcall(function() sc:startSprinting() end)
							return call
						end
						if entitylib and entitylib.Events and entitylib.Events.LocalAdded then
							sprint:clean(entitylib.Events.LocalAdded:Connect(function()
								task.delay(0.1, function()
									if sprint.enabled then
										pcall(function() sc:stopSprinting() end)
									end
								end)
							end))
						end
						pcall(function() sc:stopSprinting() end)
					else
						if oldStop then
							sc.stopSprinting = oldStop
						end
						pcall(function() sc:stopSprinting() end)
					end
				end,
				about = "Automatically sprints for you.",
			})
		end

		-- 5. TriggerBot
		if combat and not slinky.modules["TriggerBot"] then
			local triggerBot, cps
			local rayParams = RaycastParams.new()
			triggerBot = combat:module("TriggerBot", {
				info = function()
					if not cps then return nil end
					local low, high = cps.minvalue, cps.maxvalue
					return (low == high and tostring(low) or (low .. "-" .. high)) .. " cps"
				end,
				toggled = function(on)
					if not on then return end
					task.spawn(function()
						while triggerBot.enabled do
							local doAttack = false
							local localRoot = isAliveRoot(entitylib)
							if localRoot and not isGuiOpen(bedwars, slinky) and store.hand and store.hand.toolType == "sword" then
								local sc = bedwars.SwordController
								if sc then
									local handTool = store.hand.tool
									local handMeta = handTool and bedwars.ItemMeta and bedwars.ItemMeta[handTool.Name]
									local attackRange = (handMeta and handMeta.sword and handMeta.sword.attackRange) or 14.4
									if lplr and lplr.Character then
										rayParams.FilterDescendantsInstances = { lplr.Character }
									end
									local okMouse, mouse = pcall(function() return lplr:GetMouse() end)
									if okMouse and mouse and bedwars.QueryUtil then
										local unit = mouse.UnitRay
										local ray = bedwars.QueryUtil:raycast(unit.Origin, unit.Direction * 200, rayParams)
										if ray and (localRoot.Position - ray.Instance.Position).Magnitude <= attackRange then
											for _, ent in ipairs(entitylib.List or {}) do
												if ent and ent.Targetable and ent.Character and ray.Instance:IsDescendantOf(ent.Character) and (localRoot.Position - ent.RootPart.Position).Magnitude <= attackRange then
													doAttack = true
													break
												end
											end
										end
									end
									if not doAttack and sc.getTargetInRegion then
										local okReg, regTarget = pcall(function() return sc:getTargetInRegion(attackRange, 0) end)
										if okReg and regTarget then
											doAttack = true
										end
									end
									if doAttack and sc.swingSwordAtMouse then
										pcall(function() sc:swingSwordAtMouse() end)
									end
								end
							end
							local delay = doAttack and (1 / (cps and cps.random and cps:random() or 7)) or 0.016
							task.wait(delay)
						end
					end)
				end,
				about = "Swings your sword for you when an enemy is in reach.",
			})
			cps = triggerBot:range("CPS", { min = 1, max = 9, defaultMin = 7, defaultMax = 7 })
		end

		-- 6. Velocity
		if combat and not slinky.modules["Velocity"] then
			local velocity, chance, horizontal, vertical, targetCheck
			local oldKnockback
			local rand = Random.new()

			velocity = combat:module("Velocity", {
				info = function()
					if not (horizontal and vertical) then return nil end
					return horizontal.value .. "% " .. vertical.value .. "%"
				end,
				toggled = function(on)
					local kb = bedwars.KnockbackUtil
					if not kb then return end
					if on then
						oldKnockback = oldKnockback or kb.applyKnockback
						kb.applyKnockback = function(root, mass, dir, knockback, ...)
							if chance and rand:NextNumber(0, 100) > chance:random() then
								return oldKnockback(root, mass, dir, knockback, ...)
							end
							local check = (not targetCheck or not targetCheck.enabled) or (entitylib and entitylib.EntityPosition and entitylib.EntityPosition({
								Range = 50,
								Part = "RootPart",
								Players = true,
							}))
							if check then
								local h = horizontal and horizontal.value or 0
								local v = vertical and vertical.value or 0
								if h == 0 and v == 0 then return end
								local scaled = type(knockback) == "table" and table.clone(knockback) or {}
								scaled.horizontal = (scaled.horizontal or 1) * (h / 100)
								scaled.vertical = (scaled.vertical or 1) * (v / 100)
								knockback = scaled
							end
							return oldKnockback(root, mass, dir, knockback, ...)
						end
					elseif oldKnockback then
						kb.applyKnockback = oldKnockback
					end
				end,
				about = "Reduces the amount of knockback you take.",
			})
			chance = velocity:range("Chance", { min = 0, max = 100, defaultMin = 100, defaultMax = 100 })
			horizontal = velocity:slider("Horizontal", { label = "Reduce to", min = 0, max = 100, default = 0, suffix = "%" })
			vertical = velocity:slider("Vertical", { min = 0, max = 100, default = 0, suffix = "%" })
			targetCheck = velocity:toggle("Only when targeting")
		end

		-- 7. HitBoxes
		if blatant and not slinky.modules["HitBoxes"] then
			local hitBoxes, expand
			local objects = {}
			local function syncHitbox(ent)
				if ent and ent.Targetable and ent.RootPart and not objects[ent] then
					objects[ent] = ent.RootPart.Size
				end
				if objects[ent] and ent.RootPart then
					local val = expand and expand.value or 14.4
					ent.RootPart.Size = Vector3.new(3, 6, 3) + Vector3.one * (val / 5)
				end
			end
			local function restoreHitBoxes()
				for ent, origSize in pairs(objects) do
					pcall(function()
						if ent and ent.RootPart then
							ent.RootPart.Size = origSize
						end
					end)
				end
				table.clear(objects)
			end
			hitBoxes = blatant:module("HitBoxes", {
				info = function()
					return expand and tostring(expand.value) or nil
				end,
				label = "Hitboxes",
				tab = "Combat",
				toggled = function(on)
					if on then
						if entitylib and entitylib.Events then
							if entitylib.Events.EntityAdded then
								hitBoxes:clean(entitylib.Events.EntityAdded:Connect(syncHitbox))
							end
							if entitylib.Events.EntityUpdated then
								hitBoxes:clean(entitylib.Events.EntityUpdated:Connect(syncHitbox))
							end
						end
						for _, ent in ipairs(entitylib and entitylib.List or {}) do
							syncHitbox(ent)
						end
						hitBoxes:clean(restoreHitBoxes)
					else
						restoreHitBoxes()
					end
				end,
				about = "Makes other players easier to hit by expanding their hitboxes.",
			})
			expand = hitBoxes:slider("Expand amount", {
				label = "Expand",
				min = 0,
				max = 14.4,
				default = 14.4,
				decimal = 10,
				changed = function(val)
					if hitBoxes.enabled then
						for ent in pairs(objects) do
							if ent and ent.RootPart then
								ent.RootPart.Size = Vector3.new(3, 6, 3) + Vector3.one * (val / 5)
							end
						end
					end
				end,
			})
		end

		-- 8. KeepSprint
		if blatant and not slinky.modules["KeepSprint"] then
			local oldStart
			blatant:module("KeepSprint", {
				toggled = function(on)
					local sc = bedwars.SprintController
					if not sc then return end
					if on then
						oldStart = oldStart or sc.startSprinting
						sc.startSprinting = function(self, ...)
							local blocked = self.blockSprint
							if not blocked then return oldStart(self, ...) end
							self.blockSprint = false
							local res = table.pack(pcall(oldStart, self, ...))
							if self.blockSprint == false then
								self.blockSprint = blocked
							end
							if not res[1] then error(res[2], 0) end
							return table.unpack(res, 2, res.n)
						end
					elseif oldStart then
						sc.startSprinting = oldStart
					end
					pcall(function() sc:stopSprinting() end)
				end,
				about = "Keeps your sprint speed when attacking players.",
			})
		end

		-- 9. AutoClicker
		if combat and not slinky.modules["AutoClicker"] then
			local autoClicker, cps, mode
			autoClicker = combat:module("AutoClicker", {
				info = function()
					if not cps then return nil end
					local low, high = cps.minvalue, cps.maxvalue
					return (low == high and tostring(low) or (low .. "-" .. high)) .. " cps"
				end,
				toggled = function(on)
					if not on then return end
					task.spawn(function()
						while autoClicker.enabled do
							if not isGuiOpen(bedwars, slinky) then
								if mode and mode.value == "Tool" then
									local char = lplr and lplr.Character
									local tool = char and char:FindFirstChildOfClass("Tool")
									if tool and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
										pcall(function() tool:Activate() end)
									end
								else
									local click = (mode and mode.value == "RightClick") and mouse2click or mouse1click
									if type(click) == "function" then
										pcall(click)
									end
								end
							end
							task.wait(1 / (cps and cps.random and cps:random() or 10))
						end
					end)
				end,
				about = "Clicks for you at the speed you set.",
			})
			cps = autoClicker:range("CPS", { label = "Target CPS", min = 1, max = 20, defaultMin = 8, defaultMax = 12 })
			local modes = { "Tool" }
			if type(mouse1click) == "function" then
				table.insert(modes, "Click")
				if type(mouse2click) == "function" then
					table.insert(modes, "RightClick")
				end
			end
			mode = autoClicker:dropdown("Mode", { choices = modes })
		end
	end,
}
