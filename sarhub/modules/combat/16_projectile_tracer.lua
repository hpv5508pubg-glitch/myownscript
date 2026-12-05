-- 1:1 từ dump_14 [4565]: Mô phỏng quỹ đạo, giải Newton 4/3 bước & phát hiện va chạm Tracer.

local Workspace = game:GetService("Workspace")

local function StepTracer4565(tracer, now, params)
	local finishTracer = params.finishTracer
	local updateVisual = params.updateVisual
	local solveGravityAndHint = params.solveGravityAndHint
	local orientPart = params.orientPart
	local devLog = params.devLog

	if (now - tracer.born) > tracer.maxFlight then
		finishTracer(tracer, now, 0, "backstop")
		return
	end

	local shot = tracer.shot
	if shot then
		local flightT = type(shot.t) == "number" and shot.t or 0
		local s0, v0, acc = tracer.s, tracer.v0, tracer.accel
		local impactPos = tracer.impact
		if impactPos then
			local tHit = math.max((impactPos - s0):Dot(v0) / math.max(v0:Dot(v0), 1e-6), 0)
			for _ = 1, 4 do
				local err = s0 + v0 * tHit + acc * (0.5 * tHit * tHit) - impactPos
				local velAtT = v0 + acc * tHit
				local denom = velAtT:Dot(velAtT) + err:Dot(acc)
				if not (denom > 1e-6) then break end
				tHit -= err:Dot(velAtT) / denom
			end
			tHit = math.clamp(tHit, 0, flightT + 0.25)
			local arcOffset = (s0 + v0 * tHit + acc * (0.5 * tHit * tHit) - impactPos).Magnitude
			local resolvedT = arcOffset > 6 and flightT or tHit
			updateVisual(tracer, s0 + v0 * resolvedT + acc * (0.5 * resolvedT * resolvedT), v0 + acc * resolvedT, resolvedT)
			finishTracer(tracer, now, 0, "impact")
			if shared.PistonwareDeveloper == true and devLog then
				devLog(string.format(
					"tracer %s ended at the server's impact, %.2f studs off its arc, %+.3f s from the simulated shot%s",
					tostring(shot.id), arcOffset, resolvedT - flightT, arcOffset > 6 and "; it ends where the shot was" or ""
				))
			end
			return
		end

		if tracer.isLive() then
			if flightT > 0 then
				updateVisual(tracer, s0 + v0 * flightT + acc * (0.5 * flightT * flightT), v0 + acc * flightT, flightT)
				if (tracer.p - s0).Magnitude > 200 then
					finishTracer(tracer, now, 0, "range")
				end
			end
		else
			local reason = ((tonumber(shot.age) or 0) > (tonumber(shot.lifetime) or math.huge)) and "sim-expired" or "sim-over"
			if tracer.T then
				finishTracer(tracer, now, flightT - tracer.T, reason)
			else
				local cursor, hitEnd = 0, false
				for _ = 1, 30 do
					local nextCursor = math.min(cursor + 0.1, flightT)
					updateVisual(tracer, s0 + v0 * cursor + acc * (0.5 * cursor * cursor), v0 + acc * cursor, cursor)
					hitEnd = finishTracer(tracer, now, nextCursor - cursor, reason)
					cursor = nextCursor
					if hitEnd or not (nextCursor < flightT) then break end
				end
				if not hitEnd and flightT > 0 then
					updateVisual(tracer, s0 + v0 * flightT + acc * (0.5 * flightT * flightT), v0 + acc * flightT, flightT)
				end
			end
		end
		return
	end

	local root = tracer.root
	local curPos
	if root then
		if not root.Parent then
			finishTracer(tracer, now, tracer.seen and (now - tracer.seen) or 0, "gone")
			return
		end
		curPos = root.Position
	else
		curPos = tracer.isLive() and tracer.follow() or nil
	end
	if not curPos then
		finishTracer(tracer, now, 0, "lost")
		return
	end

	local mode = tracer.mode
	if not mode then
		if tracer.settling and (now - tracer.born) < 0.1 then
			return
		end
		local vel = (root and not root.Anchored) and root.AssemblyLinearVelocity or nil
		if vel and vel.Magnitude > 1 then
			local grav = tracer.gravity
			if not grav then
				local bf = root:FindFirstChildOfClass("BodyForce")
				grav = Workspace.Gravity - (bf and bf.Force.Y / math.max(root.AssemblyMass, 1e-6) or 0)
			end
			local gravVec, hintPos = Vector3.new(0, -grav, 0), tracer.hint
			local tBack = (hintPos - curPos):Dot(vel) / vel:Dot(vel)
			for _ = 1, 3 do
				local err = curPos + vel * tBack + gravVec * (0.5 * tBack * tBack) - hintPos
				local dErr = vel + gravVec * tBack
				local denom = dErr:Dot(dErr) + err:Dot(gravVec)
				if not (denom > 1e-6) then break end
				tBack -= err:Dot(dErr) / denom
			end
			tBack = math.clamp(tBack, -2, 0)
			tracer.mode = "physics"
			tracer.accel = gravVec
			tracer.s = curPos + vel * tBack + gravVec * (0.5 * tBack * tBack)
			tracer.v0 = vel + gravVec * tBack
			tracer.startPart.CFrame = orientPart(tracer.s, tracer.v0)
			updateVisual(tracer, curPos, vel, -tBack)
			tracer.seen = now
			return
		elseif root and not root.Anchored and (now - tracer.born) < 0.1 then
			return
		end
		mode = "positions"
		tracer.mode, tracer.s = mode, tracer.hint
		tracer.accel = Vector3.new(0, -(tracer.gravity or 0), 0)
	end

	if tracer.impact and tracer.v0 then
		local tBase = tracer.T or 0
		local tSolved, errDist = solveGravityAndHint(tracer, tracer.impact, tBase)
		local tFinal = errDist > 6 and tBase or tSolved
		local acc = tracer.accel
		updateVisual(tracer, tracer.s + tracer.v0 * tFinal + acc * (0.5 * tFinal * tFinal), tracer.v0 + acc * tFinal, tFinal)
		finishTracer(tracer, now, 0, "impact")
		return
	end

	if (curPos - tracer.s).Magnitude > 200 then
		finishTracer(tracer, now, 0, "range")
		return
	end

	if mode == "physics" then
		if root.Anchored then
			finishTracer(tracer, now, 0, "anchored")
			return
		end
		local curVel = root.AssemblyLinearVelocity
		if (curVel - tracer.v - tracer.accel * (now - tracer.seen)).Magnitude > (10 + 0.2 * tracer.v.Magnitude) then
			finishTracer(tracer, now, 0, "bounce")
			return
		end
		local sumV = tracer.v0 + curVel
		local lenSq = sumV:Dot(sumV)
		local tNow = lenSq > 1e-4 and (2 * (curPos - tracer.s):Dot(sumV) / lenSq) or ((tracer.T or 0) + (now - tracer.seen))
		if tNow > 0 then
			updateVisual(tracer, curPos, curVel, tNow)
			tracer.seen = now
		end
		return
	end

	if tracer.p and (curPos - tracer.p).Magnitude < 0.01 then
		tracer.still = tracer.still or now
		if (now - tracer.still) > 0.25 then
			finishTracer(tracer, now, 0, "still")
		end
		return
	end
	tracer.still = nil

	local age = now - tracer.born
	if age > 0.001 then
		local initV = (curPos - tracer.s - tracer.accel * (0.5 * age * age)) / age
		tracer.v0 = initV
		tracer.startPart.CFrame = orientPart(tracer.s, initV)
		updateVisual(tracer, curPos, initV + tracer.accel * age, age)
		tracer.seen = now
	end
end

return {
	StepTracer = StepTracer4565,
}
