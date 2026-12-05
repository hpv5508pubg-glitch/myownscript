-- Adapter layer wiring runtimeCtx (shared.bedwars) + slinky UI categories into:
-- 14_motion_predictor, 16_projectile_tracer, 17_target_scanner,
-- 18_killaura, 19_scaffold, 21_projectile_aura, 22_self_knockback.

local CombatWorldWiring = {}

local TARGET_MODULE_SPECS = {
	motionPredictor = { "motionPredictor", "MotionPredictor", "14_motion_predictor" },
	projectileTracer = { "projectileTracer", "ProjectileTracer", "16_projectile_tracer" },
	targetScanner = { "targetScanner", "TargetScanner", "17_target_scanner" },
	killaura = { "killaura", "Killaura", "18_killaura" },
	scaffold = { "scaffold", "Scaffold", "19_scaffold" },
	projectileAura = { "projectileAura", "ProjectileAura", "21_projectile_aura" },
	selfKnockback = { "selfKnockback", "SelfKnockback", "22_self_knockback" },
}

-- shortcut: PRED motion/timing constants approximate server/private PRED table values, tune if vertical or ping lead drifts
local PRED_CONSTANTS = {
	dtScale = 0.05,
	FALL_HOLD = 0.14,
	STALE = 0.75,
	TELEPORT = 120,
	EXTRA_MOVE = 0.09,
	DRIFT = 0.14,
	TURN_MAX = 8,
	TURN_SMOOTH = 0.08,
	SAMPLE = 0.05,
	SAMPLES = 5,
	SCORE_TAU = 0.35,
	MAX_SPEED = 42,
	TURN = 0.12,
	VY_GAP = 10,
	SELF_LAG = 0.05,
	CAP = 0.25,
	MARGIN = 0.18,
	PRECISE_SLACK = 0.03,
}

local SWORD_REACH_FALLBACK = 14.4
local DEFAULT_ATTACK_COOLDOWN = 0.12
local MAX_TRACERS = 16

local KIT_MULTI_PROJECTILES = {
	feather_bow = { "triple_shot" },
	flower_bow = { "flower_arrow" },
	flower_crossbow = { "flower_arrow" },
	flower_headhunter = { "flower_arrow" },
	life_bow = { "life_arrow" },
	life_crossbow = { "life_arrow" },
	life_headhunter = { "life_arrow" },
}

local IGNORED_TOOL_PATTERNS = {
	"hammer",
	"pickaxe",
	"shears",
}

local function isFiniteNumber(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isFiniteVector(vec)
	return typeof(vec) == "Vector3"
		and isFiniteNumber(vec.X)
		and isFiniteNumber(vec.Y)
		and isFiniteNumber(vec.Z)
end

local function resolveModuleTable(modulesOverride, runtimeCtx, aliases)
	local candidates = {
		modulesOverride,
		runtimeCtx and runtimeCtx.modules,
		shared and shared.PistonwareModules,
	}
	for _, container in ipairs(candidates) do
		if type(container) == "table" then
			for _, alias in ipairs(aliases) do
				if type(container[alias]) == "table" then
					return container[alias]
				end
			end
		end
	end
	if type(isfile) == "function" and type(readfile) == "function" and type(loadstring) == "function" then
		local baseDirs = { "pistonware_clean/", "pistonware/", "" }
		for _, dir in ipairs(baseDirs) do
			for _, alias in ipairs(aliases) do
				local path = dir .. alias .. ".lua"
				local existsOk, fileExists = pcall(isfile, path)
				if existsOk and fileExists then
					local readOk, source = pcall(readfile, path)
					if readOk and type(source) == "string" then
						local compiledFn = loadstring(source, "=" .. path)
						if type(compiledFn) == "function" then
							local runOk, loaded = pcall(compiledFn)
							if runOk and type(loaded) == "table" then
								return loaded
							end
						end
					end
				end
			end
		end
	end
	return nil
end

local function resolveAllModules(modulesOverride, runtimeCtx)
	local resolved = {}
	for key, aliases in pairs(TARGET_MODULE_SPECS) do
		local mod = resolveModuleTable(modulesOverride, runtimeCtx, aliases)
		if type(mod) ~= "table" then
			error("[26_wire_combat_world] Missing target module: " .. aliases[3], 2)
		end
		resolved[key] = mod
	end
	return resolved
end

local function bindConnection(connections, uiRoot, signal, callback)
	if not signal or type(signal.Connect) ~= "function" then
		return nil
	end
	local conn = signal:Connect(callback)
	if conn then
		if type(connections) == "table" then
			table.insert(connections, conn)
		end
		if uiRoot and type(uiRoot.clean) == "function" then
			pcall(uiRoot.clean, uiRoot, conn)
		end
	end
	return conn
end

local function trackObjectCleanup(connections, uiRoot, instance)
	if not instance then
		return instance
	end
	local cleanupToken = {
		Disconnect = function()
			pcall(function()
				if instance.Destroy then
					instance:Destroy()
				end
			end)
		end,
	}
	if type(connections) == "table" then
		table.insert(connections, cleanupToken)
	end
	if uiRoot and type(uiRoot.clean) == "function" then
		pcall(uiRoot.clean, uiRoot, instance)
	end
	return instance
end

local function syncThreadIdentity(uiRoot)
	if uiRoot and uiRoot.threadFix and type(setthreadidentity) == "function" then
		pcall(setthreadidentity, 8)
	end
end

local function orientBeamPart(position, direction)
	local dir = (typeof(direction) == "Vector3" and direction.Magnitude > 1e-4) and direction.Unit or Vector3.new(0, 0, -1)
	local referenceUp = math.abs(dir.Y) > 0.99 and Vector3.new(1, 0, 0) or Vector3.new(0, 1, 0)
	local lookAxis = dir:Cross(referenceUp).Unit
	local upAxis = lookAxis:Cross(dir).Unit
	return CFrame.fromMatrix(position, dir, upAxis, -lookAxis)
end

local function createInvisibleAnchorPart(position, parentObj)
	local part = Instance.new("Part")
	part.Name = "PWTracerAnchor"
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.CFrame = CFrame.new(position)
	part.Parent = parentObj or workspace
	return part
end

local function getServerClock(runtimeCtx)
	local ok, serverTime = pcall(function()
		return workspace:GetServerTimeNow()
	end)
	if ok and isFiniteNumber(serverTime) then
		return serverTime
	end
	if runtimeCtx and runtimeCtx.runService and type(os.clock) == "function" then
		return os.clock()
	end
	return tick()
end

local function buildMotionStateFactory()
	local function resetMotionState(rootPos, now, isAirborne)
		return {
			anchor = rootPos,
			anchorT = now,
			anchorY = rootPos.Y,
			pos = rootPos,
			lastPos = rootPos,
			lastT = now,
			lastVelT = now,
			vel = Vector3.zero,
			rawVel = Vector3.zero,
			assembly = Vector3.zero,
			vy = 0,
			vyInt = 0,
			vx = 0,
			vz = 0,
			vzInt = 0,
			vxInt = 0,
			air = isAirborne and true or false,
			airSince = isAirborne and now or nil,
			notFallAt = now,
			landedAt = not isAirborne and now or 0,
			samples = {},
		}
	end

	local predConfig = {
		dtScale = PRED_CONSTANTS.dtScale,
		FALL_HOLD = PRED_CONSTANTS.FALL_HOLD,
		markVertical = function(state, rootPos, rawVel, now, isAirborne)
			local prevT = state.lastVelT or now
			local dt = math.max(now - prevT, 1e-3)
			local vyVal = typeof(rawVel) == "Vector3" and rawVel.Y or 0
			local gravity = (workspace and workspace.Gravity) or 196.2
			local prevVy = state.vy or vyVal
			if not isAirborne or (vyVal - prevVy) / dt > -0.5 * gravity then
				state.notFallAt = now
			end
			if state.air and not isAirborne then
				state.landedAt = now
			end
			state.air = isAirborne and true or false
			state.vy = vyVal
			state.pos = rootPos
		end,
	}

	return resetMotionState, predConfig
end

local function getEntityRoot(entity)
	if type(entity) ~= "table" then
		return nil
	end
	if entity.RootPart then
		return entity.RootPart
	end
	local char = entity.Character
	return char and (char.PrimaryPart or char:FindFirstChild("HumanoidRootPart")) or nil
end

local function isEntityAirborne(entity, rootPart)
	local humanoid = entity and entity.Humanoid
	if humanoid and type(humanoid.GetState) == "function" then
		local ok, humState = pcall(function()
			return humanoid:GetState()
		end)
		if ok and (humState == Enum.HumanoidStateType.Freefall or humState == Enum.HumanoidStateType.Jumping) then
			return true
		end
	end
	return humanoid and humanoid.FloorMaterial == Enum.Material.Air or (rootPart and math.abs(rootPart.AssemblyLinearVelocity.Y) > 6)
end

local function buildTargetScannerCtx(runtimeCtx)
	local entitylib = runtimeCtx.entitylib
	local playersService = runtimeCtx.playersService
	local collectionService = runtimeCtx.collectionService
	local potsCache = {}
	local nextPotsScan = 0

	local function refreshPots()
		local now = os.clock()
		if now < nextPotsScan then
			return potsCache
		end
		nextPotsScan = now + 0.5
		table.clear(potsCache)
		if collectionService and type(collectionService.GetTagged) == "function" then
			local ok, tagged = pcall(function()
				return collectionService:GetTagged("Pot")
			end)
			if ok and type(tagged) == "table" then
				for _, item in ipairs(tagged) do
					if typeof(item) == "Instance" and item:IsA("Model") and item.PrimaryPart then
						table.insert(potsCache, item)
					end
				end
			end
		end
		return potsCache
	end

	return setmetatable({
		entityLib = entitylib,
		localPlayer = runtimeCtx.lplr,
		playersService = playersService,
		isValidEntity = function(ent)
			if type(ent) ~= "table" or not ent.Targetable or not ent.RootPart then
				return false
			end
			if isFiniteNumber(ent.Health) and ent.Health <= 0 then
				return false
			end
			if type(entitylib.isTargetable) == "function" then
				local ok, allowed = pcall(entitylib.isTargetable, ent)
				if ok then
					return allowed == true
				end
			end
			return true
		end,
		getTagged = function(tag)
			if not collectionService or type(collectionService.GetTagged) ~= "function" then
				return {}
			end
			local ok, tagged = pcall(function()
				return collectionService:GetTagged(tag)
			end)
			return (ok and type(tagged) == "table") and tagged or {}
		end,
	}, {
		__index = function(_, key)
			if key == "pots" then
				return refreshPots()
			end
			return nil
		end,
	})
end

local function wireMotionTracker(runtimeCtx, motionPredictorMod)
	local resetMotionState, predConfig = buildMotionStateFactory()
	local motionStateMap = {}
	local entitylib = runtimeCtx.entitylib

	local function trackEntity(entity, now)
		if type(entity) ~= "table" or not entity.Targetable then
			return nil
		end
		local rootPart = getEntityRoot(entity)
		if not rootPart then
			return nil
		end
		local airborne = isEntityAirborne(entity, rootPart)
		motionPredictorMod.TrackEntityMotion(
			entity,
			rootPart,
			now,
			airborne,
			motionStateMap,
			predConfig,
			isFiniteNumber,
			resetMotionState
		)
		return motionStateMap[entity]
	end

	local function stepAll(now)
		local seen = {}
		local list = entitylib and entitylib.List or {}
		for _, entity in ipairs(list) do
			if entity.Targetable and entity.RootPart then
				seen[entity] = true
				trackEntity(entity, now)
			end
		end
		for entity in pairs(motionStateMap) do
			if not seen[entity] then
				motionStateMap[entity] = nil
			end
		end
	end

	local function getState(entity)
		return motionStateMap[entity]
	end

	local function clear()
		table.clear(motionStateMap)
	end

	return {
		stepAll = stepAll,
		trackEntity = trackEntity,
		getState = getState,
		clear = clear,
		stateMap = motionStateMap,
	}
end

local function createSwordRemoteAdapter(bedwars, remotes)
	return {
		FireServer = function(_, payload)
			if not bedwars or not bedwars.Client or not remotes or not remotes.AttackEntity then
				return nil
			end
			local ok, remoteObj = pcall(function()
				return bedwars.Client:Get(remotes.AttackEntity)
			end)
			if not ok or not remoteObj then
				return nil
			end
			if type(remoteObj.SendToServer) == "function" then
				return remoteObj:SendToServer(payload)
			end
			local instanceObj = remoteObj.instance
			if instanceObj and type(instanceObj.FireServer) == "function" then
				return instanceObj:FireServer(payload)
			end
			return nil
		end,
	}
end

local function buildLocalProjectileCaster(runtimeCtx)
	local bedwars = runtimeCtx.bedwars
	local remotes = runtimeCtx.remotes
	local store = runtimeCtx.store
	local httpService = runtimeCtx.httpService
	local getItem = runtimeCtx.getItem
	local switchItem = runtimeCtx.switchItem

	local function fireProjectile(tool, ammoType, projectileType, origin, targetPos, velocity, drawDuration)
		if not bedwars or not bedwars.Client or not remotes or not remotes.FireProjectile then
			return false
		end
		local shotId = httpService and httpService:GenerateGUID(false) or tostring(os.clock())
		local drawId = httpService and httpService:GenerateGUID(true) or shotId
		-- shortcut: -0.045 server timestamp lead taken from BedWars ProjectileFire wrapper; tune if server rejects shot timestamps
		local firedAt = getServerClock(runtimeCtx) - 0.045
		local meta = { drawDurationSec = drawDuration or 1, shotId = shotId }

		local remoteOk, remoteWrapper = pcall(function()
			return bedwars.Client:Get(remotes.FireProjectile)
		end)
		if not remoteOk or not remoteWrapper then
			return false
		end

		if bedwars.ProjectileController and type(bedwars.ProjectileController.createLocalProjectile) == "function" then
			pcall(function()
				bedwars.ProjectileController:createLocalProjectile(
					tool,
					ammoType,
					projectileType,
					origin,
					drawId,
					velocity,
					meta,
					nil,
					nil,
					tool
				)
			end)
		end

		local invoker = remoteWrapper.instance
		if invoker and type(invoker.InvokeServer) == "function" then
			local invokeOk, result = pcall(function()
				return invoker:InvokeServer(tool, ammoType, projectileType, origin, targetPos, velocity, drawId, meta, firedAt)
			end)
			return invokeOk and result ~= false
		elseif type(remoteWrapper.CallServer) == "function" then
			local callOk, result = pcall(function()
				return remoteWrapper:CallServer(tool, ammoType, projectileType, origin, targetPos, velocity, drawId, meta, firedAt)
			end)
			return callOk and result ~= false
		end
		return false
	end

	local function killauraFireProjectile(target)
		if not target or not target.RootPart then
			return false
		end
		local entitylib = runtimeCtx.entitylib
		if not entitylib or not entitylib.isAlive or not entitylib.character or not entitylib.character.RootPart then
			return false
		end
		if store and type(store.handHeld) == "function" and store.handHeld("fireball") then
			return false
		end
		local fireballEntry = type(getItem) == "function" and getItem("fireball") or nil
		local fireballTool = fireballEntry and fireballEntry.tool or nil
		if not fireballTool then
			return false
		end
		local fireballMeta = bedwars and bedwars.ProjectileMeta and bedwars.ProjectileMeta.fireball
		local launchSpeed = (fireballMeta and fireballMeta.launchVelocity) or 100
		local origin = entitylib.character.RootPart.Position
		local aimPos = target.RootPart.Position
		local delta = aimPos - origin
		if delta.Magnitude < 1e-3 then
			return false
		end
		local velocity = delta.Unit * launchSpeed
		if type(switchItem) == "function" then
			pcall(switchItem, fireballTool, true)
		end
		return fireProjectile(fireballTool, "fireball", "fireball", origin, aimPos, velocity, 1)
	end

	return fireProjectile, killauraFireProjectile
end

local function wireKillaura(runtimeCtx, modules, motionTracker, targetScannerCtx, sharedCombatState)
	local slinky = runtimeCtx.slinky
	local combatCat = slinky.categories.Combat
	local entitylib = runtimeCtx.entitylib
	local bedwars = runtimeCtx.bedwars
	local remotes = runtimeCtx.remotes
	local store = runtimeCtx.store
	local inputService = runtimeCtx.inputService
	local RunLoops = runtimeCtx.RunLoops
	local connections = runtimeCtx.slinkyConnections
	local lplr = runtimeCtx.lplr
	local playersService = runtimeCtx.playersService
	local predictionLib = runtimeCtx.prediction or runtimeCtx.Prediction
	local sortmethods = runtimeCtx.sortmethods or {}
	local targetinfo = runtimeCtx.targetinfo
	local killauraMod = modules.killaura
	local scannerMod = modules.targetScanner

	local activeRef = { value = false }
	local dirtyRef = { value = false }
	local lastHandRef = { value = nil }
	local lastOverlayKeyRef = { value = nil }
	local lastOverlayClockRef = { value = 0 }
	local handLockRef = { value = false }
	local fhHoldUntilRef = { value = 0 }
	local nextSwingClockRef = { value = 0 }
	local overrideShowRef = { value = false }
	local targetAimPosRef = { value = nil }
	local requestProjectileEvent = trackObjectCleanup(connections, slinky, Instance.new("BindableEvent"))
	local handInvValue = trackObjectCleanup(connections, slinky, Instance.new("ObjectValue"))
	handInvValue.Name = "KillauraHandInv"

	local boxPool = {}
	local particlePool = {}
	local predTargets = {}
	local trackedList = {}
	local fhSelfState = { pos = Vector3.zero, vel = Vector3.zero, updatedAt = 0 }

	local sortChoices = { "Distance" }
	for methodName in pairs(sortmethods) do
		if not table.find(sortChoices, methodName) then
			table.insert(sortChoices, methodName)
		end
	end

	local attackRangeSlider
	local swingRangeSlider
	local fovSlider
	local sortSetting
	local targetPriority
	local maxTargetsSlider
	local targetFilter
	local aliveGuardToggle
	local swingSyncToggle
	local mouseOnly
	local inMatchOnly
	local hitChanceRange
	local swingCooldownRange
	local cooldownSlider
	local noCooldown
	local syncToggle1
	local syncToggle2
	local syncThresholdSlider
	local rateLimitSlider
	local faceTargetToggle
	local lockTargetPosToggle
	local noSwingAnimToggle
	local hideViewmodelSwingToggle
	local useSelectedHand
	local requireEquipped
	local noRide
	local suppressToggle
	local pauseOnCondition
	local killauraFireProjToggle
	local inRangeColor
	local outOfRangeColor

	local function ensurePoolSize(count)
		for index = #boxPool + 1, count do
			local box = Instance.new("BoxHandleAdornment")
			box.Name = "KillauraBox_" .. tostring(index)
			box.AlwaysOnTop = true
			box.ZIndex = 5
			box.Visible = false
			box.Parent = workspace
			trackObjectCleanup(connections, slinky, box)
			boxPool[index] = box
		end
		for index = #particlePool + 1, count do
			local holder = Instance.new("Part")
			holder.Name = "KillauraTargetPart_" .. tostring(index)
			holder.Size = Vector3.new(0.4, 0.4, 0.4)
			holder.Transparency = 1
			holder.Anchored = true
			holder.CanCollide = false
			holder.CanTouch = false
			holder.CanQuery = false
			local particles = Instance.new("ParticleEmitter")
			particles.Enabled = true
			particles.Rate = 24
			particles.Lifetime = NumberRange.new(0.25, 0.4)
			particles.Speed = NumberRange.new(0, 0.5)
			particles.Parent = holder
			trackObjectCleanup(connections, slinky, holder)
			particlePool[index] = holder
		end
	end
	ensurePoolSize(4)

	local particleFolder = trackObjectCleanup(connections, slinky, Instance.new("Folder"))
	particleFolder.Name = "KillauraParticles"
	particleFolder.Parent = workspace

	local function clearPools()
		for _, box in ipairs(boxPool) do
			box.Visible = false
			box.Adornee = nil
		end
		for _, holder in ipairs(particlePool) do
			holder.Parent = nil
			holder.CFrame = CFrame.new(0, -1000, 0)
		end
	end

	local hitState

	local function clearTrackedTargets()
		if hitState then
			hitState.Count = 0
		end
		table.clear(trackedList)
		table.clear(predTargets)
	end

	local function cleanupDisabled()
		activeRef.value = false
		dirtyRef.value = false
		Attacking = false
		sharedCombatState.KillauraTarget = nil
		runtimeCtx.KillauraTarget = nil
		if store then
			store.KillauraTarget = nil
		end
		targetAimPosRef.value = nil
		handLockRef.value = false
		clearPools()
		clearTrackedTargets()
		if slinky and type(slinky.updateOverlay) == "function" then
			pcall(slinky.updateOverlay, slinky)
		end
	end

	local rateHitTimestamps = {}
	hitState = {
		HitCall = 0,
		Sword = nil,
		Meta = nil,
		Count = 0,
		Gap = DEFAULT_ATTACK_COOLDOWN,
		Synchronized = false,
		SwingRange = 20,
		WeaponReach = SWORD_REACH_FALLBACK,
		RateGap = 0,
		TrackedList = trackedList,
		PredTargets = predTargets,
		MinNextClock = 0,
		LastRateHit = 0,
		LastAttackClock = 0,
		LastSeenSwing = 0,
		NextSwingCooldown = 0.16,
		CooldownUntil = 0,
		FhHoldUntil = 0,
		FhOwn = false,
		PWired = true,
		Prediction = { enabled = true },
		RequestAt = 0,
		RequestRing = {},
		ExtraCheck = 0,
		LastHitStep = 0,
		HitStepFallback = 0.25,
		BoxState = {},
		ParticleParent = {},
		FaceAt = 0,
	}

	hitState.selfDead = function()
		return not entitylib or not entitylib.isAlive
	end

	hitState.handHeld = function(tool)
		if store and type(store.handHeld) == "function" then
			return store.handHeld(tool)
		end
		return false
	end

	hitState.itemClaimHeld = function()
		if runtimeCtx.genv and type(runtimeCtx.genv.claimItem) == "function" then
			local ok, claimed = pcall(runtimeCtx.genv.claimItem, "killaura_probe")
			if ok and claimed == false then
				return true
			end
		end
		return hitState.handHeld(nil)
	end

	hitState.preciseWire = function()
		return predictionLib ~= nil
	end

	hitState.preciseInterval = function(gap, _lastAttack, _swordName, _serverNow, cooldown)
		local targetGap = math.max(tonumber(gap) or DEFAULT_ATTACK_COOLDOWN, tonumber(cooldown) or 0)
		return math.max(0, targetGap - PRED_CONSTANTS.PRECISE_SLACK)
	end

	hitState.preciseSpin = function(remaining, gap)
		if type(remaining) ~= "number" or type(gap) ~= "number" then
			return true
		end
		return remaining <= PRED_CONSTANTS.PRECISE_SLACK
	end

	hitState.predictSelf = function(myRoot, now)
		if myRoot then
			fhSelfState.pos = myRoot.Position
			fhSelfState.vel = myRoot.AssemblyLinearVelocity
			fhSelfState.updatedAt = now
		end
		return fhSelfState
	end

	hitState.predictTrack = function(ent, now)
		return motionTracker.trackEntity(ent, now)
	end

	hitState.predictGate = function(target, _targetRoot, _origin, _weaponReach, now)
		if target and not predTargets[target] then
			predTargets[target] = { WaitAt = now, RideAt = 0 }
		end
		return false
	end

	local swordRemote = createSwordRemoteAdapter(bedwars, remotes)
	local _, killauraFireProjectileFn = buildLocalProjectileCaster(runtimeCtx)

	local swordMetaCache = {}
	local function getItemMeta(name)
		if type(name) ~= "string" then
			return nil
		end
		if bedwars and bedwars.ItemMeta then
			return bedwars.ItemMeta[name]
		end
		return swordMetaCache[name]
	end

	local function getSwordCooldown(meta, swordName)
		if type(meta) == "table" then
			if type(meta.sword) == "table" and isFiniteNumber(meta.sword.attackSpeed) then
				return meta.sword.attackSpeed
			end
			if isFiniteNumber(meta.attackSpeed) then
				return meta.attackSpeed
			end
		end
		if type(swordName) == "string" and swordName:find("scythe", 1, true) then
			return 0.28
		end
		return DEFAULT_ATTACK_COOLDOWN
	end

	local function getWeaponReach(meta)
		if type(meta) == "table" and type(meta.sword) == "table" and isFiniteNumber(meta.sword.attackRange) then
			return math.max(SWORD_REACH_FALLBACK, meta.sword.attackRange)
		end
		local combatConst = bedwars and bedwars.CombatConstant
		if type(combatConst) == "table" and isFiniteNumber(combatConst.RAYCAST_SWORD_CHARACTER_DISTANCE) then
			return combatConst.RAYCAST_SWORD_CHARACTER_DISTANCE
		end
		return SWORD_REACH_FALLBACK
	end

	local attackPayload = {
		validate = {
			raycast = {
				cameraPosition = { value = Vector3.zero },
				cursorDirection = { value = Vector3.new(0, 0, -1) },
			},
			targetPosition = { value = Vector3.zero },
			selfPosition = { value = Vector3.zero },
		},
		chargedAttack = { chargeRatio = 0 },
		timeSinceSwingStart = 0,
		weapon = nil,
		entityInstance = nil,
	}

	local preCheckCtx = {
		userInputService = inputService,
		localPlayer = lplr,
		entityLib = entitylib,
		workspace = workspace,
		state = sharedCombatState,
		getClock = function()
			return getServerClock(runtimeCtx)
		end,
		isPaused = function()
			return (runtimeCtx.genv and runtimeCtx.genv.IsLongJumping == true)
				or (store and store.handLock ~= nil)
		end,
		onCharacterTick = function(char)
			local root = char and (char.PrimaryPart or char:FindFirstChild("HumanoidRootPart"))
			if root and char.PrimaryPart ~= root then
				pcall(function()
					char.PrimaryPart = root
				end)
			end
			local realHandInv = char and char:FindFirstChild("HandInvItem")
			if realHandInv and realHandInv.Value ~= nil then
				handInvValue.Value = realHandInv.Value
			elseif store and store.hand and store.hand.tool then
				handInvValue.Value = store.hand.tool
			end
		end,
		aliveGuard = function()
			return entitylib and entitylib.isAlive
		end,
		isStunnedOrBlocked = function()
			return sharedCombatState.StunnedUntil ~= nil and getServerClock(runtimeCtx) < sharedCombatState.StunnedUntil
		end,
		isRestrictedCharacter = function(char)
			return char ~= nil and char:GetAttribute("NoAttack") == true
		end,
		getIgnoredTools = function()
			return IGNORED_TOOL_PATTERNS
		end,
		getToolKey = function(tool)
			return typeof(tool) == "Instance" and tool.Name or nil
		end,
		getFallbackHand = function()
			local swordEntry = store and store.tools and store.tools.sword
			return swordEntry or (store and store.hand)
		end,
		controllers = bedwars or {},
		getSwingInfo = function()
			local controller = bedwars and bedwars.SwordController
			if type(controller) == "table" and isFiniteNumber(controller.lastSwing) then
				return controller
			end
			return nil
		end,
		getItemMeta = getItemMeta,
	}

	local dedupSwingToggle = { enabled = false }
	local hitCtx = {
		hitState = hitState,
		userInputService = inputService,
		entityLib = entitylib,
		workspace = workspace,
		handInvValue = handInvValue,
		getClock = preCheckCtx.getClock,
		getLastAttack = function()
			local swordCtrl = bedwars and bedwars.SwordController
			return swordCtrl and swordCtrl.lastAttack or hitState.LastAttackClock
		end,
		getSwordCooldown = getSwordCooldown,
		getSwingObj = function()
			return bedwars and bedwars.SwordController
		end,
		dedupSwing = dedupSwingToggle,
		noteAttackStep = function(serverNow, gap, _swordName, _sync, _lastAttack, interval)
			hitState.LastAttackClock = serverNow
			hitState.MinNextClock = serverNow + math.max(gap or 0, interval or 0)
		end,
		attackPayload = attackPayload,
		rateGate = function()
			local maxRate = rateLimitSlider and rateLimitSlider.value or 120
			if maxRate <= 0 or maxRate >= 120 then
				return false
			end
			local now = os.clock()
			local cutoff = now - 1.0
			local writeIdx = 0
			for readIdx = 1, #rateHitTimestamps do
				if rateHitTimestamps[readIdx] > cutoff then
					writeIdx = writeIdx + 1
					rateHitTimestamps[writeIdx] = rateHitTimestamps[readIdx]
				end
			end
			for clearIdx = writeIdx + 1, #rateHitTimestamps do
				rateHitTimestamps[clearIdx] = nil
			end
			if writeIdx >= maxRate then
				return true
			end
			rateHitTimestamps[writeIdx + 1] = now
			return false
		end,
		swordRemote = swordRemote,
		noteSwing = function(targetChar)
			if bedwars and bedwars.SwordController then
				bedwars.SwordController.lastSwing = os.clock()
			end
			if targetinfo and targetinfo.Targets then
				local expiry = os.clock() + 5
				if sharedCombatState.KillauraTarget then
					targetinfo.Targets[sharedCombatState.KillauraTarget] = expiry
				elseif targetChar then
					targetinfo.Targets[targetChar] = expiry
				end
			end
		end,
		requestProjectileEvent = requestProjectileEvent,
		fireProjectileAtTarget = function(target)
			return killauraFireProjectileFn(target)
		end,
		killauraFireProjectile = function(target)
			if killauraFireProjToggle and killauraFireProjToggle.enabled then
				return killauraFireProjectileFn(target)
			end
			return false
		end,
	}

	if entitylib and not entitylib._sarhubNpcHooked and type(entitylib.addEntity) == "function" then
		entitylib._sarhubNpcHooked = true
		local function tryAddNpc(inst)
			if typeof(inst) ~= "Instance" or not inst:IsA("Model") then return end
			if playersService and playersService:GetPlayerFromCharacter(inst) then return end
			if inst:FindFirstChildOfClass("Humanoid") and (inst.PrimaryPart or inst:FindFirstChild("HumanoidRootPart")) then
				pcall(entitylib.addEntity, inst, nil)
			end
		end
		for _, child in ipairs(workspace:GetChildren()) do
			tryAddNpc(child)
		end
		table.insert(connections, workspace.ChildAdded:Connect(function(child)
			task.defer(tryAddNpc, child)
		end))
		table.insert(connections, workspace.ChildRemoved:Connect(function(child)
			if type(entitylib.removeEntity) == "function" then
				pcall(entitylib.removeEntity, child)
			end
		end))
	end

	local function onKillauraToggle(enabled)
		if enabled then
			activeRef.value = true
			dirtyRef.value = true
			RunLoops:BindToHeartbeat("PistonwareKillaura", function()
				local auraCtx = runtimeCtx.auraCtx
				if auraCtx then
					motionTracker.stepAll(getServerClock(runtimeCtx))
					hitState.FhHoldUntil = fhHoldUntilRef.value
					killauraMod.StepKillaura(auraCtx)
					if store then
						if hitState.attackReach ~= nil then
							store.attackReach = hitState.attackReach
							store.attackReachUpdate = hitState.attackReachUpdate
						end
						store.KillauraTarget = sharedCombatState.KillauraTarget
					end
				end
			end)
		else
			RunLoops:UnbindFromHeartbeat("PistonwareKillaura")
			cleanupDisabled()
		end
	end

	local killauraModule = combatCat:module("Killaura", {
		toggled = onKillauraToggle,
		about = "Automatically attacks nearby enemies.",
	})

	killauraModule:divider("Range")
	attackRangeSlider = killauraModule:slider("Attack range", {
		min = 1,
		max = 22,
		default = 18,
		decimal = 10,
		suffix = function(val)
			return val == 1 and "stud" or "studs"
		end,
	})
	swingRangeSlider = killauraModule:slider("Swing range", {
		min = 1,
		max = 30,
		default = 22,
		decimal = 10,
		suffix = function(val)
			return val == 1 and "stud" or "studs"
		end,
	})
	fovSlider = killauraModule:slider("Max angle", {
		label = "FOV",
		min = 1,
		max = 360,
		default = 360,
	})

	killauraModule:divider("Targeting")
	sortSetting = killauraModule:dropdown("Sort", {
		choices = sortChoices,
		default = "Distance",
	})
	targetPriority = killauraModule:dropdown("Target Priority", {
		choices = { "Players first", "NPCs first", "Closest" },
		default = "Players first",
	})
	maxTargetsSlider = killauraModule:slider("Max targets", {
		min = 1,
		max = 10,
		default = 3,
	})
	targetFilter = killauraModule:targets({
		players = true,
		npcs = true,
		walls = false,
		milo = false,
	})

	killauraModule:divider("Timing")
	hitChanceRange = killauraModule:range("Hit chance", {
		min = 0,
		max = 100,
		defaultMin = 100,
		defaultMax = 100,
		suffix = "%",
	})
	-- shortcut: swingCooldownRange uses ms (100-220) scaled inside wrapper if needed because :range returns integer bounds in some profiles
	swingCooldownRange = killauraModule:range("Swing cooldown", {
		min = 0.05,
		max = 0.5,
		defaultMin = 0.14,
		defaultMax = 0.2,
		suffix = "s",
	})
	cooldownSlider = killauraModule:slider("Attack delay", {
		min = 0,
		max = 0.5,
		default = 0.12,
		decimal = 100,
		suffix = "s",
	})
	noCooldown = killauraModule:toggle("No cooldown", { default = false })
	syncToggle1 = killauraModule:toggle("Sync timing", { default = true })
	syncToggle2 = killauraModule:toggle("Strict sync", { default = false })
	syncThresholdSlider = killauraModule:slider("Sync threshold", {
		min = 0,
		max = 0.3,
		default = 0.06,
		decimal = 100,
		suffix = "s",
	})
	rateLimitSlider = killauraModule:slider("Rate limit", {
		min = 1,
		max = 120,
		default = 120,
		suffix = "hits/s",
	})

	killauraModule:divider("Behavior")
	aliveGuardToggle = killauraModule:toggle("Alive guard", { default = true })
	swingSyncToggle = killauraModule:toggle("Sync manual swing", { default = false })
	mouseOnly = killauraModule:toggle("Mouse pressed", { default = false })
	inMatchOnly = killauraModule:toggle("Require match", { default = false })
	faceTargetToggle = killauraModule:toggle("Face target", { default = false })
	lockTargetPosToggle = killauraModule:toggle("Lock target", { default = false })
	noSwingAnimToggle = killauraModule:toggle("No swing", { default = false })
	hideViewmodelSwingToggle = killauraModule:toggle("Hide viewmodel swing", { default = false })
	useSelectedHand = killauraModule:toggle("Selected hand only", { default = false })
	requireEquipped = killauraModule:toggle("Require sword", { default = false })
	noRide = killauraModule:toggle("Ignore mounted", { default = true })
	suppressToggle = killauraModule:toggle("Pause on lock", { default = false })
	pauseOnCondition = killauraModule:toggle("Pause while consuming", { default = true })
	killauraFireProjToggle = killauraModule:toggle("Fireball projectile", { default = false })

	killauraModule:divider("Visuals")
	inRangeColor = killauraModule:color("Target in range", {
		hue = 0.06,
		sat = 0.92,
		value = 0.95,
		opacity = 0.4,
	})
	outOfRangeColor = killauraModule:color("Target out of range", {
		hue = 0.6,
		sat = 0.85,
		value = 0.95,
		opacity = 0.25,
	})

	killauraModule.targetPriority = targetPriority
	preCheckCtx.aliveGuard = aliveGuardToggle
	preCheckCtx.swingSyncCheck = swingSyncToggle
	preCheckCtx.mouseOnly = mouseOnly
	preCheckCtx.inMatchOnly = inMatchOnly
	preCheckCtx.pauseOnCondition = pauseOnCondition
	preCheckCtx.useSelectedHand = useSelectedHand

	hitCtx.mouseOnly = mouseOnly
	hitCtx.hitChanceRange = { value = hitChanceRange }
	hitCtx.noRide = noRide
	hitCtx.requireEquipped = requireEquipped
	hitCtx.swingCooldownRange = { value = swingCooldownRange }
	hitCtx.syncInterval = syncThresholdSlider
	hitCtx.noCooldown = noCooldown
	hitCtx.cooldownSlider = cooldownSlider

	local auraCtx = {
		killaura = killauraModule,
		hitState = hitState,
		activeRef = activeRef,
		dirtyRef = dirtyRef,
		boxPool = boxPool,
		particlePool = particlePool,
		clearTrackedTargets = clearTrackedTargets,
		clearPools = clearPools,
		preCheckCtx = preCheckCtx,
		suppressToggle = suppressToggle,
		isSuppressed = function()
			return runtimeCtx.ScaffoldActive == true
		end,
		state = sharedCombatState,
		lastHandRef = lastHandRef,
		getOverlayKey = function()
			return sortSetting and sortSetting.value or "Distance"
		end,
		lastOverlayKeyRef = lastOverlayKeyRef,
		lastOverlayClockRef = lastOverlayClockRef,
		uiRoot = slinky,
		getClock = preCheckCtx.getClock,
		entityLib = entitylib,
		nextMark = function()
			return tick()
		end,
		getReachAndDims = function(_meta)
			return 0, false
		end,
		getWeaponReach = getWeaponReach,
		attackRangeSlider = attackRangeSlider,
		swingRangeSlider = swingRangeSlider,
		fovSlider = fovSlider,
		getAttackGap = function(meta, name)
			return math.max(cooldownSlider.value or DEFAULT_ATTACK_COOLDOWN, getSwordCooldown(meta, name))
		end,
		syncToggle1 = syncToggle1,
		syncToggle2 = syncToggle2,
		syncThresholdSlider = syncThresholdSlider,
		rateLimitSlider = rateLimitSlider,
		targetFilter = targetFilter,
		maxTargetsSlider = maxTargetsSlider,
		buildQueryOpts = function(range, wallcheck, players, npcs, maxTargets, sortFn, extraFilter)
			return {
				Range = range,
				Wallcheck = wallcheck,
				Players = players,
				NPCs = npcs,
				Part = "RootPart",
				Limit = maxTargets,
				Sort = sortFn,
				Milo = extraFilter,
			}
		end,
		resolveSort = function(name)
			if type(name) == "string" and sortmethods[name] then
				return sortmethods[name]
			end
			return nil
		end,
		sortSetting = sortSetting,
		resolveTargetFilter = function(tf)
			return tf and tf.milo and tf.milo.enabled or false
		end,
		sortByPriority = function(targets, mode)
			if type(targets) ~= "table" or #targets <= 1 or mode == "Closest" then
				return targets
			end
			local preferPlayers = (mode ~= "NPCs first")
			local myRoot = entitylib and entitylib.character and entitylib.character.RootPart
			local myPos = myRoot and myRoot.Position or Vector3.zero
			table.sort(targets, function(left, right)
				local leftIsPlayer = left.Player ~= nil
				local rightIsPlayer = right.Player ~= nil
				if leftIsPlayer ~= rightIsPlayer then
					return (leftIsPlayer and preferPlayers) or (not leftIsPlayer and not preferPlayers)
				end
				local leftRoot = getEntityRoot(left)
				local rightRoot = getEntityRoot(right)
				local leftDist = leftRoot and (leftRoot.Position - myPos).Magnitude or math.huge
				local rightDist = rightRoot and (rightRoot.Position - myPos).Magnitude or math.huge
				return leftDist < rightDist
			end)
			return targets
		end,
		combatLocks = runtimeCtx.genv or {},
		handLockRef = handLockRef,
		isEquipBlocked = function()
			return (runtimeCtx.genv and runtimeCtx.genv.ProjectileAuraFiringLock == true)
				or (store and type(store.handHeld) == "function" and store.handHeld(nil))
		end,
		handCache = { HandInv = handInvValue },
		equipTool = function(tool, _delay)
			if type(runtimeCtx.switchItem) == "function" and tool then
				local ok = pcall(runtimeCtx.switchItem, tool, 0)
				return ok
			end
			return false
		end,
		fhHoldUntilRef = fhHoldUntilRef,
		localPlayer = lplr,
		cosHalfHorizFov = function(deg)
			return math.cos(math.rad(math.clamp(deg or 360, 1, 360) * 0.5))
		end,
		cosHalfVertFov = function(deg)
			return math.cos(math.rad(math.clamp(deg or 360, 1, 360) * 0.5))
		end,
		shouldSkipTarget = function(ent)
			if not ent or not ent.Targetable then
				return true
			end
			local tf = targetFilter
			local isPlayer = ent.Player ~= nil
			if isPlayer and tf and tf.players and not tf.players.enabled then
				return true
			end
			if (not isPlayer) and tf and tf.npcs and not tf.npcs.enabled then
				return true
			end
			if tf and tf.walls and tf.walls.enabled and entitylib and entitylib.character and entitylib.character.RootPart and ent.RootPart then
				local origin = entitylib.character.RootPart.Position
				local params = RaycastParams.new()
				params.FilterType = Enum.RaycastFilterType.Exclude
				params.FilterDescendantsInstances = { entitylib.character.Character, ent.Character }
				local hit = workspace:Raycast(origin, ent.RootPart.Position - origin, params)
				if hit ~= nil then
					return true
				end
			end
			return false
		end,
		inFov = function(offset, flatLook, flatRight, cosHoriz, cosVert, checkVert)
			if typeof(offset) ~= "Vector3" or offset.Magnitude < 1e-4 then
				return true
			end
			local flatOffset = Vector3.new(offset.X, 0, offset.Z)
			if flatLook and flatOffset.Magnitude > 1e-4 and flatLook:Dot(flatOffset.Unit) < cosHoriz then
				return false
			end
			if checkVert and flatRight and math.abs(flatRight:Dot(offset.Unit)) > math.sqrt(math.max(0, 1 - cosVert * cosVert)) then
				return false
			end
			return true
		end,
		inRangeColor = inRangeColor,
		outOfRangeColor = outOfRangeColor,
		targetRegistry = targetinfo or { Targets = {} },
		noSwingAnimToggle = noSwingAnimToggle,
		nextSwingClockRef = nextSwingClockRef,
		hideViewmodelSwingToggle = hideViewmodelSwingToggle,
		overrideShowRef = overrideShowRef,
		sharedState = sharedCombatState,
		controllers = bedwars or {},
		getSwordController = function()
			return bedwars and bedwars.SwordController
		end,
		triggerSwingAnim = function()
			local swordCtrl = bedwars and bedwars.SwordController
			if swordCtrl and type(swordCtrl.playSwordSwingAnimation) == "function" then
				pcall(swordCtrl.playSwordSwingAnimation, swordCtrl)
			end
		end,
		hitCtx = hitCtx,
		lockTargetPosToggle = lockTargetPosToggle,
		setTargetPosition = function(pos)
			targetAimPosRef.value = pos
			local root = entitylib and entitylib.character and entitylib.character.RootPart
			if root and pos and faceTargetToggle and faceTargetToggle.enabled then
				local flat = Vector3.new(pos.X, root.Position.Y, pos.Z)
				if (flat - root.Position).Magnitude > 0.05 then
					root.CFrame = CFrame.lookAt(root.Position, flat)
				end
			end
		end,
		targetAimPosRef = targetAimPosRef,
		isVisualsHidden = function()
			return false
		end,
		parkedParticlePos = Vector3.new(0, -1000, 0),
		activeParticleParent = particleFolder,
		faceTargetToggle = faceTargetToggle,
	}

	if entitylib and type(entitylib.AllPosition) ~= "function" then
		entitylib.AllPosition = function(opts)
			local rawSort = opts and opts.Sort
			local adaptedSort = type(rawSort) == "function" and function(left, right)
				return rawSort({ Entity = left }, { Entity = right })
			end or nil
			return scannerMod.ScanTargets(
				opts and opts.Range or 18,
				opts and opts.Limit or 3,
				adaptedSort,
				false,
				nil,
				false,
				targetScannerCtx
			)
		end
	end

	auraCtx.hitCtx.projAuraModule = nil
	runtimeCtx.auraCtx = auraCtx

	local function getCombatHelpers()
		return {
			killauraModule = killauraModule,
			killauraFireProjToggle = killauraFireProjToggle,
			preCheckCtx = preCheckCtx,
			auraCtx = auraCtx,
			hitCtx = hitCtx,
		}
	end

	return getCombatHelpers
end

local function wireProjectileTracers(runtimeCtx, modules)
	local slinky = runtimeCtx.slinky
	local worldCat = slinky.categories.World
	local slinkyEvents = runtimeCtx.slinkyEvents
	local bedwars = runtimeCtx.bedwars
	local RunLoops = runtimeCtx.RunLoops
	local connections = runtimeCtx.slinkyConnections
	local lplr = runtimeCtx.lplr
	local playersService = runtimeCtx.playersService
	local tweenService = runtimeCtx.tweenService
	local predictionLib = runtimeCtx.prediction or runtimeCtx.Prediction
	local tracerMod = modules.projectileTracer

	local activeTracers = {}
	local colorSetting
	local opacitySetting
	local thicknessSetting
	local lifetimeSetting
	local friendlyToggle
	local enemyToggle
	local tracersModule

	local function destroyTracerVisuals(tracer)
		if not tracer then
			return
		end
		if tracer.beam then
			pcall(function()
				tracer.beam.Enabled = false
				tracer.beam:Destroy()
			end)
		end
		if tracer.startPart then
			pcall(function()
				tracer.startPart:Destroy()
			end)
		end
		if tracer.endPart then
			pcall(function()
				tracer.endPart:Destroy()
			end)
		end
	end

	local function finishTracer(tracer, now, _remDt, _reason)
		if tracer.landedAt then
			return
		end
		tracer.landedAt = now
		local fadeTime = math.max(0.05, tracer.lifetime or 1.5)
		local fadeInfo = TweenInfo.new(fadeTime, Enum.EasingStyle.Linear)
		if tweenService and tracer.beam then
			pcall(function()
				tweenService:Create(tracer.beam, fadeInfo, { Width0 = 0, Width1 = 0 }):Play()
			end)
		end
		task.delay(fadeTime + 0.05, function()
			destroyTracerVisuals(tracer)
		end)
	end

	local function updateVisual(tracer, pos, vel, tSec)
		tracer.p = pos
		tracer.v = vel
		tracer.T = tSec
		if tracer.endPart then
			tracer.endPart.CFrame = orientBeamPart(pos, vel)
		end
		local beam = tracer.beam
		if beam then
			beam.CurveSize0 = tracer.v0.Magnitude * tSec / 3
			beam.CurveSize1 = vel.Magnitude * tSec / 3
			if not tracer.shown then
				tracer.shown = true
				beam.Enabled = true
			end
		end
	end

	local function solveGravityAndHint(tracer, impactPos, tBase)
		local timeVal = math.max(tBase or 0.05, 0.05)
		if tracer.s and tracer.v0 and tracer.accel and isFiniteVector(impactPos) then
			local projPos = tracer.s + tracer.v0 * timeVal + 0.5 * tracer.accel * (timeVal * timeVal)
			return timeVal, (impactPos - projPos).Magnitude
		end
		return timeVal, 0
	end

	local tracerParams = {
		finishTracer = finishTracer,
		updateVisual = updateVisual,
		solveGravityAndHint = solveGravityAndHint,
		orientPart = orientBeamPart,
		devLog = function(message)
			if shared and shared.PistonwareDeveloper == true then
				warn("[ProjectileTracers] " .. tostring(message))
			end
		end,
	}

	local function resolveProjectileMeta(name)
		if type(name) ~= "string" or not bedwars or not bedwars.ProjectileMeta then
			return nil
		end
		return bedwars.ProjectileMeta[name]
	end

	local function spawnTracerForShot(shotEvent)
		if not tracersModule or not tracersModule.enabled or type(shotEvent) ~= "table" then
			return
		end
		local isFriendly = shotEvent.shooter == lplr or shotEvent.shooter == (lplr and lplr.Character)
		if isFriendly and friendlyToggle and not friendlyToggle.enabled then
			return
		end
		if (not isFriendly) and enemyToggle and not enemyToggle.enabled then
			return
		end
		local origin = shotEvent.origin or shotEvent.shooterPosition
		local projObj = shotEvent.projectile
		if not isFiniteVector(origin) then
			return
		end
		local root = nil
		if typeof(projObj) == "Instance" then
			root = projObj:IsA("BasePart") and projObj or (projObj:IsA("Model") and projObj.PrimaryPart or projObj:FindFirstChildWhichIsA("BasePart", true))
		end
		if not root then
			return
		end

		if #activeTracers >= MAX_TRACERS then
			local dropped = table.remove(activeTracers, 1)
			destroyTracerVisuals(dropped)
		end

		local projMeta = resolveProjectileMeta(projObj and projObj.Name)
		local gravityMag = tonumber(projMeta and projMeta.gravitationalAcceleration) or 196.2
		local maxFlight = math.clamp(tonumber(projMeta and projMeta.lifetimeSec) or 10, 0.5, 60) + 0.5
		local hue = colorSetting and colorSetting.hue or 0.06
		local sat = colorSetting and colorSetting.sat or 0.92
		local val = colorSetting and colorSetting.value or 0.95
		local beamColor = Color3.fromHSV(hue, sat, val)
		local opacity = opacitySetting and opacitySetting.value or 0.85
		local thickness = thicknessSetting and thicknessSetting.value or 0.25
		local lifetime = lifetimeSetting and lifetimeSetting.value or 1.5

		syncThreadIdentity(slinky)
		local startPart = createInvisibleAnchorPart(origin, workspace)
		local endPart = createInvisibleAnchorPart(root.Position, workspace)
		local att0 = Instance.new("Attachment", startPart)
		local att1 = Instance.new("Attachment", endPart)
		local beam = Instance.new("Beam")
		beam.Attachment0 = att0
		beam.Attachment1 = att1
		beam.Color = ColorSequence.new(beamColor)
		beam.Transparency = NumberSequence.new(1 - opacity)
		beam.Width0 = thickness
		beam.Width1 = thickness
		beam.FaceCamera = true
		beam.LightInfluence = 0
		beam.Segments = 300
		beam.CurveSize0 = 0
		beam.CurveSize1 = 0
		beam.Enabled = false
		beam.Parent = startPart

		local initialVel = root.AssemblyLinearVelocity
		if initialVel.Magnitude < 1 and isFiniteVector(shotEvent.shooterVelocity) then
			initialVel = shotEvent.shooterVelocity
		end
		startPart.CFrame = orientBeamPart(origin, initialVel)

		local tracer = {
			beam = beam,
			startPart = startPart,
			endPart = endPart,
			root = root,
			hint = origin,
			s = origin,
			v0 = initialVel,
			p = origin,
			v = initialVel,
			T = 0,
			accel = Vector3.new(0, -gravityMag, 0),
			gravity = gravityMag,
			born = shotEvent.launchedAt or os.clock(),
			maxFlight = maxFlight,
			opacity = opacity,
			thickness = thickness,
			lifetime = lifetime,
			shown = false,
			seen = 0,
			mode = "tracked",
			follow = function()
				return root and root.Parent and root.Position or nil
			end,
			isLive = function()
				return root ~= nil and root.Parent ~= nil
			end,
		}
		table.insert(activeTracers, tracer)
	end

	local function clearAllTracers()
		for index = #activeTracers, 1, -1 do
			destroyTracerVisuals(activeTracers[index])
			activeTracers[index] = nil
		end
	end

	tracersModule = worldCat:module("ProjectileTracers", {
		toggled = function(enabled)
			if enabled then
				RunLoops:BindToRenderStep("PistonwareProjectileTracers", function()
					local now = os.clock()
					for index = #activeTracers, 1, -1 do
						local tracer = activeTracers[index]
						tracerMod.StepTracer(tracer, now, tracerParams)
						if tracer.landedAt and (now - tracer.landedAt) > ((tracer.lifetime or 1.5) + 0.5) then
							destroyTracerVisuals(tracer)
							table.remove(activeTracers, index)
						end
					end
				end)
			else
				RunLoops:UnbindFromRenderStep("PistonwareProjectileTracers")
				clearAllTracers()
			end
		end,
		about = "Draws smooth ballistic trails behind fired projectiles.",
	})

	friendlyToggle = tracersModule:toggle("Friendly", { default = true })
	enemyToggle = tracersModule:toggle("Enemy", { default = true })
	opacitySetting = tracersModule:slider("Opacity", { min = 0.1, max = 1, default = 0.85, decimal = 20 })
	thicknessSetting = tracersModule:slider("Thickness", { min = 0.05, max = 1, default = 0.25, decimal = 20 })
	lifetimeSetting = tracersModule:slider("Fade time", { min = 0.2, max = 5, default = 1.5, decimal = 10, suffix = "s" })
	colorSetting = tracersModule:color("Trail Color", { hue = 0.06, sat = 0.92, value = 0.95, opacity = 0.85 })

	if slinkyEvents and slinkyEvents.ProjectileFired then
		bindConnection(connections, slinky, slinkyEvents.ProjectileFired.Event, spawnTracerForShot)
	end
	if predictionLib and type(predictionLib.IsTrajectoryClear) == "function" then
		tracerParams.isTrajectoryClear = predictionLib.IsTrajectoryClear
	end

	return {
		module = tracersModule,
		clear = clearAllTracers,
	}
end

local function wireScaffold(runtimeCtx, modules)
	local slinky = runtimeCtx.slinky
	local worldCat = slinky.categories.World
	local entitylib = runtimeCtx.entitylib
	local bedwars = runtimeCtx.bedwars
	local store = runtimeCtx.store
	local inputService = runtimeCtx.inputService
	local RunLoops = runtimeCtx.RunLoops
	local lplr = runtimeCtx.lplr
	local playersService = runtimeCtx.playersService
	local getWool = runtimeCtx.getWool
	local getItem = runtimeCtx.getItem
	local scaffoldMod = modules.scaffold

	local counterUi = nil
	local scaffoldModule
	local expandSlider
	local downwardsToggle
	local diagonalToggle
	local towerToggle
	local mouseOnly
	local autoDisableToggle
	local showCountToggle
	local woolOnlyToggle
	local scaffoldSharedState = { ScaffoldActive = false }

	local function getSelectedBlockType()
		local hand = store and store.hand
		if hand then
			local handName = (type(hand.itemType) == "string" and hand.itemType ~= "" and hand.itemType)
				or (hand.tool and hand.tool.Name)
			local isBlock = hand.toolType == "block"
				or (type(hand.meta) == "table" and hand.meta.block ~= nil)
				or (handName and bedwars and type(bedwars.ItemMeta) == "table" and type(bedwars.ItemMeta[handName]) == "table" and bedwars.ItemMeta[handName].block ~= nil)
			if isBlock and type(handName) == "string" and handName ~= "" then
				if not woolOnlyToggle or not woolOnlyToggle.enabled or handName:find("wool", 1, true) then
					return handName
				end
			end
		end
		if type(getWool) == "function" then
			local woolItem = getWool()
			if type(woolItem) == "string" and woolItem ~= "" then
				return woolItem
			elseif type(woolItem) == "table" and type(woolItem.itemType) == "string" then
				return woolItem.itemType
			end
		end
		return nil
	end

	local function getBlockCount(itemType)
		local targetType = itemType or getSelectedBlockType()
		if not targetType then
			return 0
		end
		local invItem = type(getItem) == "function" and getItem(targetType) or nil
		if type(invItem) == "table" then
			return tonumber(invItem.amount) or 0
		end
		return 0
	end

	local function updateCounterLabel(ui, itemType, count)
		if not ui then
			return
		end
		local countLabel = ui:FindFirstChild("Count")
		if countLabel then
			countLabel.Text = tostring(count or 0)
		end
		local iconLabel = ui:FindFirstChild("Icon")
		if iconLabel and itemType and bedwars and type(bedwars.getIcon) == "function" then
			local ok, iconAsset = pcall(bedwars.getIcon, { itemType = itemType }, true)
			if ok and type(iconAsset) == "string" and iconAsset ~= "" then
				iconLabel.Image = iconAsset
			end
		end
	end

	local function refreshCounterAppearance(ui)
		if not ui then
			return
		end
		ui.Visible = (scaffoldModule ~= nil and scaffoldModule.enabled)
			and (showCountToggle == nil or showCountToggle.enabled)
	end

	local function toBlockCell(worldPos)
		local rounded
		if type(runtimeCtx.roundPos) == "function" then
			rounded = runtimeCtx.roundPos(worldPos)
		else
			rounded = Vector3.new(
				math.floor((worldPos.X + 1.5) / 3) * 3,
				math.floor((worldPos.Y + 1.5) / 3) * 3,
				math.floor((worldPos.Z + 1.5) / 3) * 3
			)
		end
		return Vector3.new(math.round(rounded.X / 3), math.round(rounded.Y / 3), math.round(rounded.Z / 3))
	end

	local function isCellOccupied(cell)
		if bedwars and type(bedwars.BlockController) == "table" and type(bedwars.BlockController.getStore) == "function" then
			local ok, blockStore = pcall(bedwars.BlockController.getStore, bedwars.BlockController)
			if ok and blockStore and type(blockStore.getBlockAt) == "function" then
				local blkOk, found = pcall(blockStore.getBlockAt, blockStore, cell)
				if blkOk and found ~= nil then
					return true, cell
				end
			end
		end
		if type(runtimeCtx.getPlacedBlock) == "function" then
			local placed = runtimeCtx.getPlacedBlock(cell * 3)
			if placed ~= nil then
				return true, cell
			end
		end
		return false, cell
	end

	local function isPlaceable(worldPos)
		if bedwars and type(bedwars.isAllowed) == "function" then
			local ok, allowed = pcall(bedwars.isAllowed, worldPos)
			if ok then
				return allowed == true
			end
		end
		local occupied = isCellOccupied(toBlockCell(worldPos))
		return not occupied
	end

	local scaffoldCtx = {
		counterUi = nil,
		prevCell = Vector3.zero,
		isUiHidden = function()
			return showCountToggle ~= nil and not showCountToggle.enabled
		end,
		refreshCounterAppearance = refreshCounterAppearance,
		entityLib = entitylib,
		getSelectedBlock = getSelectedBlockType,
		userInputService = inputService,
		getBlockCount = function()
			return getBlockCount(getSelectedBlockType())
		end,
		updateCounterLabel = updateCounterLabel,
		sharedState = scaffoldSharedState,
		localPlayer = lplr,
		toBlockPos = toBlockCell,
		isCellOccupied = isCellOccupied,
		isPlaceable = isPlaceable,
		fallbackSpot = function(cell)
			return cell * 3
		end,
		placeBlock = function(worldPos, itemType, animate)
			if type(itemType) ~= "string" or itemType == "" then
				return false
			end
			local hand = store and store.hand
			local handName = hand and ((type(hand.itemType) == "string" and hand.itemType) or (hand.tool and hand.tool.Name))
			if handName ~= itemType and type(runtimeCtx.switchItem) == "function" then
				local invItem = type(getItem) == "function" and getItem(itemType) or nil
				if type(invItem) == "table" and invItem.tool ~= nil then
					pcall(runtimeCtx.switchItem, invItem.tool, 0)
				end
			end
			if bedwars and type(bedwars.placeBlock) == "function" then
				local ok, res = pcall(bedwars.placeBlock, worldPos, itemType, animate == true)
				if ok and res ~= false then
					return true
				end
			end
			local client = bedwars and bedwars.Client
			if client and type(client.Get) == "function" then
				local okGet, remote = pcall(client.Get, client, "PlaceBlock")
				if okGet and remote then
					local cell = toBlockCell(worldPos)
					if bedwars and type(bedwars.BlockController) == "table" and type(bedwars.BlockController.getBlockPosition) == "function" then
						local okPos, bcCell = pcall(bedwars.BlockController.getBlockPosition, bedwars.BlockController, worldPos)
						if okPos and bcCell then
							cell = bcCell
						end
					end
					local payload = { blockType = itemType, position = cell }
					if type(remote.CallServerAsync) == "function" then
						local okCall = pcall(remote.CallServerAsync, remote, payload)
						if okCall then return true end
					end
					if type(remote.CallServer) == "function" then
						local okCall = pcall(remote.CallServer, remote, payload)
						if okCall then return true end
					end
				end
			end
			return false
		end,
	}

	scaffoldModule = worldCat:module("Scaffold", {
		toggled = function(enabled)
			runtimeCtx.ScaffoldActive = enabled
			if enabled then
				if not counterUi then
					syncThreadIdentity(slinky)
					counterUi = scaffoldMod.CreateScaffoldCountUI(slinky)
					trackObjectCleanup(runtimeCtx.slinkyConnections, slinky, counterUi)
				end
				scaffoldCtx.counterUi = counterUi
				RunLoops:BindToHeartbeat("PistonwareScaffold", function()
					scaffoldMod.StepScaffold(scaffoldCtx)
				end)
			else
				RunLoops:UnbindFromHeartbeat("PistonwareScaffold")
				if counterUi then
					counterUi.Visible = false
				end
				scaffoldCtx.prevCell = Vector3.zero
			end
		end,
		about = "Places blocks under you automatically as you move.",
	})

	expandSlider = scaffoldModule:slider("Expand", {
		min = 0,
		max = 6,
		default = 1,
		suffix = function(val)
			return val == 1 and "block" or "blocks"
		end,
	})
	downwardsToggle = scaffoldModule:toggle("Downwards", { default = true })
	diagonalToggle = scaffoldModule:toggle("Diagonal", { default = true })
	towerToggle = scaffoldModule:toggle("Tower", { default = true })
	mouseOnly = scaffoldModule:toggle("Mouse pressed", { default = false })
	autoDisableToggle = scaffoldModule:toggle("Auto disable", { default = false })
	woolOnlyToggle = scaffoldModule:toggle("Limit to wool", { default = false })
	showCountToggle = scaffoldModule:toggle("Block counter", { default = true })

	scaffoldCtx.scaffoldMod = scaffoldModule
	scaffoldCtx.mouseOnly = mouseOnly
	scaffoldCtx.autoDisableToggle = autoDisableToggle
	scaffoldCtx.towerToggle = towerToggle
	scaffoldCtx.expandSlider = expandSlider
	scaffoldCtx.downwardsToggle = downwardsToggle
	scaffoldCtx.diagonalToggle = diagonalToggle

	return scaffoldModule
end

local function wireProjectileAura(runtimeCtx, modules, motionTracker, targetScannerCtx, getCombatHelpers)
	local slinky = runtimeCtx.slinky
	local combatCat = slinky.categories.Combat
	local entitylib = runtimeCtx.entitylib
	local bedwars = runtimeCtx.bedwars
	local store = runtimeCtx.store
	local predictionLib = runtimeCtx.prediction or runtimeCtx.Prediction
	local RunLoops = runtimeCtx.RunLoops
	local targetinfo = runtimeCtx.targetinfo
	local lplr = runtimeCtx.lplr
	local playersService = runtimeCtx.playersService
	local switchItem = runtimeCtx.switchItem
	local projAuraMod = modules.projectileAura
	local scannerMod = modules.targetScanner

	local fireProjectileFn = buildLocalProjectileCaster(runtimeCtx)
	local projAuraModule
	local listSetting
	local rangeSlider
	local partSetting
	local targetsFilter
	local allowNonArrow
	local subKitToggle
	local whimToggle
	local nazarToggle
	local umekoToggle
	local sophiaToggle
	local lassoToggle
	local autoShootToggle
	local shootIntervalSlider

	local projAimState = {
		expires = 0,
		interval = 0.08,
		unit = nil,
		rate = 0,
		Targets = targetinfo and targetinfo.Targets or {},
		reset = function() end,
		projectile = function(projSource)
			if type(projSource) ~= "table" then
				return nil
			end
			if type(projSource.projectile) == "string" then
				return projSource.projectile
			end
			if type(projSource.projectileType) == "function" then
				local ok, resolved = pcall(projSource.projectileType, nil)
				if ok and type(resolved) == "string" then
					return resolved
				end
			end
			return nil
		end,
	}
	projAimState.reset = function()
		projAimState.unit = nil
	end

	local function expandKitProjectiles(activeList, useWhim, useNazar, useUmeko, useSophia, useLasso)
		local out = {}
		for _, entry in ipairs(activeList or {}) do
			table.insert(out, entry)
		end
		if subKitToggle and subKitToggle.enabled then
			if useWhim then table.insert(out, "whim_spell") end
			if useNazar then table.insert(out, "life_arrow") end
			if useUmeko then table.insert(out, "umeko_chakram") end
			if useSophia then table.insert(out, "sophia_knife") end
			if useLasso then table.insert(out, "lasso") end
		end
		return out
	end

	local function resolveMulti(itemType, meta, resolvedList)
		local extras = KIT_MULTI_PROJECTILES[itemType]
		if extras then
			for _, extraName in ipairs(extras) do
				if table.find(resolvedList, extraName) then
					return meta and meta.multiProjectileSource or meta, extraName
				end
			end
		end
		return nil, nil
	end

	local function buildCollectCtx()
		return {
			listSetting = listSetting,
			subKitToggle = subKitToggle,
			whimToggle = whimToggle,
			nazarToggle = nazarToggle,
			umekoToggle = umekoToggle,
			sophiaToggle = sophiaToggle,
			lassoToggle = lassoToggle,
			store = store,
			bedwars = bedwars,
			expandKitProjectiles = expandKitProjectiles,
			isSourceEnabled = function(_src)
				return true
			end,
			resolveCombo = function(src)
				return src
			end,
			resolveMulti = resolveMulti,
		}
	end

	local function getAimPoint(target, partName, _projName, _tool)
		local char = target and target.Character
		if partName == "Head" and target.Head then
			return target.Head.CFrame
		end
		if char and type(partName) == "string" then
			local named = char:FindFirstChild(partName)
			if named and named:IsA("BasePart") then
				return named.CFrame
			end
		end
		return target.RootPart.CFrame
	end

	local function getTargetGravity(target)
		local root = getEntityRoot(target)
		local gravity = (workspace and workspace.Gravity) or 196.2
		if root and isEntityAirborne(target, root) then
			return gravity
		end
		return 0
	end

	local function solveBallistics(origin, projSpeed, projGravity, target, offset, targetVel, targetGrav, pingLead)
		if predictionLib and type(predictionLib.SolveTrajectory) == "function" then
			local hitPos = predictionLib.SolveTrajectory(
				origin,
				projSpeed,
				projGravity,
				target.RootPart.Position + offset,
				targetVel,
				targetGrav,
				pingLead or 0
			)
			if isFiniteVector(hitPos) then
				return hitPos
			end
		end
		return target.RootPart.Position + offset
	end

	local function buildAimCtx()
		local camera = runtimeCtx.gameCamera or workspace.CurrentCamera
		local projController = bedwars and bedwars.ProjectileController
		return {
			fallbackCamera = camera,
			entityLib = entitylib,
			aimState = projAimState,
			handState = setmetatable({
				CFrame = camera and camera.CFrame or CFrame.new(),
			}, {
				__index = function(_, key)
					if key == "tool" then
						return store and store.hand and store.hand.tool or nil
					elseif key == "hand" then
						return store and store.hand
					elseif key == "BeamPart" then
						return projController and projController.beamPart or nil
					end
					return nil
				end,
			}),
			bedwars = bedwars,
			allowNonArrow = allowNonArrow,
			partSetting = partSetting,
			isBlockedProjectile = function(projName)
				if not listSetting or type(listSetting.active) ~= "table" or #listSetting.active == 0 then
					return false
				end
				return not table.find(listSetting.active, projName)
			end,
			findTarget = function(origin)
				local maxRange = rangeSlider and rangeSlider.value or 80
				local results = scannerMod.ScanTargets(maxRange, 1, nil, false, origin, false, targetScannerCtx)
				return results and results[1] or nil
			end,
			isExemptTarget = function(target)
				if not target or not target.RootPart or target.Player == lplr then
					return true
				end
				if targetsFilter and targetsFilter.walls and targetsFilter.walls.enabled and entitylib and entitylib.character and entitylib.character.RootPart then
					local origin = entitylib.character.RootPart.Position
					local params = RaycastParams.new()
					params.FilterType = Enum.RaycastFilterType.Exclude
					params.FilterDescendantsInstances = { entitylib.character.Character, target.Character }
					if workspace:Raycast(origin, target.RootPart.Position - origin, params) ~= nil then
						return true
					end
				end
				return false
			end,
			getAimPoint = getAimPoint,
			solveBallistics = solveBallistics,
			targetGravity = getTargetGravity,
		}
	end

	local nextShootClock = 0
	local function stepProjectileAura(dt)
		if not projAuraModule or not projAuraModule.enabled then
			return
		end
		local now = os.clock()
		motionTracker.stepAll(now)

		local aimCtx = buildAimCtx()
		if aimCtx.handState and aimCtx.handState.BeamPart then
			projAuraMod.StepProjectileAim(dt or 0.016, aimCtx)
		end

		if not autoShootToggle or not autoShootToggle.enabled or now < nextShootClock then
			return
		end
		if store and type(store.handHeld) == "function" and store.handHeld(nil) then
			return
		end
		local charRoot = entitylib and entitylib.isAlive and entitylib.character and entitylib.character.RootPart
		if not charRoot then
			return
		end

		local collectOpts = {
			Name = "ProjectileAura",
			list = listSetting and listSetting.active or {},
			useWhim = whimToggle and whimToggle.enabled,
			useNazar = nazarToggle and nazarToggle.enabled,
			useUmeko = umekoToggle and umekoToggle.enabled,
			useSophia = sophiaToggle and sophiaToggle.enabled,
			useLasso = lassoToggle and lassoToggle.enabled,
		}
		local candidates = projAuraMod.CollectProjectileItems(collectOpts, buildCollectCtx())
		if type(candidates) ~= "table" or #candidates == 0 then
			return
		end

		local chosen = candidates[1]
		local itemData, ammoType, projectileType, projMeta = chosen[1], chosen[2], chosen[3], chosen[4]
		if not itemData or not itemData.tool then
			return
		end
		local origin = charRoot.Position
		local target = aimCtx.findTarget(origin)
		if not target or aimCtx.isExemptTarget(target) then
			return
		end

		local projInfo = bedwars and bedwars.ProjectileMeta and bedwars.ProjectileMeta[projectileType]
		local launchSpeed = tonumber(projInfo and projInfo.launchVelocity) or tonumber(projMeta and projMeta.projectileVelocity) or 100
		local grav = tonumber(projInfo and projInfo.gravitationalAcceleration) or 196.2
		local aimFrame = getAimPoint(target, partSetting and partSetting.value or "RootPart", projectileType, itemData.tool)
		local offset = aimFrame.Position - target.RootPart.Position
		local targetPos = solveBallistics(origin, launchSpeed, grav, target, offset, target.RootPart.AssemblyLinearVelocity, getTargetGravity(target), 0.04)
		local dir = targetPos - origin
		if dir.Magnitude < 1e-3 then
			return
		end

		local genv = runtimeCtx.genv
		if type(genv) == "table" then
			genv.ProjectileAuraFiringLock = true
		end
		local prevHandTool = store and store.hand and store.hand.tool
		if type(switchItem) == "function" then
			pcall(switchItem, itemData.tool, 0)
		end
		local fired = fireProjectileFn(itemData.tool, ammoType or projectileType, projectileType, origin, targetPos, dir.Unit * launchSpeed, 1)
		if fired and targetinfo and targetinfo.Targets then
			targetinfo.Targets[target] = tick() + 1
		end
		if type(switchItem) == "function" and prevHandTool and prevHandTool ~= itemData.tool then
			pcall(switchItem, prevHandTool, 0)
		end
		if type(genv) == "table" then
			genv.ProjectileAuraFiringLock = false
		end
		if fired then
			nextShootClock = now + (shootIntervalSlider and shootIntervalSlider.value or 0.25)
		end
	end

	projAuraModule = combatCat:module("ProjectileAura", {
		toggled = function(enabled)
			if enabled then
				RunLoops:BindToHeartbeat("PistonwareProjectileAura", stepProjectileAura)
			else
				RunLoops:UnbindFromHeartbeat("PistonwareProjectileAura")
				projAimState.reset()
				if type(runtimeCtx.genv) == "table" then
					runtimeCtx.genv.ProjectileAuraFiringLock = false
				end
			end
		end,
		about = "Predicts and fires bows and throwables at targets in range.",
	})

	rangeSlider = projAuraModule:slider("Range", {
		min = 10,
		max = 150,
		default = 90,
		suffix = "studs",
	})
	partSetting = projAuraModule:dropdown("Part", {
		choices = { "RootPart", "Head" },
		default = "RootPart",
	})
	shootIntervalSlider = projAuraModule:slider("Shot delay", {
		min = 0.05,
		max = 1.5,
		default = 0.25,
		decimal = 20,
		suffix = "s",
	})
	autoShootToggle = projAuraModule:toggle("Auto shoot", { default = true })
	allowNonArrow = projAuraModule:toggle("Non-arrow projectiles", { default = true })
	listSetting = projAuraModule:list("Projectiles", {
		default = { "arrow", "fireball", "snowball", "lasso" },
	})
	targetsFilter = projAuraModule:targets({
		players = true,
		walls = true,
		npcs = false,
	})

	projAuraModule:divider("Kits")
	subKitToggle = projAuraModule:toggle("Sub-kit projectiles", { default = true })
	whimToggle = projAuraModule:toggle("Whim", { default = true })
	nazarToggle = projAuraModule:toggle("Nazar", { default = true })
	umekoToggle = projAuraModule:toggle("Umeko", { default = true })
	sophiaToggle = projAuraModule:toggle("Sophia", { default = true })
	lassoToggle = projAuraModule:toggle("Lasso", { default = true })

	local combatHelpers = getCombatHelpers()
	if combatHelpers and combatHelpers.hitCtx then
		combatHelpers.hitCtx.projAuraModule = projAuraModule
	end

	return projAuraModule
end

local function wireSelfKnockback(runtimeCtx, modules)
	local slinky = runtimeCtx.slinky
	local blatantCat = slinky.categories.Blatant
	local slinkyEvents = runtimeCtx.slinkyEvents
	local entitylib = runtimeCtx.entitylib
	local RunLoops = runtimeCtx.RunLoops
	local connections = runtimeCtx.slinkyConnections
	local lplr = runtimeCtx.lplr
	local playersService = runtimeCtx.playersService
	local getItem = runtimeCtx.getItem
	local selfKbMod = modules.selfKnockback

	local selfKbModule
	local modeSetting
	local powerSlider
	local bestPowerRef = { value = 0 }
	local expireClockRef = { value = 0 }
	local impulseVecRef = { value = nil }

	local kbCtx = {
		localPlayer = lplr,
		entityLib = entitylib,
		bestPower = bestPowerRef,
		expireClock = expireClockRef,
		impulseVec = impulseVecRef,
		hasItem = function(mode)
			if type(getItem) == "function" then
				return getItem(mode) ~= nil
			end
			return mode == "fireball" or mode == "tnt"
		end,
		getPower = function(mode)
			local base = mode == "tnt" and 2 or 1
			return base * (powerSlider and powerSlider.value or 1)
		end,
		computeImpulse = function(awayVec)
			local flat = Vector3.new(awayVec.X, 0, awayVec.Z)
			local dir = flat.Magnitude > 1e-4 and flat.Unit or Vector3.new(0, 0, 0)
			local boost = powerSlider and powerSlider.value or 1.4
			return Vector3.new(dir.X * 65 * boost, 38 * boost, dir.Z * 65 * boost)
		end,
	}

	selfKbModule = blatantCat:module("SelfKnockback", {
		toggled = function(enabled)
			if enabled then
				RunLoops:BindToHeartbeat("PistonwareSelfKnockback", function()
					local now = os.clock()
					if now > expireClockRef.value then
						bestPowerRef.value = 0
						impulseVecRef.value = nil
						return
					end
					local impulse = impulseVecRef.value
					local root = entitylib and entitylib.isAlive and entitylib.character and entitylib.character.RootPart
					if root and isFiniteVector(impulse) then
						root.AssemblyLinearVelocity = impulse
						impulseVecRef.value = nil
					end
				end)
			else
				RunLoops:UnbindFromHeartbeat("PistonwareSelfKnockback")
				bestPowerRef.value = 0
				expireClockRef.value = 0
				impulseVecRef.value = nil
			end
		end,
		about = "Amplifies self-explosion knockback from fireballs and TNT.",
	})

	modeSetting = selfKbModule:dropdown("Mode", {
		choices = { "Auto", "fireball", "tnt" },
		default = "Auto",
	})
	powerSlider = selfKbModule:slider("Boost", {
		min = 0.5,
		max = 3.0,
		default = 1.4,
		decimal = 10,
		suffix = "x",
	})
	kbCtx.modeSetting = modeSetting

	if slinkyEvents and slinkyEvents.EntityDamageEvent then
		bindConnection(connections, slinky, slinkyEvents.EntityDamageEvent.Event, function(dmgEvent)
			if selfKbModule.enabled then
				selfKbMod.OnSelfExplosionKnockback(dmgEvent, kbCtx)
			end
		end)
	end

	return selfKbModule
end

function CombatWorldWiring.Init(runtimeCtx, modulesOverride)
	if type(runtimeCtx) ~= "table" then
		error("[26_wire_combat_world] runtimeCtx (shared.bedwars) is required", 2)
	end
	if type(runtimeCtx.slinky) ~= "table" or type(runtimeCtx.slinky.categories) ~= "table" then
		error("[26_wire_combat_world] runtimeCtx.slinky.categories is required", 2)
	end
	if type(runtimeCtx.RunLoops) ~= "table" then
		error("[26_wire_combat_world] runtimeCtx.RunLoops is required", 2)
	end

	local modules = resolveAllModules(modulesOverride, runtimeCtx)
	local sharedCombatState = setmetatable({
		KillauraTarget = nil,
		Spinning = false,
		StunnedUntil = 0,
		Elk = nil,
		selectedHand = function()
			return runtimeCtx.store and runtimeCtx.store.selectedHand
		end,
		selfDead = function()
			return not runtimeCtx.entitylib or not runtimeCtx.entitylib.isAlive
		end,
	}, {
		__index = function(_, key)
			if key == "hand" then
				return runtimeCtx.store and runtimeCtx.store.hand or nil
			elseif key == "matchState" then
				return runtimeCtx.store and runtimeCtx.store.matchState or 0
			end
			return nil
		end,
	})

	local motionTracker = wireMotionTracker(runtimeCtx, modules.motionPredictor)
	local targetScannerCtx = buildTargetScannerCtx(runtimeCtx)
	local getCombatHelpers = wireKillaura(runtimeCtx, modules, motionTracker, targetScannerCtx, sharedCombatState)
	local tracerController = wireProjectileTracers(runtimeCtx, modules)
	local scaffoldModule = wireScaffold(runtimeCtx, modules)
	local projectileAuraModule = wireProjectileAura(runtimeCtx, modules, motionTracker, targetScannerCtx, getCombatHelpers)
	local selfKnockbackModule = wireSelfKnockback(runtimeCtx, modules)

	if runtimeCtx.entitylib and runtimeCtx.entitylib.Events and runtimeCtx.entitylib.Events.EntityRemoved then
		bindConnection(runtimeCtx.slinkyConnections, runtimeCtx.slinky, runtimeCtx.entitylib.Events.EntityRemoved, function(ent)
			if ent then
				motionTracker.stateMap[ent] = nil
			end
		end)
	end

	local combatHelpers = getCombatHelpers()
	return {
		killaura = combatHelpers.killauraModule,
		projectileTracers = tracerController.module,
		scaffold = scaffoldModule,
		projectileAura = projectileAuraModule,
		selfKnockback = selfKnockbackModule,
		motionTracker = motionTracker,
	}
end

if shared and shared.PistonwareAuthenticated and type(shared.bedwars) == "table" and type(shared.slinky) == "table" and not shared.PistonwareCombatWorldWired then
	local hasModules = type(shared.PistonwareModules) == "table"
	if hasModules then
		local ok, wired = pcall(CombatWorldWiring.Init, shared.bedwars, shared.PistonwareModules)
		if ok then
			shared.PistonwareCombatWorldWired = wired
		end
	end
end

return CombatWorldWiring
