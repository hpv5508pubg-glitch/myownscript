-- Projectile Aimbot: smooth camera aim toward predicted intercept point using prediction.SolveTrajectory.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local BIND_NAME = "ProjectileAimbot"

local function getHandInfo(ctx)
	local store = ctx.store
	local hand = store and store.hand
	if hand and (hand.itemType or hand.tool) then
		return hand
	end
	local entitylib = ctx.entitylib
	local char = entitylib and entitylib.character
	local handItem = char and char.HandInvItem
	if handItem and handItem.Value then
		return {
			tool = handItem.Value,
			toolType = handItem.Value.Name,
			itemType = handItem.Value.Name,
		}
	end
	return nil
end

local function resolveProjectileParams(ctx, hand)
	if not hand then
		return nil, 150, 196.2
	end
	local bedwars = ctx.bedwars or {}
	local itemMetaMap = bedwars.ItemMeta or {}
	local projMetaMap = bedwars.ProjectileMeta or {}

	local itemType = hand.itemType or (hand.tool and hand.tool.Name)
	local itemMeta = hand.meta or (itemType and itemMetaMap[itemType])
	local src = itemMeta and not itemMeta.sword and (itemMeta.projectileSource or (itemMeta.block and itemMeta.block.projectileSource))
	if type(src) ~= "table" then
		return nil, 150, 196.2
	end

	local projType = itemType
	if type(src.projectileType) == "function" then
		local ok, resolved = pcall(src.projectileType, nil)
		if ok and type(resolved) == "string" then
			projType = resolved
		end
	end

	local projMeta = projType and projMetaMap[projType]
	local speed = (projMeta and (projMeta.launchVelocity or projMeta.maxVelocity or projMeta.velocity)) or 150
	local gravity = (projMeta and projMeta.gravitationalAcceleration) or 196.2
	return projType, speed, gravity
end

local function getAimPart(ent, partChoice)
	if partChoice == "Head" and ent.Head then
		return ent.Head
	end
	return ent.RootPart
end

return {
	Init = function(ctx)
		local slinky = ctx.slinky
		if not (slinky and slinky.categories and slinky.modules) then
			return
		end
		local combat = slinky.categories.Combat
		if not combat or slinky.modules["ProjectileAimbot"] then
			return
		end

		local entitylib = ctx.entitylib
		local runLoops = ctx.RunLoops
		local prediction = ctx.prediction or shared.prediction
		local lplr = Players.LocalPlayer

		local mod
		local fovSlider, rangeSlider, targetsFilter, predictionToggle, smoothingSlider, mouseHeldToggle, handCheckToggle, partDropdown

		mod = combat:module("ProjectileAimbot", {
			about = "Smoothly aims camera at predicted projectile intercept point.",
			toggled = function(enabled)
				if not enabled then
					if runLoops and runLoops.UnbindFromRenderStep then
						runLoops:UnbindFromRenderStep(BIND_NAME)
					end
					return
				end

				local function step(dt)
					local cam = Workspace.CurrentCamera
					if not cam then return end
					if not (entitylib and entitylib.isAlive and entitylib.character and entitylib.character.RootPart) then
						return
					end

					if mouseHeldToggle and mouseHeldToggle.enabled then
						if not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
							return
						end
					end

					local hand = getHandInfo(ctx)
					local projType, speed, gravity = resolveProjectileParams(ctx, hand)
					if handCheckToggle and handCheckToggle.enabled and not projType then
						return
					end

					local origin = cam.CFrame.Position
					local look = cam.CFrame.LookVector
					local maxRange = rangeSlider and rangeSlider.value or 250
					local halfFovRad = math.rad(fovSlider and fovSlider.value or 90) * 0.5
					local partChoice = partDropdown and partDropdown.value or "RootPart"
					local allowPlayers = not targetsFilter or not targetsFilter.players or targetsFilter.players.enabled ~= false
					local allowNpcs = not targetsFilter or not targetsFilter.npcs or targetsFilter.npcs.enabled ~= false
					local allowWalls = not targetsFilter or not targetsFilter.walls or targetsFilter.walls.enabled ~= false

					local bestEnt, bestAngle, bestAimPos = nil, halfFovRad, nil
					for _, ent in ipairs((entitylib and entitylib.List) or {}) do
						if ent and ent.Targetable and ent.RootPart and ent.Humanoid and ent.Humanoid.Health > 0 then
							local isPlayer = ent.Player ~= nil
							if (isPlayer and allowPlayers) or (not isPlayer and allowNpcs) then
								local aimPart = getAimPart(ent, partChoice)
								if aimPart then
									local delta = aimPart.Position - origin
									local dist = delta.Magnitude
									if dist > 0.01 and dist <= maxRange then
										local blocked = false
										if not allowWalls and Workspace.Raycast then
											local hit = Workspace:Raycast(origin, delta)
											if hit and hit.Instance then
												local char = ent.Character or ent.RootPart.Parent
												local localChar = lplr and lplr.Character
												if (not char or not hit.Instance:IsDescendantOf(char)) and (not localChar or not hit.Instance:IsDescendantOf(localChar)) then
													blocked = true
												end
											end
										end
										if not blocked then
											local angle = math.acos(math.clamp(look:Dot(delta.Unit), -1, 1))
											if angle <= bestAngle then
												bestAngle = angle
												bestEnt = ent
												bestAimPos = aimPart.Position
											end
										end
									end
								end
							end
						end
					end

					if not bestEnt or not bestAimPos then
						return
					end

					local targetPos = bestAimPos
					if predictionToggle and predictionToggle.enabled and prediction and type(prediction.SolveTrajectory) == "function" then
						local root = bestEnt.RootPart
						local vel = root.AssemblyLinearVelocity or root.Velocity or Vector3.zero
						local offset = bestAimPos - root.Position
						local solved = prediction.SolveTrajectory(
							origin,
							speed,
							gravity,
							root.Position,
							vel,
							Workspace.Gravity or 196.2,
							0,
							0,
							nil,
							offset,
							0,
							nil,
							root
						)
						if solved then
							targetPos = solved
						end
					end

					if (targetPos - origin).Magnitude < 0.01 then
						return
					end

					if ctx.targetinfo and ctx.targetinfo.Targets then
						ctx.targetinfo.Targets[bestEnt] = tick() + 1
					end

					local smooth = smoothingSlider and smoothingSlider.value or 6
					local alpha = math.clamp((dt or (1 / 60)) * math.max(21 - smooth, 1), 0, 1)
					cam.CFrame = cam.CFrame:Lerp(CFrame.lookAt(origin, targetPos), alpha)
				end

				if runLoops and runLoops.BindToRenderStep then
					runLoops:BindToRenderStep(BIND_NAME, step)
				else
					mod:clean(RunService.RenderStepped:Connect(step))
				end
			end,
		})

		fovSlider = mod:slider("FOV", { min = 1, max = 360, default = 90, suffix = "°" })
		rangeSlider = mod:slider("Range", { min = 10, max = 500, default = 250, suffix = "m" })
		targetsFilter = mod:targets({ players = true, npcs = true, walls = false })
		predictionToggle = mod:toggle("Prediction", { default = true })
		smoothingSlider = mod:slider("Smoothing", { min = 1, max = 20, default = 6 })
		mouseHeldToggle = mod:toggle("Only while mouse held", { default = true })
		handCheckToggle = mod:toggle("Hand check", { default = true })
		partDropdown = mod:dropdown("Target part", { choices = { "RootPart", "Head" } })
	end,
}
