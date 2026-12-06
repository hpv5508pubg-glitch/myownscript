-- Live BedWars TS/Knit probing + clean sandbox fallbacks + RunLoops/CollectionWatcher.
local CollectionService = game:GetService("CollectionService")
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = select(2, pcall(function() return game:GetService("VirtualInputManager") end))
local Workspace = game:GetService("Workspace")

local bridge = {}

function bridge.createSignal(log)
	local listeners = {}
	local sig = {}
	function sig:Connect(fn)
		table.insert(listeners, fn)
		return {
			Disconnect = function()
				local idx = table.find(listeners, fn)
				if idx then table.remove(listeners, idx) end
			end,
		}
	end
	function sig:Once(fn)
		local conn
		conn = self:Connect(function(...)
			if conn then conn.Disconnect() end
			return fn(...)
		end)
		return conn
	end
	function sig:Wait()
		local thread = coroutine.running()
		self:Once(function(...)
			task.spawn(thread, ...)
		end)
		return coroutine.yield()
	end
	function sig:Fire(...)
		for _, fn in ipairs(table.clone(listeners)) do
			local ok, err = xpcall(fn, log.withTrace, ...)
			if not ok then
				log.logMsg("ERR", "Signal", tostring(err))
			end
		end
	end
	return { Event = sig, Fire = function(_, ...) sig:Fire(...) end }
end

function bridge.createCollectionWatcher(tags, moduleObj, customAdd, customRemove)
	local tagList = typeof(tags) ~= "table" and { tags } or tags
	local objs, conns = {}, {}
	for _, tag in ipairs(tagList) do
		table.insert(conns, CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst)
			if customAdd then customAdd(objs, inst, tag); return end
			table.insert(objs, inst)
		end))
		table.insert(conns, CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
			if customRemove then customRemove(objs, inst, tag); return end
			local idx = table.find(objs, inst)
			if idx then table.remove(objs, idx) end
		end))
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do
			if customAdd then customAdd(objs, inst, tag) else table.insert(objs, inst) end
		end
	end
	local function cleanFunc(self)
		for _, conn in ipairs(conns) do pcall(function() conn:Disconnect() end) end
		table.clear(conns)
		table.clear(objs)
		if type(self) == "table" then table.clear(self) end
	end
	if moduleObj and type(moduleObj.clean) == "function" then
		pcall(moduleObj.clean, moduleObj, cleanFunc)
	end
	return objs, cleanFunc
end

function bridge.createRunLoops(slinky, log)
	local loops = { RenderStepTable = {}, StepTable = {}, HeartTable = {} }
	local function wrap(kind, name, fn)
		return function(...)
			local ok, err = xpcall(fn, log.withTrace, ...)
			if not ok then
				local key = kind .. ":" .. tostring(name) .. ":" .. tostring(err):sub(1, 100)
				local now = os.clock()
				if (now - (log.state.seenLoopErrAt[key] or 0)) >= 3 then
					log.state.seenLoopErrAt[key] = now
					log.logMsg("ERR", "Loop:" .. tostring(name), tostring(err))
				end
			end
		end
	end
	function loops:BindToRenderStep(name, fn)
		if self.RenderStepTable[name] == nil then
			self.RenderStepTable[name] = RunService.RenderStepped:Connect(wrap("RenderStepped", name, fn))
		end
	end
	function loops:UnbindFromRenderStep(name)
		local c = self.RenderStepTable[name]
		if c then pcall(function() c:Disconnect() end); self.RenderStepTable[name] = nil end
	end
	function loops:BindToStepped(name, fn)
		if self.StepTable[name] == nil then
			self.StepTable[name] = RunService.Stepped:Connect(wrap("Stepped", name, fn))
		end
	end
	function loops:UnbindFromStepped(name)
		local c = self.StepTable[name]
		if c then pcall(function() c:Disconnect() end); self.StepTable[name] = nil end
	end
	function loops:BindToHeartbeat(name, fn)
		if self.HeartTable[name] == nil then
			self.HeartTable[name] = RunService.Heartbeat:Connect(wrap("Heartbeat", name, fn))
		end
	end
	function loops:UnbindFromHeartbeat(name)
		local c = self.HeartTable[name]
		if c then pcall(function() c:Disconnect() end); self.HeartTable[name] = nil end
	end
	slinky:clean(function()
		for _, map in ipairs({ loops.RenderStepTable, loops.StepTable, loops.HeartTable }) do
			for k, conn in pairs(map) do
				pcall(function() conn:Disconnect() end)
				map[k] = nil
			end
		end
	end)
	return loops
end

function bridge.probeLiveBedwars(safeRequire)
	local lplr = Players.LocalPlayer
	local tsFolder = ReplicatedStorage:FindFirstChild("TS")
	local probed = { isLiveMatch = false }
	if not tsFolder then return probed end

	local remotesMod = safeRequire(tsFolder:FindFirstChild("remotes"))
	local itemMetaMod = safeRequire(tsFolder:FindFirstChild("item") and tsFolder.item:FindFirstChild("item-meta"))
	local projMetaMod = safeRequire(tsFolder:FindFirstChild("projectile") and tsFolder.projectile:FindFirstChild("projectile-meta"))
	local invUtilMod = safeRequire(tsFolder:FindFirstChild("inventory") and tsFolder.inventory:FindFirstChild("inventory-util"))
	local kitMetaMod = safeRequire(tsFolder:FindFirstChild("games") and tsFolder.games:FindFirstChild("bedwars")
		and tsFolder.games.bedwars:FindFirstChild("kit") and tsFolder.games.bedwars.kit:FindFirstChild("bedwars-kit-meta"))
	local combatConstMod = safeRequire(tsFolder:FindFirstChild("combat") and tsFolder.combat:FindFirstChild("combat-constant"))
	local bowConstMod = safeRequire(tsFolder:FindFirstChild("item") and tsFolder.item:FindFirstChild("bow-constants"))
	local entityUtilMod = safeRequire(tsFolder:FindFirstChild("entity") and tsFolder.entity:FindFirstChild("entity-util"))
	local ps = lplr and lplr:FindFirstChild("PlayerScripts")
	local psTs = ps and ps:FindFirstChild("TS")
	local clientStoreMod = psTs and safeRequire(psTs:FindFirstChild("ui") and psTs.ui:FindFirstChild("store"))
	local syncEventsMod = psTs and safeRequire(psTs:FindFirstChild("client-sync-events"))
	local rbxInclude = ReplicatedStorage:FindFirstChild("rbxts_include")
	local nodeMods = rbxInclude and rbxInclude:FindFirstChild("node_modules")
	local easyGames = nodeMods and nodeMods:FindFirstChild("@easy-games")
	local blockEngMod = easyGames and safeRequire(easyGames:FindFirstChild("block-engine") and easyGames["block-engine"]:FindFirstChild("out"))
	local blockPlacerMod = easyGames and safeRequire(easyGames:FindFirstChild("block-engine") and easyGames["block-engine"]:FindFirstChild("out")
		and easyGames["block-engine"].out:FindFirstChild("client")
		and easyGames["block-engine"].out.client:FindFirstChild("placement")
		and easyGames["block-engine"].out.client.placement:FindFirstChild("block-placer"))
	local knitMod = easyGames and safeRequire(easyGames:FindFirstChild("knit") and easyGames.knit:FindFirstChild("src")
		and easyGames.knit.src:FindFirstChild("Knit") and easyGames.knit.src.Knit:FindFirstChild("KnitClient"))

	probed.Client = remotesMod and remotesMod.default and remotesMod.default.Client or nil
	probed.NetManaged = (nodeMods and nodeMods:FindFirstChild("@rbxts") and nodeMods["@rbxts"]:FindFirstChild("net")
		and nodeMods["@rbxts"].net:FindFirstChild("out") and nodeMods["@rbxts"].net.out:FindFirstChild("_NetManaged")) or nil
	probed.ItemMeta = itemMetaMod and itemMetaMod.items or nil
	probed.ProjectileMeta = projMetaMod and projMetaMod.ProjectileMeta or nil
	probed.BedwarsKitMeta = kitMetaMod and kitMetaMod.BedwarsKitMeta or nil
	probed.InvUtil = invUtilMod and invUtilMod.InventoryUtil or nil
	probed.CombatConstant = combatConstMod and combatConstMod.CombatConstant or nil
	probed.BowConstantsTable = bowConstMod and (bowConstMod.BowConstants or bowConstMod) or nil
	probed.EntityUtil = entityUtilMod and entityUtilMod.EntityUtil or nil
	probed.Store = clientStoreMod and clientStoreMod.ClientStore or nil
	probed.SyncEvents = syncEventsMod and syncEventsMod.ClientSyncEvents or nil
	probed.BlockEngine = blockEngMod and blockEngMod.BlockEngine or nil
	probed.BlockPlacer = blockPlacerMod and blockPlacerMod.BlockPlacer or nil
	probed.Knit = knitMod
	probed.isLiveMatch = type(probed.ItemMeta) == "table" and probed.Client ~= nil
	return probed
end

function bridge.buildRuntimeContext(opts)
	local slinky = opts.slinky
	local identity = opts.identity
	local log = opts.log
	local lplr = Players.LocalPlayer
	local probed = bridge.probeLiveBedwars(identity.safeRequire)

	local remotes = {
		AttackEntity = "SwordHit",
		EquipItem = "SetInvItem",
		FireProjectile = "ProjectileFire",
		GroundHit = "GroundHit",
		ConsumeItem = "ConsumeItem",
		HarvestCrop = "CropHarvest",
		SummonerClawAttack = "SummonerClawAttackRequest",
		PickupItem = "PickupItemDrop",
	}

	local store = {
		matchState = 1,
		hand = nil,
		tools = {},
		selectedHand = nil,
		attackReach = 0,
		attackReachUpdate = 0,
		KillauraTarget = nil,
		inventory = { inventory = { items = {}, armor = {} } },
		AutoBank = { GetAvailable = function() return {} end },
		handHeld = function() return false end,
		hasKit = function() return false end,
		blockPlacer = (function()
			if not (probed.BlockPlacer and probed.BlockEngine) then return nil end
			local ok, placer = pcall(function() return probed.BlockPlacer.new(probed.BlockEngine, "wool_white") end)
			identity.restoreIdentity(8)
			return ok and placer or nil
		end)(),
	}

	local function inferToolType(itemType, meta)
		if type(meta) == "table" then
			if meta.sword then return "sword" end
			if meta.block then return "block" end
			if meta.projectileSource then return "bow" end
			if meta.breakBlock then return "pickaxe" end
		end
		if type(itemType) == "string" then
			if itemType:find("sword") or itemType:find("blade") or itemType:find("scythe") or itemType:find("dagger") then
				return "sword"
			end
			if itemType:find("wool") or itemType:find("stone") or itemType:find("wood") or itemType:find("ceramic") then
				return "block"
			end
		end
		return "other"
	end

	local function buildToolEntry(raw)
		if raw == nil then return nil end
		local toolInst = (type(raw) == "table" and raw.tool) or (typeof(raw) == "Instance" and raw) or nil
		local itemType = (type(raw) == "table" and raw.itemType) or (toolInst and toolInst.Name) or nil
		if type(itemType) ~= "string" or itemType == "" then return nil end
		local meta = probed.ItemMeta and probed.ItemMeta[itemType] or nil
		local toolType = (type(raw) == "table" and raw.toolType) or inferToolType(itemType, meta)
		return {
			tool = toolInst,
			toolType = toolType,
			itemType = itemType,
			amount = (type(raw) == "table" and raw.amount) or 1,
			meta = meta,
		}
	end

	local function rebuildToolsFromInventory()
		local tools = {}
		local bestSwordDmg = -1
		local items = store.inventory and store.inventory.inventory and store.inventory.inventory.items
		if type(items) == "table" then
			for _, item in pairs(items) do
				local entry = buildToolEntry(item)
				if entry then
					if entry.toolType == "sword" then
						local dmg = (entry.meta and entry.meta.sword and tonumber(entry.meta.sword.damage)) or 0
						if not tools.sword or dmg > bestSwordDmg then
							tools.sword = entry
							bestSwordDmg = dmg
						end
					elseif not tools[entry.toolType] then
						tools[entry.toolType] = entry
					end
				end
			end
		end
		if store.hand and store.hand.toolType == "sword" and not tools.sword then
			tools.sword = store.hand
		end
		store.tools = tools
	end

	local function syncFromClientStore(st)
		if type(st) ~= "table" then return end
		if type(st.Inventory) == "table" then
			local observed = st.Inventory.observedInventory
			if type(observed) == "table" and type(observed.inventory) == "table" then
				if type(observed.inventory.items) ~= "table" then observed.inventory.items = {} end
				if type(observed.inventory.armor) ~= "table" then observed.inventory.armor = {} end
				store.inventory = observed
				store.hand = buildToolEntry(observed.inventory.hand)
			elseif type(st.Inventory.inventory) == "table" then
				if type(st.Inventory.inventory.items) ~= "table" then st.Inventory.inventory.items = {} end
				if type(st.Inventory.inventory.armor) ~= "table" then st.Inventory.inventory.armor = {} end
				store.inventory = st.Inventory
				store.hand = buildToolEntry(st.Inventory.inventory.hand)
			else
				store.inventory = { inventory = { items = {}, armor = {} } }
				store.hand = nil
			end
			rebuildToolsFromInventory()
		end
		if st.Game and st.Game.matchState ~= nil then
			store.matchState = st.Game.matchState
		end
	end

	if probed.Store and type(probed.Store.getState) == "function" then
		local okSt, st = pcall(function() return probed.Store:getState() end)
		if okSt then syncFromClientStore(st) end
		if probed.Store.changed and type(probed.Store.changed.connect) == "function" then
			local okConn, conn = pcall(function()
				return probed.Store.changed:connect(syncFromClientStore)
			end)
			if okConn and conn then
				slinky:clean(function() pcall(function() conn:disconnect() end) end)
			end
		end
	end

	local function resolveNetManaged(remoteName)
		local folder = probed.NetManaged
		if not folder then
			local rbx = ReplicatedStorage:FindFirstChild("rbxts_include")
			local nm = rbx and rbx:FindFirstChild("node_modules")
			local rb = nm and nm:FindFirstChild("@rbxts")
			local net = rb and rb:FindFirstChild("net")
			local out = net and net:FindFirstChild("out")
			folder = out and out:FindFirstChild("_NetManaged")
			if folder then probed.NetManaged = folder end
		end
		if not folder or type(remoteName) ~= "string" then return nil end
		local inst = folder:FindFirstChild(remoteName)
		if not inst then
			for sub in remoteName:gmatch("[^/]+") do
				inst = (inst or folder):FindFirstChild(sub)
				if not inst then break end
			end
		end
		return inst
	end

	local fallbackClient = {
		Get = function(_, remoteName)
			local inst = resolveNetManaged(remoteName)
			if inst then
				return {
					instance = inst,
					SendToServer = function(_, ...)
						if inst:IsA("RemoteFunction") then
							return inst:InvokeServer(...)
						end
						return inst:FireServer(...)
					end,
					CallServer = function(_, ...)
						if inst:IsA("RemoteFunction") then
							return inst:InvokeServer(...)
						end
						return inst:FireServer(...)
					end,
					CallServerAsync = function(_, ...)
						if inst:IsA("RemoteFunction") then
							return inst:InvokeServer(...)
						end
						return inst:FireServer(...)
					end,
				}
			end
			return {
				SendToServer = function() log.logMsg("INFO", "MockRemote", "Send(" .. tostring(remoteName) .. ")") end,
				CallServer = function() return nil end,
				CallServerAsync = function() return nil end,
			}
		end,
	}

	local bedwars = setmetatable({
		ItemMeta = probed.ItemMeta or {},
		ProjectileMeta = probed.ProjectileMeta or {},
		BedwarsKitMeta = probed.BedwarsKitMeta or {},
		CombatConstant = probed.CombatConstant,
		BowConstantsTable = probed.BowConstantsTable,
		EntityUtil = probed.EntityUtil,
		NetManaged = probed.NetManaged,
		ResolveNetManaged = resolveNetManaged,
		Client = probed.Client or fallbackClient,
		Store = probed.Store or { getState = function() return store end, changed = bridge.createSignal(log), dispatch = function() end },
		ClientSyncEvents = probed.SyncEvents,
		Knit = probed.Knit,
		BlockController = probed.BlockEngine or {
			getBlockPosition = function(_, pos)
				return Vector3.new(math.round(pos.X / 3), math.round(pos.Y / 3), math.round(pos.Z / 3))
			end,
			getStore = function()
				return { getBlockAt = function() return nil end }
			end,
		},
		getIcon = function(item, showinv)
			local meta = type(item) == "table" and probed.ItemMeta and probed.ItemMeta[item.itemType]
			return (meta and showinv and meta.image) or ""
		end,
		getInventory = function(plr)
			if probed.InvUtil and type(probed.InvUtil.getInventory) == "function" then
				local ok, res = pcall(probed.InvUtil.getInventory, plr or lplr)
				if ok and type(res) == "table" then return res end
			end
			return { items = {}, armor = {} }
		end,
	}, {
		__index = function(self, ind)
			if not probed.Knit then
				local rbx = ReplicatedStorage:FindFirstChild("rbxts_include")
				local nm = rbx and rbx:FindFirstChild("node_modules")
				local eg = nm and nm:FindFirstChild("@easy-games")
				local knitMod = eg and identity.safeRequire(eg:FindFirstChild("knit") and eg.knit:FindFirstChild("src")
					and eg.knit.src:FindFirstChild("Knit") and eg.knit.src.Knit:FindFirstChild("KnitClient"))
				if knitMod then
					probed.Knit = knitMod
					rawset(self, "Knit", knitMod)
				end
			end
			local ctrls = probed.Knit and probed.Knit.Controllers
			local ctrl = type(ctrls) == "table" and ctrls[ind] or nil
			if ctrl ~= nil then
				rawset(self, ind, ctrl)
				return ctrl
			end
			if ind == "ProjectileController" then
				local ps = lplr and lplr:FindFirstChild("PlayerScripts")
				local psTs = ps and ps:FindFirstChild("TS")
				local ctrlsDir = psTs and psTs:FindFirstChild("controllers")
				local globalDir = ctrlsDir and ctrlsDir:FindFirstChild("global")
				local combatDir = globalDir and globalDir:FindFirstChild("combat")
				local projDir = (combatDir and combatDir:FindFirstChild("projectile")) or (globalDir and globalDir:FindFirstChild("projectile"))
				local projMod = projDir and identity.safeRequire(projDir:FindFirstChild("projectile-controller"))
				local resolved = type(projMod) == "table" and (projMod.ProjectileController or projMod.default or projMod) or nil
				if type(resolved) == "table" and (type(resolved.calculateImportantLaunchValues) == "function" or type(resolved.launchProjectile) == "function") then
					rawset(self, ind, resolved)
					return resolved
				end
				return nil
			end
			if ind == "FishingMinigameController" then
				return { startMinigame = function() end }
			end
			if ind == "SwordController" then
				local fallbackCtrl = {
					lastSwing = 0,
					lastAttack = 0,
					sendServerRequest = function(_, target, chargeRatio, options)
						local char = lplr and lplr.Character
						local cam = Workspace.CurrentCamera
						local handTool = store.hand and store.hand.tool
						if not (char and char.PrimaryPart and target and handTool) then return false end
						local remote = self.Client and self.Client:Get(remotes.AttackEntity)
						if not remote or type(remote.SendToServer) ~= "function" then return false end
						local raycast
						if type(options) == "table" and options.rayDirection and cam then
							raycast = { cameraPosition = { value = cam.CFrame.Position }, cursorDirection = { value = options.rayDirection } }
						end
						local swingStart = type(options) == "table" and options.swingStartTime or nil
						remote:SendToServer({
							weapon = handTool,
							entityInstance = target,
							validate = {
								raycast = raycast,
								targetPosition = { value = target:GetPivot().Position },
								selfPosition = { value = char:GetPivot().Position },
							},
							chargedAttack = { chargeRatio = chargeRatio or 0 },
							timeSinceSwingStart = (swingStart and swingStart ~= 0) and (Workspace:GetServerTimeNow() - swingStart) or nil,
						})
						return true
					end,
					attackEntity = function(ctrlSelf, target, direction, _charge, _effect)
						local now = Workspace:GetServerTimeNow()
						ctrlSelf.lastAttack = now
						ctrlSelf.lastSwing = os.clock()
						return ctrlSelf:sendServerRequest(target, 0, { rayDirection = direction })
					end,
				}
				rawset(self, ind, fallbackCtrl)
				return fallbackCtrl
			end
			return nil
		end,
	})

	local function getItem(itemType)
		local items = store.inventory and store.inventory.inventory and store.inventory.inventory.items
		if type(items) ~= "table" then return nil end
		for slot, item in pairs(items) do
			if item and item.itemType == itemType then return item, slot end
		end
		return nil
	end

	local function getWool()
		local items = store.inventory and store.inventory.inventory and store.inventory.inventory.items
		if type(items) ~= "table" then return nil end
		for _, item in pairs(items) do
			if item and type(item.itemType) == "string" and item.itemType:find("wool") then
				return item.itemType, item.amount
			end
		end
		return nil
	end

	local function switchItem(tool, delayTime)
		delayTime = type(delayTime) == "number" and delayTime or 0.05
		if store.handHeld(tool) then return false end
		local check = lplr and lplr.Character and lplr.Character:FindFirstChild("HandInvItem")
		if check and check.Value ~= tool and tool and tool.Parent ~= nil then
			task.spawn(function()
				pcall(function() bedwars.Client:Get(remotes.EquipItem):CallServerAsync({ hand = tool }) end)
			end)
			check.Value = tool
			if delayTime > 0 then task.wait(delayTime) end
			return true
		end
		return false
	end

	bedwars.placeBlock = function(pos, item)
		if not getItem(item) or not store.blockPlacer then return end
		store.blockPlacer.blockType = item
		local ok, res = pcall(function()
			return store.blockPlacer:placeBlock(bedwars.BlockController:getBlockPosition(pos))
		end)
		if not ok then log.logMsg("ERR", "placeBlock", tostring(res)) end
		return res
	end

	local runtimeCtx = {
		playersService = Players,
		replicatedStorage = ReplicatedStorage,
		runService = RunService,
		inputService = UserInputService,
		httpService = HttpService,
		collectionService = CollectionService,
		lightingService = Lighting,
		tweenService = TweenService,
		virtualInputManager = typeof(VirtualInputManager) == "Instance" and VirtualInputManager or nil,
		coreGui = CoreGui,
		guiService = GuiService,
		slinky = slinky,
		slinkyEvents = {
			EntityDamageEvent = bridge.createSignal(log),
			ProjectileFired = bridge.createSignal(log),
			InventoryChanged = bridge.createSignal(log),
		},
		entitylib = opts.entitylib,
		prediction = opts.prediction,
		Prediction = opts.prediction,
		targetinfo = { Targets = {}, Reset = function() end },
		lplr = lplr,
		gameCamera = Workspace.CurrentCamera,
		bedwars = bedwars,
		remotes = remotes,
		store = store,
		slinkyConnections = {},
		RunLoops = bridge.createRunLoops(slinky, log),
		collection = bridge.createCollectionWatcher,
		uipallet = slinky.libraries.uipallet,
		genv = type(getgenv) == "function" and getgenv() or {},
		requireFn = identity.safeRequire,
		log = log,
		probed = probed,
		modules = opts.modulesMap,
		notif = function(title, text, dur, kind) slinky:notify(title, text, dur, kind) end,
		switchItem = switchItem,
		getItem = getItem,
		getWool = getWool,
		roundPos = function(pos)
			return Vector3.new(math.round(pos.X / 3) * 3, math.round(pos.Y / 3) * 3, math.round(pos.Z / 3) * 3)
		end,
		getPlacedBlock = function(pos)
			if not pos or not bedwars.BlockController then return nil end
			local blockPos = bedwars.BlockController:getBlockPosition(pos)
			return bedwars.BlockController:getStore():getBlockAt(blockPos), blockPos
		end,
		sortmethods = {
			Distance = function(a, b)
				local ea = type(a) == "table" and a.Entity or a
				local eb = type(b) == "table" and b.Entity or b
				return (ea and eb and ea.RootPart and eb.RootPart) and ea.RootPart.Position.Magnitude < eb.RootPart.Position.Magnitude or false
			end,
		},
		exec = {
			Connections = type(getconnections) == "function",
			Teleport = type(queue_on_teleport or queueonteleport) == "function",
			skip = function() return false end,
			hide = function() end,
		},
	}

	return runtimeCtx, probed
end

return bridge
