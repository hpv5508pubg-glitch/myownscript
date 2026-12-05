-- Projectile Aimbot: Hybrid / Silent / Camera / Flick with prediction.SolveTrajectory and shared SilentAim hook.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local BIND_NAME = "SarHub_ProjectileAimbot"
local DEFAULT_SPEED = 150
local DEFAULT_GRAVITY = 196.2

local RANGED_KEYWORDS = {
	"bow", "crossbow", "gun", "blunderbuss", "tactical", "headhunter",
	"fireball", "snowball", "pearl", "blaster", "cannon", "launcher",
	"carrot", "lasso", "slingshot", "dart",
}

shared.__SarHub_SilentAim = shared.__SarHub_SilentAim or {
	active = false,
	targetPos = nil,
	origin = nil,
	gravity = DEFAULT_GRAVITY,
	predicted = false,
	source = nil,
}

local function computeAimDirection(shootOrigin, st)
	local tpos = st.targetPos
	if not (shootOrigin and tpos) then
		return nil, nil
	end
	local aimPoint = tpos
	local delta = aimPoint - shootOrigin
	local dist = delta.Magnitude
	if dist <= 0.01 then
		return nil, nil
	end
	if not st.predicted and (st.gravity or 0) > 0 then
		local spd = math.max(st.speed or DEFAULT_SPEED, 1)
		local flightT = dist / spd
		aimPoint = aimPoint + Vector3.new(0, 0.5 * st.gravity * flightT * flightT, 0)
		delta = aimPoint - shootOrigin
		dist = delta.Magnitude
		if dist <= 0.01 then
			return nil, nil
		end
	end
	return delta / dist, aimPoint
end

local function isShooterOriginVec(vec, refOrigin, camOrigin)
	if typeof(vec) ~= "Vector3" then
		return false
	end
	if refOrigin and (vec - refOrigin).Magnitude <= 28 then
		return true
	end
	if camOrigin and (vec - camOrigin).Magnitude <= 28 then
		return true
	end
	return false
end

local function redirectVecTable(tbl, origin, targetPos)
	local dir = targetPos - origin
	if dir.Magnitude < 0.01 then
		return
	end
	local unitDir = dir.Unit
	for k, v in pairs(tbl) do
		local kl = tostring(k):lower()
		if typeof(v) == "Vector3" then
			if kl:find("vel", 1, true) and v.Magnitude > 5 then
				tbl[k] = unitDir * v.Magnitude
			elseif kl:find("dir", 1, true) then
				tbl[k] = unitDir
			elseif kl:find("pos", 1, true) and kl:find("target", 1, true) then
				tbl[k] = targetPos
			end
		elseif type(v) == "table" and typeof(v.value) == "Vector3" then
			if kl:find("dir", 1, true) then
				v.value = unitDir
			elseif kl:find("vel", 1, true) and v.value.Magnitude > 5 then
				v.value = unitDir * v.value.Magnitude
			elseif kl:find("target", 1, true) then
				v.value = targetPos
			end
		end
	end
end

local function installSilentAimHook(ctx)
	if shared.__SarHub_SilentAim_Installed then
		return true
	end
	if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
		return false
	end
	shared.__SarHub_SilentAim_Installed = true

	local lplr = Players.LocalPlayer
	local mouse = lplr and lplr.GetMouse and lplr:GetMouse() or nil

	local oldNamecall
	local function namecallHook(self, ...)
		local st = shared.__SarHub_SilentAim
		local method = getnamecallmethod()
		if st and st.active and st.targetPos and typeof(self) == "Instance"
			and (method == "FireServer" or method == "InvokeServer") then
			local nl = self.Name:lower()
			if nl:find("proj", 1, true) or nl:find("shoot", 1, true) or nl:find("fire", 1, true)
				or nl:find("launch", 1, true) or nl:find("bow", 1, true) or nl:find("gun", 1, true)
				or nl:find("throw", 1, true) then
				local args = table.pack(...)
				local cam = Workspace.CurrentCamera
				local camOrigin = cam and cam.CFrame.Position or nil
				local lpChar = lplr and lplr.Character
				local lpRoot = lpChar and (lpChar.PrimaryPart or lpChar:FindFirstChild("HumanoidRootPart"))
				local rootOrigin = lpRoot and lpRoot.Position or st.origin or camOrigin

				-- BedWars ProjectileFire(tool, ammoType, projectileType, origin, targetPos, velocity, drawId, meta, firedAt):
				-- preserve args[4] (origin!) so server validation succeeds and a real projectile spawns.
				if args.n >= 6 and typeof(args[1]) == "Instance" and type(args[2]) == "string"
					and typeof(args[4]) == "Vector3" and typeof(args[5]) == "Vector3" and typeof(args[6]) == "Vector3" then
					local shootOrigin = args[4]
					local unitDir, aimPoint = computeAimDirection(shootOrigin, st)
					if unitDir then
						args[5] = aimPoint
						args[6] = unitDir * args[6].Magnitude
					end
				else
					local shootOrigin = st.origin or rootOrigin or camOrigin or Vector3.zero
					for i = 1, args.n do
						local a = args[i]
						if typeof(a) == "Vector3" and isShooterOriginVec(a, rootOrigin, camOrigin) then
							shootOrigin = a
							break
						end
					end
					local unitDir, aimPoint = computeAimDirection(shootOrigin, st)
					if unitDir then
						for i = 1, args.n do
							local a = args[i]
							if typeof(a) == "Vector3" then
								if isShooterOriginVec(a, rootOrigin, camOrigin) then
									-- never overwrite world-space shooter spawn origin
								elseif a.Magnitude > 10 then
									args[i] = unitDir * a.Magnitude
								elseif math.abs(a.Magnitude - 1) < 0.08 then
									args[i] = unitDir
								end
							elseif typeof(a) == "CFrame" then
								args[i] = CFrame.lookAt(a.Position, aimPoint)
							elseif type(a) == "table" then
								redirectVecTable(a, shootOrigin, aimPoint)
							end
						end
					end
				end
				return oldNamecall(self, table.unpack(args, 1, args.n))
			end
		end
		return oldNamecall(self, ...)
	end
	oldNamecall = hookmetamethod(game, "__namecall", newcclosure and newcclosure(namecallHook) or namecallHook)

	local oldIndex
	local function indexHook(self, key)
		local st = shared.__SarHub_SilentAim
		if st and st.active and st.targetPos and mouse and self == mouse then
			if key == "Hit" then
				return CFrame.new(st.targetPos)
			elseif key == "UnitRay" then
				local cam = Workspace.CurrentCamera
				local origin = st.origin or (cam and cam.CFrame.Position) or Vector3.zero
				local dir = st.targetPos - origin
				if dir.Magnitude > 0.01 then
					return Ray.new(origin, dir.Unit)
				end
			end
		end
		return oldIndex(self, key)
	end
	oldIndex = hookmetamethod(game, "__index", newcclosure and newcclosure(indexHook) or indexHook)

	-- Optional ProjectileController.calculateImportantLaunchValues hook
	if not shared.__SarHub_SilentAim_ProjHook and type(hookfunction) == "function" then
		local bedwars = ctx and ctx.bedwars
		local projCtrl = bedwars and bedwars.ProjectileController
		if projCtrl and type(projCtrl.calculateImportantLaunchValues) == "function" then
			shared.__SarHub_SilentAim_ProjHook = true
			local oldCalc
			oldCalc = hookfunction(projCtrl.calculateImportantLaunchValues, function(self, projMeta, worldMeta, shootPos, ...)
				local res = oldCalc(self, projMeta, worldMeta, shootPos, ...)
				local st = shared.__SarHub_SilentAim
				if st and st.active and st.targetPos and type(res) == "table" and typeof(res.initialVelocity) == "Vector3" then
					local origin = typeof(shootPos) == "Vector3" and shootPos or st.origin
					if origin then
						local unitDir = computeAimDirection(origin, st)
						if unitDir then
							res.initialVelocity = unitDir * res.initialVelocity.Magnitude
						end
					end
				end
				return res
			end)
		end
	end

	return true
end

local function isRangedName(name)
	if type(name) ~= "string" then
		return false
	end
	local lower = name:lower()
	for _, kw in ipairs(RANGED_KEYWORDS) do
		if lower:find(kw, 1, true) then
			return true
		end
	end
	return false
end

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
	local lplr = Players.LocalPlayer
	local lpChar = lplr and lplr.Character
	if lpChar and lpChar.FindFirstChildOfClass then
		local tool = lpChar:FindFirstChildOfClass("Tool")
		if tool then
			return {
				tool = tool,
				toolType = tool.Name,
				itemType = tool.Name,
			}
		end
	end
	return nil
end

local function resolveProjectileParams(ctx, hand)
	if not hand then
		return false, DEFAULT_SPEED, DEFAULT_GRAVITY
	end
	local bedwars = ctx.bedwars or {}
	local itemMetaMap = bedwars.ItemMeta or {}
	local projMetaMap = bedwars.ProjectileMeta or {}

	local itemType = hand.itemType or (hand.tool and hand.tool.Name)
	local itemMeta = hand.meta or (itemType and itemMetaMap[itemType])
	local src = itemMeta and not itemMeta.sword and (itemMeta.projectileSource or itemMeta.projectile or (itemMeta.block and itemMeta.block.projectileSource))

	local isRanged = type(src) == "table" or src == true or isRangedName(itemType)
	local projType = itemType
	if type(src) == "table" and type(src.projectileType) == "function" then
		local ok, resolved = pcall(src.projectileType, nil)
		if ok and type(resolved) == "string" then
			projType = resolved
		end
	end

	local projMeta = projType and projMetaMap[projType]
	local speed = (projMeta and (projMeta.launchVelocity or projMeta.maxVelocity or projMeta.velocity)) or DEFAULT_SPEED
	local gravity = (projMeta and projMeta.gravitationalAcceleration) or DEFAULT_GRAVITY
	return isRanged, speed, gravity
end

local function getAimPart(ent, partChoice)
	if partChoice == "Head" and ent.Head then
		return ent.Head
	end
	return ent.RootPart
end

local function isTriggerActive(triggerMode)
	if triggerMode == "Hold LMB" then
		return UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
	elseif triggerMode == "Hold RMB" then
		return UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	end
	return true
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
		local prediction = ctx.prediction or shared.prediction
		local lplr = Players.LocalPlayer

		local mod
		local modeDropdown, triggerDropdown, fovSlider, rangeSlider, targetsFilter
		local predictionToggle, smoothingSlider, handCheckToggle, firstPersonToggle
		local partDropdown, fovCircleToggle

		local fovCircle = nil
		local inputEndedConn = nil
		local bound = false

		local function destroyCircle()
			if fovCircle then
				pcall(function()
					fovCircle.Visible = false
					fovCircle:Remove()
				end)
				fovCircle = nil
			end
		end

		local function clearSilentState()
			local st = shared.__SarHub_SilentAim
			if st and st.source == "ProjectileAimbot" then
				st.active = false
				st.targetPos = nil
				st.origin = nil
			end
		end

		local function cleanup()
			if bound then
				bound = false
				pcall(function()
					RunService:UnbindFromRenderStep(BIND_NAME)
				end)
			end
			if inputEndedConn then
				pcall(function() inputEndedConn:Disconnect() end)
				inputEndedConn = nil
			end
			clearSilentState()
			destroyCircle()
		end

		mod = combat:module("ProjectileAimbot", {
			about = "Hybrid/Silent/Camera/Flick projectile aimbot using prediction.SolveTrajectory.",
			toggled = function(enabled)
				if not enabled then
					cleanup()
					return
				end

				local mode = modeDropdown and modeDropdown.value or "Hybrid"
				if mode == "Hybrid" or mode == "Silent" then
					installSilentAimHook(ctx)
				end

				local lastBestPos = nil
				local flickUntil, flickTarget, flickSavedCF = 0, nil, nil

				if not inputEndedConn and UserInputService.InputEnded then
					inputEndedConn = UserInputService.InputEnded:Connect(function(input)
						local curMode = modeDropdown and modeDropdown.value or "Hybrid"
						if curMode ~= "Flick" or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
							return
						end
						if not lastBestPos then
							return
						end
						local cam = Workspace.CurrentCamera
						if not cam then
							return
						end
						flickSavedCF = cam.CFrame
						flickTarget = lastBestPos
						flickUntil = os.clock() + 0.06
						cam.CFrame = CFrame.lookAt(flickSavedCF.Position, flickTarget)
					end)
				end

				local function step(dt)
					local cam = Workspace.CurrentCamera
					if not cam then
						clearSilentState()
						if fovCircle then fovCircle.Visible = false end
						return
					end
					if not (entitylib and entitylib.isAlive and entitylib.character and entitylib.character.RootPart) then
						clearSilentState()
						if fovCircle then fovCircle.Visible = false end
						return
					end

					if flickSavedCF then
						if os.clock() < flickUntil and flickTarget then
							cam.CFrame = CFrame.lookAt(cam.CFrame.Position, flickTarget)
							return
						else
							cam.CFrame = flickSavedCF
							flickSavedCF, flickTarget = nil, nil
						end
					end

					if firstPersonToggle and firstPersonToggle.enabled then
						local isFirstPerson = (cam.CFrame.Position - cam.Focus.Position).Magnitude < 1.5
						if not isFirstPerson then
							clearSilentState()
							if fovCircle then fovCircle.Visible = false end
							return
						end
					end

					local triggerMode = triggerDropdown and triggerDropdown.value or "Always"
					if not isTriggerActive(triggerMode) then
						clearSilentState()
						return
					end

					local hand = getHandInfo(ctx)
					local isRanged, speed, gravity = resolveProjectileParams(ctx, hand)
					if handCheckToggle and handCheckToggle.enabled and not isRanged then
						clearSilentState()
						if fovCircle then fovCircle.Visible = false end
						return
					end

					local fovDeg = fovSlider and fovSlider.value or 90
					if fovCircleToggle and fovCircleToggle.enabled and type(Drawing) == "table" and type(Drawing.new) == "function" then
						if not fovCircle then
							local ok, c = pcall(Drawing.new, "Circle")
							if ok then
								c.Thickness = 1.5
								c.NumSides = 64
								c.Filled = false
								c.Color = Color3.fromRGB(255, 255, 255)
								c.Transparency = 0.7
								fovCircle = c
							end
						end
						if fovCircle then
							local vp = cam.ViewportSize
							local r = math.tan(math.rad(fovDeg * 0.5)) / math.tan(math.rad(cam.FieldOfView * 0.5)) * (vp.Y * 0.5)
							fovCircle.Position = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
							fovCircle.Radius = math.max(r, 1)
							fovCircle.Visible = true
						end
					elseif fovCircle then
						fovCircle.Visible = false
					end

					local origin = cam.CFrame.Position
					local look = cam.CFrame.LookVector
					local maxRange = rangeSlider and rangeSlider.value or 250
					local halfFovRad = math.rad(fovDeg) * 0.5
					local partChoice = partDropdown and partDropdown.value or "RootPart"
					local allowPlayers = not targetsFilter or not targetsFilter.players or targetsFilter.players.enabled ~= false
					local allowNpcs = not targetsFilter or not targetsFilter.npcs or targetsFilter.npcs.enabled ~= false
					local allowWalls = not targetsFilter or not targetsFilter.walls or targetsFilter.walls.enabled ~= false

					local bestEnt, bestAngle, bestAimPos = nil, halfFovRad, nil
					for _, ent in ipairs((entitylib and entitylib.List) or {}) do
						if ent and ent.Targetable and ent.RootPart and ent.Humanoid and ent.Humanoid.Health > 0
							and not (entitylib.isFriendlyNpc and entitylib.isFriendlyNpc(ent.Character, lplr)) then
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
						clearSilentState()
						lastBestPos = nil
						return
					end

					local isPredicted = (predictionToggle and predictionToggle.enabled and prediction and type(prediction.SolveTrajectory) == "function") and true or false
					local targetPos = bestAimPos
					if isPredicted then
						local root = bestEnt.RootPart
						local vel = root.AssemblyLinearVelocity or root.Velocity or Vector3.zero
						local offset = bestAimPos - root.Position
						local solved = prediction.SolveTrajectory(
							origin,
							speed,
							gravity,
							root.Position,
							vel,
							Workspace.Gravity or DEFAULT_GRAVITY,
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
						else
							isPredicted = false
						end
					end

					if (targetPos - origin).Magnitude < 0.01 then
						clearSilentState()
						return
					end

					lastBestPos = targetPos
					if ctx.targetinfo and ctx.targetinfo.Targets then
						ctx.targetinfo.Targets[bestEnt] = os.clock() + 1
					end

					local curMode = modeDropdown and modeDropdown.value or "Hybrid"
					if curMode == "Hybrid" or curMode == "Silent" then
						installSilentAimHook(ctx)
						local st = shared.__SarHub_SilentAim
						st.active = true
						st.targetPos = targetPos
						st.origin = origin
						st.speed = speed
						st.gravity = gravity
						st.predicted = isPredicted
						st.source = "ProjectileAimbot"
					else
						clearSilentState()
					end

					if curMode == "Hybrid" or curMode == "Camera" then
						local smooth = smoothingSlider and smoothingSlider.value or 6
						local alpha = math.clamp((dt or (1 / 60)) * math.max(21 - smooth, 1), 0, 1)
						cam.CFrame = cam.CFrame:Lerp(CFrame.lookAt(origin, targetPos), alpha)
					end
				end

				bound = true
				RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Camera.Value + 5, step)
			end,
		})

		modeDropdown = mod:dropdown("Mode", { choices = { "Hybrid", "Silent", "Camera", "Flick" } })
		triggerDropdown = mod:dropdown("Trigger", { choices = { "Always", "Hold LMB", "Hold RMB" } })
		fovSlider = mod:slider("FOV", { min = 1, max = 360, default = 90, suffix = "°" })
		rangeSlider = mod:slider("Range", { min = 10, max = 500, default = 250, suffix = "m" })
		targetsFilter = mod:targets({ players = true, npcs = true, walls = false })
		predictionToggle = mod:toggle("Prediction", { default = true })
		smoothingSlider = mod:slider("Smoothing", { min = 1, max = 20, default = 6 })
		handCheckToggle = mod:toggle("Hand check", { default = false })
		firstPersonToggle = mod:toggle("1st Person Only", { default = false })
		partDropdown = mod:dropdown("Target part", { choices = { "RootPart", "Head" } })
		fovCircleToggle = mod:toggle("FOV Circle", { default = true })
	end,
}
