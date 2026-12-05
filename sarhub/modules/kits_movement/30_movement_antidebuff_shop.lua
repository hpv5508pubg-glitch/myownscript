-- 1:1 từ dump_14 [4205]+[835]+[5535]+[16169]+[14452]+[2502]+[12520], [9724]+[5913]+[5978]+[13063], [7220]+[15922]+[176]+[14943]+[5123], [3864]+[6421]+[16332]+[11274]+[7292]+[13070], [1628]+[12977], [11078]+[12452], [15397]+[11323]+[174], [3270]+[6753]+[4675]+[13170], [7722]+[12673]+[8027].

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local Workspace = game:GetService("Workspace")

-- ============================================================================
-- 1. Void / Teleport & Movement AntiCheat Tracker ([4205] + helpers)
-- ============================================================================

local function MeasureGroundGap5535(entity, pos, trackerState, mapModel, localPlayer)
	local filter = trackerState.filter
	table.clear(filter)
	filter[1] = entity.Character
	filter[2] = mapModel
	if localPlayer and localPlayer.Character then
		filter[3] = localPlayer.Character
	end
	trackerState.params.FilterDescendantsInstances = filter

	local downVec = Vector3.new(0, -trackerState.config.voidDepth, 0)
	local bestGap = nil
	for _, offset in trackerState.offsets do
		local hit = Workspace:Raycast(pos + offset, downVec, trackerState.params)
		if hit then
			local gap = pos.Y - hit.Position.Y
			if not bestGap or gap < bestGap then
				bestGap = gap
			end
			if gap <= trackerState.config.flyDepth then
				return bestGap
			end
		end
	end
	return bestGap
end

local function IsEntityCaged16169(entity, playerState, pos, trackerState)
	local cage = trackerState.cage
	if cage then
		local localPos = cage.cframe:PointToObjectSpace(pos)
		local half = cage.half
		if math.abs(localPos.X) <= half.X and math.abs(localPos.Y) <= half.Y and math.abs(localPos.Z) <= half.Z then
			playerState.caged = true
			return true
		end
	end
	if not playerState.caged then
		return false
	end
	local gap = trackerState.groundGap(entity, pos)
	if gap and gap <= trackerState.config.liftFrom then
		playerState.caged = nil
		return false
	end
	return true
end

local function IsTrackerExempt835(entity, player, now, trackerState, networkClient, abilityUtil, getEquippedItemFn)
	local char = entity.Character
	if entity.RootPart.Anchored then
		return true
	end
	local humanoid = entity.Humanoid
	if typeof(humanoid) == "Instance" then
		if humanoid.Sit or humanoid.SeatPart ~= nil or humanoid.PlatformStand then
			return true
		end
	end
	if (now - (trackerState.hurt[char] or -math.huge)) < trackerState.config.exempt then
		return true
	end
	if (trackerState.pearled[player] or 0) > now then
		return true
	end

	local lastTeleported = player:GetAttribute("LastTeleported")
	local playerState = trackerState.states[player]
	if playerState and lastTeleported ~= playerState.teleported then
		playerState.teleported = lastTeleported
		playerState.teleportSeen = now
	end
	if playerState and (now - (playerState.teleportSeen or -math.huge)) < trackerState.config.pearl then
		return true
	end
	if type(lastTeleported) == "number" then
		local ping = networkClient and networkClient:GetNetworkPing() or 0
		if (Workspace:GetServerTimeNow() - lastTeleported) < (trackerState.config.exempt + ping) then
			return true
		end
	end
	if playerState and trackerState.caged(entity, playerState, entity.RootPart.Position) then
		return true
	end

	if abilityUtil.isAbility(char) then
		local equipped = getEquippedItemFn(char)
		local lowerName = equipped and string.lower(equipped.Name) or nil
		if lowerName and lowerName:find("fireball", 1, true) then
			local balloons = tonumber(char:GetAttribute("InflatedBalloons"))
			if not balloons or balloons <= 0 then
				return false, true
			end
		end
		return true
	end

	return false, false
end

local function GetExpectedSpeedLimit14452(character, isFireball, trackerState)
	local cfg = trackerState.config
	local boost = tonumber(character:GetAttribute("SpeedBoost"))
	local limit = (boost and boost > 0) and (cfg.walkSpeed * (boost + cfg.potionHeadroom)) or cfg.speedLimit
	for slotIdx = 0, 2 do
		local armorValue = character:FindFirstChild("PublicArmorInvItem_" .. slotIdx) or character:FindFirstChild("ArmorInvItem_" .. slotIdx)
		local armorItem = armorValue and armorValue.Value
		if armorItem and armorItem.Name == "speed_boots" then
			limit *= 2
			break
		end
	end
	return limit * (isFireball and cfg.fireballSpeed or 1)
end

local function FlagWithCooldown2502(rule, playerState, player, now, trackerState)
	if (playerState.flagged[rule] or 0) > now then
		return
	end
	playerState.flagged[rule] = now + trackerState.config.cooldown
	rule.normal(player)
end

local function SampleEntityMovement4205(entity, now, ctx)
	local player = entity.Player
	local rootPart = entity.RootPart
	local localPlayer = ctx.localPlayer or Players.LocalPlayer
	if not player or player == localPlayer or not rootPart or not rootPart.Parent then
		return
	end

	local tracker = ctx.trackerState
	if not ctx.isTrackablePlayer(player) then
		tracker.states[player] = nil
		return
	end
	if not ctx.isTargetValid(entity) then
		return
	end

	local cfg = tracker.config
	local pos = rootPart.Position
	local playerState = tracker.states[player]
	if not playerState or playerState.character ~= entity.Character then
		tracker.states[player] = {
			character = entity.Character,
			y = pos.Y,
			void = 0,
			voidAt = now,
			from = pos,
			fromAt = now,
			runs = 0,
			seen = now,
			flagged = {},
			teleported = player:GetAttribute("LastTeleported"),
		}
		return
	end

	local dy = pos.Y - playerState.y
	playerState.y = pos.Y
	playerState.seen = now

	local velY = rootPart.AssemblyLinearVelocity.Y
	local isExempt, isFireball = tracker.exempt(entity, player, now)
	if isExempt then
		playerState.flyAt = nil
		playerState.void = 0
		playerState.voidAt = now
		playerState.runs = 0
		playerState.wasVoid = false
		playerState.wasAirborne = false
		playerState.lastDy = 0
		playerState.pendingRise = nil
		if playerState.lifts then
			table.clear(playerState.lifts)
		end
		playerState.from = pos
		playerState.fromAt = now
		return
	end

	local flyOn = ctx.flyRule and ctx.flyRule.enabled() and not isFireball
	local voidOn = ctx.voidRule and ctx.voidRule.enabled() and not isFireball
	local liftOn = ctx.liftRule and ctx.liftRule.enabled() and not isFireball
	local groundGap = (flyOn or voidOn or liftOn) and tracker.groundGap(entity, pos) or nil

	local isAirborne = groundGap == nil or groundGap > cfg.liftFrom
	local jumpScale = math.sqrt(math.max(1, tonumber(entity.Character:GetAttribute("JumpBoost")) or 1))
	local wasFalling = (playerState.lastDy or 0) < -2
	local pendingRise = playerState.pendingRise
	playerState.pendingRise = nil

	local lifted, snapped = false, false
	if pendingRise and dy > 0 and (pendingRise.dy + dy) >= (cfg.liftRise * jumpScale) then
		lifted = pendingRise.airborne
	elseif wasFalling and dy >= (cfg.liftRise * jumpScale) then
		lifted = playerState.wasAirborne == true
	else
		snapped = pendingRise ~= nil and pendingRise.void
		if wasFalling and playerState.wasVoid and velY > (cfg.snapVelocity * jumpScale) then
			snapped = true
		elseif wasFalling and dy > (cfg.snapRise * jumpScale) then
			playerState.pendingRise = {
				dy = dy,
				void = playerState.wasVoid == true,
				airborne = playerState.wasAirborne == true,
			}
		end
	end

	if liftOn and lifted then
		local lifts = playerState.lifts or {}
		playerState.lifts = lifts
		table.insert(lifts, now)
		while lifts[1] and (now - lifts[1]) > cfg.liftWindow do
			table.remove(lifts, 1)
		end
		if #lifts >= cfg.lifts then
			table.clear(lifts)
			tracker.flag(ctx.liftRule, playerState, player, now)
		end
	end

	if flyOn then
		if groundGap == nil or groundGap > cfg.flyDepth then
			if playerState.flyAt then
				playerState.flyMin = math.min(playerState.flyMin, pos.Y)
				playerState.flyMax = math.max(playerState.flyMax, pos.Y)
				if (playerState.flyMax - playerState.flyMin) > cfg.flyBand then
					playerState.flyAt, playerState.flyMin, playerState.flyMax = now, pos.Y, pos.Y
				elseif (now - playerState.flyAt) >= cfg.flyTime then
					playerState.flyAt = nil
					tracker.flag(ctx.flyRule, playerState, player, now)
				end
			else
				playerState.flyAt, playerState.flyMin, playerState.flyMax = now, pos.Y, pos.Y
			end
		else
			playerState.flyAt = nil
		end
	else
		playerState.flyAt = nil
	end

	if voidOn then
		local overVoidNow = groundGap == nil
		playerState.void = math.max(0, playerState.void - cfg.voidDecay * (now - playerState.voidAt))
		playerState.voidAt = now
		if overVoidNow and math.abs(dy) < cfg.voidSlow then
			playerState.void = playerState.void + 1
		end
		if snapped then
			playerState.void = playerState.void + cfg.snapScore
		end
		if playerState.void >= cfg.voidScore then
			playerState.void = 0
			tracker.flag(ctx.voidRule, playerState, player, now)
		end
	else
		playerState.void = 0
		playerState.voidAt = now
	end

	playerState.wasVoid = groundGap == nil
	playerState.wasAirborne = isAirborne
	playerState.lastDy = dy

	if ctx.speedRule and ctx.speedRule.enabled() then
		local elapsed = now - playerState.fromAt
		if elapsed >= cfg.speedWindow then
			local horizDist = Vector3.new(pos.X - playerState.from.X, 0, pos.Z - playerState.from.Z).Magnitude
			playerState.from = pos
			playerState.fromAt = now
			local limit = tracker.speedLimit(entity.Character, isFireball)
			if horizDist < cfg.teleport then
				if (horizDist / elapsed) > limit then
					playerState.runs = playerState.runs + 1
					if playerState.runs >= cfg.speedRuns then
						playerState.runs = 0
						tracker.flag(ctx.speedRule, playerState, player, now)
					end
				else
					playerState.runs = 0
				end
			else
				playerState.runs = 0
			end
		end
	end
end

local function TickMovementTracker12520(trackerState, matchStateContainer, networkClient, entityLib)
	if trackerState.owners <= 0 then
		return
	end
	local ping = networkClient and networkClient:GetNetworkPing() or 0
	if matchStateContainer.matchState ~= 1 or ping > trackerState.config.maxPing then
		table.clear(trackerState.states)
		return
	end
	local now = os.clock()
	trackerState.readPearls(now)
	trackerState.readCage(now)
	for _, entity in entityLib.List do
		trackerState.sampleEntity(entity, now)
	end
	for player, playerState in trackerState.states do
		if (now - playerState.seen) > 2 then
			trackerState.states[player] = nil
		end
	end
end

-- ============================================================================
-- 2. AutoClutch & Void Protection ([9724] + [5913] + [5978] + [13063])
-- ============================================================================

local function IsAboveCloudEnchantVoid5913(rootPart, state, resolveModuleFn, replicatedStorage)
	local storage = replicatedStorage or ReplicatedStorage
	if state.cloudEnchantUtil == nil then
		local ok, util = pcall(function()
			return resolveModuleFn(storage.TS.enchant.cloud["cloud-enchant-util"]).CloudEnchantUtil
		end)
		state.cloudEnchantUtil = (ok and type(util) == "table") and util or false
	end
	if not state.cloudEnchantUtil then
		return nil
	end
	local ok, aboveVoid = pcall(function()
		return state.cloudEnchantUtil:isAboveVoid(rootPart)
	end)
	if not ok then
		return nil
	end
	return aboveVoid == true
end

local function ClearClutchState13063(state)
	for part in state.trackedParts do
		pcall(state.destroyPart, part)
	end
	table.clear(state.trackedParts)
	state.pendingCell = nil
	if state.clutching then
		state.clutching = false
		if not state.sharedState.InfiniteFlyActive then
			state.sharedState.Clutching = nil
		end
	end
end

local function StepAutoClutch9724(dt, ctx)
	local state = ctx.state
	state.elapsed = (state.elapsed or 0) + dt
	if state.elapsed < (1 / 60) then
		return
	end
	state.elapsed = 0

	local charData = ctx.entityLib.isAlive and ctx.entityLib.character
	local rootPart = charData and charData.RootPart
	local humanoid = charData and charData.Humanoid
	local seatPart = humanoid and humanoid.SeatPart
	local shouldAbort = (not ctx.clutchMod.enabled or ctx.matchStateContainer.matchState == 0)
		or ctx.sharedState.InfiniteFlyActive
		or not rootPart
		or not humanoid
		or humanoid.Health <= 0
		or (seatPart and seatPart:IsDescendantOf(Workspace))

	if shouldAbort then
		if state.clutchStartAt then
			ctx.stopClutch()
		end
		return
	elseif ctx.isPaused() then
		if state.clutchStartAt then
			ctx.stopClutch()
		end
		return
	end

	if state.clutchStartAt then
		local ok, groundState = pcall(ctx.hasSolidGround, rootPart)
		if ok and groundState ~= false then
			local safeY = ctx.getSafeReturnY()
			if safeY and rootPart.Position.Y < safeY then
				pcall(ctx.recoverAboveMinY, charData, rootPart)
			end
			ctx.stopClutch()
		elseif ok then
			local rayParams = ctx.getRayParams()
			if rayParams and not Workspace:Raycast(rootPart.Position, ctx.downRayVec, rayParams) then
				ctx.placeClutchUnder(rootPart, humanoid)
			end
		else
			ctx.stopClutch()
		end
		return
	end

	if humanoid.FloorMaterial ~= Enum.Material.Air or rootPart.Anchored then
		state.airVoidTicks = 0
		return
	end

	local rayParams = ctx.getRayParams()
	if not rayParams or Workspace:Raycast(rootPart.Position, ctx.downRayVec, rayParams) then
		state.airVoidTicks = 0
		return
	end

	local ok, groundState = pcall(ctx.hasSolidGround, rootPart)
	if not ok or groundState ~= false then
		state.airVoidTicks = 0
		return
	end

	state.airVoidTicks = (state.airVoidTicks or 0) + 1
	if state.airVoidTicks < 3 then
		return
	end
	state.airVoidTicks = 0
	state.clutchStartAt = os.clock()
	state.freshClutch = ctx.sharedState.Clutching ~= true
	ctx.sharedState.Clutching = true
	ctx.placeClutchUnder(rootPart, humanoid)
end

local function StepAntiVoidSnap5978(ctx)
	local antiVoidMod = ctx.antiVoidMod
	local isAvailable = antiVoidMod.enabled and ctx.entityLib.isAlive and not (ctx.modules.Godmode and ctx.modules.Godmode.enabled)
	if not isAvailable or ctx.matchStateContainer.matchState == 0 or (ctx.modules.InfiniteFly and ctx.modules.InfiniteFly.enabled) then
		ctx.updateAirTimer()
		return
	end

	local state = ctx.state
	if os.clock() < (state.cooldownUntil or 0) then
		ctx.updateAirTimer()
		return
	end

	local charData = ctx.entityLib.character
	local rootPart = charData and charData.RootPart
	local humanoid = charData and charData.Humanoid
	if not rootPart or not humanoid then
		ctx.updateAirTimer()
		return
	end

	local attrHealth = charData.Character:GetAttribute("Health")
	if humanoid.Health <= 0 or (attrHealth and attrHealth <= 0) then
		ctx.updateAirTimer()
		return
	end

	if state.cachedCharacter ~= charData.Character or state.cachedFilterA ~= ctx.filterTagA or state.cachedFilterB ~= ctx.filterTagB then
		state.cachedCharacter = charData.Character
		state.cachedFilterA = ctx.filterTagA
		state.cachedFilterB = ctx.filterTagB
		local excludeList = {}
		ctx.collectDescendants(excludeList, charData.Character, ctx.filterTagA, ctx.filterTagB)
		ctx.rayParams.FilterDescendantsInstances = excludeList
	end
	ctx.rayParams.CollisionGroup = rootPart.CollisionGroup

	local airTime = os.clock() - (charData.AirTime or os.clock())
	ctx.updateAirTimer(airTime)

	if state.armed
		and not ctx.sharedState.Clutching
		and not ctx.sharedState.InfiniteFlyActive
		and not ctx.isPaused()
		and airTime > ctx.fallDelaySlider.value
		and not state.pendingSnapY
		and not ctx.isFlyBlocked()
		and not ctx.hasSafePlatform()
	then
		local maxDist = ctx.snapDistanceSlider and ctx.snapDistanceSlider.value or 100
		local hit = Workspace:Raycast(rootPart.Position, Vector3.new(0, -maxDist, 0), ctx.rayParams)
		if hit and ctx.matchStateContainer.matchState ~= 2 then
			state.armed = false
			state.pendingSnapY = rootPart.Position.Y
			state.snapRestoreAt = os.clock() + 0.08
			rootPart.CFrame = CFrame.lookAlong(
				Vector3.new(rootPart.Position.X, hit.Position.Y + (charData.HipHeight or 3), rootPart.Position.Z),
				rootPart.CFrame.LookVector
			)
		end
	elseif state.pendingSnapY and os.clock() >= state.snapRestoreAt then
		local restoredPos = Vector3.new(rootPart.Position.X, state.pendingSnapY, rootPart.Position.Z)
		rootPart.CFrame = CFrame.lookAlong(restoredPos, rootPart.CFrame.LookVector)
		state.armed = true
		state.pendingSnapY = nil
	end
end

-- ============================================================================
-- 3. Movement Trajectory Simulator ([7220] + [15922] + [176] + [14943] + [5123])
-- ============================================================================

local function SolveVerticalTime14943(vy, gravity, deltaY, fallingRoot)
	if gravity <= 1e-6 then
		return math.abs(vy) > 1e-6 and (deltaY / vy) or nil
	end
	local disc = vy * vy - 2 * gravity * deltaY
	if disc < 0 then
		return nil
	end
	local root = math.sqrt(disc)
	return (vy + (fallingRoot and root or -root)) / gravity
end

local function SweepCharacterBox176(bodyShape, origin, minY, maxY, deltaVec, rayParams, useBlockcast)
	if deltaVec.Magnitude <= 1e-4 or (maxY - minY) <= 0.001 then
		return nil
	end
	if not useBlockcast or not Workspace.Blockcast then
		local castY = deltaVec.Y > 0 and maxY or minY
		return Workspace:Raycast(Vector3.new(origin.X, castY, origin.Z), deltaVec, rayParams)
	end
	local center = Vector3.new(origin.X, (minY + maxY) * 0.5, origin.Z)
	return Workspace:Blockcast(CFrame.lookAt(center, center + bodyShape.look), Vector3.new(bodyShape.sx, maxY - minY, bodyShape.sz), deltaVec, rayParams)
end

local function DefaultOverVoidFallback(_bodyShape, pos, hipHeight, rayParams)
	-- shortcut: fallback downward raycast when ctx.overVoid is omitted, pass exact map overVoid helper for full footprint
	return Workspace:Raycast(Vector3.new(pos.X, pos.Y - hipHeight + 0.5, pos.Z), Vector3.new(0, -100, 0), rayParams) == nil
end

local function StepGroundedMovement15922(bodyShape, pos, horizVel, maxDt, hipHeight, rayParams, sweepFn, overVoidFn)
	local speed = horizVel.Magnitude
	if speed <= 0.001 then
		return pos, maxDt, "end", horizVel
	end
	local sweep = sweepFn or SweepCharacterBox176
	local overVoid = overVoidFn or DefaultOverVoidFallback
	local footY = pos.Y - hipHeight
	local moveVec = horizVel * maxDt
	local wallHit = sweep(bodyShape, pos, footY + 1.5, pos.Y + 2 - 0.02, moveVec, rayParams, true)
	local hitDt = wallHit and (maxDt * math.clamp(wallHit.Distance / moveVec.Magnitude, 0, 1)) or maxDt

	local subSteps = math.ceil(speed * hitDt / 0.7)
	local prevFrac = 0
	for stepIdx = 1, subSteps do
		local fracDt = hitDt * stepIdx / subSteps
		if overVoid(bodyShape, pos + horizVel * fracDt, hipHeight, rayParams) then
			local safeDt, voidDt = prevFrac, fracDt
			for _ = 1, 7 do
				local midDt = (safeDt + voidDt) * 0.5
				if not overVoid(bodyShape, pos + horizVel * midDt, hipHeight, rayParams) then
					safeDt = midDt
				else
					voidDt = midDt
				end
			end
			return pos + horizVel * voidDt, voidDt, "fall", horizVel
		end
		prevFrac = fracDt
	end

	if wallHit then
		local wallNorm = Vector3.new(wallHit.Normal.X, 0, wallHit.Normal.Z)
		if wallNorm.Magnitude <= 0.001 then
			return pos + horizVel * hitDt, hitDt, "wall", Vector3.zero
		end
		wallNorm = wallNorm.Unit
		local slideVel = horizVel - wallNorm * horizVel:Dot(wallNorm)
		return pos + horizVel * hitDt + wallNorm * 0.05, hitDt, "wall", Vector3.new(slideVel.X, 0, slideVel.Z)
	end

	return pos + moveVec, maxDt, "end", horizVel
end

local function SimulateTrajectory7220(startPos, velocity, gravity, hipHeight, tMax, startAirborne, hopConfig, bodyShape, voidFloorY, ctx)
	local shape = bodyShape or (ctx and ctx.defaultBodyShape)
	local rayParams = ctx and ctx.createRayParams and ctx.createRayParams() or RaycastParams.new()
	local stepGround = ctx and ctx.stepGround or StepGroundedMovement15922
	local sweepCast = ctx and ctx.sweepCast or SweepCharacterBox176
	local solveVerticalTime = ctx and ctx.solveVerticalTime or SolveVerticalTime14943
	local overVoid = ctx and ctx.overVoid or DefaultOverVoidFallback

	local keys = {}
	local simResult = { keys = keys, grav = gravity, tMax = tMax }
	local elapsed = 0
	local pos = startPos
	local horizVel = Vector3.new(velocity.X, 0, velocity.Z)
	local vy = startAirborne and velocity.Y or 0
	local grounded = not startAirborne
	local hopWait = (grounded and hopConfig) and (hopConfig.wait or hopConfig.dwell) or 0

	local function pushKey()
		table.insert(keys, {
			t = elapsed,
			pos = pos,
			horiz = horizVel,
			vy = vy,
			grounded = grounded,
		})
	end

	pushKey()
	local hopCount = 0
	local slidingOverVoid = false

	for _ = 1, 600 do
		local remaining = tMax - elapsed
		if remaining <= 1e-6 then
			break
		end

		if grounded then
			local canHop = hopConfig ~= nil and hopCount < 3
			local stepLimit = canHop and math.min(hopWait, remaining) or remaining
			local stepOutcome = "end"
			if stepLimit > 1e-6 then
				local stepDt, nextHoriz
				if slidingOverVoid then
					pos += horizVel * stepLimit
					nextHoriz = horizVel
					stepOutcome, stepDt = "end", stepLimit
				else
					pos, stepDt, stepOutcome, nextHoriz = stepGround(shape, pos, horizVel, stepLimit, hipHeight, rayParams, sweepCast, overVoid)
				end
				elapsed += stepDt
				horizVel = nextHoriz
				if canHop then
					hopWait = math.max(0, hopWait - stepDt)
				end
			end

			if stepOutcome == "fall" and voidFloorY and overVoid(shape, pos, hipHeight, rayParams) then
				pushKey()
				slidingOverVoid = true
			elseif stepOutcome == "fall" then
				grounded, vy = false, 0
				pushKey()
			elseif stepOutcome == "wall" then
				pushKey()
			elseif canHop and hopWait <= 1e-6 and (tMax - elapsed) > 1e-6 then
				hopCount += 1
				vy, grounded = hopConfig.speed, false
				pushKey()
			end
		else
			local lastKey = keys[#keys]
			local segDt = elapsed - lastKey.t
			local subDt = math.min(0.05, remaining)
			local curPos = lastKey.pos + lastKey.horiz * segDt + Vector3.new(0, lastKey.vy * segDt - 0.5 * gravity * segDt * segDt, 0)
			local curVy = lastKey.vy - gravity * segDt
			local moveDelta = lastKey.horiz * subDt + Vector3.new(0, curVy * subDt - 0.5 * gravity * subDt * subDt, 0)
			local footY = curPos.Y - hipHeight

			local hit = sweepCast(shape, curPos, footY + 0.02, curPos.Y + 2 - 0.02, moveDelta, rayParams, true)
			if hit then
				local normal = hit.Normal
				local hitTime = nil
				if normal.Y > 0.5 then
					hitTime = solveVerticalTime(curVy, gravity, hit.Position.Y - footY, true)
				elseif normal.Y < -0.5 then
					hitTime = solveVerticalTime(curVy, gravity, hit.Position.Y - (curPos.Y + 2), false)
				end
				hitTime = math.clamp(hitTime or (subDt * math.clamp(hit.Distance / moveDelta.Magnitude, 0, 1)), 0, subDt)

				local hitPos = curPos + lastKey.horiz * hitTime + Vector3.new(0, curVy * hitTime - 0.5 * gravity * hitTime * hitTime, 0)
				local hitVy = curVy - gravity * hitTime
				elapsed += math.max(hitTime, 1e-4)

				if normal.Y > 0.5 then
					pos = Vector3.new(hitPos.X, hit.Position.Y + hipHeight, hitPos.Z)
					vy, grounded = 0, true
					hopWait = hopConfig and hopConfig.dwell or 0
					if voidFloorY ~= nil then
						voidFloorY = pos.Y
					end
					slidingOverVoid = false
				elseif normal.Y < -0.5 then
					pos = hitPos
					vy = math.min(hitVy, 0)
				else
					pos, vy = hitPos, hitVy
					local wallNorm = Vector3.new(normal.X, 0, normal.Z)
					if wallNorm.Magnitude > 0.001 then
						wallNorm = wallNorm.Unit
						pos += wallNorm * 0.05
						horizVel -= wallNorm * horizVel:Dot(wallNorm)
						horizVel = Vector3.new(horizVel.X, 0, horizVel.Z)
					else
						horizVel = Vector3.zero
					end
				end
				pushKey()
			else
				local hitVoidFloor = voidFloorY
					and curPos.Y >= voidFloorY
					and (curPos.Y + moveDelta.Y) < voidFloorY
					and (slidingOverVoid or overVoid(shape, curPos + moveDelta, hipHeight, rayParams))
				if hitVoidFloor then
					local floorTime = math.clamp(solveVerticalTime(curVy, gravity, voidFloorY - curPos.Y, true) or subDt, 0, subDt)
					local floorPos = curPos + lastKey.horiz * floorTime
					elapsed += math.max(floorTime, 1e-4)
					pos = Vector3.new(floorPos.X, voidFloorY, floorPos.Z)
					vy, grounded = 0, true
					hopWait = hopConfig and hopConfig.dwell or 0
					pushKey()
					slidingOverVoid = true
				else
					elapsed += subDt
				end
			end
		end
	end

	return simResult
end

local function SampleTrajectoryAt5123(sim, elapsedTime)
	local keys = sim.keys
	local key = keys[1]
	for idx = #keys, 1, -1 do
		if keys[idx].t <= elapsedTime then
			key = keys[idx]
			break
		end
	end
	local segDt = elapsedTime - key.t
	if segDt <= 0 then
		return key.pos
	end
	if key.grounded then
		return key.pos + key.horiz * segDt
	end
	return key.pos + key.horiz * segDt + Vector3.new(0, key.vy * segDt - 0.5 * sim.grav * segDt * segDt, 0)
end

-- ============================================================================
-- 4. AntiDizzy & Werewolf Fear ([3864] + [6421] + [16332] + [11274] + [7292] + [13070])
-- ============================================================================

local function FilterStatusEffectPacket3864(packet, ctx)
	if not packet then
		return
	end
	local statusType = ctx.statusEffectType
	if packet.statusEffect == statusType.DIZZY then
		if ctx.isAntiDizzyActive() then
			packet.statusEffect = nil
		end
	elseif ctx.antiFearToggle and ctx.antiFearToggle.enabled then
		if packet.statusEffect == statusType.WEREWOLF_FEAR and packet.entityInstance == ctx.localPlayer.Character then
			packet.statusEffect = nil
		end
	end
end

local function ClearDizzyEffectInstance6421(inst, ctx)
	if inst.Name ~= "DizzyEffect" then
		return
	end
	task.defer(function()
		if ctx.antiDebuffMod.enabled and ctx.isAntiDizzyActive() and inst.Parent then
			inst.Parent = nil
		end
	end)
end

local function UnbindDebuffRenderSteps11274(attrName, ctx)
	if not ctx.antiDebuffMod.enabled then
		return
	end
	local runService = ctx.runService or RunService
	if attrName == "StatusEffect_dizzy" then
		if ctx.isAntiDizzyActive() then
			pcall(function()
				runService:UnbindFromRenderStep("dizzy-status")
			end)
		end
	elseif ctx.antiFearToggle and ctx.antiFearToggle.enabled then
		pcall(function()
			runService:UnbindFromRenderStep("werewolf-fear-status")
		end)
	end
end

local function WatchDebuffAttributes16332(character, connections, onDebuffFn)
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	if not character then
		return
	end
	local attrs = { "StatusEffect_dizzy", "StatusEffect_werewolf_fear" }
	for _, attrName in attrs do
		table.insert(connections, character:GetAttributeChangedSignal(attrName):Connect(function()
			if character:GetAttribute(attrName) ~= nil then
				onDebuffFn(attrName)
			end
		end))
		if character:GetAttribute(attrName) ~= nil then
			onDebuffFn(attrName)
		end
	end
end

local function CleanDizzyStatusEffect7292(ctx)
	local runService = ctx.runService or RunService
	pcall(function()
		runService:UnbindFromRenderStep("dizzy-status")
	end)
	local handler = ctx.getStatusHandler()
	local effectMap = handler and handler.effectMap
	local dizzyEntry = effectMap and effectMap[ctx.dizzyEffectKey]
	if dizzyEntry then
		pcall(function()
			dizzyEntry:DoCleaning()
		end)
		effectMap[ctx.dizzyEffectKey] = nil
	end
end

local function RestoreDizzyRenderStep13070(ctx)
	if not ctx.isDizzyActiveOnPlayer() then
		return
	end
	local runService = ctx.runService or RunService
	local phase = 0
	local checkOnStep = false
	runService:BindToRenderStep("dizzy-status", Enum.RenderPriority.Character.Value + 1, function(stepDt)
		if checkOnStep and not ctx.isDizzyActiveOnPlayer() then
			runService:UnbindFromRenderStep("dizzy-status")
			return
		end
		phase = phase + stepDt * math.random() * 2
		local char = ctx.localPlayer.Character
		local humanoid = char and char:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.MoveDirection.Magnitude == 0 then
			return
		end
		humanoid:Move(CFrame.Angles(0, math.sin(phase * 2 * math.pi / 1.2) * (math.pi / 6), 0) * humanoid.MoveDirection)
	end)

	local registeredInMaid = false
	pcall(function()
		local handler = ctx.getStatusHandler()
		local dizzyMaid = handler and handler.dizzyMaid
		if dizzyMaid then
			dizzyMaid:GiveTask(function()
				runService:UnbindFromRenderStep("dizzy-status")
			end)
			registeredInMaid = true
		end
	end)
	checkOnStep = not registeredInMaid
end

-- ============================================================================
-- 5. Block-In ([1628] + [12977])
-- ============================================================================

local function GetBlockInMaterials12977(ctx)
	local materials = {}
	local items = ctx.handState.inventory.inventory.items
	for _, entry in items do
		local meta = ctx.bedwars.ItemMeta[entry.itemType]
		local blockMeta = meta and meta.block
		if blockMeta and ctx.handState.trapReserved and ctx.handState.trapReserved(entry.itemType) then
			blockMeta = nil
		end
		if blockMeta and entry.tool then
			local filterKey = entry.itemType:find("wool") and "wool" or entry.itemType
			if not table.find(ctx.excludedBlocks.active, filterKey) then
				if not ctx.hotbarOnly.enabled or ctx.findHotbarSlot(entry.tool) then
					table.insert(materials, { entry.itemType, blockMeta.health or 0, entry.tool })
				end
			end
		end
	end
	if #materials > 1 then
		table.sort(materials, function(left, right)
			return left[2] > right[2]
		end)
	end
	return materials
end

local function ExecuteBlockIn1628(ctx)
	if not ctx.entityLib.isAlive then
		return
	end
	local initialMaterials = ctx.getMaterials()
	if #initialMaterials == 0 then
		return
	end

	local prevTool = ctx.handState.hand and ctx.handState.hand.tool
	local prevHotbarSlot = ctx.handState.inventory.hotbarSlot
	local rootPart = ctx.entityLib.character.RootPart
	local centerCell = ctx.snapGridCenter(ctx.getGroundOrigin(), rootPart.Position)
	local layers = ctx.buildBlockInLayers(centerCell)
	local lockConn = ctx.lockPositionToggle.enabled and ctx.bindPositionLock(centerCell) or nil
	local layerDelay = ctx.layerDelayMs.value / 1000
	local inFlight = 0
	local claimHold = ctx.itemClaim.hold()
	local switchedTool = false
	local lastEquippedTool = nil

	local function placeCell(cell, itemType)
		ctx.ensureCanPlace()
		inFlight += 1
		task.spawn(function()
			pcall(ctx.blockPlacer.placeBlock, cell * 3, itemType, false)
			inFlight -= 1
		end)
	end

	pcall(function()
		for _ = 1, 4 do
			claimHold.renew()
			local currentMat = ctx.getMaterials()[1]
			local placedTotal = 0
			for _, layer in layers do
				if not ctx.entityLib.isAlive then
					return
				end
				local placedInLayer = 0
				for _, cell in layer do
					if not ctx.isCellOccupied(cell) then
						if not (currentMat and currentMat[3] and currentMat[3].Parent) then
							currentMat = ctx.getMaterials()[1]
							if not currentMat then
								return
							end
						end
						if currentMat[3] ~= lastEquippedTool then
							if claimHold.take() then
								ctx.equipBlockTool(currentMat[3])
								switchedTool = true
							end
							lastEquippedTool = currentMat[3]
						end
						placeCell(cell, currentMat[1])
						placedInLayer = placedInLayer + 1
					end
				end
				placedTotal += placedInLayer
				if placedInLayer > 0 and layerDelay > 0 then
					task.wait(layerDelay)
				end
			end
			if placedTotal == 0 then
				return
			end
			local waitDeadline = os.clock() + 1
			while true do
				task.wait()
				if inFlight <= 0 or os.clock() > waitDeadline then
					break
				end
			end
			task.wait()
		end
	end)

	if lockConn then
		lockConn:Disconnect()
	end

	local missingCount = 0
	for _, layer in layers do
		for _, cell in layer do
			if not ctx.isCellOccupied(cell) then
				missingCount += 1
			end
		end
	end
	if missingCount > 0 and ctx.entityLib.isAlive then
		ctx.notify("Block-In", missingCount .. (missingCount == 1 and " block" or " blocks") .. " could not be placed.", 3)
	end

	if ctx.switchBackToggle.enabled and switchedTool and claimHold.take() then
		if ctx.restoreHotbarToggle.enabled then
			ctx.selectHotbarSlot(prevHotbarSlot)
		end
		if prevTool then
			ctx.equipTool(prevTool)
		end
	end
	claimHold.release()
	return true
end

-- ============================================================================
-- 6. Fortified Bed Scanner / AutoFortify ([11078] + [12452])
-- ============================================================================

local function CheckFortificationCost12452(blockName, bedwars, getCurrencyItemFn)
	local builderUtil = bedwars.BuilderUtil
	if not builderUtil or type(builderUtil.getFortificationCost) ~= "function" then
		return true, true
	end
	local ok, costList = pcall(builderUtil.getFortificationCost, blockName)
	if not ok then
		return true, true
	end
	if costList == nil then
		return false, false
	end
	if type(costList) ~= "table" then
		return true, true
	end
	for _, entry in costList do
		local currency, amount = entry.currency, entry.amount or 0
		if type(currency) == "string" and amount > 0 then
			local invEntry = getCurrencyItemFn(currency)
			if not invEntry or (invEntry.amount or 0) < amount then
				return true, false
			end
		end
	end
	return true, true
end

local function RunAutoFortifyBeds11078(enabled, ctx)
	if not enabled then
		return
	end
	local collection = ctx.collectionService or CollectionService
	local mod = ctx.autoFortifyMod
	table.clear(ctx.cooldownMap)
	table.clear(ctx.pendingQueue)
	ctx.resetTracker()
	mod:clean(collection:GetInstanceAddedSignal("block"):Connect(ctx.onBlockAdded))
	mod:clean(collection:GetInstanceRemovedSignal("block"):Connect(ctx.onBlockRemoved))
	mod:clean(ctx.resetTracker)

	local bedTracker = ctx.watchTagged("bed", mod)
	while true do
		local canScan = ctx.entityLib.isAlive
			and (not ctx.requireHoldingToggle.enabled or ctx.isHoldingValid())
		if canScan then
			local bedPositions = ctx.collectBedPositions(bedTracker)
			if #bedPositions > 0 then
				ctx.sortCandidates(bedPositions, ctx.rangeSlider.value)
				for _, blockInst in ctx.candidateList do
					if not mod.enabled then
						break
					end
					local blockPos = ctx.getBlockWorldPos(blockInst)
					if not blockPos or not ctx.isNearAnyBed(bedPositions, blockPos, ctx.rangeSlider.value) then
						continue
					end
					local now = os.clock()
					if (ctx.cooldownMap[blockInst] or 0) > now then
						continue
					end
					if not blockInst.Parent or blockInst:GetAttribute("Fortified") == true or not blockInst:GetAttribute("PlacedByUserId") then
						continue
					end
					if ctx.isExcludedBlock(blockInst.Name) then
						continue
					end
					local gridCell = ctx.getGridCell(blockInst)
					if gridCell == nil then
						continue
					end
					local worldTarget = ctx.cellToWorld(gridCell)
					local canFortify, canAfford = ctx.checkFortifyCost(blockInst.Name)
					if not canFortify or not canAfford then
						continue
					end
					ctx.cooldownMap[blockInst] = now + 5
					ctx.fortifyBlock(worldTarget)
					ctx.markFortified(gridCell)
					if ctx.delaySlider.value > 0 then
						task.wait(ctx.delaySlider.value)
					end
				end
			end
		end
		if ctx.overlayObj and #ctx.overlayQueue > 0 then
			ctx.sortCandidates(ctx.overlayObj, ctx.overlayTarget)
		end
		task.wait(0.1)
		if not mod.enabled then
			break
		end
	end
end

-- ============================================================================
-- 7. Chest Loot / ObservedChest Watcher ([15397] + [11323] + [174])
-- ============================================================================

local function GetObservedChestFolder174(character)
	local folderVal = character and character:FindFirstChild("ObservedChestFolder")
	return (folderVal and folderVal:IsA("ObjectValue")) and folderVal or nil
end

local function IsChestRecentlyOpened11323(player, character, chestFolder, now, state)
	local observedVal = character and character:FindFirstChild("ObservedChestFolder")
	if observedVal and observedVal.Value == chestFolder then
		return true
	end
	local folderHistory = state.opened[chestFolder]
	local lastOpenedAt = folderHistory and folderHistory[player]
	return lastOpenedAt ~= nil and (now - lastOpenedAt) <= state.recent
end

local function WatchChestsAndObserved15397(session, ctx)
	local mod = ctx.chestWatcherMod
	if not mod.isCurrent(session) then
		return
	end
	local state = ctx.state
	local collection = ctx.collectionService or CollectionService
	local entityLib = ctx.entityLib
	local localPlayer = ctx.localPlayer or Players.LocalPlayer

	local function watchChest(chestInst)
		if state.watched[chestInst] then
			return
		end
		state.watched[chestInst] = true
		task.spawn(function()
			local folderVal = chestInst:WaitForChild("ChestFolderValue", 10)
			local folder = folderVal and folderVal.Value
			if not (folder and mod.isCurrent(session)) then
				state.watched[chestInst] = nil
				return
			end
			mod.connect(folder.ChildRemoved, function(removed)
				if not mod.enabled() or not removed:IsA("Accessory") or not folder.Parent or not chestInst.Parent then
					return
				end
				local now = os.clock()
				local window = state.windows[folder]
				if not window or (now - window.start) > state.burst then
					window = { start = now, count = 0 }
					state.windows[folder] = window
				end
				window.count = window.count + 1
				if window.count ~= 4 then
					return
				end
				local summary = state.taker(chestInst, folder)
				if summary then
					mod.normal(summary)
				end
			end, session)
		end)
	end

	for _, chestInst in collection:GetTagged("chest") do
		watchChest(chestInst)
	end
	mod.connect(collection:GetInstanceAddedSignal("chest"), watchChest, session)

	local function observePlayer(player, character)
		if not (player and character) or state.observing[character] then
			return
		end
		state.observing[character] = true
		task.spawn(function()
			local observedVal = character:WaitForChild("ObservedChestFolder", 10)
			if not observedVal or not mod.isCurrent(session) then
				return
			end
			mod.connect(observedVal.Changed, function(newFolder)
				state.noteOpen(player, newFolder)
			end, session)
		end)
	end

	for _, ent in entityLib.List do
		observePlayer(ent.Player, ent.Character)
	end
	observePlayer(localPlayer, localPlayer.Character)
	if entityLib.Events and entityLib.Events.EntityAdded then
		mod.connect(entityLib.Events.EntityAdded, function(ent)
			if ent then
				observePlayer(ent.Player, ent.Character)
			end
		end, session)
	end
	mod.connect(localPlayer.CharacterAdded, function(character)
		observePlayer(localPlayer, character)
	end, session)
end

-- ============================================================================
-- 8. AutoFish ([3270] + [6753] + [4675] + [13170])
-- ============================================================================

local function IsFishingRodTool6753(toolName, extraRodNames)
	return toolName == "fishing_rod" or (extraRodNames ~= nil and table.find(extraRodNames, toolName) ~= nil)
end

local function HasActiveFishingProjectile4675(bedwars)
	local ok, handler = pcall(function()
		return bedwars.FishingRodController.projectileHandler
	end)
	return ok and handler ~= nil
end

local function FindOwnFishermanBobber13170(localPlayer)
	for _, child in Workspace:GetChildren() do
		if child.Name == "fisherman_bobber" and child:GetAttribute("ProjectileShooter") == localPlayer.UserId then
			return child
		end
	end
	return nil
end

local function RunAutoFish3270(enabled, ctx)
	local state = ctx.state
	if not enabled then
		state.inAirSkip = false
		return
	end

	local bedwars = ctx.bedwars
	local autoFishMod = ctx.autoFishMod
	local virtualInput = ctx.virtualInput or VirtualInputManager
	local localPlayer = ctx.localPlayer or Players.LocalPlayer

	state.inAirSkip = false
	state.origStartMinigame = state.origStartMinigame or bedwars.FishingMinigameController.startMinigame
	autoFishMod:clean(function()
		if state.origStartMinigame then
			bedwars.FishingMinigameController.startMinigame = state.origStartMinigame
			state.origStartMinigame = nil
		end
	end)

	bedwars.FishingMinigameController.startMinigame = function(...)
		local args = { ... }
		local minigameData, finishCallback = args[2], args[3]
		local shouldSkip = false
		if minigameData then
			local fishModel = minigameData.fishModel or ""
			if table.find(ctx.skipFilterList.active, fishModel) then
				shouldSkip = true
			elseif minigameData.drops then
				for _, drop in minigameData.drops do
					if table.find(ctx.skipFilterList.active, drop.itemType) then
						shouldSkip = true
						break
					end
				end
			end
		end

		local catchDelay = ctx.catchDelaySlider.value or 0
		if catchDelay > 0 then
			task.wait(catchDelay)
		end

		if shouldSkip then
			if ctx.jumpCancelToggle.enabled then
				state.inAirSkip = true
				task.spawn(function()
					pcall(function()
						local char = localPlayer.Character
						local humanoid = char and char:FindFirstChildOfClass("Humanoid")
						if humanoid then
							humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
							task.wait(0.1)
							humanoid.Jump = true
							local ticksLeft = 20
							while humanoid.FloorMaterial ~= Enum.Material.Air and humanoid.Health > 0 and ticksLeft > 0 do
								task.wait(0.05)
								ticksLeft -= 1
							end
							while humanoid.FloorMaterial == Enum.Material.Air and humanoid.Health > 0 do
								task.wait(0.05)
							end
						end
					end)
					state.inAirSkip = false
				end)
			end
			finishCallback({ win = false })
		else
			finishCallback({ win = true })
		end
	end

	local prevWaitReason = nil
	while true do
		local charData = ctx.entityLib.character
		local headPart = charData and charData.Head
		local hand = ctx.handState.hand
		local tool = hand and hand.tool
		local activeFishing = false
		pcall(function()
			activeFishing = bedwars.FishingRodController.activeFishing
		end)

		local waitReason = nil
		if ctx.entityLib.isAlive and ctx.autoCastToggle.enabled and tool and ctx.isFishingRod(tool.Name) then
			if state.inAirSkip then
				waitReason = "in the air"
			elseif activeFishing then
				waitReason = "line out"
			elseif ctx.pauseOnMenuToggle.enabled and ctx.isMenuOpen() then
				waitReason = "menu open"
			elseif ctx.hasBobberOut() then
				waitReason = "bobber out"
			elseif not headPart then
				waitReason = "no head"
			elseif not ctx.isWaterAhead(headPart) then
				waitReason = "ground ahead"
			else
				local center = Workspace.CurrentCamera.ViewportSize / 2
				task.wait(math.max(ctx.castDelaySlider.value or 0, 0.05))
				virtualInput:SendMouseButtonEvent(center.X, center.Y, 0, true, game, 1)
				local castDeadline = os.clock() + 1.5
				while true do
					task.wait()
					if ctx.hasProjectileHandler() or os.clock() > castDeadline or not autoFishMod.enabled then
						break
					end
				end
				local castSucceeded = ctx.hasProjectileHandler()
				virtualInput:SendMouseButtonEvent(center.X, center.Y, 0, false, game, 1)
				if not castSucceeded and shared.PistonwareDeveloper and ctx.devLog then
					ctx.devLog("print", "autofish.cast", "the rod did not take the press (a menu over the middle of the screen?)")
				end
				task.wait(0.5)
			end
		end

		if waitReason ~= prevWaitReason then
			if waitReason and ctx.logReasons[waitReason] and shared.PistonwareDeveloper and ctx.devLog then
				ctx.devLog("print", "autofish.cast", "waiting: " .. waitReason)
			end
			prevWaitReason = waitReason
		end

		if ctx.tickReel then
			pcall(ctx.tickReel)
		end
		task.wait(0.1)
		if not autoFishMod.enabled then
			break
		end
	end
end

-- ============================================================================
-- 9. Shop & BlackMarket ([7722] + [12673] + [8027])
-- ============================================================================

local function FindNearestShopOrBlackMarket7722(ctx)
	if not ctx.entityLib.isAlive then
		return nil
	end
	local rootPos = ctx.entityLib.character.RootPart.Position
	local bestDist, bestId, bestIsBlackMarket = nil, nil, nil

	for _, shopEntry in ctx.shopStore.shop do
		if shopEntry.Shop then
			local dist = (shopEntry.RootPart:GetPivot().Position - rootPos).Magnitude
			if dist <= 20 and (not bestDist or dist < bestDist) then
				bestDist, bestId, bestIsBlackMarket = dist, shopEntry.Id, false
			end
		end
	end

	local getTagged = ctx.getTagged or function(tag)
		return CollectionService:GetTagged(tag)
	end
	for _, marketInst in next, getTagged("BLackMarketShop") do
		local marketId = marketInst.Parent and marketInst:GetAttribute("Id")
		if type(marketId) == "string" and marketId ~= "" then
			local dist = (marketInst:GetPivot().Position - rootPos).Magnitude
			if dist <= 20 and (not bestDist or dist < bestDist) then
				bestDist, bestId, bestIsBlackMarket = dist, marketId, true
			end
		end
	end

	return bestId, bestIsBlackMarket
end

local function GetShopItemMeta12673(itemType, shopId, bedwars)
	local ok, shopItems = pcall(function()
		local comp = bedwars.BedwarsShopController:getShopComponent(shopId)
		return comp and comp:getShopItems()
	end)
	if not ok or type(shopItems) ~= "table" then
		return nil
	end
	for _, entry in shopItems do
		if entry.itemType == itemType then
			return entry
		end
	end
	return nil
end

local function CanAffordShopItem8027(shopItem, ctx)
	if shopItem.ignoredByKit then
		for _, kitId in shopItem.ignoredByKit do
			if ctx.hasKit(kitId) then
				return false
			end
		end
	end
	if shopItem.lockedByForge or shopItem.disabled then
		return false
	end
	if shopItem.require and shopItem.require.teamUpgrade then
		local req = shopItem.require.teamUpgrade
		local upgrades = ctx.bedwars.Store:getState().Bedwars.teamUpgrades
		if (upgrades[req.upgradeId] or -1) < req.lowestTierIndex then
			return false
		end
	end

	local autoBank = ctx.sharedState.AutoBank
	local available
	if autoBank and autoBank.GetAvailable then
		available = autoBank:GetAvailable(shopItem.currency)
	else
		local invItem = ctx.getCurrencyItem(shopItem.currency)
		available = invItem and invItem.amount or 0
	end
	return available >= shopItem.price
end

return {
	MeasureGroundGap = MeasureGroundGap5535,
	IsEntityCaged = IsEntityCaged16169,
	IsTrackerExempt = IsTrackerExempt835,
	GetExpectedSpeedLimit = GetExpectedSpeedLimit14452,
	FlagWithCooldown = FlagWithCooldown2502,
	SampleEntityMovement = SampleEntityMovement4205,
	TickMovementTracker = TickMovementTracker12520,

	IsAboveCloudEnchantVoid = IsAboveCloudEnchantVoid5913,
	ClearClutchState = ClearClutchState13063,
	StepAutoClutch = StepAutoClutch9724,
	StepAntiVoidSnap = StepAntiVoidSnap5978,

	SolveVerticalTime = SolveVerticalTime14943,
	SweepCharacterBox = SweepCharacterBox176,
	StepGroundedMovement = StepGroundedMovement15922,
	SimulateTrajectory = SimulateTrajectory7220,
	SampleTrajectoryAt = SampleTrajectoryAt5123,

	FilterStatusEffectPacket = FilterStatusEffectPacket3864,
	ClearDizzyEffectInstance = ClearDizzyEffectInstance6421,
	UnbindDebuffRenderSteps = UnbindDebuffRenderSteps11274,
	WatchDebuffAttributes = WatchDebuffAttributes16332,
	CleanDizzyStatusEffect = CleanDizzyStatusEffect7292,
	RestoreDizzyRenderStep = RestoreDizzyRenderStep13070,

	GetBlockInMaterials = GetBlockInMaterials12977,
	ExecuteBlockIn = ExecuteBlockIn1628,

	CheckFortificationCost = CheckFortificationCost12452,
	RunAutoFortifyBeds = RunAutoFortifyBeds11078,

	GetObservedChestFolder = GetObservedChestFolder174,
	IsChestRecentlyOpened = IsChestRecentlyOpened11323,
	WatchChestsAndObserved = WatchChestsAndObserved15397,

	IsFishingRodTool = IsFishingRodTool6753,
	HasActiveFishingProjectile = HasActiveFishingProjectile4675,
	FindOwnFishermanBobber = FindOwnFishermanBobber13170,
	RunAutoFish = RunAutoFish3270,

	FindNearestShopOrBlackMarket = FindNearestShopOrBlackMarket7722,
	GetShopItemMeta = GetShopItemMeta12673,
	CanAffordShopItem = CanAffordShopItem8027,
}
