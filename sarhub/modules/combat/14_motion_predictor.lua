-- 1:1 từ dump_14 [12189]: Theo dõi chuyển động, ring buffer 8 mẫu, knockback decay, strafe & turn rate.

local function TrackEntityMotion12189(entity, rootPart, now, isAirborne, stateMap, predConfig, isFiniteNumber, resetState)
	local pos = rootPart.Position
	local rawVel = rootPart.AssemblyLinearVelocity
	local char = entity.Character
	local lastDamageTime
	if typeof(char) == "Instance" then
		lastDamageTime = char:GetAttribute("LastDamageTakenTime")
	elseif char then
		lastDamageTime = char:GetAttribute("LastDamageTakenTime")
	end

	local state = stateMap[entity]
	if not state or state.root ~= rootPart or (now - state.time) > 0.75 then
		state = resetState(state or {}, rootPart, pos, rawVel, now, lastDamageTime)
		stateMap[entity] = state
		return state
	end

	local dt = now - state.time
	if dt <= 1e-4 then
		return state
	end

	local deltaPos = pos - state.position
	local maxStep = math.max(12, (math.max(state.velocity.Magnitude, rawVel.Magnitude) + 30) * dt * 1.5)
	if deltaPos.Magnitude > maxStep or not isFiniteNumber(rawVel.Magnitude) or rawVel.Magnitude > 260 then
		local safeVel = (isFiniteNumber(rawVel.Magnitude) and rawVel.Magnitude <= 260) and rawVel or Vector3.zero
		resetState(state, rootPart, pos, safeVel, now, lastDamageTime)
		return state
	end

	local samplePos, sampleTime = state.samplePos, state.sampleTime
	local head, count = state.sampleHead, state.sampleCount
	if count == 0 or (pos - samplePos[(head + count - 2) % 8 + 1]).Magnitude > 1e-4 then
		local writeIdx = (head + count - 1) % 8 + 1
		samplePos[writeIdx] = pos
		sampleTime[writeIdx] = now
		count += 1
	end
	while count > 6 or (count > 2 and now - sampleTime[head] > 0.2) do
		head = (head % 8) + 1
		count -= 1
	end
	state.sampleHead = head
	state.sampleCount = count

	local sampledVel = nil
	local tailIdx = (head + count - 2) % 8 + 1
	if count >= 2 and (sampleTime[tailIdx] - sampleTime[head]) > 0.02 then
		local v = (samplePos[tailIdx] - samplePos[head]) / (sampleTime[tailIdx] - sampleTime[head])
		sampledVel = (v.Magnitude > 260) and nil or v
	end

	local dtScale = predConfig.dtScale
	local rawScaled = rawVel * dtScale
	local blendedHoriz = rawScaled
	if sampledVel then
		local sScaled = sampledVel * dtScale
		if (sScaled - rawScaled).Magnitude < math.max(6, rawScaled.Magnitude * 0.35) then
			blendedHoriz = rawScaled:Lerp(sScaled, 0.15)
		elseif rawScaled.Magnitude < 2 and sScaled.Magnitude > 2 and sScaled.Magnitude < 45 then
			blendedHoriz = sScaled
		end
	end

	local candidateVel = Vector3.new(blendedHoriz.X, rawVel.Y, blendedHoriz.Z)
	local prevVel = state.velocity
	local prevScaled = prevVel * dtScale
	local angleMismatch = blendedHoriz.Magnitude > 2 and prevScaled.Magnitude > 2 and blendedHoriz.Unit:Dot(prevScaled.Unit) < 0.65
	local ratio = (candidateVel - prevVel).Magnitude / math.max(prevVel.Magnitude * 0.35, 7)

	local smoothedVel
	if ratio >= 1 or angleMismatch then
		smoothedVel = candidateVel
	else
		local alpha = math.clamp(dt * 20, 0.2, 1)
		smoothedVel = prevVel:Lerp(candidateVel, alpha + (1 - alpha) * ratio * ratio)
	end

	local scaledVel = smoothedVel * dtScale
	local tookDamage = isFiniteNumber(lastDamageTime) and lastDamageTime > 0 and lastDamageTime ~= state.damageTime
	if tookDamage then
		state.hitAt = now
	end

	local deltaV = (smoothedVel - prevVel) * dtScale
	local kbTriggered = tookDamage and (deltaV.Magnitude > 1.5 or math.abs(smoothedVel.Y - prevVel.Y) > 1.5)
	if not kbTriggered and typeof(entity.Humanoid) == "Instance" and entity.Humanoid.PlatformStand then
		kbTriggered = deltaV.Magnitude > 5 or math.abs(smoothedVel.Y - prevVel.Y) > 5
	end
	if kbTriggered then
		state.kbBase = state.stable * dtScale
		state.kbDecay = isAirborne and 1.8 or 3.5
		state.kbStart = now
		state.kbUntil = now + 0.6
		state.kbImpulse = nil
	end

	local inKb = state.kbUntil and now < state.kbUntil
	if inKb then
		local kbDelta, prevImpulse = scaledVel - state.kbBase, state.kbImpulse
		if prevImpulse and prevImpulse.Magnitude > 4 and kbDelta.Magnitude > 4 and prevImpulse.Unit:Dot(kbDelta.Unit) < 0.35 then
			state.kbUntil = nil
			inKb = false
		elseif prevImpulse and prevImpulse.Magnitude > 3 and kbDelta.Magnitude > 3 and prevImpulse.Unit:Dot(kbDelta.Unit) > 0.8 and kbDelta.Magnitude < prevImpulse.Magnitude then
			local decayRate = -math.log(kbDelta.Magnitude / prevImpulse.Magnitude) / dt
			if isFiniteNumber(decayRate) and decayRate > 0 then
				state.kbDecay = state.kbDecay + (math.clamp(decayRate, 0.75, 8) - state.kbDecay) * 0.35
			end
		end
		if inKb then
			if kbDelta.Magnitude < 3 and (now - state.kbStart) > 0.1 then
				state.kbUntil = nil
				inKb = false
			else
				state.kbImpulse = kbDelta
			end
		end
	end
	if not inKb then
		state.kbImpulse = nil
		state.stable = smoothedVel
	end

	local speedMag = scaledVel.Magnitude
	if speedMag > 4 and not inKb then
		state.slowSince = nil
		state.strafeSpeed = state.strafeSpeed and (state.strafeSpeed + (speedMag - state.strafeSpeed) * 0.2) or speedMag
		local dir, prevDir = scaledVel.Unit, state.strafeDirection
		if prevDir and dir:Dot(prevDir) < -0.5 then
			if state.strafeReversal then
				local halfPeriod = now - state.strafeReversal
				if halfPeriod > 0.08 and halfPeriod < 1.2 then
					state.strafeHalf = state.strafeHalf and (state.strafeHalf + (halfPeriod - state.strafeHalf) * 0.35) or halfPeriod
					state.strafeSeen = math.min((state.strafeSeen or 0) + 1, 6)
				end
			end
			state.strafeDirection = dir
			state.strafeReversal = now
		elseif not prevDir or dir:Dot(prevDir) > 0.5 then
			state.strafeDirection = dir
		end
	elseif speedMag < 1 then
		state.slowSince = state.slowSince or now
		if now - state.slowSince > 0.35 then
			state.strafeDirection = nil
		end
	end

	if state.strafeReversal and (now - state.strafeReversal) > 2.5 then
		state.strafeHalf, state.strafeReversal, state.strafeSeen, state.strafeSpeed = nil, nil, nil, nil
	end

	if speedMag > 5 and not inKb then
		local dir, prevTurnUnit = scaledVel.Unit, state.turnUnit
		if prevTurnUnit then
			local crossY = prevTurnUnit.X * dir.Z - prevTurnUnit.Z * dir.X
			local ang = math.atan2(crossY, math.clamp(prevTurnUnit:Dot(dir), -1, 1))
			if math.abs(ang) < 1.4 then
				local rate = ang / dt
				if state.turnRate and state.turnRate * rate > 0 and math.abs(rate) > 0.25 then
					state.turnSeen = math.min((state.turnSeen or 0) + 1, 12)
				elseif math.abs(rate) < 0.25 then
					state.turnSeen = math.max((state.turnSeen or 0) - 1, 0)
				else
					state.turnSeen = 0
				end
				state.turnRate = state.turnRate and (state.turnRate + (rate - state.turnRate) * 0.3) or rate
			else
				state.turnRate, state.turnSeen = nil, 0
			end
		end
		state.turnUnit = dir
	else
		state.turnRate, state.turnSeen, state.turnUnit = nil, 0, nil
	end

	if state.strafeReversal and (now - state.strafeReversal) < dt * 1.5 then
		state.turnRate, state.turnSeen = nil, 0
	end

	if speedMag > 4 then
		if deltaPos.Magnitude > 1e-4 then
			if state.updateTime then
				local interval = now - state.updateTime
				if interval > 1e-4 and interval < 0.5 then
					state.updateInterval = state.updateInterval and (state.updateInterval + (interval - state.updateInterval) * 0.2) or interval
				end
			end
			state.updateTime = now
		end
	else
		state.updateInterval, state.updateTime = nil, nil
	end

	local pending = state.pending
	if pending then
		while pending[1] and pending[1].arrival <= now do
			local item = table.remove(pending, 1)
			local miss = ((pos - item.position) * dtScale).Magnitude / item.horizon
			miss = state.missRate and math.min(miss, state.missRate * 1.5) or miss
			state.missRate = state.missRate and (state.missRate + (miss - state.missRate) * 0.3) or miss
		end
	end

	state.vyInt = (state.vyInt or 0) + (state.assembly.Y + rawVel.Y) * 0.5 * dt
	if (now - (state.vyMarkAt or -math.huge)) >= predConfig.FALL_HOLD then
		predConfig.markVertical(state, pos, rawVel, now, isAirborne)
	end
	if not isAirborne then
		state.groundY = pos.Y
	end

	state.assembly = rawVel
	state.damageTime = lastDamageTime
	state.position = pos
	state.time = now
	state.velocity = smoothedVel
	return state
end

return {
	TrackEntityMotion = TrackEntityMotion12189,
}
