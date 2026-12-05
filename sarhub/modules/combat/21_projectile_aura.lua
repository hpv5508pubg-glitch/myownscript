-- 1:1 từ dump_14 [5927] + [8067]: Quét kho đạn/kit projectiles & Aim camera theo ProjectilePreviewBeam.

local Workspace = game:GetService("Workspace")

local function CollectProjectileItems5927(opts, ctx)
	local activeList = (opts and opts.list) or (ctx.listSetting and ctx.listSetting.active)
	local out = {}
	if not activeList then return out end

	local useWhim, useNazar, useUmeko, useSophia, useLasso
	if opts then
		useWhim, useNazar, useUmeko, useSophia, useLasso = opts.useWhim, opts.useNazar, opts.useUmeko, opts.useSophia, opts.useLasso
	else
		local parentOn = ctx.subKitToggle and ctx.subKitToggle.enabled
		useWhim = parentOn and ctx.whimToggle and ctx.whimToggle.enabled
		useNazar = parentOn and ctx.nazarToggle and ctx.nazarToggle.enabled
		useUmeko = parentOn and ctx.umekoToggle and ctx.umekoToggle.enabled
		useSophia = parentOn and ctx.sophiaToggle and ctx.sophiaToggle.enabled
		useLasso = parentOn and ctx.lassoToggle and ctx.lassoToggle.enabled
	end

	local resolvedList = ctx.expandKitProjectiles(activeList, useWhim, useNazar, useUmeko, useSophia, useLasso)
	local invRoot = ctx.store and ctx.store.inventory and ctx.store.inventory.inventory
	local items = invRoot and invRoot.items
	if type(items) ~= "table" then return out end
	for _, item in pairs(items) do
		if item then
			local meta = ctx.bedwars.ItemMeta[item.itemType]
			local src = meta and (meta.projectileSource or (meta.block and meta.block.projectileSource))
			if src and ctx.isSourceEnabled(src) then
				local pType = src.projectileType and src.projectileType(nil) or item.itemType
				if table.find(resolvedList, pType) or table.find(resolvedList, item.itemType) then
					table.insert(out, { item, nil, pType, src })
				end
			elseif src then
				local combo = ctx.resolveCombo(src)
				if combo and (table.find(resolvedList, combo) or table.find(resolvedList, item.itemType)) then
					table.insert(out, { item, combo, src.projectileType(combo), src })
				end
			elseif meta and meta.multiProjectileSource then
				local mSrc, pType = ctx.resolveMulti(item.itemType, meta, resolvedList)
				if mSrc and (table.find(resolvedList, pType) or table.find(resolvedList, item.itemType)) then
					table.insert(out, { item, nil, pType, mSrc })
				end
			elseif meta and meta.projectile and table.find(resolvedList, item.itemType) then
				local amt = item.count or item.quantity or item.amount
				if amt == nil or amt > 0 then
					table.insert(out, { item, item.itemType, item.itemType, meta })
				end
			end
		end
	end
	return out
end

local function StepProjectileAim8067(dt, ctx)
	local folder = Workspace:FindFirstChild("ProjectileTargeting")
	local preview = folder and folder:FindFirstChild("ProjectilePreviewBeam")
	local beam = preview and preview:FindFirstChildOfClass("Beam")
	local attachParent = beam and beam.Attachment0 and beam.Attachment0.Parent
	local cam = Workspace.CurrentCamera or ctx.fallbackCamera

	if not attachParent or not attachParent:IsA("BasePart") or not ctx.entityLib.isAlive or not cam or cam.CameraType == Enum.CameraType.Scriptable then
		ctx.aimState.reset()
		return
	end

	local tool = ctx.handState.hand and ctx.handState.hand.tool
	local meta = tool and ctx.bedwars.ItemMeta[tool.Name]
	local src = meta and not meta.sword and meta.projectileSource
	if type(src) ~= "table" then return end

	local projName = ctx.aimState.projectile(src)
	local projMeta = projName and ctx.bedwars.ProjectileMeta[projName]
	if not projMeta or ctx.isBlockedProjectile(projName) then return end
	if not ctx.allowNonArrow.enabled and not projName:find("arrow") then return end

	local launchSpeed = 3 * beam.CurveSize0 / (projMeta.predictionLifetimeSec or 3)
	if launchSpeed < 1 or (attachParent.Position - ctx.entityLib.character.RootPart.Position).Magnitude > 10 then
		return
	end

	local gravity = projMeta.gravitationalAcceleration or 196.2
	local now = os.clock()
	if now >= ctx.aimState.expires then
		ctx.aimState.expires = now + ctx.aimState.interval
		ctx.aimState.unit = nil
		local target = ctx.findTarget(attachParent.Position)
		if target and target.RootPart and not ctx.isExemptTarget(target) then
			local aimPart = ctx.getAimPoint(target, ctx.partSetting.value, projName, tool)
			local targetVel = (projName == "telepearl") and Vector3.zero or target.RootPart.Velocity
			local solved = ctx.solveBallistics(attachParent.Position, launchSpeed, gravity, target, aimPart.Position - target.RootPart.Position, targetVel, ctx.targetGravity(target), 0)
			local delta = solved and (solved - attachParent.Position)
			if delta and delta.Magnitude > 0.001 then
				ctx.aimState.unit = delta.Unit
				ctx.aimState.Targets[target] = tick() + 1
			end
		end
	end

	local unitDir = ctx.aimState.unit
	if not unitDir then return end

	local rightVec = attachParent.CFrame.RightVector
	local yaw = (math.atan2(-unitDir.X, -unitDir.Z) - math.atan2(-rightVec.X, -rightVec.Z) + math.pi) % (2 * math.pi) - math.pi
	local pitch = math.asin(math.clamp(unitDir.Y, -1, 1)) - math.asin(math.clamp(rightVec.Y, -1, 1))
	if math.abs(yaw) < 1e-4 and math.abs(pitch) < 1e-4 then return end

	local alpha = 1 - math.exp(-ctx.aimState.rate * dt)
	local curCf = cam.CFrame
	local curPitch = math.asin(math.clamp(curCf.LookVector.Y, -1, 1))
	local pitchStep = math.clamp(curPitch + pitch * alpha, -1.39, 1.39) - curPitch
	cam.CFrame = CFrame.new(curCf.Position) * CFrame.Angles(0, yaw * alpha, 0) * curCf.Rotation * CFrame.Angles(pitchStep, 0, 0)
end

return {
	CollectProjectileItems = CollectProjectileItems5927,
	StepProjectileAim = StepProjectileAim8067,
}
