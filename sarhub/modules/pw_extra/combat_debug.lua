-- SarHub Combat Debug module (Utility tab): snapshots BedWars combat hooks/remotes and captures 8s of live traffic.
-- Exposes: return { Init = function(ctx) ... end }

local Players = game:GetService("Players")

local CombatDebugMod = {}

local COMBAT_REMOTE_HINTS = {
	"proj", "sword", "hit", "shoot", "fire", "launch", "bow",
	"setinv", "ground", "damage", "attack", "throw", "swing",
}

local function matchesCombatRemote(name)
	if type(name) ~= "string" then
		return false
	end
	local lower = name:lower()
	for _, kw in ipairs(COMBAT_REMOTE_HINTS) do
		if lower:find(kw, 1, true) then
			return true
		end
	end
	return false
end

local function fmtVal(v, depth)
	depth = depth or 0
	local tv = typeof(v)
	if tv == "Vector3" then
		return string.format("vec(%.1f,%.1f,%.1f|%.1f)", v.X, v.Y, v.Z, v.Magnitude)
	elseif tv == "CFrame" then
		local p = v.Position
		return string.format("cf(%.1f,%.1f,%.1f)", p.X, p.Y, p.Z)
	elseif tv == "Instance" then
		return v.Name .. "<" .. v.ClassName .. ">"
	elseif tv == "table" then
		if depth >= 1 then
			return "{...}"
		end
		local parts = {}
		local n = 0
		for k, val in pairs(v) do
			n = n + 1
			if n > 5 then
				table.insert(parts, "...")
				break
			end
			table.insert(parts, tostring(k) .. "=" .. fmtVal(val, depth + 1))
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	elseif tv == "string" then
		return string.format("%q", #v > 40 and (v:sub(1, 37) .. "...") or v)
	elseif tv == "number" then
		return string.format("%.3g", v)
	end
	return tostring(v)
end

local function serializeArgs(args)
	if type(args) ~= "table" then
		return ""
	end
	local n = args.n or #args
	local out = {}
	for i = 1, math.min(n, 8) do
		table.insert(out, fmtVal(args[i], 0))
	end
	if n > 8 then
		table.insert(out, "...(" .. tostring(n) .. ")")
	end
	return table.concat(out, ", ")
end

local function countMapKeys(tbl)
	if type(tbl) ~= "table" then
		return 0
	end
	local n = 0
	for _ in pairs(tbl) do
		n = n + 1
	end
	return n
end

local function installObserverHookIfNeeded()
	if shared.__SarHub_SilentAim_MetaInstalled or shared.__SarHub_DebugCapture_MetaInstalled then
		return true
	end
	if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
		return false
	end
	shared.__SarHub_DebugCapture_MetaInstalled = true
	local oldNamecall
	local function spyHook(self, ...)
		if shared.__SarHub_SilentAim_MetaInstalled then
			return oldNamecall(self, ...)
		end
		local dbg = shared.__SarHub_DebugCapture
		if type(dbg) == "table" and dbg.active and type(dbg.onEvent) == "function" and typeof(self) == "Instance" then
			local method = getnamecallmethod()
			if method == "FireServer" or method == "InvokeServer" then
				pcall(dbg.onEvent, "remote", {
					remote = self.Name,
					method = method,
					redirected = false,
					args = table.pack(...),
				})
			end
		end
		return oldNamecall(self, ...)
	end
	oldNamecall = hookmetamethod(game, "__namecall", newcclosure and newcclosure(spyHook) or spyHook)
	return true
end

function CombatDebugMod.Init(ctx)
	if type(ctx) ~= "table" or type(ctx.slinky) ~= "table" then
		return
	end
	local slinky = ctx.slinky
	local utilCat = slinky.categories and slinky.categories.Utility
	if not utilCat or (slinky.modules and slinky.modules["CombatDebug"]) then
		return
	end

	local log = ctx.log
	local captureGen = 0
	local maxEvents = 80
	local eventCount = 0

	shared.__SarHub_DebugCapture = shared.__SarHub_DebugCapture or { active = false, onEvent = nil }

	local function emit(tag, msg)
		local line = "[CombatDebug][" .. tag .. "] " .. tostring(msg)
		print(line)
		if type(log) == "table" and type(log.logMsg) == "function" then
			log.logMsg("DBG", "CombatDebug:" .. tag, tostring(msg))
		end
	end

	local function snapshotSummary()
		local bedwars = ctx.bedwars or {}
		local probed = ctx.probed or {}
		local store = ctx.store or {}
		local projCtrl = rawget(bedwars, "ProjectileController") or bedwars.ProjectileController
		local lplr = ctx.lplr or Players.LocalPlayer
		local handObj = lplr and lplr.Character and lplr.Character:FindFirstChild("HandInvItem")
		local liveHand = handObj and handObj.Value and handObj.Value.Name or (store.hand and store.hand.itemType) or "none"
		local nmFolder = probed.NetManaged or bedwars.NetManaged
		local netOk = nmFolder and {
			ProjFire = nmFolder:FindFirstChild("ProjectileFire") ~= nil,
			ProjHit = nmFolder:FindFirstChild("ProjectileHit") ~= nil,
			SwordHit = nmFolder:FindFirstChild("SwordHit") ~= nil,
		} or {}
		local sa = shared.__SarHub_SilentAim or {}

		emit("SNAP", string.format(
			"live=%s hookmeta=%s getnc=%s saMeta=%s dbgMeta=%s",
			tostring(probed.isLiveMatch),
			tostring(type(hookmetamethod) == "function"),
			tostring(type(getnamecallmethod) == "function"),
			tostring(shared.__SarHub_SilentAim_MetaInstalled == true),
			tostring(shared.__SarHub_DebugCapture_MetaInstalled == true)
		))
		emit("SNAP", string.format(
			"Knit=%s ProjCtrl=%s calc=%s launch=%s charge=%s",
			tostring(bedwars.Knit ~= nil),
			tostring(type(projCtrl) == "table"),
			tostring(type(projCtrl) == "table" and type(projCtrl.calculateImportantLaunchValues)),
			tostring(type(projCtrl) == "table" and type(projCtrl.launchProjectile)),
			tostring(type(projCtrl) == "table" and type(projCtrl.getChargeTime))
		))
		emit("SNAP", string.format(
			"Meta(Item=%d Proj=%d Kit=%d) Net(PF=%s PH=%s SH=%s) Hand=%s SA(act=%s pred=%s hook=%s)",
			countMapKeys(bedwars.ItemMeta),
			countMapKeys(bedwars.ProjectileMeta),
			countMapKeys(bedwars.BedwarsKitMeta),
			tostring(netOk.ProjFire),
			tostring(netOk.ProjHit),
			tostring(netOk.SwordHit),
			tostring(liveHand),
			tostring(sa.active == true),
			tostring(sa.predicted == true),
			tostring(sa.lastHookKind)
		))
	end

	local function stopCapture(gen)
		if gen and gen ~= captureGen then
			return
		end
		local dbg = shared.__SarHub_DebugCapture
		if type(dbg) == "table" then
			dbg.active = false
			dbg.onEvent = nil
		end
		emit("DONE", string.format("capture finished (%d events logged)", eventCount))
		if slinky.notify then
			slinky:notify("Combat Debug", "Capture finished (" .. tostring(eventCount) .. " events).", 4)
		end
	end

	local function startCapture(seconds)
		seconds = tonumber(seconds) or 8
		captureGen = captureGen + 1
		local myGen = captureGen
		eventCount = 0

		installObserverHookIfNeeded()
		emit("START", string.format("capturing combat/projectile traffic for %ds...", seconds))
		snapshotSummary()

		local dbg = shared.__SarHub_DebugCapture
		dbg.active = true
		dbg.onEvent = function(kind, data)
			if not dbg.active or eventCount >= maxEvents then
				return
			end
			if kind == "remote" and type(data) == "table" then
				if not matchesCombatRemote(data.remote) then
					return
				end
				eventCount = eventCount + 1
				emit("RPC", string.format(
					"%s.%s redir=%s [%s]",
					tostring(data.remote),
					tostring(data.method),
					tostring(data.redirected == true),
					serializeArgs(data.args)
				))
			elseif kind == "projCtrl" and type(data) == "table" then
				eventCount = eventCount + 1
				emit("CTRL", string.format(
					"%s item=%s redir=%s full=%s spd=%s vMul=%s",
					tostring(data.fn),
					tostring(data.itemType),
					tostring(data.redirected),
					tostring(data.fullCharge),
					tostring(data.speed),
					tostring(data.velocityMult)
				))
			end
		end

		if slinky.notify then
			slinky:notify("Combat Debug", "Capturing for " .. tostring(seconds) .. "s — shoot/swing now.", seconds)
		end
		task.delay(seconds, function()
			stopCapture(myGen)
		end)
	end

	local function copyLogAction()
		snapshotSummary()
		local copied = false
		if type(log) == "table" and type(log.copyToClipboard) == "function" then
			local ok = pcall(log.copyToClipboard)
			copied = ok
		end
		local path = (type(log) == "table" and log.state and log.state.logPath) or "pistonware_clean_logs/"
		if slinky.notify then
			slinky:notify(
				"Combat Debug",
				(copied and "Copied debug log to clipboard (" or "Logged summary to ") .. tostring(path) .. ")",
				5
			)
		end
	end

	local mod = utilCat:module("CombatDebug", {
		about = "Captures BedWars projectile/sword traffic & snapshots combat hooks.",
		default = false,
		toggled = function(on)
			if on then
				startCapture(8)
			else
				captureGen = captureGen + 1
				local dbg = shared.__SarHub_DebugCapture
				if type(dbg) == "table" then
					dbg.active = false
					dbg.onEvent = nil
				end
			end
		end,
	})

	if type(slinky.clean) == "function" then
		slinky:clean(function()
			captureGen = captureGen + 1
			local dbg = shared.__SarHub_DebugCapture
			if type(dbg) == "table" then
				dbg.active = false
				dbg.onEvent = nil
			end
		end)
	end

	if type(mod.button) == "function" then
		mod:button("Capture 8s", {
			about = "Snapshots hooks/metas and records combat remotes for 8 seconds.",
			callback = function()
				startCapture(8)
			end,
		})
		mod:button("Copy Debug Log", {
			about = "Writes snapshot + copies full SarHub session log to clipboard.",
			callback = function()
				copyLogAction()
			end,
		})
	else
		mod:toggle("Capture 8s", {
			default = false,
			toggled = function(on)
				if on then startCapture(8) end
			end,
		})
		mod:toggle("Copy Debug Log", {
			default = false,
			toggled = function(on)
				if on then copyLogAction() end
			end,
		})
	end
end

return CombatDebugMod
