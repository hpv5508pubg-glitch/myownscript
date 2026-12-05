-- 1:1 từ dump_14 [11035]+[8620], [8257]+[9426]+[13183]+[13996]+[10232]+[14164], [334]+[4693], [1330], [12481]+[9942]+[2666], [4516]+[5950]+[1850]+[10065]+[11655], [13062], [884], [5600]+[10750]+[16232]+[10595], [12078]+[7744]+[13605], [1646]+[1840].

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

-- ============================================================================
-- 1. AutoVesta ([11035] + [8620])
-- ============================================================================

local function OnVestaAttackDamage8620(damageEvent, ctx)
	if ctx.modeSetting.value ~= "On attack" or type(damageEvent) ~= "table" then
		return
	end
	if damageEvent.damageType ~= 0 then
		return
	end
	local localChar = ctx.localPlayer.Character
	if not localChar then
		return
	end
	local otherChar = if damageEvent.fromEntity == localChar
		then damageEvent.entityInstance
		elseif damageEvent.entityInstance == localChar then damageEvent.fromEntity
		else nil
	if otherChar and ctx.hasKit("vesta") and ctx.isValidTargetCharacter(otherChar) then
		task.spawn(ctx.triggerVestaAbility)
	end
end

local function RunAutoVesta11035(enabled, ctx)
	if not enabled then
		return
	end
	ctx.state.lastTriggerAt = 0
	ctx.vestaMod:clean(ctx.bedwars.EntityDamageEvent.Event:Connect(ctx.onAttackDamage))

	while true do
		if ctx.modeSetting.value == "On near" and ctx.entityLib.isAlive and ctx.hasKit("vesta") then
			local targetFilter = ctx.targetFilter
			local nearby = ctx.entityLib.EntityPosition({
				Range = ctx.rangeSlider.value,
				Part = "RootPart",
				Players = targetFilter.players.enabled,
				NPCs = targetFilter.npcs.enabled,
				Wallcheck = targetFilter.walls.enabled or nil,
				Milo = ctx.getMiloOption(targetFilter),
			})
			if nearby then
				ctx.triggerVestaAbility()
			end
		end
		task.wait(0.1)
		if not ctx.vestaMod.enabled then
			break
		end
	end
end

-- ============================================================================
-- 2. AutoBountyHunter ([8257] + [9426] + [13183] + [13996] + [10232] + [14164])
-- ============================================================================

local function OnBountyStatsChanged8257(player, ctx)
	local level = tonumber(player:GetAttribute("BountyHunterLevel")) or 0
	local exp = tonumber(player:GetAttribute("BountyHunterExp")) or 0
	local prev = ctx.statsByPlayer[player]
	ctx.statsByPlayer[player] = { level = level, exp = exp }
	if not prev then
		return
	end
	local leveledUp = level > prev.level
	if not leveledUp then
		if level ~= prev.level or not (exp > prev.exp) then
			return
		end
	end
	if not ctx.isTrackablePlayer(player) or not ctx.hasPlayerKit(player, "bounty_hunter") then
		return
	end
	local record = ctx.getHunterRecord(player)
	if leveledUp then
		record.levelUp = level
	end
end

local function OnBountyDamageEvent9426(damageEvent, ctx)
	local playersSvc = ctx.playersService or Players
	local hunter = damageEvent.fromEntity and playersSvc:GetPlayerFromCharacter(damageEvent.fromEntity)
	if not hunter or not ctx.isTrackablePlayer(hunter) or not ctx.hasPlayerKit(hunter, "bounty_hunter") then
		return
	end
	local victim = playersSvc:GetPlayerFromCharacter(damageEvent.entityInstance)
	if not victim then
		return
	end
	local match = ctx.resolveBountyKill(hunter, victim, damageEvent.entityInstance)
	local history = ctx.recentHits[hunter]
	if not history then
		history = {}
		ctx.recentHits[hunter] = history
	end
	table.insert(history, { victim = victim, at = os.clock() })
	if #history > 4 then
		table.remove(history, 1)
	end
	if match then
		ctx.awardBountyReward(hunter, victim, match.reward)
	end
end

local function OnBountyTargetChanged13183(data, ctx)
	local hunter = type(data) == "table" and data.hunter
	if typeof(hunter) ~= "Instance" or not hunter:IsA("Player") then
		return
	end
	local prev = ctx.targetsByHunter[hunter]
	if prev then
		prev.previous = nil
	end
	ctx.targetsByHunter[hunter] = {
		target = data.target,
		reward = data.reward,
		previous = prev,
		changed = os.clock(),
	}
end

local function WatchBountyHunterPlayer13996(player, ctx)
	if player == ctx.localPlayer or ctx.watchedPlayers[player] then
		return
	end
	ctx.statsByPlayer[player] = {
		level = tonumber(player:GetAttribute("BountyHunterLevel")) or 0,
		exp = tonumber(player:GetAttribute("BountyHunterExp")) or 0,
	}
	local conns = {}
	local function onChanged()
		ctx.onStatsChanged(player)
	end
	ctx.registerConnections(conns, player:GetAttributeChangedSignal("BountyHunterLevel"):Connect(onChanged), player:GetAttributeChangedSignal("BountyHunterExp"):Connect(onChanged))
	ctx.watchedPlayers[player] = conns
end

local function ResolveBountyUpgradeReward10232(rewardTier, ctx)
	local state = ctx.state
	local storage = ctx.replicatedStorage or ReplicatedStorage
	if state.upgradeRewards == nil then
		local ok, util = pcall(function()
			return ctx.resolveModule(storage.TS.games.bedwars.kit.kits.bountyhunter["bounty-hunter-util"]).BountyHunterUtil
		end)
		local rewards = ok and type(util) == "table" and util.UPGRADE_REWARD
		state.upgradeRewards = type(rewards) == "table" and rewards or ctx.fallbackRewards
	end
	local entry = state.upgradeRewards[rewardTier]
	local amount = type(entry) == "table" and tonumber(entry.amount)
	if not amount or type(entry.itemType) ~= "string" then
		return nil
	end
	return ctx.buildRewardItem(entry.itemType, amount)
end

local function GetLocalBountyTarget14164(bedwars)
	local ok, target = pcall(function()
		local st = bedwars.Store:getState()
		return st and st.Kit and st.Kit.bountyHunterTarget
	end)
	if not ok then
		return nil
	end
	return target
end

-- ============================================================================
-- 3. AutoTinker ([334] + [4693])
-- ============================================================================

local function GetTinkerMaxShield334(ctx)
	local state = ctx.state
	local storage = ctx.replicatedStorage or ReplicatedStorage
	if not state.tinkerBalanceChecked then
		state.tinkerBalanceChecked = true
		pcall(function()
			state.tinkerBalance = ctx.resolveModule(storage.TS.games.bedwars.kit.kits.tinker["tinker-util"]).TinkerBalance
		end)
	end
	if state.tinkerBalance then
		local ok, maxShield = pcall(function()
			return state.tinkerBalance:getMaxShield(ctx.localPlayer)
		end)
		if ok and maxShield then
			return maxShield
		end
	end
	local level = math.clamp(ctx.localPlayer:GetAttribute("TinkerMachineLevel") or 1, 1, 5)
	return 100 + ({ 10, 80, 170, 310, 500 })[level]
end

local function StepAutoTinker4693(ctx)
	if not ctx.hasKit("tinker") then
		return
	end
	local bedwars = ctx.bedwars
	local state = ctx.state
	local tinkerCtrl = bedwars.TinkerKitController
	local mounted = tinkerCtrl and tinkerCtrl.mounted or false

	if mounted then
		state.summonDispatched = false
	elseif bedwars.AbilityController:canUseAbility("tinker_summon", { disableBlockedAbilityAlert = true }) then
		if ctx.autoSummonToggle.enabled and not state.summonDispatched then
			state.summonDispatched = true
			ctx.remotes["events-@easy-games/game-core:shared/game-core-networking@getEvents.Events"].useAbility:FireServer("tinker_summon")
		end
	else
		state.summonDispatched = false
	end

	if not mounted or os.clock() < (state.nextRepairAt or 0) then
		return
	end
	local repairing = ctx.localPlayer:GetAttribute("SelfRepairing")
	if repairing and repairing ~= 0 then
		return
	end
	local char = ctx.localPlayer.Character
	local currentShield = char and char:GetAttribute("Shield_TINKER_MACHINE") or 0
	if currentShield >= ctx.getMaxShield() then
		return
	end
	if not bedwars.AbilityController:canUseAbility("tinker_self_repair", { disableBlockedAbilityAlert = true }) then
		return
	end
	if (Workspace:GetServerTimeNow() - bedwars.SwordController.lastAttack) <= 1 then
		return
	end
	state.nextRepairAt = os.clock() + 0.5
	bedwars.AbilityController:useAbility("tinker_self_repair")
end

-- ============================================================================
-- 4. AutoEvelynn ([1330])
-- ============================================================================

local function RunAutoEvelynn1330(enabled, ctx)
	if not enabled then
		return
	end
	local souls = ctx.watchTagged("EvelynnSoul", ctx.evelynnMod)
	while true do
		if ctx.entityLib.isAlive then
			local rootPos = ctx.entityLib.character.RootPart.Position
			for _, soul in souls do
				if not ctx.evelynnMod.enabled then
					break
				end
				local soulPart = soul:IsA("Model") and soul.PrimaryPart or soul
				if soulPart and soulPart:IsA("BasePart") then
					local range = ctx.rangeMinMax:Get(ctx.rangeSetting)
					if (soulPart.Position - rootPos).Magnitude <= range then
						local delayVal = ctx.delayMinMax:Get(ctx.delaySetting)
						if delayVal > 0 then
							task.wait(delayVal)
						end
						if soulPart and soulPart.Parent and (soulPart.Position - rootPos).Magnitude <= ctx.rangeMinMax:Get(ctx.rangeSetting) then
							ctx.bedwars.SpiritAssassinController:useSpirit(ctx.localPlayer, soul)
						end
					end
				end
			end
		end
		task.wait(0.1)
		if not ctx.evelynnMod.enabled then
			break
		end
	end
end

-- ============================================================================
-- 5. AutoCat ([12481] + [9942] + [2666])
-- ============================================================================

local function CanUseCatPounce12481(bedwars)
	return bedwars.AbilityController:canUseAbility("CAT_POUNCE", { disableBlockedAbilityAlert = true })
end

local function StepCatStamina9942(dt, ctx)
	local state = ctx.state
	local rawAttr = ctx.localPlayer:GetAttribute("CatStamina")
	local rawStamina = type(rawAttr) == "number" and tonumber(rawAttr) or nil
	if not rawStamina or not ctx.hasKit("cat") then
		state.baseAttr = nil
		state.prevRaw = nil
		state.simStamina = nil
		state.accumDt = nil
		ctx.publishDisplay(0)
		return
	end

	if rawStamina ~= state.prevRaw then
		local simNum = tonumber(state.simStamina)
		local baseNum = tonumber(state.baseAttr)
		if simNum and baseNum and (rawStamina - baseNum) > ctx.regenStep then
			state.simStamina = math.max(simNum, rawStamina)
		end
		state.baseAttr = rawStamina
		state.prevRaw = nil
	end

	local baseAttr = tonumber(state.baseAttr) or 0
	local maxCap = math.max(ctx.maxStamina, baseAttr)
	local displayVal
	if ctx.isFlightActive() then
		local charData = ctx.entityLib.isAlive and ctx.entityLib.character
		local freefallBlocked = (charData and charData.Humanoid) and (not charData.Humanoid:GetStateEnabled(Enum.HumanoidStateType.Freefall)) or false
		local current = math.clamp(tonumber(state.simStamina) or baseAttr, 0, maxCap)
		state.accumDt = (state.accumDt or 0) + dt
		while state.accumDt >= ctx.stepInterval do
			state.accumDt -= ctx.stepInterval
			local delta = freefallBlocked and (-ctx.drainRate / ctx.getDrainScale()) or ctx.regenStep
			current = math.clamp(current + delta, 0, maxCap)
		end
		state.simStamina = current
		local rounded = math.ceil(current)
		displayVal = rounded > 0 and (rounded - 0.001) or 0
	else
		state.simStamina = state.baseAttr
		state.accumDt = nil
		displayVal = maxCap - 0.001
	end

	ctx.publishDisplay(displayVal)
	if displayVal ~= rawStamina then
		ctx.applyAttribute(displayVal)
	end
end

local function OnCatAbilityUsed2666(character, abilityId, ctx)
	if character == ctx.localPlayer.Character and abilityId == "CAT_POUNCE" then
		ctx.onPounceUsed()
	end
end

-- ============================================================================
-- 6. AutoJade ([4516] + [5950] + [1850] + [10065] + [11655])
-- ============================================================================

local function GetJadeBalance11655(ctx)
	local state = ctx.state
	local storage = ctx.replicatedStorage or ReplicatedStorage
	if not state.jadeBalanceChecked then
		state.jadeBalanceChecked = true
		pcall(function()
			state.jadeBalance = ctx.resolveModule(storage.TS.balance["jade-balance"]).JadeBalance
		end)
	end
	return state.jadeBalance
end

local function IsJadeHammer1850(itemType, getControllerFn)
	if type(itemType) ~= "string" then
		return false
	end
	local ctrl = getControllerFn()
	if ctrl and ctrl.isJadeHammer then
		local ok, isHammer = pcall(ctrl.isJadeHammer, itemType)
		if ok then
			return isHammer and true or false
		end
	end
	return itemType:find("jade_hammer") ~= nil
end

local function GetJadeJumpAnimation10065(itemType, isJadeHammerFn)
	if type(itemType) ~= "string" then
		return nil
	end
	return isJadeHammerFn(itemType) and "jade_hammer_jump" or (itemType .. "_jump")
end

local function SetJadeSlamLock4516(locked, tool, ctx)
	local state = ctx.state
	state.locked = locked
	state.tool = locked and tool or nil
	ctx.sharedState.JadeSlamLock = locked or nil
	if ctx.envInfo and ctx.envInfo.Knitless then
		ctx.sharedState.JadeSlamHold = locked and { tool = tool, expires = os.clock() + 10 } or nil
	end
end

local function ExecuteAutoJade5950(itemEntry, targetArg, ctx)
	if not itemEntry or not itemEntry.tool then
		return
	end
	ctx.equipTool(itemEntry.tool, 0.1)
	local deadline = os.clock() + 6
	while not ctx.isHoldingItem(itemEntry.itemType) and ctx.jadeMod.enabled and os.clock() < deadline do
		task.wait()
	end
	if ctx.jadeMod.enabled and ctx.isHoldingItem(itemEntry.itemType) then
		if ctx.useJadeSlam(itemEntry, true) then
			ctx.state.cooldownAt = ctx.getKitCooldown("jade")
			ctx.state.activeUntil = os.clock() + 2.5
			ctx.state.lockTarget = ctx.resolveTarget(targetArg)
		end
	end
end

-- ============================================================================
-- 7. AutoDrill ([13062])
-- ============================================================================

local function CollectDrills13062(extraDrills, ctx)
	local collected, seen = {}, {}
	for _, drill in extraDrills do
		ctx.collectDrill(collected, seen, drill)
	end
	local tabletDrills = (ctx.bedwars.DrillTabletController and ctx.bedwars.DrillTabletController.drillList) or {}
	for _, drill in tabletDrills do
		ctx.collectDrill(collected, seen, drill)
	end
	return collected
end

-- ============================================================================
-- 8. Fisherman ([884])
-- ============================================================================

local function CanCastBobberIntoWater884(headPart, ctx)
	local exclude = { headPart }
	local localPlayer = ctx.localPlayer or Players.LocalPlayer
	if localPlayer.Character then
		table.insert(exclude, localPlayer.Character)
	end
	for _, child in Workspace:GetChildren() do
		if child.Name == "fisherman_bobber" then
			table.insert(exclude, child)
		end
	end
	ctx.rayParams.FilterDescendantsInstances = exclude
	local hit = Workspace:Raycast(headPart.Position + headPart.CFrame.LookVector * 6, Vector3.new(0, -20, 0), ctx.rayParams)
	return hit == nil or hit.Material == Enum.Material.Water
end

-- ============================================================================
-- 9. SummonerClaw ([5600] + [10750] + [16232] + [10595])
-- ============================================================================

local function IsSummonerKit10595(bedwars, localPlayer)
	if bedwars.hasKit("summoner") then
		return true
	end
	local kitsAttr = localPlayer:GetAttribute("PlayingAsKits")
	if type(kitsAttr) == "string" then
		for _, kitId in string.split(tostring(kitsAttr), ",") do
			if kitId == "summoner" then
				return true
			end
		end
	end
	return false
end

local function FindClawInInventory10750(handState)
	local inv = handState.inventory and handState.inventory.inventory
	for _, entry in (inv and inv.items or {}) do
		if entry and type(entry.itemType) == "string" and entry.itemType:find("^summoner_claw") and entry.tool then
			return entry
		end
	end
	return nil
end

local function GetEquippedClawTool16232(getHandFn)
	local hand = getHandFn()
	local tool = hand and hand.tool
	return (tool and tool.Name:find("^summoner_claw")) and tool or nil
end

local function GetActiveSummonerClaw5600(ctx)
	local localPlayer = ctx.localPlayer or Players.LocalPlayer
	local userInput = ctx.userInputService or UserInputService
	local resolved

	if ctx.selectedOnlyToggle.enabled then
		local hand = ctx.handState.hand
		if hand and hand.tool and hand.tool.Name:find("summoner_claw") then
			resolved = hand
		else
			local handInv = localPlayer.Character and localPlayer.Character:FindFirstChild("HandInvItem")
			local equipped = handInv and handInv.Value
			if equipped and equipped.Name:find("summoner_claw") then
				resolved = { tool = equipped }
			end
		end
	else
		resolved = ctx.findClawInInventory()
	end

	if resolved and resolved.tool and resolved.tool.Name:find("summoner_claw") then
		if ctx.mouseOnlyToggle.enabled and not userInput:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
			return false
		end
		if ctx.isBlocked() then
			return false
		end
		return resolved
	end

	return false
end

-- ============================================================================
-- 10. SpiritBridge ([12078] + [7744] + [13605])
-- ============================================================================

local function UseSpiritBridge12078(itemEntry, targetArg, aimFallback, ctx)
	local bridgeHelper = ctx.bridgeHelper
	local isHolding = bridgeHelper.holding("spirit_bridge", itemEntry)
	local isHotbarMode = ctx.equipModeSetting.value == "Hotbar"
	local hotbarSlot = (isHotbarMode and not isHolding) and ctx.findHotbarSlot(itemEntry.tool) or nil
	if isHotbarMode and not isHolding and hotbarSlot == nil then
		return false
	end

	local itemClaim = ctx.itemClaim
	local claimOk, claimed, claimToken = pcall(itemClaim.claimItem, "standalone")
	if not claimOk or not claimed then
		return false
	end

	local prevTool = ctx.handState.hand and ctx.handState.hand.tool
	local prevHotbarSlot = ctx.handState.inventory and ctx.handState.inventory.hotbarSlot
	local switchDelay = ctx.switchDelaySlider.value
	local localPlayer = ctx.localPlayer or Players.LocalPlayer

	local fireOk, fireResult = pcall(function()
		if not isHolding then
			if isHotbarMode then
				ctx.selectHotbarSlot(hotbarSlot)
				ctx.equipTool(itemEntry.tool, 0)
				if switchDelay > 0 then
					task.wait(switchDelay)
				end
			else
				ctx.equipTool(itemEntry.tool, switchDelay)
			end
		end

		local handInv = localPlayer.Character and localPlayer.Character:FindFirstChild("HandInvItem")
		if not handInv or handInv.Value ~= itemEntry.tool then
			return false
		end

		local aimPos = targetArg and ctx.resolveAim(targetArg) or aimFallback
		local itemMeta = ctx.bedwars.ItemMeta.spirit_bridge
		return bridgeHelper.fire(itemEntry, "spirit_bridge", "spirit_bridge", aimPos, itemMeta and itemMeta.projectileSource)
	end)

	if not isHolding and prevTool and prevTool.Parent and prevTool ~= itemEntry.tool then
		task.delay(switchDelay, function()
			if itemClaim.ItemOwner == "standalone" and (claimToken == nil or itemClaim.ItemOwnerToken == claimToken) then
				if isHotbarMode then
					pcall(ctx.selectHotbarSlot, prevHotbarSlot)
				end
				pcall(function()
					ctx.equipTool(prevTool, 0)
				end)
			end
			pcall(itemClaim.releaseItem, "standalone", claimToken)
		end)
	else
		pcall(itemClaim.releaseItem, "standalone", claimToken)
	end

	return fireOk and fireResult == true
end

local function OnSpiritBridgeCreated7744(data, ctx)
	local bridges = type(data) == "table" and data.newBridgeInfo
	if type(bridges) ~= "table" then
		return
	end
	local localPlayer = ctx.localPlayer or Players.LocalPlayer
	for _, info in bridges do
		local char = localPlayer.Character
		if type(info) == "table" and info.creator == localPlayer and type(info.bridge) == "table" and char and char.PrimaryPart then
			local balance = ctx.bedwars.BalanceFile
			local duration = (type(balance) == "table" and tonumber(balance.SPIRIT_BRIDGE_DURATION)) or 30
			ctx.state.activeBridge = {
				bridge = info.bridge,
				expires = os.clock() + duration,
			}
		end
	end
end

local function GetActiveBridgeWalker13605(bedwars, bridgeId)
	local ctrl = bedwars.SpiritBridgeController
	local walkerMap = ctrl and ctrl.activeBridgeWalkerMap
	if not walkerMap then
		return nil
	end
	local ok, walker = pcall(walkerMap.get, walkerMap, bridgeId)
	return ok and walker or nil
end

-- ============================================================================
-- 11. HarvestableCrop / Nugget Tracker ([1646] + [1840])
-- ============================================================================

local function TryCreateCropTag1840(cropKey, cropInst, ctx)
	if ctx.tagsByInst[cropKey] then
		return ctx.tagsByInst[cropKey]
	end
	local minStage = ctx.getMinCropStage(cropKey)
	if minStage and not ctx.collectionService:HasTag(cropInst, "HarvestableCrop") then
		if (cropInst:GetAttribute("CropStage") or 0) < minStage then
			return nil
		end
	end
	local tagGui = ctx.createTag(cropInst)
	if not tagGui then
		return nil
	end
	if not ctx.attachTag(tagGui) then
		tagGui:Destroy()
		return nil
	end
	ctx.tagsByInst[cropKey] = tagGui
	return tagGui
end

local function ProcessTrackedCropOrNugget1646(targetInst, ctx)
	if ctx.nuggetToggle.enabled and targetInst.Name == "Nugget" and targetInst:IsA("BasePart") then
		return ctx.onNugget(targetInst)
	end

	local toggle = ctx.blockToggles[targetInst.Name]
	if not toggle or not toggle.enabled then
		return
	end
	if not targetInst:IsA("BasePart") and not targetInst:IsA("Model") then
		return
	end
	if ctx.tagsByInst[targetInst] then
		return
	end

	local ancestor = targetInst.Parent
	while ancestor and ancestor ~= Workspace do
		if ctx.tagsByInst[ancestor] then
			return
		end
		ancestor = ancestor.Parent
	end

	local spec = ctx.blockSpecs[targetInst.Name]
	if spec and spec.Require and targetInst:GetAttribute(spec.Attribute) == nil and not ctx.collectionService:HasTag(targetInst, "HarvestableCrop") then
		local conn
		conn = targetInst:GetAttributeChangedSignal(spec.Attribute):Connect(function()
			conn:Disconnect()
			task.defer(ctx.recheckBlock, targetInst)
		end)
		ctx.trackerMod:clean(conn)
		return
	end

	if not (spec and spec.Own) then
		if ctx.isOwnPlacedBlock(targetInst) then
			return
		end
		if targetInst:GetAttribute("PlacedByUserId") == nil then
			ctx.trackerMod:clean(targetInst:GetAttributeChangedSignal("PlacedByUserId"):Connect(function()
				if ctx.isOwnPlacedBlock(targetInst) then
					task.defer(ctx.removeBlock, targetInst)
				end
			end))
		end
	end

	local tagGui = ctx.createBlockTag(targetInst, targetInst.Name)
	if not tagGui then
		ctx.pendingByKind[targetInst] = "block"
		return
	end
	ctx.tagsByInst[targetInst] = tagGui

	local countLabel = nil
	local function renderTag()
		if not tagGui.Parent then
			return
		end
		ctx.ensureTheme()
		pcall(function()
			ctx.applyFrameStyle(tagGui.Frame)
			local label = ctx.setTagLabel(tagGui, ctx.displayNames[targetInst.Name] or targetInst.Name, targetInst)
			countLabel = spec and ctx.setTagCounter(label, targetInst:GetAttribute(spec.Attribute) or 0) or nil
		end)
	end

	renderTag()
	if spec then
		local updateQueued = false
		local function flushAttr()
			updateQueued = false
			ctx.ensureTheme()
			if not tagGui.Parent then
				return
			end
			if ctx.stageTracked[targetInst.Name] and not ctx.keepStaticTag[targetInst.Name] then
				renderTag()
				return
			end
			if countLabel then
				pcall(function()
					countLabel.Text = tostring(targetInst:GetAttribute(spec.Attribute) or 0)
				end)
			end
		end
		ctx.trackerMod:clean(targetInst:GetAttributeChangedSignal(spec.Attribute):Connect(function()
			if updateQueued then
				return
			end
			updateQueued = true
			task.defer(flushAttr)
		end))
	end
	return nil
end

return {
	OnVestaAttackDamage = OnVestaAttackDamage8620,
	RunAutoVesta = RunAutoVesta11035,

	OnBountyStatsChanged = OnBountyStatsChanged8257,
	OnBountyDamageEvent = OnBountyDamageEvent9426,
	OnBountyTargetChanged = OnBountyTargetChanged13183,
	WatchBountyHunterPlayer = WatchBountyHunterPlayer13996,
	ResolveBountyUpgradeReward = ResolveBountyUpgradeReward10232,
	GetLocalBountyTarget = GetLocalBountyTarget14164,

	GetTinkerMaxShield = GetTinkerMaxShield334,
	StepAutoTinker = StepAutoTinker4693,

	RunAutoEvelynn = RunAutoEvelynn1330,

	CanUseCatPounce = CanUseCatPounce12481,
	StepCatStamina = StepCatStamina9942,
	OnCatAbilityUsed = OnCatAbilityUsed2666,

	GetJadeBalance = GetJadeBalance11655,
	IsJadeHammer = IsJadeHammer1850,
	GetJadeJumpAnimation = GetJadeJumpAnimation10065,
	SetJadeSlamLock = SetJadeSlamLock4516,
	ExecuteAutoJade = ExecuteAutoJade5950,

	CollectDrills = CollectDrills13062,

	CanCastBobberIntoWater = CanCastBobberIntoWater884,

	IsSummonerKit = IsSummonerKit10595,
	FindClawInInventory = FindClawInInventory10750,
	GetEquippedClawTool = GetEquippedClawTool16232,
	GetActiveSummonerClaw = GetActiveSummonerClaw5600,

	UseSpiritBridge = UseSpiritBridge12078,
	OnSpiritBridgeCreated = OnSpiritBridgeCreated7744,
	GetActiveBridgeWalker = GetActiveBridgeWalker13605,

	TryCreateCropTag = TryCreateCropTag1840,
	ProcessTrackedCropOrNugget = ProcessTrackedCropOrNugget1646,
}
