-- Projectile Aimbot: Hybrid / Silent / Camera / Flick with prediction.SolveTrajectory and ProjectileController + ProjectileFire hooks.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local BIND_NAME = "SarHub_ProjectileAimbot"
local DEFAULT_SPEED = 100
local DEFAULT_GRAVITY = 196.2

local RANGED_KEYWORDS = {
	"bow", "crossbow", "gun", "blunderbuss", "tactical", "headhunter",
	"fireball", "snowball", "blaster", "cannon", "launcher",
	"carrot", "lasso", "slingshot", "dart",
}

shared.__SarHub_SilentAim = shared.__SarHub_SilentAim or {
	active = false,
	targetPos = nil,
	rawTargetPos = nil,
	targetEntity = nil,
	origin = nil,
	speed = DEFAULT_SPEED,
	gravity = DEFAULT_GRAVITY,
	predicted = false,
	source = nil,
	solveForOrigin = nil,
	lastHookKind = nil,
	lastRedirectAt = 0,
}

local function notifyDebugCapture(kind, data)
	local dbg = shared and shared.__SarHub_DebugCapture
	if type(dbg) == "table" and dbg.active and type(dbg.onEvent) == "function" then
		pcall(dbg.onEvent, kind, data)
	end
end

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

local function resolveDirection(launchOrigin, launchSpeed, launchGravity, st)
	if not (launchOrigin and st and st.active and st.targetPos) then
		return nil, nil
	end
	if type(st.solveForOrigin) == "function" then
		local dir, aimPt = st.solveForOrigin(launchOrigin, launchSpeed, launchGravity)
		if dir then
			return dir, aimPt
		end
	end
	return computeAimDirection(launchOrigin, st)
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

local function installMetamethodHooks()
	if shared.__SarHub_SilentAim_MetaInstalled then
		return true
	end
	if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
		return false
	end
	shared.__SarHub_SilentAim_MetaInstalled = true

	local lplr = Players.LocalPlayer
	local mouse = lplr and lplr.GetMouse and lplr:GetMouse() or nil

	local oldNamecall
	local function namecallHook(self, ...)
		local st = shared.__SarHub_SilentAim
		local method = getnamecallmethod()
		local dbg = shared and shared.__SarHub_DebugCapture
		local debugActive = type(dbg) == "table" and dbg.active == true and type(dbg.onEvent) == "function"
		local isRemoteCall = typeof(self) == "Instance" and (method == "FireServer" or method == "InvokeServer")
		if isRemoteCall and st and st.active and st.targetPos then
			local nl = self.Name:lower()
			if nl == "projectilefire" or nl:find("proj", 1, true) or nl:find("shoot", 1, true)
				or nl:find("fire", 1, true) or nl:find("launch", 1, true) or nl:find("bow", 1, true)
				or nl:find("gun", 1, true) or nl:find("throw", 1, true) then
				local args = table.pack(...)
				local cam = Workspace.CurrentCamera
				local camOrigin = cam and cam.CFrame.Position or nil
				local lpChar = lplr and lplr.Character
				local lpRoot = lpChar and (lpChar.PrimaryPart or lpChar:FindFirstChild("HumanoidRootPart"))
				local rootOrigin = lpRoot and lpRoot.Position or st.origin or camOrigin

				-- BedWars ProjectileFire(tool, ammoType, projectileType, origin, targetPos, velocity, drawId, meta, firedAt):
				-- preserve args[4] (origin) so server validation succeeds and a real projectile spawns.
				if (nl == "projectilefire" or (args.n >= 6 and typeof(args[1]) == "Instance" and type(args[2]) == "string"))
					and typeof(args[4]) == "Vector3" and typeof(args[5]) == "Vector3" and typeof(args[6]) == "Vector3" then
					local shootOrigin = args[4]
					local velMag = args[6].Magnitude
					local unitDir, aimPoint = resolveDirection(shootOrigin, velMag > 1 and velMag or st.speed, st.gravity, st)
					if unitDir then
						args[5] = aimPoint or (shootOrigin + unitDir * 1000)
						args[6] = unitDir * velMag
						st.lastHookKind = "ProjectileFire"
						st.lastRedirectAt = os.clock()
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
					local unitDir, aimPoint = resolveDirection(shootOrigin, st.speed, st.gravity, st)
					if unitDir then
						local resolvedTarget = aimPoint or (shootOrigin + unitDir * 1000)
						for i = 1, args.n do
							local a = args[i]
							if typeof(a) == "Vector3" then
								if not isShooterOriginVec(a, rootOrigin, camOrigin) and math.abs(a.Magnitude - 1) < 0.08 then
									args[i] = unitDir
								end
							elseif typeof(a) == "CFrame" then
								args[i] = CFrame.lookAt(a.Position, resolvedTarget)
							elseif type(a) == "table" then
								redirectVecTable(a, shootOrigin, resolvedTarget)
							end
						end
						st.lastHookKind = "Remote:" .. self.Name
						st.lastRedirectAt = os.clock()
					end
				end
				if debugActive then
					pcall(dbg.onEvent, "remote", { remote = self.Name, method = method, redirected = true, args = args })
				end
				return oldNamecall(self, table.unpack(args, 1, args.n))
			end
		end
		if debugActive and isRemoteCall then
			pcall(dbg.onEvent, "remote", { remote = self.Name, method = method, redirected = false, args = table.pack(...) })
		end
		return oldNamecall(self, ...)
	end
	oldNamecall = hookmetamethod(game, "__namecall", newcclosure and newcclosure(namecallHook) or namecallHook)

	local oldIndex
	local function indexHook(self, key)
		local st = shared.__SarHub_SilentAim
		if st and st.active and st.targetPos and mouse and self == mouse then
			if key == "Hit" then
				return CFrame.new(st.rawTargetPos or st.targetPos)
			elseif key == "UnitRay" then
				local cam = Workspace.CurrentCamera
				local origin = st.origin or (cam and cam.CFrame.Position) or Vector3.zero
				local unitDir = resolveDirection(origin, st.speed, st.gravity, st)
				if unitDir then
					return Ray.new(origin, unitDir)
				end
			end
		end
		return oldIndex(self, key)
	end
	oldIndex = hookmetamethod(game, "__index", newcclosure and newcclosure(indexHook) or indexHook)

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
	local storeHand = store and store.hand
	local lplr = Players.LocalPlayer
	local lpChar = lplr and lplr.Character
	local entitylib = ctx.entitylib
	local char = entitylib and entitylib.character
	local handInvObj = (lpChar and lpChar:FindFirstChild("HandInvItem")) or (char and char.HandInvItem)
	local liveTool = handInvObj and handInvObj.Value
	if liveTool then
		if storeHand and storeHand.tool == liveTool then
			return storeHand
		end
		return {
			tool = liveTool,
			toolType = liveTool.Name,
			itemType = liveTool.Name,
		}
	end
	if storeHand and (storeHand.itemType or storeHand.tool) then
		return storeHand
	end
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
	if itemType == "telepearl" then
		return false, DEFAULT_SPEED, DEFAULT_GRAVITY
	end

	local itemMeta = hand.meta or (itemType and itemMetaMap[itemType])
	local src = itemMeta and not itemMeta.sword and (itemMeta.projectileSource or itemMeta.projectile or (itemMeta.block and itemMeta.block.projectileSource))

	local isRanged = type(src) == "table" or src == true or isRangedName(itemType)
	local projType = itemType
	if type(src) == "table" and type(src.projectileType) == "function" then
		local resolved
		if type(src.ammoItemTypes) == "table" then
			for _, ammo in ipairs(src.ammoItemTypes) do
				if ctx.getItem and ctx.getItem(ammo) then
					local ok, pt = pcall(src.projectileType, ammo)
					if ok and type(pt) == "string" then
						resolved = pt
						break
					end
				end
			end
			if not resolved and src.ammoItemTypes[1] ~= nil then
				local ok, pt = pcall(src.projectileType, src.ammoItemTypes[1])
				if ok and type(pt) == "string" then
					resolved = pt
				end
			end
		end
		if not resolved then
			local ok, pt = pcall(src.projectileType, nil)
			if ok and type(pt) == "string" then
				resolved = pt
			end
		end
		if resolved then
			if resolved == "telepearl" then
				return false, DEFAULT_SPEED, DEFAULT_GRAVITY
			end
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

local function isPartIgnoredForWalls(inst)
	return inst and (not inst.CanCollide or inst.Transparency >= 0.9)
end

local function buildWallRayParams(localChar)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = localChar and { localChar } or {}
	params.IgnoreWater = true
	return params
end

local function isLineClear(origin, targetPos, params, targetChar)
	local dir = targetPos - origin
	if dir.Magnitude <= 0.01 then
		return true
	end
	local clearRay = RaycastParams.new()
	clearRay.FilterType = params.FilterType
	clearRay.FilterDescendantsInstances = params.FilterDescendantsInstances
		and table.clone(params.FilterDescendantsInstances) or {}
	clearRay.IgnoreWater = params.IgnoreWater
	clearRay.RespectCanCollide = params.RespectCanCollide
	local hit = Workspace:Raycast(origin, dir, clearRay)
	local seen = 0
	while hit and hit.Instance do
		seen += 1
		if seen > 8 then
			return false
		end
		local inst = hit.Instance
		if targetChar and inst:IsDescendantOf(targetChar) then
			return true
		end
		if not isPartIgnoredForWalls(inst) then
			return false
		end
		if type(clearRay.AddToFilter) == "function" then
			clearRay:AddToFilter(inst)
		else
			local list = clearRay.FilterDescendantsInstances
			table.insert(list, inst)
			clearRay.FilterDescendantsInstances = list
		end
		hit = Workspace:Raycast(origin, dir, clearRay)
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
		local modeDropdown, triggerDropdown, priorityDropdown, fovSlider, rangeSlider, targetsFilter
		local predictionToggle, fullChargeToggle, smoothingSlider, handCheckToggle, firstPersonToggle
		local partDropdown, fovCircleToggle

		local FOV_IDLE_COLOR = Color3.fromRGB(255, 255, 255)
		local FOV_LOCK_COLOR = Color3.fromRGB(56, 215, 255)

		local fovCircle = nil
		local inputEndedConn = nil
		local bound = false
		local hookedCtrl = nil
		local origCalc = nil
		local origLaunch = nil

		local function isBowLikeWeapon(itemType)
			local bedwars = ctx.bedwars
			local itemMeta = type(itemType) == "string" and bedwars and bedwars.ItemMeta and bedwars.ItemMeta[itemType] or nil
			local src = itemMeta and itemMeta.projectileSource
			local maxCharge = type(src) == "table" and (tonumber(src.maxStrengthChargeSec) or tonumber(src.chargeTime) or tonumber(src.drawTimeSeconds)) or nil
			if maxCharge then
				return true, maxCharge
			end
			if type(itemType) == "string" then
				local nl = itemType:lower()
				if nl:find("bow", 1, true) or nl:find("slingshot", 1, true) then
					return true, 1
				end
			end
			return false, 1
		end

		local function applyFullChargeIfEnabled(projCtrl, handler, ...)
			if not (fullChargeToggle and fullChargeToggle.enabled and type(handler) == "table") then
				return
			end
			local maxCharge = nil
			local matched = false
			local argc = select("#", ...)
			for i = 1, argc do
				local cand = select(i, ...)
				local name = (type(cand) == "string" and cand) or (typeof(cand) == "Instance" and cand.Name) or nil
				if name then
					local isBow, mc = isBowLikeWeapon(name)
					if isBow then
						matched = true
						maxCharge = mc
						break
					end
				end
			end
			if not matched then
				local hand = getHandInfo(ctx)
				local hName = hand and (hand.itemType or (hand.tool and hand.tool.Name)) or nil
				local isBow, mc = isBowLikeWeapon(hName)
				if isBow then
					matched = true
					maxCharge = mc
				end
			end
			if not matched then
				return
			end
			handler.velocityMultiplier = 1
			handler.drawDurationSeconds = math.max(tonumber(handler.drawDurationSeconds) or 0, maxCharge or 1)
			if projCtrl and type(projCtrl.getChargeTime) == "function"
				and tonumber(projCtrl.overchargeStartTime) and projCtrl.overchargeStartTime > 0 then
				local ok, ct = pcall(projCtrl.getChargeTime, projCtrl)
				if ok and tonumber(ct) and ct > 0 then
					projCtrl.overchargeStartTime = tick() - ct - 0.05
				end
			end
		end

		local function destroyCircle()
			if fovCircle then
				pcall(function()
					fovCircle.Visible = false
					fovCircle:Remove()
				end)
				fovCircle = nil
			end
		end

		local function restoreProjCtrlHooks()
			if hookedCtrl then
				if origCalc and hookedCtrl.calculateImportantLaunchValues then
					hookedCtrl.calculateImportantLaunchValues = origCalc
				end
				if origLaunch and hookedCtrl.launchProjectile then
					hookedCtrl.launchProjectile = origLaunch
				end
			end
			hookedCtrl, origCalc, origLaunch = nil, nil, nil
		end

		local function ensureProjCtrlHooks()
			local bedwars = ctx.bedwars
			local projCtrl = bedwars and bedwars.ProjectileController
			if type(projCtrl) ~= "table" then
				return
			end
			if hookedCtrl == projCtrl then
				return
			end
			restoreProjCtrlHooks()
			hookedCtrl = projCtrl

			if type(projCtrl.calculateImportantLaunchValues) == "function" then
				origCalc = projCtrl.calculateImportantLaunchValues
				projCtrl.calculateImportantLaunchValues = function(self, projectileHandler, isPreviewBool, tool, ...)
					if isPreviewBool ~= true then
						applyFullChargeIfEnabled(self, projectileHandler, tool)
					end
					local res = origCalc(self, projectileHandler, isPreviewBool, tool, ...)
					if isPreviewBool == true then
						return res
					end
					local st = shared.__SarHub_SilentAim
					local redirected = false
					if st and st.active and st.targetPos and type(res) == "table" and typeof(res.initialVelocity) == "Vector3" then
						local launchOrigin = typeof(res.positionFrom) == "Vector3" and res.positionFrom or st.origin
						local launchSpeed = res.initialVelocity.Magnitude
						local launchGrav = type(res.gravitationalAcceleration) == "number" and res.gravitationalAcceleration or st.gravity
						local unitDir = resolveDirection(launchOrigin, launchSpeed > 1 and launchSpeed or st.speed, launchGrav, st)
						if unitDir then
							res.initialVelocity = unitDir * launchSpeed
							redirected = true
							st.lastHookKind = "CalcLaunch"
							st.lastRedirectAt = os.clock()
						end
					end
					notifyDebugCapture("projCtrl", {
						fn = "calculateImportantLaunchValues",
						redirected = redirected,
						fullCharge = fullChargeToggle and fullChargeToggle.enabled == true,
						speed = type(res) == "table" and typeof(res.initialVelocity) == "Vector3" and res.initialVelocity.Magnitude or nil,
					})
					return res
				end
			end

			if type(projCtrl.launchProjectile) == "function" then
				origLaunch = projCtrl.launchProjectile
				projCtrl.launchProjectile = function(self, itemType, arg3, projectileHandler, tool, ...)
					applyFullChargeIfEnabled(self, projectileHandler, tool, itemType, arg3)
					local st = shared.__SarHub_SilentAim
					local redirected = false
					if st and st.active and st.targetPos and type(projectileHandler) == "table" then
						local launchOrigin = st.origin
						local unitDir = resolveDirection(launchOrigin, st.speed, st.gravity, st)
						if launchOrigin and unitDir then
							projectileHandler.lockedAimPoint = nil
							projectileHandler.targetPoint = launchOrigin + unitDir * 1200
							redirected = true
							st.lastHookKind = "LaunchProj"
							st.lastRedirectAt = os.clock()
						end
					end
					notifyDebugCapture("projCtrl", {
						fn = "launchProjectile",
						itemType = itemType,
						redirected = redirected,
						velocityMult = type(projectileHandler) == "table" and projectileHandler.velocityMultiplier or nil,
					})
					return origLaunch(self, itemType, arg3, projectileHandler, tool, ...)
				end
			end
		end

		local function clearSilentState()
			local st = shared.__SarHub_SilentAim
			if st and st.source == "ProjectileAimbot" then
				st.active = false
				st.targetPos = nil
				st.rawTargetPos = nil
				st.targetEntity = nil
				st.origin = nil
				st.solveForOrigin = nil
			end
			if fovCircle then
				fovCircle.Color = FOV_IDLE_COLOR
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
			restoreProjCtrlHooks()
			clearSilentState()
			destroyCircle()
		end

		if type(slinky.clean) == "function" then
			slinky:clean(cleanup)
		end

		mod = combat:module("ProjectileAimbot", {
			about = "Hybrid/Silent/Camera/Flick projectile aimbot using prediction.SolveTrajectory.",
			toggled = function(enabled)
				if not enabled then
					cleanup()
					return
				end

				local mode = modeDropdown and modeDropdown.value or "Silent"
				if mode == "Hybrid" or mode == "Silent" then
					installMetamethodHooks()
					ensureProjCtrlHooks()
				end

				local lastBestPos = nil
				local flickUntil, flickTarget, flickSavedCF = 0, nil, nil
				local lastTriggerClock = 0

				if not inputEndedConn and UserInputService.InputEnded then
					inputEndedConn = UserInputService.InputEnded:Connect(function(input)
						local curMode = modeDropdown and modeDropdown.value or "Silent"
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
					local triggerDown = isTriggerActive(triggerMode)
					if triggerDown then
						lastTriggerClock = os.clock()
					elseif triggerMode ~= "Always" then
						-- Preserve Silent state briefly on LMB/RMB release because BedWars bows fire in InputEnded.
						if (os.clock() - lastTriggerClock) > 0.15 then
							clearSilentState()
							return
						end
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

					local fovOrigin = cam.CFrame.Position
					local look = cam.CFrame.LookVector
					local lpChar = lplr and lplr.Character
					local lpHead = lpChar and lpChar:FindFirstChild("Head")
					local shootOrigin = (lpHead and lpHead.Position) or fovOrigin
					local maxRange = rangeSlider and rangeSlider.value or 250
					local halfFovRad = math.rad(fovDeg) * 0.5
					local partChoice = partDropdown and partDropdown.value or "RootPart"
					local allowPlayers = not targetsFilter or not targetsFilter.players or targetsFilter.players.enabled ~= false
					local allowNpcs = not targetsFilter or not targetsFilter.npcs or targetsFilter.npcs.enabled ~= false
					local wallcheck = not targetsFilter or not targetsFilter.walls or targetsFilter.walls.enabled ~= false
					local usePred = (predictionToggle and predictionToggle.enabled and prediction and type(prediction.SolveTrajectory) == "function") and true or false
					local rayParams = buildWallRayParams(lpChar)
					local okPing, rawPing = pcall(function() return lplr and lplr.GetNetworkPing and lplr:GetNetworkPing() or 0 end)
					local ping = okPing and type(rawPing) == "number" and rawPing or 0
					local worldGrav = Workspace.Gravity or DEFAULT_GRAVITY

					local function solveTargetFor(ent, aimPart, launchOrigin, launchSpeed, launchGrav)
						if not usePred then
							return nil, nil
						end
						local root = ent.RootPart
						if not root then
							return nil, nil
						end
						local vel = root.AssemblyLinearVelocity or root.Velocity or Vector3.zero
						local offset = aimPart.Position - root.Position
						local airborne
						if ent.Humanoid then
							airborne = ent.Humanoid.FloorMaterial == Enum.Material.Air
						end
						local playerHeight = ent.HipHeight or (ent.Humanoid and ent.Humanoid.HipHeight) or 2
						return prediction.SolveTrajectory(
							launchOrigin,
							launchSpeed,
							launchGrav,
							root.Position,
							vel,
							worldGrav,
							playerHeight,
							0,
							rayParams,
							offset,
							ping,
							airborne,
							root
						)
					end

					local priorityMode = priorityDropdown and priorityDropdown.value or "Players first"
					local bestEnt, bestPart, bestAngle, bestAimPos, bestPred, bestIsPlayer = nil, nil, halfFovRad, nil, false, nil
					for _, ent in ipairs((entitylib and entitylib.List) or {}) do
						if ent and ent.Targetable and not ent.Friend and ent.RootPart and ent.Humanoid and ent.Humanoid.Health > 0
							and not (entitylib.isFriendlyNpc and entitylib.isFriendlyNpc(ent.Character, lplr)) then
							local isPlayer = ent.Player ~= nil
							if (isPlayer and allowPlayers) or (not isPlayer and allowNpcs) then
								local aimPart = getAimPart(ent, partChoice)
								if aimPart then
									local delta = aimPart.Position - fovOrigin
									local dist = delta.Magnitude
									if dist > 0.01 and dist <= maxRange then
										local angle = math.acos(math.clamp(look:Dot(delta.Unit), -1, 1))
										local canBeat = false
										if angle <= halfFovRad then
											if bestIsPlayer == nil then
												canBeat = true
											elseif priorityMode == "Players first" and isPlayer ~= bestIsPlayer then
												canBeat = isPlayer
											elseif priorityMode == "NPCs first" and isPlayer ~= bestIsPlayer then
												canBeat = not isPlayer
											else
												canBeat = angle < bestAngle
											end
										end
										if canBeat then
											local solved, flightTime = solveTargetFor(ent, aimPart, shootOrigin, speed, gravity)
											local candPos = solved or aimPart.Position
											local candPred = solved ~= nil
											local clear = true
											if wallcheck then
												if candPred and flightTime and type(prediction.IsTrajectoryClear) == "function" then
													clear = prediction.IsTrajectoryClear(shootOrigin, candPos, gravity, flightTime, rayParams, aimPart, isPartIgnoredForWalls)
												else
													clear = isLineClear(shootOrigin, aimPart.Position, rayParams, ent.Character or aimPart.Parent)
												end
											end
											if clear then
												bestAngle = angle
												bestEnt = ent
												bestPart = aimPart
												bestAimPos = candPos
												bestPred = candPred
												bestIsPlayer = isPlayer
											end
										end
									end
								end
							end
						end
					end

					if not bestEnt or not bestPart or not bestAimPos then
						clearSilentState()
						lastBestPos = nil
						return
					end

					if (bestAimPos - shootOrigin).Magnitude < 0.01 then
						clearSilentState()
						return
					end

					if fovCircle then
						fovCircle.Color = FOV_LOCK_COLOR
					end

					lastBestPos = bestAimPos
					if ctx.targetinfo and ctx.targetinfo.Targets then
						ctx.targetinfo.Targets[bestEnt] = os.clock() + 1.5
					end

					local curMode = modeDropdown and modeDropdown.value or "Silent"
					if curMode == "Hybrid" or curMode == "Silent" then
						installMetamethodHooks()
						ensureProjCtrlHooks()
						local st = shared.__SarHub_SilentAim
						st.active = true
						st.targetPos = bestAimPos
						st.rawTargetPos = bestPart.Position
						st.targetEntity = bestEnt
						st.origin = shootOrigin
						st.speed = speed
						st.gravity = gravity
						st.predicted = bestPred
						st.source = "ProjectileAimbot"
						st.solveForOrigin = function(launchOrigin, launchSpeed, launchGrav)
							if not (bestEnt and bestEnt.Humanoid and bestEnt.Humanoid.Health > 0 and bestPart and bestPart.Parent) then
								return nil, nil
							end
							local solved = solveTargetFor(bestEnt, bestPart, launchOrigin, launchSpeed or speed, launchGrav or gravity)
							local pt = solved or bestPart.Position
							local d = pt - launchOrigin
							if d.Magnitude <= 0.01 then
								return nil, nil
							end
							if not solved and (launchGrav or gravity) > 0 then
								local spd = math.max(launchSpeed or speed, 1)
								local ft = d.Magnitude / spd
								pt = pt + Vector3.new(0, 0.5 * (launchGrav or gravity) * ft * ft, 0)
								d = pt - launchOrigin
								if d.Magnitude <= 0.01 then
									return nil, nil
								end
							end
							return d.Unit, pt
						end
					else
						clearSilentState()
						if fovCircle then
							fovCircle.Color = FOV_LOCK_COLOR
						end
					end

					if (curMode == "Hybrid" or curMode == "Camera") and (triggerDown or triggerMode == "Always") then
						local smooth = smoothingSlider and smoothingSlider.value or 6
						local alpha = math.clamp((dt or (1 / 60)) * math.max(21 - smooth, 1), 0, 1)
						local aimDir = (bestAimPos - shootOrigin).Unit
						cam.CFrame = cam.CFrame:Lerp(CFrame.lookAt(fovOrigin, fovOrigin + aimDir), alpha)
					end
				end

				bound = true
				RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Camera.Value + 5, step)
			end,
		})

		modeDropdown = mod:dropdown("Mode", { choices = { "Silent", "Hybrid", "Camera", "Flick" }, default = "Silent" })
		triggerDropdown = mod:dropdown("Trigger", { choices = { "Always", "Hold LMB", "Hold RMB" } })
		priorityDropdown = mod:dropdown("Target Priority", { choices = { "Players first", "NPCs first", "Closest Angle" }, default = "Players first" })
		fovSlider = mod:slider("FOV", { min = 1, max = 360, default = 90, suffix = "°" })
		rangeSlider = mod:slider("Range", { min = 10, max = 500, default = 250, suffix = "m" })
		targetsFilter = mod:targets({ players = true, npcs = true, walls = true })
		predictionToggle = mod:toggle("Prediction", { default = true })
		fullChargeToggle = mod:toggle("Force Full Charge", { default = false })
		smoothingSlider = mod:slider("Smoothing", { min = 1, max = 20, default = 6 })
		handCheckToggle = mod:toggle("Hand check", { default = true })
		firstPersonToggle = mod:toggle("1st Person Only", { default = false })
		partDropdown = mod:dropdown("Target part", { choices = { "RootPart", "Head" } })
		fovCircleToggle = mod:toggle("FOV Circle", { default = true })
	end,
}
