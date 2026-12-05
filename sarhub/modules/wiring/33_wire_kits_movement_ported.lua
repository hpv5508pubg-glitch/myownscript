-- Wiring adapter: bridges dump_12 runtime frame (`shared.bedwars` + `slinky` categories)
-- into `30_movement_antidebuff_shop.lua` and `31_kit_automations.lua`.
-- Zero DRM/script_key bypass, zero fake remotes; missing upstream dependencies marked with `-- shortcut:`.

local Workspace = game:GetService("Workspace")

local function loadModuleFallback(relPath)
	local ok, mod = pcall(require, relPath)
	return (ok and type(mod) == "table") and mod or nil
end

local function createItemClaim(store)
	local claim = {
		ItemOwner = nil,
		ItemOwnerToken = 0,
		HoldCount = 0,
	}

	function claim.claimItem(owner)
		if store.handHeld and store.handHeld() then
			return false, nil
		end
		if claim.ItemOwner ~= nil and claim.ItemOwner ~= owner then
			return false, nil
		end
		claim.ItemOwner = owner
		claim.ItemOwnerToken += 1
		return true, claim.ItemOwnerToken
	end

	function claim.releaseItem(owner, token)
		if claim.ItemOwner == owner and (token == nil or claim.ItemOwnerToken == token) then
			claim.ItemOwner = nil
		end
	end

	function claim.hold()
		claim.HoldCount += 1
		local active = true
		local token = claim.ItemOwnerToken + 1
		local holdObj = {}
		function holdObj.renew()
			return active
		end
		function holdObj.take()
			if not active then
				return false
			end
			if store.handHeld and store.handHeld() then
				return false
			end
			claim.ItemOwner = "standalone"
			claim.ItemOwnerToken = token
			return true
		end
		function holdObj.release()
			if not active then
				return
			end
			active = false
			claim.HoldCount = math.max(0, claim.HoldCount - 1)
			claim.releaseItem("standalone", token)
		end
		return holdObj
	end

	return claim
end

local function createHotbarHelpers(frame)
	local store = frame.store
	local bedwars = frame.bedwars
	local slinkyEvents = frame.slinkyEvents
	local exec = frame.exec or {}

	local function findHotbarSlot(tool)
		if not tool or not store.inventory or not store.inventory.hotbar then
			return nil
		end
		for slotIdx, slotData in store.inventory.hotbar do
			if type(slotData) == "table" and slotData.item and slotData.item.tool == tool then
				return slotIdx
			end
		end
		return nil
	end

	local function selectHotbarSlot(slotIdx)
		if not slotIdx or (store.handHeld and store.handHeld()) then
			return false
		end
		if store.inventory and store.inventory.hotbarSlot ~= slotIdx and bedwars.Store then
			bedwars.Store:dispatch({
				type = "InventorySelectHotbarSlot",
				slot = slotIdx,
			})
			if exec.Knitless and slinkyEvents and slinkyEvents.InventoryChanged then
				local changed = false
				local conn = slinkyEvents.InventoryChanged.Event:Once(function()
					changed = true
				end)
				local deadline = os.clock() + 1
				repeat
					task.wait()
				until changed or os.clock() > deadline
				conn:Disconnect()
			elseif slinkyEvents and slinkyEvents.InventoryChanged then
				slinkyEvents.InventoryChanged.Event:Wait()
			end
			return true
		end
		return false
	end

	return findHotbarSlot, selectHotbarSlot
end

local function isChestScreenOpen(localPlayer)
	local playerGui = localPlayer and localPlayer:FindFirstChildOfClass("PlayerGui")
	local chestApp = playerGui and playerGui:FindFirstChild("ChestApp")
	return chestApp ~= nil and chestApp:IsA("LayerCollector") and chestApp.Enabled
end

local function resolveModule(moduleScript)
	return require(moduleScript)
end

local function WireMovementAntiDebuffShop(frame, mod30, mod31)
	local slinky = frame.slinky
	local categories = slinky.categories
	local utility = categories.Utility
	local blatant = categories.Blatant
	local world = categories.World or utility

	local replicatedStorage = frame.replicatedStorage
	local runService = frame.runService
	local collectionService = frame.collectionService
	local virtualInput = frame.virtualInputManager
	local entitylib = frame.entitylib
	local bedwars = frame.bedwars
	local store = frame.store
	local lplr = frame.lplr
	local notif = frame.notif or function(...)
		slinky:notify(...)
	end
	local getItem = frame.getItem
	local switchItem = frame.switchItem
	local roundPos = frame.roundPos
	local getNearGround = frame.getNearGround
	local getPlacedBlock = frame.getPlacedBlock
	local isLocalAfk = frame.isLocalAfk
	local collection = frame.collection

	local findHotbarSlot, selectHotbarSlot = createHotbarHelpers(frame)
	local itemClaim = createItemClaim(store)
	local trackedModules = {}

	local function getCurrencyItem(currency)
		if getItem then
			return getItem(currency)
		end
		local items = store.inventory and store.inventory.inventory and store.inventory.inventory.items or {}
		for _, entry in items do
			if entry and entry.itemType == currency then
				return entry
			end
		end
		return nil
	end

	local function isTrackableEnemy(player)
		if not player or player == lplr then
			return false
		end
		local myTeam = lplr:GetAttribute("Team")
		local otherTeam = player:GetAttribute("Team")
		if myTeam ~= nil and otherTeam ~= nil and tostring(myTeam) == tostring(otherTeam) then
			return false
		end
		return player:GetAttribute("Spectator") ~= true
	end

	-- ------------------------------------------------------------------------
	-- 1. Void / Teleport Tracker ([4205] + helpers)
	-- ------------------------------------------------------------------------
	local trackerRayParams = RaycastParams.new()
	trackerRayParams.FilterType = Enum.RaycastFilterType.Exclude
	trackerRayParams.RespectCanCollide = true

	local trackerState = {
		owners = 0,
		states = {},
		hurt = {},
		pearled = {},
		filter = {},
		params = trackerRayParams,
		offsets = {
			Vector3.zero,
			Vector3.new(1.5, 0, 0),
			Vector3.new(-1.5, 0, 0),
			Vector3.new(0, 0, 1.5),
			Vector3.new(0, 0, -1.5),
		},
		config = {
			voidDepth = 80,
			flyDepth = 8,
			liftFrom = 6,
			liftRise = 1.5,
			liftWindow = 1.2,
			lifts = 3,
			flyBand = 2.5,
			flyTime = 1.25,
			voidDecay = 0.5,
			voidSlow = 0.35,
			snapVelocity = 25,
			snapRise = 3,
			snapScore = 2,
			voidScore = 4,
			speedWindow = 0.4,
			teleport = 35,
			walkSpeed = 20,
			potionHeadroom = 1.25,
			speedLimit = 28,
			fireballSpeed = 1.8,
			speedRuns = 3,
			cooldown = 6,
			exempt = 1.5,
			pearl = 1.5,
			maxPing = 0.35,
		},
		readPearls = function() end,
		readCage = function() end,
	}

	function trackerState.groundGap(entity, pos)
		local mapModel = Workspace:FindFirstChild("Map")
		return mod30.MeasureGroundGap(entity, pos, trackerState, mapModel, lplr)
	end

	function trackerState.caged(entity, playerState, pos)
		return mod30.IsEntityCaged(entity, playerState, pos, trackerState)
	end

	function trackerState.exempt(entity, player, now)
		local abilityUtil = {
			isAbility = function(character)
				return character and character:GetAttribute("UsingAbility") ~= nil
			end,
		}
		local function getEquippedItem(character)
			local handVal = character and character:FindFirstChild("HandInvItem")
			return handVal and handVal.Value or nil
		end
		return mod30.IsTrackerExempt(entity, player, now, trackerState, frame.networkClient, abilityUtil, getEquippedItem)
	end

	function trackerState.speedLimit(character, isFireball)
		return mod30.GetExpectedSpeedLimit(character, isFireball, trackerState)
	end

	function trackerState.flag(rule, playerState, player, now)
		mod30.FlagWithCooldown(rule, playerState, player, now, trackerState)
	end

	local trackerMod
	local flyRuleToggle
	local voidRuleToggle
	local liftRuleToggle
	local speedRuleToggle

	local function makeTrackerRule(toggleObj, labelText)
		return {
			enabled = function()
				return trackerMod.enabled and toggleObj.enabled
			end,
			normal = function(player)
				notif("VoidTracker", string.format("%s flagged for %s", player.Name, labelText), 3, "warning")
			end,
		}
	end

	local trackerCtx = nil
	trackerMod = utility:module("VoidTracker", {
		label = "Void Tracker",
		tab = "Utility",
		toggled = function(on)
			if on then
				trackerState.owners += 1
				trackerMod:clean(runService.Heartbeat:Connect(function()
					mod30.TickMovementTracker(trackerState, store, frame.networkClient, entitylib)
				end))
				trackerMod:clean(function()
					trackerState.owners = math.max(0, trackerState.owners - 1)
				end)
			else
				table.clear(trackerState.states)
			end
		end,
		about = "Tracks enemy void hover, snap teleports, airjumps and speed bursts.",
	})
	flyRuleToggle = trackerMod:toggle("Fly Check", { default = true })
	voidRuleToggle = trackerMod:toggle("Void Check", { default = true })
	liftRuleToggle = trackerMod:toggle("Airjump Check", { default = true })
	speedRuleToggle = trackerMod:toggle("Speed Check", { default = true })

	trackerCtx = {
		localPlayer = lplr,
		trackerState = trackerState,
		isTrackablePlayer = isTrackableEnemy,
		isTargetValid = function(entity)
			return entity and entity.Targetable ~= false and entity.Health and entity.Health > 0
		end,
		flyRule = makeTrackerRule(flyRuleToggle, "Void/Fly"),
		voidRule = makeTrackerRule(voidRuleToggle, "Void Hover"),
		liftRule = makeTrackerRule(liftRuleToggle, "Airjump"),
		speedRule = makeTrackerRule(speedRuleToggle, "Speed"),
	}
	function trackerState.sampleEntity(entity, now)
		mod30.SampleEntityMovement(entity, now, trackerCtx)
	end
	trackedModules.VoidTracker = trackerMod

	-- ------------------------------------------------------------------------
	-- 2. AutoClutch & AntiVoidSnap ([9724] + [5913] + [5978] + [13063])
	-- ------------------------------------------------------------------------
	local clutchRayParams = RaycastParams.new()
	clutchRayParams.FilterType = Enum.RaycastFilterType.Exclude
	clutchRayParams.RespectCanCollide = true

	local clutchState = {
		elapsed = 0,
		clutchStartAt = nil,
		airVoidTicks = 0,
		freshClutch = false,
		cloudEnchantUtil = nil,
		trackedParts = {},
		pendingCell = nil,
		clutching = false,
		sharedState = store,
		destroyPart = function(part)
			if typeof(part) == "Instance" then
				part:Destroy()
			end
		end,
	}

	local autoClutchMod
	local function placeClutchBlockUnder(rootPart)
		local woolName = frame.getWool and frame.getWool() or nil
		if not woolName or not bedwars.placeBlock then
			return
		end
		local cellPos = roundPos and roundPos(rootPart.Position - Vector3.new(0, 3.5, 0))
			or (rootPart.Position - Vector3.new(0, 3.5, 0))
		pcall(bedwars.placeBlock, cellPos, woolName, false)
	end

	autoClutchMod = blatant:module("AutoClutch", {
		label = "Auto Clutch",
		tab = "Move",
		toggled = function(on)
			if on then
				autoClutchMod:clean(runService.Heartbeat:Connect(function(dt)
					mod30.StepAutoClutch(dt, {
						state = clutchState,
						entityLib = entitylib,
						clutchMod = autoClutchMod,
						matchStateContainer = store,
						sharedState = store,
						isPaused = function()
							return isLocalAfk and isLocalAfk() or false
						end,
						stopClutch = function()
							clutchState.clutchStartAt = nil
							mod30.ClearClutchState(clutchState)
						end,
						hasSolidGround = function(rootPart)
							local aboveVoid = mod30.IsAboveCloudEnchantVoid(rootPart, clutchState, resolveModule, replicatedStorage)
							if aboveVoid ~= nil then
								return not aboveVoid
							end
							return Workspace:Raycast(rootPart.Position, Vector3.new(0, -16, 0), clutchRayParams) ~= nil
						end,
						getSafeReturnY = function()
							local near = getNearGround and getNearGround(12)
							return near and near.Y or nil
						end,
						recoverAboveMinY = function(_, rootPart)
							local near = getNearGround and getNearGround(12)
							if near then
								rootPart.CFrame = CFrame.new(near + Vector3.new(0, 3.5, 0)) * (rootPart.CFrame - rootPart.CFrame.Position)
								rootPart.AssemblyLinearVelocity = Vector3.zero
							end
						end,
						getRayParams = function()
							local mapModel = Workspace:FindFirstChild("Map")
							local filter = {}
							if lplr.Character then
								table.insert(filter, lplr.Character)
							end
							if not mapModel then
								clutchRayParams.FilterDescendantsInstances = filter
							else
								clutchRayParams.FilterDescendantsInstances = filter
							end
							return clutchRayParams
						end,
						downRayVec = Vector3.new(0, -10, 0),
						placeClutchUnder = placeClutchBlockUnder,
					})
				end))
			else
				clutchState.clutchStartAt = nil
				mod30.ClearClutchState(clutchState)
			end
		end,
		about = "Automatically places blocks beneath you when falling into the void.",
	})
	trackedModules.AutoClutch = autoClutchMod

	local antiVoidRayParams = RaycastParams.new()
	antiVoidRayParams.FilterType = Enum.RaycastFilterType.Exclude
	local antiVoidState = { armed = true, cooldownUntil = 0, pendingSnapY = nil, snapRestoreAt = 0 }
	local antiVoidMod, fallDelaySlider, snapDistanceSlider

	antiVoidMod = blatant:module("AntiVoidSnap", {
		label = "AntiVoid Snap",
		tab = "Move",
		toggled = function(on)
			if on then
				antiVoidState.armed = true
				antiVoidState.pendingSnapY = nil
				antiVoidMod:clean(runService.Heartbeat:Connect(function()
					mod30.StepAntiVoidSnap({
						antiVoidMod = antiVoidMod,
						entityLib = entitylib,
						modules = slinky.modules,
						matchStateContainer = store,
						sharedState = store,
						state = antiVoidState,
						rayParams = antiVoidRayParams,
						filterTagA = frame.gameCamera,
						filterTagB = nil,
						fallDelaySlider = fallDelaySlider,
						snapDistanceSlider = snapDistanceSlider,
						updateAirTimer = function() end,
						collectDescendants = function(out, char, cam)
							if char then
								table.insert(out, char)
							end
							if cam then
								table.insert(out, cam)
							end
						end,
						isPaused = function()
							return false
						end,
						isFlyBlocked = function()
							return slinky.modules.Fly and slinky.modules.Fly.enabled or false
						end,
						hasSafePlatform = function()
							return frame.AntiFallPart ~= nil and frame.AntiFallPart.Parent ~= nil
						end,
					})
				end))
			else
				antiVoidState.pendingSnapY = nil
				antiVoidState.armed = true
			end
		end,
		about = "Momentarily snaps to surface below after falling past Fall Delay.",
	})
	fallDelaySlider = antiVoidMod:slider("Fall Delay", { min = 0.1, max = 2.0, default = 0.45, decimal = 100, suffix = "s" })
	snapDistanceSlider = antiVoidMod:slider("Snap Distance", { min = 10, max = 200, default = 100 })
	trackedModules.AntiVoidSnap = antiVoidMod

	-- ------------------------------------------------------------------------
	-- 3. Movement Trajectory Sim Wrapper ([7220] + [15922] + [176] + [14943] + [5123])
	-- ------------------------------------------------------------------------
	local function createTrajectoryContext()
		return {
			defaultBodyShape = { look = Vector3.new(0, 0, -1), sx = 2, sz = 2 },
			createRayParams = function()
				local rp = RaycastParams.new()
				rp.FilterType = Enum.RaycastFilterType.Include
				local mapFolder = Workspace:FindFirstChild("Map")
				rp.FilterDescendantsInstances = mapFolder and { mapFolder } or {}
				rp.RespectCanCollide = true
				return rp
			end,
			stepGround = mod30.StepGroundedMovement,
			sweepCast = mod30.SweepCharacterBox,
			solveVerticalTime = mod30.SolveVerticalTime,
		}
	end

	-- ------------------------------------------------------------------------
	-- 4. AntiDizzy & Werewolf Fear ([3864] + [6421] + [16332] + [11274] + [7292] + [13070])
	-- ------------------------------------------------------------------------
	local antiDebuffMod, antiDizzyToggle, antiFearToggle
	local debuffAttrConns = {}
	local function isAntiDizzyActive()
		return antiDebuffMod.enabled and antiDizzyToggle.enabled
	end
	local function isDizzyActiveOnPlayer()
		local char = lplr.Character
		if not char then
			return false
		end
		if bedwars.StatusEffectUtil and bedwars.StatusEffectType then
			local ok, active = pcall(function()
				return bedwars.StatusEffectUtil:isActive(char, bedwars.StatusEffectType.DIZZY or "dizzy")
			end)
			if ok then
				return active == true
			end
		end
		return char:GetAttribute("StatusEffect_dizzy") ~= nil
	end

	local debuffCtx = {
		localPlayer = lplr,
		runService = runService,
		statusEffectType = bedwars.StatusEffectType or { DIZZY = "dizzy", WEREWOLF_FEAR = "werewolf_fear" },
		dizzyEffectKey = (bedwars.StatusEffectType and bedwars.StatusEffectType.DIZZY) or "dizzy",
		isAntiDizzyActive = isAntiDizzyActive,
		isDizzyActiveOnPlayer = isDizzyActiveOnPlayer,
		getStatusHandler = function()
			return bedwars.StatusEffectController
		end,
	}

	antiDebuffMod = utility:module("AntiDebuff", {
		label = "Anti Debuff",
		tab = "Utility",
		toggled = function(on)
			if on then
				mod30.WatchDebuffAttributes(lplr.Character, debuffAttrConns, function(attrName)
					mod30.UnbindDebuffRenderSteps(attrName, debuffCtx)
				end)
				antiDebuffMod:clean(lplr.CharacterAdded:Connect(function(char)
					mod30.WatchDebuffAttributes(char, debuffAttrConns, function(attrName)
						mod30.UnbindDebuffRenderSteps(attrName, debuffCtx)
					end)
				end))
				antiDebuffMod:clean(Workspace.DescendantAdded:Connect(function(inst)
					mod30.ClearDizzyEffectInstance(inst, debuffCtx)
				end))
				if bedwars.ClientSyncEvents and bedwars.ClientSyncEvents.StatusEffectAdded then
					antiDebuffMod:clean(bedwars.ClientSyncEvents.StatusEffectAdded:connect(function(packet)
						mod30.FilterStatusEffectPacket(packet, debuffCtx)
					end))
				else
					-- shortcut: StatusEffectAdded sync hook absent in knitless frame, rely on attribute + renderstep unbind
				end
				if isAntiDizzyActive() then
					mod30.CleanDizzyStatusEffect(debuffCtx)
				end
			else
				mod30.WatchDebuffAttributes(nil, debuffAttrConns, function() end)
				mod30.RestoreDizzyRenderStep(debuffCtx)
			end
		end,
		about = "Removes dizzy camera wobble and werewolf fear status effects.",
	})
	antiDizzyToggle = antiDebuffMod:toggle("Anti Dizzy", { default = true })
	antiFearToggle = antiDebuffMod:toggle("Anti Werewolf Fear", { default = true })
	debuffCtx.antiDebuffMod = antiDebuffMod
	debuffCtx.antiFearToggle = antiFearToggle
	trackedModules.AntiDebuff = antiDebuffMod

	-- ------------------------------------------------------------------------
	-- 5. Block-In ([1628] + [12977])
	-- ------------------------------------------------------------------------
	local blockInMod, blockInHotbarOnly, blockInLockPos, blockInDelayMs, blockInSwitchBack, blockInRestoreHotbar, blockInExcluded
	local function buildBoxLayers(centerCell)
		local layer1 = {}
		local layer2 = {}
		local ringOffsets = {
			Vector3.new(1, 0, 0),
			Vector3.new(-1, 0, 0),
			Vector3.new(0, 0, 1),
			Vector3.new(0, 0, -1),
		}
		for _, off in ringOffsets do
			table.insert(layer1, centerCell + off)
			table.insert(layer2, centerCell + off + Vector3.new(0, 1, 0))
		end
		table.insert(layer2, centerCell + Vector3.new(0, 2, 0))
		return { layer1, layer2 }
	end

	local blockInCtx
	blockInMod = world:module("BlockIn", {
		label = "Block-In",
		tab = "Utility",
		toggled = function(on)
			if on then
				task.spawn(function()
					mod30.ExecuteBlockIn(blockInCtx)
					if blockInMod.enabled then
						blockInMod:flip()
					end
				end)
			end
		end,
		about = "Surrounds you in blocks using your strongest available building material.",
	})
	blockInDelayMs = blockInMod:slider("Layer Delay", { min = 0, max = 250, default = 40, suffix = "ms" })
	blockInHotbarOnly = blockInMod:toggle("Hotbar Only", { default = false })
	blockInLockPos = blockInMod:toggle("Lock Position", { default = true })
	blockInSwitchBack = blockInMod:toggle("Switch Back", { default = true })
	blockInRestoreHotbar = blockInMod:toggle("Restore Hotbar", { default = true })
	blockInExcluded = blockInMod:list("Excluded Blocks", { placeholder = "Block id..." })

	blockInCtx = {
		entityLib = entitylib,
		handState = store,
		bedwars = bedwars,
		itemClaim = itemClaim,
		blockPlacer = {
			placeBlock = function(worldPos, itemType, animate)
				if bedwars.placeBlock then
					return bedwars.placeBlock(worldPos, itemType, animate)
				end
				return nil
			end,
		},
		hotbarOnly = blockInHotbarOnly,
		lockPositionToggle = blockInLockPos,
		layerDelayMs = blockInDelayMs,
		switchBackToggle = blockInSwitchBack,
		restoreHotbarToggle = blockInRestoreHotbar,
		excludedBlocks = blockInExcluded,
		findHotbarSlot = findHotbarSlot,
		selectHotbarSlot = selectHotbarSlot,
		equipBlockTool = function(tool)
			if switchItem then
				switchItem(tool, 0)
			end
		end,
		equipTool = function(tool)
			if switchItem then
				switchItem(tool, 0)
			end
		end,
		ensureCanPlace = function() end,
		getGroundOrigin = function()
			return (getNearGround and getNearGround(8)) or (entitylib.character and entitylib.character.RootPart.Position) or Vector3.zero
		end,
		snapGridCenter = function(originPos, rootPos)
			local ref = originPos or rootPos
			return Vector3.new(math.round(ref.X / 3), math.round(ref.Y / 3), math.round(ref.Z / 3))
		end,
		buildBlockInLayers = buildBoxLayers,
		bindPositionLock = function(centerCell)
			local root = entitylib.character and entitylib.character.RootPart
			if not root then
				return { Disconnect = function() end }
			end
			local targetPos = centerCell * 3
			return runService.Heartbeat:Connect(function()
				if root.Parent then
					root.CFrame = CFrame.new(targetPos.X, root.Position.Y, targetPos.Z) * (root.CFrame - root.CFrame.Position)
					root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
				end
			end)
		end,
		isCellOccupied = function(cell)
			if getPlacedBlock then
				return getPlacedBlock(cell * 3) ~= nil
			end
			return bedwars.BlockController and bedwars.BlockController:getStore():getBlockAt(cell) ~= nil
		end,
		notify = notif,
	}
	function blockInCtx.getMaterials()
		return mod30.GetBlockInMaterials(blockInCtx)
	end
	trackedModules.BlockIn = blockInMod

	-- ------------------------------------------------------------------------
	-- 6. Fortified Bed Scanner / AutoFortify ([11078] + [12452])
	-- ------------------------------------------------------------------------
	local autoFortifyMod, fortifyRangeSlider, fortifyDelaySlider, fortifyHoldToggle
	local fortifyState = {
		cooldownMap = {},
		pendingQueue = {},
		candidateList = {},
	}
	local fortifyCtx

	autoFortifyMod = world:module("AutoFortify", {
		label = "Auto Fortify",
		tab = "Utility",
		toggled = function(on)
			if on then
				task.spawn(function()
					mod30.RunAutoFortifyBeds(true, fortifyCtx)
				end)
			end
		end,
		about = "Scans placed blocks near beds and fortifies unfortified defenses when affordable.",
	})
	fortifyRangeSlider = autoFortifyMod:slider("Range", { min = 4, max = 30, default = 15, suffix = " studs" })
	fortifyDelaySlider = autoFortifyMod:slider("Delay", { min = 0, max = 1, default = 0.1, decimal = 100, suffix = "s" })
	fortifyHoldToggle = autoFortifyMod:toggle("Require Builder Tool", { default = false })

	fortifyCtx = {
		collectionService = collectionService,
		autoFortifyMod = autoFortifyMod,
		entityLib = entitylib,
		cooldownMap = fortifyState.cooldownMap,
		pendingQueue = fortifyState.pendingQueue,
		candidateList = fortifyState.candidateList,
		rangeSlider = fortifyRangeSlider,
		delaySlider = fortifyDelaySlider,
		requireHoldingToggle = fortifyHoldToggle,
		watchTagged = function(tag, modObj)
			return collection and collection(tag, modObj) or collectionService:GetTagged(tag)
		end,
		resetTracker = function()
			table.clear(fortifyState.candidateList)
		end,
		onBlockAdded = function(blockInst)
			table.insert(fortifyState.candidateList, blockInst)
		end,
		onBlockRemoved = function(blockInst)
			local idx = table.find(fortifyState.candidateList, blockInst)
			if idx then
				table.remove(fortifyState.candidateList, idx)
			end
		end,
		isHoldingValid = function()
			local hand = store.hand and store.hand.tool
			return hand ~= nil and hand.Name:find("hammer") ~= nil
		end,
		collectBedPositions = function(beds)
			local positions = {}
			for _, bed in beds do
				if typeof(bed) == "Instance" and bed:IsA("BasePart") then
					table.insert(positions, bed.Position)
				end
			end
			return positions
		end,
		sortCandidates = function() end,
		getBlockWorldPos = function(blockInst)
			return blockInst:IsA("BasePart") and blockInst.Position or (blockInst.PrimaryPart and blockInst.PrimaryPart.Position or nil)
		end,
		isNearAnyBed = function(bedPositions, blockPos, maxDist)
			for _, bedPos in bedPositions do
				if (bedPos - blockPos).Magnitude <= maxDist then
					return true
				end
			end
			return false
		end,
		isExcludedBlock = function(name)
			return name == "bed" or name == "obsidian"
		end,
		getGridCell = function(blockInst)
			if not bedwars.BlockController then
				return nil
			end
			local pos = blockInst:IsA("BasePart") and blockInst.Position or (blockInst.PrimaryPart and blockInst.PrimaryPart.Position)
			return pos and bedwars.BlockController:getBlockPosition(pos) or nil
		end,
		cellToWorld = function(cell)
			return cell * 3
		end,
		checkFortifyCost = function(blockName)
			return mod30.CheckFortificationCost(blockName, bedwars, getCurrencyItem)
		end,
		fortifyBlock = function(worldTarget)
			-- shortcut: BedWars FortifyBlock remote path differs per season/kit update, forward to BuilderController if present
			if bedwars.BuilderController and type(bedwars.BuilderController.fortifyBlock) == "function" then
				pcall(bedwars.BuilderController.fortifyBlock, bedwars.BuilderController, worldTarget)
			end
		end,
		markFortified = function() end,
		overlayQueue = {},
	}
	trackedModules.AutoFortify = autoFortifyMod

	-- ------------------------------------------------------------------------
	-- 7. Chest Loot / ObservedChest Watcher ([15397] + [11323] + [174])
	-- ------------------------------------------------------------------------
	local chestWatcherState
	chestWatcherState = {
		watched = {},
		observing = {},
		windows = {},
		opened = {},
		burst = 1.5,
		recent = 10,
		taker = function(chestInst)
			return "Looted burst at " .. chestInst.Name
		end,
		noteOpen = function(player, folder)
			if not folder then
				return
			end
			chestWatcherState.opened[folder] = chestWatcherState.opened[folder] or {}
			chestWatcherState.opened[folder][player] = os.clock()
		end,
	}
	local chestWatcherSession = 0
	local chestWatcherMod
	chestWatcherMod = world:module("ChestWatcher", {
		label = "Chest Watcher",
		tab = "Utility",
		toggled = function(on)
			chestWatcherSession += 1
			local session = chestWatcherSession
			if on then
				local adapterMod = {
					isCurrent = function(id)
						return chestWatcherMod.enabled and chestWatcherSession == id
					end,
					enabled = function()
						return chestWatcherMod.enabled
					end,
					connect = function(signal, callback, sessionId)
						local conn = signal:Connect(function(...)
							if chestWatcherSession == sessionId and chestWatcherMod.enabled then
								callback(...)
							end
						end)
						chestWatcherMod:clean(conn)
						return conn
					end,
					normal = function(msg)
						notif("ChestWatcher", msg, 3)
					end,
				}
				mod30.WatchChestsAndObserved(session, {
					chestWatcherMod = adapterMod,
					state = chestWatcherState,
					collectionService = collectionService,
					entityLib = entitylib,
					localPlayer = lplr,
				})
			else
				table.clear(chestWatcherState.watched)
				table.clear(chestWatcherState.observing)
				table.clear(chestWatcherState.windows)
			end
		end,
		about = "Tracks ObservedChestFolder openers and rapid chest-loot bursts.",
	})
	trackedModules.ChestWatcher = chestWatcherMod

	-- ------------------------------------------------------------------------
	-- 8. AutoFish ([3270] + [6753] + [4675] + [13170] + [884] from mod31)
	-- ------------------------------------------------------------------------
	local autoFishState = { inAirSkip = false, origStartMinigame = nil }
	local waterRayParams = RaycastParams.new()
	waterRayParams.FilterType = Enum.RaycastFilterType.Exclude

	local autoFishMod, autoCastToggle, castDelaySlider, catchDelaySlider, jumpCancelToggle, pauseMenuToggle, skipFishList
	local autoFishCtx
	autoFishMod = categories.Minigames:module("AutoFish", {
		label = "Auto Fish",
		tab = "Utility",
		toggled = function(on)
			if on then
				task.spawn(function()
					mod30.RunAutoFish(true, autoFishCtx)
				end)
			else
				mod30.RunAutoFish(false, autoFishCtx)
			end
		end,
		about = "Automatically casts your rod into water and completes or skips fishing minigames.",
	})
	autoCastToggle = autoFishMod:toggle("Auto Cast", { default = true })
	castDelaySlider = autoFishMod:slider("Cast Delay", { min = 0.05, max = 2, default = 0.2, decimal = 100, suffix = "s" })
	catchDelaySlider = autoFishMod:slider("Catch Delay", { min = 0, max = 1, default = 0.1, decimal = 100, suffix = "s" })
	jumpCancelToggle = autoFishMod:toggle("Jump Cancel Skipped", { default = true })
	pauseMenuToggle = autoFishMod:toggle("Pause In Menu", { default = true })
	skipFishList = autoFishMod:list("Skip Fish", { placeholder = "Fish or drop id..." })

	autoFishCtx = {
		state = autoFishState,
		bedwars = bedwars,
		autoFishMod = autoFishMod,
		virtualInput = virtualInput,
		localPlayer = lplr,
		entityLib = entitylib,
		handState = store,
		autoCastToggle = autoCastToggle,
		castDelaySlider = castDelaySlider,
		catchDelaySlider = catchDelaySlider,
		jumpCancelToggle = jumpCancelToggle,
		pauseOnMenuToggle = pauseMenuToggle,
		skipFilterList = skipFishList,
		isFishingRod = function(name)
			return mod30.IsFishingRodTool(name, { "ice_fishing_rod", "fishing_rod_1", "fishing_rod_2", "fishing_rod_3" })
		end,
		isMenuOpen = function()
			return slinky.menuOpen == true or isChestScreenOpen(lplr)
		end,
		hasBobberOut = function()
			return mod30.FindOwnFishermanBobber(lplr) ~= nil
		end,
		isWaterAhead = function(headPart)
			if mod31 and mod31.CanCastBobberIntoWater then
				return mod31.CanCastBobberIntoWater(headPart, {
					localPlayer = lplr,
					rayParams = waterRayParams,
				})
			end
			return true
		end,
		hasProjectileHandler = function()
			return mod30.HasActiveFishingProjectile(bedwars)
		end,
		logReasons = { ["ground ahead"] = true, ["menu open"] = true, ["no head"] = true },
		devLog = function(_, tag, msg)
			if frame.buffer and frame.buffer.print then
				frame.buffer.print(tag, msg)
			end
		end,
	}
	trackedModules.AutoFish = autoFishMod

	-- ------------------------------------------------------------------------
	-- 9. Shop & BlackMarket Helper Adapter ([7722] + [12673] + [8027])
	-- ------------------------------------------------------------------------
	local shopCtx = {
		entityLib = entitylib,
		shopStore = store,
		bedwars = bedwars,
		sharedState = store,
		hasKit = store.hasKit,
		getCurrencyItem = getCurrencyItem,
		getTagged = function(tag)
			return collectionService:GetTagged(tag)
		end,
	}

	return {
		modules = trackedModules,
		trackerState = trackerState,
		trajectoryCtx = createTrajectoryContext(),
		SimulateTrajectory = function(startPos, velocity, gravity, hipHeight, tMax, startAirborne, hopConfig, bodyShape, voidFloorY)
			return mod30.SimulateTrajectory(startPos, velocity, gravity, hipHeight, tMax, startAirborne, hopConfig, bodyShape, voidFloorY, createTrajectoryContext())
		end,
		SampleTrajectoryAt = mod30.SampleTrajectoryAt,
		FindNearestShopOrBlackMarket = function()
			return mod30.FindNearestShopOrBlackMarket(shopCtx)
		end,
		GetShopItemMeta = function(itemType, shopId)
			return mod30.GetShopItemMeta(itemType, shopId, bedwars)
		end,
		CanAffordShopItem = function(shopItem)
			return mod30.CanAffordShopItem(shopItem, shopCtx)
		end,
		IsChestRecentlyOpened = function(player, char, folder, now)
			return mod30.IsChestRecentlyOpened(player, char, folder, now or os.clock(), chestWatcherState)
		end,
		GetObservedChestFolder = mod30.GetObservedChestFolder,
	}
end

local function WireKitAutomations(frame, mod31)
	local slinky = frame.slinky
	local minigames = slinky.categories.Minigames
	local playersService = frame.playersService
	local replicatedStorage = frame.replicatedStorage
	local runService = frame.runService
	local inputService = frame.inputService
	local collectionService = frame.collectionService
	local entitylib = frame.entitylib
	local bedwars = frame.bedwars
	local remotes = frame.remotes
	local store = frame.store
	local lplr = frame.lplr
	local exec = frame.exec or {}
	local slinkyEvents = frame.slinkyEvents
	local switchItem = frame.switchItem
	local collection = frame.collection

	local findHotbarSlot, selectHotbarSlot = createHotbarHelpers(frame)
	local itemClaim = createItemClaim(store)
	local trackedModules = {}

	-- ------------------------------------------------------------------------
	-- 1. AutoVesta ([11035] + [8620])
	-- ------------------------------------------------------------------------
	local vestaState = { lastTriggerAt = 0 }
	local vestaMod, vestaModeDropdown, vestaRangeSlider, vestaTargets
	local vestaCtx

	vestaMod = minigames:module("AutoVesta", {
		label = "Auto Vesta",
		tab = "Kits",
		toggled = function(on)
			if on then
				task.spawn(function()
					mod31.RunAutoVesta(true, vestaCtx)
				end)
			end
		end,
		about = "Triggers Vesta's ability when targets enter range or exchange hits.",
	})
	vestaModeDropdown = vestaMod:dropdown("Trigger Mode", {
		choices = { "On near", "On attack" },
		default = "On near",
	})
	vestaRangeSlider = vestaMod:slider("Range", { min = 4, max = 25, default = 14, suffix = " studs" })
	vestaTargets = vestaMod:targets({ players = true, npcs = true, walls = false })

	vestaCtx = {
		state = vestaState,
		vestaMod = vestaMod,
		modeSetting = vestaModeDropdown,
		rangeSlider = vestaRangeSlider,
		targetFilter = vestaTargets,
		localPlayer = lplr,
		entityLib = entitylib,
		bedwars = {
			EntityDamageEvent = slinkyEvents and slinkyEvents.EntityDamageEvent or { Event = runService.Heartbeat },
		},
		hasKit = store.hasKit,
		getMiloOption = function(filter)
			return filter.milo and filter.milo.enabled or nil
		end,
		isValidTargetCharacter = function(char)
			return char ~= nil and char ~= lplr.Character
		end,
		triggerVestaAbility = function()
			if os.clock() - vestaState.lastTriggerAt < 0.25 then
				return
			end
			vestaState.lastTriggerAt = os.clock()
			-- shortcut: Vesta kit ability id may vary by season, using AbilityController fallback when available
			if bedwars.AbilityController and bedwars.AbilityController:canUseAbility("vesta_ability") then
				bedwars.AbilityController:useAbility("vesta_ability")
			end
		end,
		onAttackDamage = function(dmgEvent)
			mod31.OnVestaAttackDamage(dmgEvent, vestaCtx)
		end,
	}
	trackedModules.AutoVesta = vestaMod

	-- ------------------------------------------------------------------------
	-- 2. AutoBountyHunter ([8257] + [9426] + [13183] + [13996] + [10232] + [14164])
	-- ------------------------------------------------------------------------
	local bountyCtx
	bountyCtx = {
		state = {},
		playersService = playersService,
		replicatedStorage = replicatedStorage,
		localPlayer = lplr,
		resolveModule = resolveModule,
		statsByPlayer = {},
		watchedPlayers = {},
		recentHits = {},
		targetsByHunter = {},
		hunterRecords = {},
		fallbackRewards = {},
		isTrackablePlayer = function(plr)
			return plr ~= nil and plr.Parent ~= nil
		end,
		hasPlayerKit = function(plr, kitId)
			local kits = plr and plr:GetAttribute("PlayingAsKits")
			return type(kits) == "string" and table.find(string.split(tostring(kits), ","), kitId) ~= nil
		end,
		getHunterRecord = function(plr)
			return bountyCtx.hunterRecords[plr] or (function()
				local rec = {}
				bountyCtx.hunterRecords[plr] = rec
				return rec
			end)()
		end,
		resolveBountyKill = function(hunter)
			return bountyCtx.targetsByHunter[hunter]
		end,
		awardBountyReward = function() end,
		buildRewardItem = function(itemType, amount)
			return { itemType = itemType, amount = amount }
		end,
		registerConnections = function(connList, connA, connB)
			table.insert(connList, connA)
			table.insert(connList, connB)
		end,
	}
	function bountyCtx.onStatsChanged(plr)
		mod31.OnBountyStatsChanged(plr, bountyCtx)
	end

	local bountyMod
	bountyMod = minigames:module("AutoBountyHunter", {
		label = "Bounty Tracker",
		tab = "Kits",
		toggled = function(on)
			if on then
				for _, plr in playersService:GetPlayers() do
					mod31.WatchBountyHunterPlayer(plr, bountyCtx)
				end
				bountyMod:clean(playersService.PlayerAdded:Connect(function(plr)
					mod31.WatchBountyHunterPlayer(plr, bountyCtx)
				end))
				if slinkyEvents and slinkyEvents.EntityDamageEvent then
					bountyMod:clean(slinkyEvents.EntityDamageEvent.Event:Connect(function(dmg)
						mod31.OnBountyDamageEvent(dmg, bountyCtx)
					end))
				end
			else
				for plr, conns in bountyCtx.watchedPlayers do
					for _, conn in conns do
						conn:Disconnect()
					end
					bountyCtx.watchedPlayers[plr] = nil
				end
			end
		end,
		about = "Tracks Bounty Hunter targets, kill hits, XP/level ups and upgrade rewards.",
	})
	bountyCtx.bountyMod = bountyMod
	trackedModules.AutoBountyHunter = bountyMod

	-- ------------------------------------------------------------------------
	-- 3. AutoTinker ([334] + [4693])
	-- ------------------------------------------------------------------------
	local tinkerState = { nextRepairAt = 0, summonDispatched = false }
	local tinkerMod, tinkerAutoSummonToggle
	local tinkerCtx

	tinkerMod = minigames:module("AutoTinker", {
		label = "Auto Tinker",
		tab = "Kits",
		toggled = function(on)
			if on then
				tinkerMod:clean(runService.Heartbeat:Connect(function()
					mod31.StepAutoTinker(tinkerCtx)
				end))
			end
		end,
		about = "Automatically summons and self-repairs Tinker's mech shield.",
	})
	tinkerAutoSummonToggle = tinkerMod:toggle("Auto Summon", { default = true })
	tinkerCtx = {
		state = tinkerState,
		localPlayer = lplr,
		replicatedStorage = replicatedStorage,
		bedwars = bedwars,
		remotes = replicatedStorage,
		autoSummonToggle = tinkerAutoSummonToggle,
		hasKit = store.hasKit,
		resolveModule = resolveModule,
		getMaxShield = function()
			return mod31.GetTinkerMaxShield(tinkerCtx)
		end,
	}
	trackedModules.AutoTinker = tinkerMod

	-- ------------------------------------------------------------------------
	-- 4. AutoEvelynn ([1330])
	-- ------------------------------------------------------------------------
	local evelynnMod, evelynnRange, evelynnDelay
	local evelynnCtx
	local rangeMinMaxAdapter = {
		Get = function(_, rangeComp)
			return rangeComp:random()
		end,
	}

	evelynnMod = minigames:module("AutoEvelynn", {
		label = "Auto Evelynn",
		tab = "Kits",
		toggled = function(on)
			if on then
				task.spawn(function()
					mod31.RunAutoEvelynn(true, evelynnCtx)
				end)
			end
		end,
		about = "Automatically claims nearby Evelynn souls within range.",
	})
	evelynnRange = evelynnMod:range("Soul Range", { min = 4, max = 30, defaultMin = 12, defaultMax = 18, decimal = 10 })
	evelynnDelay = evelynnMod:range("Claim Delay", { min = 0, max = 0.5, defaultMin = 0.02, defaultMax = 0.08, decimal = 100 })
	evelynnCtx = {
		evelynnMod = evelynnMod,
		entityLib = entitylib,
		bedwars = bedwars,
		localPlayer = lplr,
		rangeMinMax = rangeMinMaxAdapter,
		delayMinMax = rangeMinMaxAdapter,
		rangeSetting = evelynnRange,
		delaySetting = evelynnDelay,
		watchTagged = function(tag, modObj)
			return collection and collection(tag, modObj) or collectionService:GetTagged(tag)
		end,
	}
	trackedModules.AutoEvelynn = evelynnMod

	-- ------------------------------------------------------------------------
	-- 5. AutoCat ([12481] + [9942] + [2666])
	-- ------------------------------------------------------------------------
	local catState = {}
	local catMod
	catMod = minigames:module("AutoCat", {
		label = "Auto Cat",
		tab = "Kits",
		toggled = function(on)
			if on then
				catMod:clean(runService.Heartbeat:Connect(function(dt)
					mod31.StepCatStamina(dt, {
						state = catState,
						localPlayer = lplr,
						entityLib = entitylib,
						hasKit = store.hasKit,
						regenStep = 2,
						maxStamina = 100,
						stepInterval = 0.1,
						drainRate = 5,
						getDrainScale = function()
							return 1
						end,
						isFlightActive = function()
							return slinky.modules.Fly and slinky.modules.Fly.enabled or false
						end,
						publishDisplay = function() end,
						applyAttribute = function() end,
					})
				end))
			end
		end,
		about = "Tracks Cat stamina/pounce readiness during movement abilities.",
	})
	trackedModules.AutoCat = catMod

	-- ------------------------------------------------------------------------
	-- 6. AutoJade ([4516] + [5950] + [1850] + [10065] + [11655])
	-- ------------------------------------------------------------------------
	local jadeState = { locked = false, tool = nil }
	local jadeMod
	local jadeCtx
	jadeMod = minigames:module("AutoJade", {
		label = "Auto Jade",
		tab = "Kits",
		toggled = function(on)
			if not on then
				mod31.SetJadeSlamLock(false, nil, jadeCtx)
			end
		end,
		about = "Equips Jade Hammer and coordinates Jade slam lock state.",
	})
	jadeCtx = {
		state = jadeState,
		jadeMod = jadeMod,
		sharedState = store,
		envInfo = exec,
		replicatedStorage = replicatedStorage,
		resolveModule = resolveModule,
		equipTool = function(tool, delayTime)
			if switchItem then
				switchItem(tool, delayTime)
			end
		end,
		isHoldingItem = function(itemType)
			local hand = store.hand and store.hand.tool
			return hand ~= nil and hand.Name == itemType
		end,
		useJadeSlam = function(itemEntry)
			-- shortcut: actual Jade slam activation uses controller click/activate depending on executor Knit mode
			if bedwars.JadeHammerController and bedwars.JadeHammerController.slam then
				pcall(bedwars.JadeHammerController.slam, bedwars.JadeHammerController, itemEntry)
				return true
			end
			return false
		end,
		getKitCooldown = function()
			return os.clock() + 4
		end,
		resolveTarget = function(target)
			return target
		end,
	}
	trackedModules.AutoJade = jadeMod

	-- ------------------------------------------------------------------------
	-- 7. SummonerClaw ([5600] + [10750] + [16232] + [10595])
	-- ------------------------------------------------------------------------
	local clawMod, clawSelectedOnlyToggle, clawMouseOnlyToggle
	clawMod = minigames:module("SummonerClaw", {
		label = "Summoner Claw",
		tab = "Kits",
		about = "Configures Summoner Claw activation rules for Killaura/Scaffold checks.",
	})
	clawSelectedOnlyToggle = clawMod:toggle("Selected Only", { default = false })
	clawMouseOnlyToggle = clawMod:toggle("Mouse Only", { default = false })
	local clawCtx = {
		localPlayer = lplr,
		userInputService = inputService,
		handState = store,
		selectedOnlyToggle = clawSelectedOnlyToggle,
		mouseOnlyToggle = clawMouseOnlyToggle,
		findClawInInventory = function()
			return mod31.FindClawInInventory(store)
		end,
		isBlocked = function()
			return slinky.menuOpen == true
		end,
	}
	trackedModules.SummonerClaw = clawMod

	-- ------------------------------------------------------------------------
	-- 8. SpiritBridge ([12078] + [7744] + [13605])
	-- ------------------------------------------------------------------------
	local spiritBridgeState = {}
	local spiritBridgeMod, bridgeModeDropdown, bridgeDelaySlider
	local spiritBridgeCtx

	spiritBridgeMod = minigames:module("SpiritBridge", {
		label = "Spirit Bridge",
		tab = "Kits",
		about = "Equips and fires Spirit Bridge in Hotbar or Silent mode.",
	})
	bridgeModeDropdown = spiritBridgeMod:dropdown("Equip Mode", {
		choices = { "Hotbar", "Silent" },
		default = "Hotbar",
	})
	bridgeDelaySlider = spiritBridgeMod:slider("Switch Delay", { min = 0, max = 0.5, default = 0.05, decimal = 100, suffix = "s" })
	spiritBridgeCtx = {
		state = spiritBridgeState,
		equipModeSetting = bridgeModeDropdown,
		switchDelaySlider = bridgeDelaySlider,
		itemClaim = itemClaim,
		handState = store,
		bedwars = bedwars,
		localPlayer = lplr,
		findHotbarSlot = findHotbarSlot,
		selectHotbarSlot = selectHotbarSlot,
		equipTool = function(tool, delayTime)
			if switchItem then
				switchItem(tool, delayTime)
			end
		end,
		resolveAim = function(target)
			return typeof(target) == "Instance" and target.Position or target
		end,
		bridgeHelper = {
			holding = function(itemType, entry)
				local hand = store.hand and store.hand.tool
				return hand ~= nil and (hand == entry.tool or hand.Name == itemType)
			end,
			fire = function(_, itemType, projName, aimPos)
				local remote = remotes and remotes.FireProjectile and bedwars.Client and bedwars.Client:Get(remotes.FireProjectile)
				if not remote then
					return false
				end
				pcall(remote.CallServer, remote, itemType, projName, aimPos)
				return true
			end,
		},
	}
	trackedModules.SpiritBridge = spiritBridgeMod

	-- ------------------------------------------------------------------------
	-- 9. HarvestableCrop / Nugget Tracker ([1646] + [1840])
	-- ------------------------------------------------------------------------
	local cropMod, nuggetToggle
	local cropCtx = {
		collectionService = collectionService,
		nuggetToggle = nil,
		blockToggles = {},
		tagsByInst = {},
		pendingByKind = {},
		blockSpecs = {},
		displayNames = {},
		stageTracked = {},
		keepStaticTag = {},
		onNugget = function() end,
		getMinCropStage = function()
			return 3
		end,
		createTag = function()
			return nil
		end,
		attachTag = function()
			return false
		end,
		recheckBlock = function() end,
		isOwnPlacedBlock = function(inst)
			return inst:GetAttribute("PlacedByUserId") == lplr.UserId
		end,
		removeBlock = function() end,
		createBlockTag = function()
			return nil
		end,
		ensureTheme = function() end,
		applyFrameStyle = function() end,
		setTagLabel = function()
			return nil
		end,
		setTagCounter = function()
			return nil
		end,
	}

	cropMod = minigames:module("CropNuggetTracker", {
		label = "Crop & Nugget Tracker",
		tab = "Kits",
		toggled = function(on)
			if on then
				cropMod:clean(Workspace.DescendantAdded:Connect(function(inst)
					mod31.ProcessTrackedCropOrNugget(inst, cropCtx)
				end))
			end
		end,
		about = "Watches HarvestableCrop stages and Nugget drops for ESP tagging.",
	})
	nuggetToggle = cropMod:toggle("Track Nuggets", { default = true })
	cropCtx.nuggetToggle = nuggetToggle
	cropCtx.trackerMod = cropMod
	trackedModules.CropNuggetTracker = cropMod

	return {
		modules = trackedModules,
		CanUseCatPounce = function()
			return mod31.CanUseCatPounce(bedwars)
		end,
		CollectDrills = function(extraDrills, collectFn)
			return mod31.CollectDrills(extraDrills or {}, {
				bedwars = bedwars,
				collectDrill = collectFn,
			})
		end,
		IsSummonerKit = function()
			return mod31.IsSummonerKit(bedwars, lplr)
		end,
		GetActiveSummonerClaw = function()
			return mod31.GetActiveSummonerClaw(clawCtx)
		end,
		UseSpiritBridge = function(itemEntry, targetArg, aimFallback)
			return mod31.UseSpiritBridge(itemEntry, targetArg, aimFallback, spiritBridgeCtx)
		end,
		GetActiveBridgeWalker = function(bridgeId)
			return mod31.GetActiveBridgeWalker(bedwars, bridgeId)
		end,
		OnSpiritBridgeCreated = function(data)
			return mod31.OnSpiritBridgeCreated(data, spiritBridgeCtx)
		end,
		GetJadeBalance = function()
			return mod31.GetJadeBalance(jadeCtx)
		end,
		ResolveBountyUpgradeReward = function(tier)
			return mod31.ResolveBountyUpgradeReward(tier, bountyCtx)
		end,
		GetLocalBountyTarget = function()
			return mod31.GetLocalBountyTarget(bedwars)
		end,
	}
end

local function Wire(bedwarsFrame, mod30Override, mod31Override)
	local frame = bedwarsFrame or shared.bedwars
	assert(type(frame) == "table" and type(frame.slinky) == "table", "shared.bedwars frame with slinky is required")
	local mod30 = mod30Override or loadModuleFallback("./30_movement_antidebuff_shop")
	local mod31 = mod31Override or loadModuleFallback("./31_kit_automations")
	assert(type(mod30) == "table" and type(mod31) == "table", "30_movement_antidebuff_shop and 31_kit_automations are required")

	local movementResult = WireMovementAntiDebuffShop(frame, mod30, mod31)
	local kitsResult = WireKitAutomations(frame, mod31)
	return {
		movement = movementResult,
		kits = kitsResult,
	}
end

local function SelfCheck(mod30, mod31)
	local required30 = {
		"SampleEntityMovement",
		"StepAutoClutch",
		"IsAboveCloudEnchantVoid",
		"SimulateTrajectory",
		"SampleTrajectoryAt",
		"FilterStatusEffectPacket",
		"WatchDebuffAttributes",
		"ExecuteBlockIn",
		"RunAutoFortifyBeds",
		"WatchChestsAndObserved",
		"RunAutoFish",
		"FindNearestShopOrBlackMarket",
		"GetShopItemMeta",
		"CanAffordShopItem",
	}
	for _, key in required30 do
		assert(type(mod30[key]) == "function", "missing mod30 export: " .. key)
	end
	local required31 = {
		"OnVestaAttackDamage",
		"RunAutoVesta",
		"OnBountyStatsChanged",
		"OnBountyDamageEvent",
		"OnBountyTargetChanged",
		"GetTinkerMaxShield",
		"StepAutoTinker",
		"RunAutoEvelynn",
		"CanUseCatPounce",
		"SetJadeSlamLock",
		"CollectDrills",
		"CanCastBobberIntoWater",
		"GetActiveSummonerClaw",
		"UseSpiritBridge",
		"ProcessTrackedCropOrNugget",
	}
	for _, key in required31 do
		assert(type(mod31[key]) == "function", "missing mod31 export: " .. key)
	end
	return true
end

return {
	WireMovementAntiDebuffShop = WireMovementAntiDebuffShop,
	WireKitAutomations = WireKitAutomations,
	Wire = Wire,
	SelfCheck = SelfCheck,
}
