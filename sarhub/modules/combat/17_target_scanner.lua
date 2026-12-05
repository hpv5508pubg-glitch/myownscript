-- 1:1 từ dump_14 [5237]: Quét người chơi, Monster (Duck UserId 2020831224), DiamondGuardian, GolemBoss, Drone & Pot.

local function ScanTargets5237(range, maxCount, sortFn, useLocalPosFallback, customOrigin, skipNonPlayers, ctx)
	local results = {}
	local limitCount = 0
	if not ctx.entityLib.isAlive then
		return results
	end

	local myRootPos = ctx.entityLib.character.HumanoidRootPart.Position
	local myPlayer = ctx.localPlayer
	local myTeam = myPlayer:GetAttribute("Team")
	local candidates = {}

	for _, ent in pairs(ctx.entityLib.List) do
		if ent.Targetable and ctx.isValidEntity(ent) then
			local pos = ent.RootPart.Position
			local dist = (myRootPos - pos).Magnitude
			if useLocalPosFallback and dist > range then
				dist = (ctx.entityLib.LocalPosition - pos).Magnitude
			end
			local checkDist = customOrigin and (customOrigin - pos).Magnitude or dist
			if checkDist <= range then
				table.insert(candidates, ent)
			end
		end
	end

	if not skipNonPlayers then
		for _, model in ipairs(ctx.getTagged("Monster")) do
			if model.PrimaryPart then
				local dist = (myRootPos - model.PrimaryPart.Position).Magnitude
				if useLocalPosFallback and dist > range then
					dist = (ctx.entityLib.LocalPosition - model.PrimaryPart.Position).Magnitude
				end
				if dist <= range and model:GetAttribute("Team") ~= myTeam then
					table.insert(candidates, {
						Player = {
							Name = model.Name,
							UserId = model.Name == "Duck" and 2020831224 or 1443379645,
							GetAttribute = function() return "none" end,
						},
						Character = model,
						RootPart = model.PrimaryPart,
						Humanoid = model.Humanoid,
					})
				end
			end
		end

		for _, model in ipairs(ctx.getTagged("DiamondGuardian")) do
			if model.PrimaryPart then
				local dist = (myRootPos - model.PrimaryPart.Position).Magnitude
				if useLocalPosFallback and dist > range then
					dist = (ctx.entityLib.LocalPosition - model.PrimaryPart.Position).Magnitude
				end
				if dist <= range then
					table.insert(candidates, {
						Player = {
							Name = "DiamondGuardian",
							UserId = 1443379645,
							GetAttribute = function() return "none" end,
						},
						Character = model,
						RootPart = model.PrimaryPart,
						Humanoid = model.Humanoid,
					})
				end
			end
		end

		for _, model in ipairs(ctx.getTagged("GolemBoss")) do
			if model.PrimaryPart then
				local dist = (myRootPos - model.PrimaryPart.Position).Magnitude
				if useLocalPosFallback and dist > range then
					dist = (ctx.entityLib.LocalPosition - model.PrimaryPart.Position).Magnitude
				end
				if dist <= range then
					table.insert(candidates, {
						Player = {
							Name = "GolemBoss",
							UserId = 1443379645,
							GetAttribute = function() return "none" end,
						},
						Character = model,
						RootPart = model.PrimaryPart,
						Humanoid = model.Humanoid,
					})
				end
			end
		end

		for _, model in ipairs(ctx.getTagged("Drone")) do
			if model.PrimaryPart then
				local dist = (myRootPos - model.PrimaryPart.Position).Magnitude
				if useLocalPosFallback and dist > range then
					dist = (ctx.entityLib.LocalPosition - model.PrimaryPart.Position).Magnitude
				end
				if dist <= range then
					local rawOwnerId = model:GetAttribute("PlayerUserId")
					if tonumber(rawOwnerId) == myPlayer.UserId then continue end
					local ownerPlr = rawOwnerId and ctx.playersService:GetPlayerByUserId(rawOwnerId)
					if ownerPlr and ownerPlr.Team == myPlayer.Team then continue end
					table.insert(candidates, {
						Player = { Name = "Drone", UserId = 1443379645 },
						GetAttribute = function() return "none" end,
						Character = model,
						RootPart = model.PrimaryPart,
						Humanoid = model.Humanoid,
					})
				end
			end
		end

		for _, pot in ipairs(ctx.pots or {}) do
			if pot.PrimaryPart then
				local dist = (myRootPos - pot.PrimaryPart.Position).Magnitude
				if useLocalPosFallback and dist > range then
					dist = (ctx.entityLib.LocalPosition - pot.PrimaryPart.Position).Magnitude
				end
				if dist <= range then
					table.insert(candidates, {
						Player = {
							Name = "Pot",
							UserId = 1443379645,
							GetAttribute = function() return "none" end,
						},
						Character = pot,
						RootPart = pot.PrimaryPart,
						Humanoid = { Health = 100, MaxHealth = 100 },
					})
				end
			end
		end
	end

	if sortFn then
		table.sort(candidates, sortFn)
	end

	for _, item in ipairs(candidates) do
		table.insert(results, item)
		limitCount += 1
		if limitCount >= maxCount then break end
	end

	return results
end

return {
	ScanTargets = ScanTargets5237,
}
