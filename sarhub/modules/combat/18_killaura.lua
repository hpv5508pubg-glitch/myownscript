-- 1:1 từ dump_14 [4038] + [2977] + [3684]: Kiểm tra điều kiện, vòng lặp quét mục tiêu/FOV/visual/FaceTarget & thực thi đánh Killaura.

local XZ_MASK = Vector3.new(1, 0, 1)

local function CanRunKillaura4038(ctx)
	if ctx.mouseOnly.enabled and not ctx.userInputService:IsMouseButtonPressed(0) then
		return false
	end
	if ctx.inMatchOnly.enabled and ctx.state.matchState == 0 then
		return false
	end
	if ctx.pauseOnCondition.enabled and ctx.isPaused() then
		return false
	end

	local char = ctx.localPlayer.Character
	ctx.onCharacterTick(char)
	if ctx.state.Spinning then return false end
	if ctx.state.selfDead() then return false end

	if ctx.aliveGuard.enabled then
		if not ctx.entityLib.isAlive or not char then return false end
		if ctx.state.StunnedUntil > ctx.workspace:GetServerTimeNow() then return false end
		if ctx.isStunnedOrBlocked() then return false end
		if ctx.state.Elk then return false end
		if ctx.isRestrictedCharacter(char) then return false end
	end

	local hand = ctx.state.selectedHand and ctx.state.selectedHand() or ctx.state.hand
	local ignoredTools = ctx.getIgnoredTools()
	if ignoredTools and #ignoredTools > 0 and hand and hand.tool then
		local toolKey = ctx.getToolKey(hand.tool)
		for _, bad in ipairs(ignoredTools) do
			if toolKey:find(bad, 1, true) then
				return false
			end
		end
	end

	local useSelected = ctx.useSelectedHand.enabled
	local requireEq = ctx.requireEquipped and ctx.requireEquipped.enabled
	local activeHand = (useSelected or requireEq) and hand or ctx.getFallbackHand()
	if not activeHand or not activeHand.tool then return false end

	if useSelected or requireEq then
		if not hand or not hand.tool or hand.toolType ~= "sword" then
			return false
		elseif ctx.controllers.DaoController and ctx.controllers.DaoController.chargingMaid then
			return false
		end
	end

	if ctx.swingSyncCheck.enabled then
		local swingInfo = ctx.getSwingInfo()
		if swingInfo and (ctx.getClock() - swingInfo.lastSwing) > 0.25 then
			return false
		end
	end

	local itemMeta = ctx.getItemMeta(activeHand.tool.Name)
	if not itemMeta or not itemMeta.sword then
		return false
	end

	return activeHand, itemMeta
end

local function ExecuteKillauraHit3684(ctx)
	local hitState = ctx.hitState
	hitState.HitCall += 1
	local sword, meta = hitState.Sword, hitState.Meta
	if not sword or not meta or hitState.Count == 0 then return end
	if ctx.mouseOnly.enabled and not ctx.userInputService:IsMouseButtonPressed(0) then return end

	local char = ctx.entityLib.isAlive and ctx.entityLib.character
	local root = char and char.RootPart
	if not root or hitState.selfDead() then return end

	local serverNow = ctx.workspace:GetServerTimeNow()
	local clockNow = ctx.getClock()
	if clockNow < hitState.MinNextClock then return end

	if (hitState.handHeld and hitState.handHeld(sword.tool)) or (hitState.itemClaimHeld and hitState.itemClaimHeld()) then
		local handInv = ctx.handInvValue
		local liveTool = handInv and handInv.Value
		if not liveTool or (liveTool ~= sword.tool and liveTool.Name ~= sword.tool.Name) then return end
	end

	local gap = hitState.Gap
	local swordName = sword.tool.Name
	local lastAttack = ctx.getLastAttack()
	if type(lastAttack) ~= "number" or lastAttack > serverNow then
		lastAttack = hitState.LastAttackClock or 0
	end
	local allowSpin = false
	local interval

	if hitState.Synchronized then
		interval = ctx.syncInterval.value
	else
		allowSpin = true
		if not hitState.PWired then hitState.preciseWire() end
		interval = hitState.preciseInterval(gap, lastAttack, swordName, serverNow, ctx.getSwordCooldown(meta, swordName))
	end

	if (serverNow - lastAttack) < interval then
		if not allowSpin or not hitState.RateGap or (serverNow - hitState.LastRateHit) < hitState.RateGap then
			return
		end
		local hasInRange = false
		for i = 1, hitState.Count do
			if hitState.TrackedList[i].InRange then hasInRange = true; break end
		end
		if not hasInRange or not hitState.preciseSpin(interval - (serverNow - lastAttack), gap) then
			return
		end
		serverNow = ctx.workspace:GetServerTimeNow()
		clockNow = ctx.getClock()
	end

	if hitState.RateGap and (serverNow - hitState.LastRateHit) < hitState.RateGap then
		return
	end

	local origin = root.Position
	local swingRange = hitState.SwingRange
	local weaponReach = hitState.WeaponReach
	local usePred = hitState.Prediction and hitState.Prediction.enabled
	local hitChance = ctx.hitChanceRange.value:random()
	local rideCandidate = nil

	for i = 1, hitState.Count do
		local entry = hitState.TrackedList[i]
		if not entry.InRange then continue end

		local target = entry.Entity
		local tChar = target.Character
		if not tChar or not target.Humanoid or not target.RootPart or not ((target.Health or 0) > 0) then
			continue
		end

		local tRoot = tChar.PrimaryPart or target.RootPart
		if usePred and tRoot and hitState.predictGate(target, tRoot, origin, weaponReach, clockNow) then
			local pTarget = hitState.PredTargets[target]
			if not rideCandidate and not ctx.noRide.enabled and (clockNow - pTarget.WaitAt) >= interval and clockNow >= (pTarget.RideAt or 0) then
				if target.Humanoid.FloorMaterial ~= Enum.Material.Air or math.random(1, 100) <= hitChance then
					rideCandidate = target
				end
			end
			continue
		end

		if clockNow < hitState.FhHoldUntil then continue end
		local liveHandTool = ctx.handInvValue and ctx.handInvValue.Value or nil
		if ctx.requireEquipped.enabled and (usePred or hitState.FhOwn) then
			if not liveHandTool or (liveHandTool ~= sword.tool and liveHandTool.Name ~= sword.tool.Name) then continue end
		end
		local activeWeapon = liveHandTool or sword.tool

		if target.Humanoid.FloorMaterial ~= Enum.Material.Air or math.random(1, 100) <= hitChance then
			local swingObj = ctx.getSwingObj()
			if ctx.dedupSwing.enabled and swingObj then
				if swingObj.lastSwing == hitState.LastSeenSwing then continue end
				hitState.LastSeenSwing = swingObj.lastSwing
			end

			local delta = tRoot.Position - origin
			local dist = delta.Magnitude
			local dir = dist > 0 and (delta / dist) or Vector3.zero
			local maxServerReach = math.max(14.0, (weaponReach or 14.4) - 0.4)
			local selfPos = (dist > maxServerReach) and (origin + dir * math.min(dist - maxServerReach, 8.0)) or origin
			local tPivot = tChar:GetPivot().Position
			local cam = ctx.workspace and ctx.workspace.CurrentCamera
			local rayCam = (cam and (cam.CFrame.Position - selfPos).Magnitude <= 16) and cam.CFrame.Position or (selfPos + Vector3.new(0, 1.5, 0))
			local rayVec = tPivot - rayCam
			local rayDir = rayVec.Magnitude > 0.01 and rayVec.Unit or dir

			ctx.noteAttackStep(serverNow, gap, swordName, hitState.Synchronized, lastAttack, interval)
			hitState.LastAttackClock, hitState.LastRateHit = serverNow, serverNow
			hitState.NextSwingCooldown = ctx.swingCooldownRange.value:random()
			if swingObj then swingObj.lastAttack = serverNow end

			hitState.attackReach = math.sqrt(entry.DistSq) * 100 // 1 / 100
			hitState.attackReachUpdate = clockNow + 1

			local rayData = ctx.attackPayload.validate.raycast
			rayData.cameraPosition.value = rayCam
			rayData.cursorDirection.value = rayDir
			ctx.attackPayload.validate.targetPosition.value = tPivot
			ctx.attackPayload.validate.selfPosition.value = selfPos
			ctx.attackPayload.weapon = activeWeapon
			ctx.attackPayload.entityInstance = tChar

			if not ctx.rateGate or not ctx.rateGate(ctx.swordRemote) then
				ctx.swordRemote:FireServer(ctx.attackPayload)
			end
			ctx.noteSwing(tChar, target)

			hitState.RequestAt = (hitState.RequestAt % 8) + 1
			hitState.RequestRing[hitState.RequestAt] = target
			pcall(ctx.requestProjectileEvent.Fire, ctx.requestProjectileEvent, hitState.RequestAt)

			if ctx.killauraFireProjectile then
				task.spawn(ctx.killauraFireProjectile, target)
			end

			if not ctx.noCooldown.enabled and hitState.CooldownUntil < clockNow and not ctx.dedupSwing.enabled then
				hitState.CooldownUntil = clockNow + ctx.cooldownSlider.value
			end
			return
		end
	end

	if rideCandidate then
		hitState.PredTargets[rideCandidate].RideAt = clockNow + interval
		if ctx.killauraFireProjectile then
			task.spawn(ctx.killauraFireProjectile, rideCandidate)
		end
	end
end

local function StepKillaura2977(ctx)
	local hitState = ctx.hitState
	if not (ctx.killaura.enabled and ctx.activeRef.value) then
		ctx.clearTrackedTargets()
		if ctx.dirtyRef.value or #ctx.boxPool > 0 or #ctx.particlePool > 0 then
			ctx.clearPools()
			ctx.dirtyRef.value = false
		end
		return
	end

	if ctx.dirtyRef.value then
		ctx.clearPools()
	end
	ctx.dirtyRef.value = true

	local sword, meta = CanRunKillaura4038(ctx.preCheckCtx or ctx)
	if ctx.suppressToggle and ctx.suppressToggle.enabled and ctx.isSuppressed() then
		sword, meta = nil, nil
	end

	local curHand = ctx.state.hand
	if curHand ~= ctx.lastHandRef.value then
		ctx.lastHandRef.value = curHand
		local overlayKey = ctx.getOverlayKey()
		if overlayKey ~= ctx.lastOverlayKeyRef.value then
			ctx.lastOverlayKeyRef.value = overlayKey
			ctx.uiRoot:updateOverlay()
		end
	end

	local now = ctx.getClock()
	if (now - hitState.ExtraCheck) >= 0.2 then
		hitState.ExtraCheck = now
		local overlayKey = ctx.getOverlayKey()
		if overlayKey ~= ctx.lastOverlayKeyRef.value and (now - ctx.lastOverlayClockRef.value) >= 0.2 then
			ctx.lastOverlayKeyRef.value = overlayKey
			ctx.lastOverlayClockRef.value = now
			ctx.uiRoot:updateOverlay()
		end
	end

	if hitState.Prediction and hitState.Prediction.enabled and ctx.entityLib.isAlive then
		local myRoot = ctx.entityLib.character.RootPart
		if myRoot then
			hitState.predictSelf(myRoot, now)
		end
	end

	ctx.clearTrackedTargets()
	ctx.state.KillauraTarget = nil
	Attacking = false

	if sword then
		local reachBonus, checkVert = ctx.getReachAndDims(meta)
		local weaponReach = ctx.getWeaponReach(meta)
		local maxAttackRange = ctx.attackRangeSlider.value + reachBonus
		local maxAttackSq = maxAttackRange * maxAttackRange
		local swingRange = ctx.swingRangeSlider.value + reachBonus
		local fovDeg = ctx.fovSlider.value
		local clockNow = ctx.getClock()
		local targetMark = ctx.nextMark() + 1
		local gap = ctx.getAttackGap(meta, sword.tool.Name)
		local synchronized = ctx.syncToggle1.enabled and ctx.syncToggle2.enabled and ctx.syncThresholdSlider.value > gap
		local cpsCap = ctx.rateLimitSlider.value
		local rateGap = cpsCap < 120 and (1 / cpsCap) or nil

		local targets = ctx.entityLib.AllPosition(ctx.buildQueryOpts(
			swingRange,
			ctx.targetFilter.walls.enabled or nil,
			ctx.targetFilter.players.enabled,
			ctx.targetFilter.npcs.enabled,
			ctx.maxTargetsSlider.value,
			ctx.resolveSort(ctx.sortSetting.value),
			ctx.resolveTargetFilter(ctx.targetFilter)
		))
		ctx.sortByPriority(targets, ctx.killaura.targetPriority.value)

		if #targets > 0 then
			local equipBlocked = ctx.useSelectedHand.enabled
				or (ctx.requireEquipped and ctx.requireEquipped.enabled)
				or ctx.handLockRef.value
				or ctx.isEquipBlocked()
				or (ctx.combatLocks and ctx.combatLocks.itemClaimHeld and ctx.combatLocks.itemClaimHeld())
			if not equipBlocked then
				local handInv = ctx.handCache.HandInv
				if not (handInv and handInv.Value == sword.tool) then
					if ctx.equipTool(sword.tool, 0) then
						ctx.fhHoldUntilRef.value = clockNow + math.min(ctx.localPlayer:GetNetworkPing() + 0.03, 0.25)
					end
				end
			end

			local myRoot = ctx.entityLib.character.RootPart
			local myPos = myRoot.Position
			local useFov = fovDeg < 360
			local flatLook, cosHoriz, flatRight, cosVert
			if useFov then
				local cf = myRoot.CFrame
				flatLook = (cf.LookVector * XZ_MASK).Unit
				cosHoriz = ctx.cosHalfHorizFov(fovDeg)
				if checkVert then
					flatRight = (cf.RightVector * XZ_MASK).Unit
					cosVert = ctx.cosHalfVertFov(fovDeg)
				end
			end

			local usePred = hitState.Prediction and hitState.Prediction.enabled
			for _, ent in targets do
				if ctx.shouldSkipTarget(ent) then continue end
				if usePred then
					hitState.predictTrack(ent, now)
				end

				local offset = ent.RootPart.Position - myPos
				local distSq = offset:Dot(offset)
				local inRange = distSq <= maxAttackSq
				if useFov and not ctx.inFov(offset, flatLook, flatRight, cosHoriz, cosVert, checkVert) then
					continue
				end

				hitState.Count += 1
				local entry = hitState.TrackedList[hitState.Count]
				if not entry then
					entry = {}
					hitState.TrackedList[hitState.Count] = entry
				end
				entry.Entity = ent
				entry.Check = inRange and ctx.inRangeColor or ctx.outOfRangeColor
				entry.InRange = inRange
				entry.DistSq = distSq
				ctx.targetRegistry.Targets[ent] = targetMark

				if not Attacking then
					Attacking = true
					ctx.state.KillauraTarget = ent
					if not ctx.noSwingAnimToggle.enabled and ctx.nextSwingClockRef.value < clockNow then
						if not ctx.syncToggle2.enabled then
							local swingInterval = math.max((ctx.swingAnimIntervalSlider and ctx.swingAnimIntervalSlider.value or 0.32), 0.28)
							ctx.nextSwingClockRef.value = clockNow + swingInterval
							local hideBase = ctx.hideViewmodelSwingToggle.enabled and not ctx.overrideShowRef.value
							local hideVm = hideBase and not ctx.sharedState.Debug
							local playEffect = meta.sword and (hideBase and hideVm or not hideBase)
							if playEffect then
								local swordCtrl = ctx.getSwordController()
								if swordCtrl then
									local activeTool = ctx.state.hand and ctx.state.hand.tool
									local vmCtrl = hideVm and ctx.controllers.ViewmodelController
									local origIsVisible, falseFn
									if type(vmCtrl) == "table" then
										origIsVisible = rawget(vmCtrl, "isVisible")
										falseFn = function() return false end
										vmCtrl.isVisible = falseFn
									end
									pcall(swordCtrl.playSwordEffect, swordCtrl, meta, false, activeTool and { itemSkin = activeTool:GetAttribute("ItemSkin") } or nil)
									if falseFn and rawget(vmCtrl, "isVisible") == falseFn then
										vmCtrl.isVisible = origIsVisible
									end
								end
							end
							ctx.triggerSwingAnim()
							if ctx.uiRoot.threadFix then
								setthreadidentity(8)
							end
						end
					end
				end
			end
		end

		hitState.Sword = sword
		hitState.Meta = meta
		hitState.Gap = gap
		hitState.Synchronized = synchronized
		hitState.SwingRange = swingRange
		hitState.WeaponReach = weaponReach
		hitState.RateGap = rateGap
	end

	if (now - hitState.LastHitStep) > hitState.HitStepFallback then
		ExecuteKillauraHit3684(ctx.hitCtx or ctx)
	end

	if ctx.lockTargetPosToggle and ctx.lockTargetPosToggle.enabled and ctx.state.KillauraTarget and ctx.state.matchState ~= 0 then
		ctx.setTargetPosition(ctx.state.KillauraTarget.RootPart.Position)
	else
		ctx.targetAimPosRef.value = nil
	end

	local hideVisuals = ctx.isVisualsHidden()
	if #ctx.boxPool > 0 then
		if ctx.uiRoot.threadFix then
			setthreadidentity(8)
		end
		for idx, box in ctx.boxPool do
			local showEntry = not hideVisuals and idx <= hitState.Count
			local entry = showEntry and hitState.TrackedList[idx] or nil
			local adornee = entry and entry.Entity.RootPart or nil
			if adornee ~= nil and (type(adornee) ~= "userdata" or typeof(adornee) ~= "Instance") then
				adornee = nil
			end
			local bState = hitState.BoxState[box]
			if not bState then
				bState = {}
				hitState.BoxState[box] = bState
			end
			if bState.Adornee ~= adornee or bState.Written == nil then
				pcall(function() box.Adornee = adornee end)
				bState.Adornee = adornee
				bState.Written = true
			end
			if entry then
				local col = entry.Check
				local h, s, v, o = col.hue, col.sat, col.value, col.opacity
				if bState.Hue ~= h or bState.Sat ~= s or bState.Value ~= v or bState.Opacity ~= o then
					bState.Hue, bState.Sat, bState.Value, bState.Opacity = h, s, v, o
					box.Color3 = Color3.fromHSV(h, s, v)
					box.Transparency = 1 - o
				end
			end
		end
	end

	if #ctx.particlePool > 0 then
		for idx, particle in ctx.particlePool do
			local showEntry = not hideVisuals and idx <= hitState.Count
			local entry = showEntry and hitState.TrackedList[idx] or nil
			local tRoot = entry and entry.Entity.RootPart
			particle.Position = tRoot and tRoot.Position or ctx.parkedParticlePos
			local nextParent = tRoot and ctx.activeParticleParent or false
			if hitState.ParticleParent[particle] ~= nextParent then
				hitState.ParticleParent[particle] = nextParent
				particle.Parent = nextParent or nil
			end
		end
	end

	ctx.dirtyRef.value = false
	if ctx.faceTargetToggle.enabled and hitState.Count > 0 and (now - hitState.FaceAt) >= 0.008333333333333333 then
		hitState.FaceAt = now
		local myRoot = ctx.entityLib.character.RootPart
		local myPos = myRoot.Position
		local primaryPos = hitState.TrackedList[1].Entity.RootPart.Position
		myRoot.CFrame = CFrame.lookAt(myPos, Vector3.new(primaryPos.X, myPos.Y + 0.001, primaryPos.Z))
	end
end

return {
	CanRunKillaura = CanRunKillaura4038,
	StepKillaura = StepKillaura2977,
	ExecuteKillauraHit = ExecuteKillauraHit3684,
}
