-- sarhub/ui/wrench_adapter.lua
-- Wraps WrenchHub (guis/newgui.lua / vape) into the SarHub slinky API.

local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")

local NEWGUI_URL = "https://raw.githubusercontent.com/hpv5508pubg-glitch/myownscript/main/guis/newgui.lua"
local LOCAL_PATHS = {
	"guis/newgui.lua",
	"myownscript-repo/guis/newgui.lua",
	"wrenchhub/guis/newgui.lua",
}

local function restoreIdentity()
	if type(setthreadidentity) == "function" then
		pcall(setthreadidentity, 8)
	end
end

local function fetchNewGuiSource()
	if type(readfile) == "function" then
		for _, path in ipairs(LOCAL_PATHS) do
			local exists = true
			if type(isfile) == "function" then
				local okEx, res = pcall(isfile, path)
				exists = okEx and res
			end
			if exists then
				local okR, body = pcall(readfile, path)
				if okR and type(body) == "string" and #body > 0 then
					return body, path
				end
			end
		end
	end
	local okHttp, body = pcall(function()
		return game:HttpGet(NEWGUI_URL, true)
	end)
	if okHttp and type(body) == "string" and #body > 0 and body ~= "404: Not Found" then
		return body, NEWGUI_URL
	end
	return nil, tostring(body)
end

local function ensureProfileFolders()
	if type(isfolder) ~= "function" or type(makefolder) ~= "function" then
		return
	end
	for _, dir in ipairs({ "pistonware", "pistonware/profiles" }) do
		local okEx, exists = pcall(isfolder, dir)
		if not (okEx and exists) then
			pcall(makefolder, dir)
		end
	end
end

local function loadVape()
	restoreIdentity()
	ensureProfileFolders()
	local src, label = fetchNewGuiSource()
	if not src then
		error("[wrench_adapter] Failed to fetch guis/newgui.lua: " .. tostring(label))
	end
	local fn, compileErr = loadstring(src, "=guis/newgui.lua")
	if type(fn) ~= "function" then
		error("[wrench_adapter] Compile error in guis/newgui.lua: " .. tostring(compileErr))
	end
	local okRun, vape = pcall(fn)
	restoreIdentity()
	if not okRun or type(vape) ~= "table" then
		error("[wrench_adapter] Runtime error in guis/newgui.lua: " .. tostring(vape))
	end
	return vape
end

local function parseNameAndProps(nameOrProps, propsMaybe)
	if type(nameOrProps) == "table" then
		local p = nameOrProps
		return tostring(p.name or p.Name or ""), p
	end
	return tostring(nameOrProps or ""), type(propsMaybe) == "table" and propsMaybe or {}
end

local function wrapToggle(vapeMod, nameOrProps, propsMaybe)
	local name, opts = parseNameAndProps(nameOrProps, propsMaybe)
	local defaultVal = opts.default == true
	local cb = opts.toggled or opts.callback
	local wrapper = { enabled = defaultVal, value = defaultVal }
	local vToggle = vapeMod:CreateToggle({
		Name = name,
		Tooltip = opts.about or opts.tooltip,
		Default = defaultVal,
		Function = function(on)
			wrapper.enabled = on
			wrapper.value = on
			if type(cb) == "function" then cb(on) end
		end,
	})
	wrapper._raw = vToggle
	wrapper.row = vToggle and vToggle.Object or nil
	function wrapper:set(on)
		on = on == true
		if vToggle and vToggle.Enabled ~= on and type(vToggle.Toggle) == "function" then
			vToggle:Toggle()
		end
		wrapper.enabled = on
		wrapper.value = on
	end
	return wrapper
end

local function wrapSlider(vapeMod, nameOrProps, propsMaybe)
	local name, opts = parseNameAndProps(nameOrProps, propsMaybe)
	local defaultVal = opts.default or opts.min or 0
	local cb = opts.changed or opts.callback
	local wrapper = { value = defaultVal }
	local vSlider = vapeMod:CreateSlider({
		Name = name,
		Tooltip = opts.about or opts.tooltip,
		Min = opts.min or 0,
		Max = opts.max or 100,
		Default = defaultVal,
		Decimal = opts.decimal or (opts.step and opts.step < 1 and math.floor(1 / opts.step + 0.5)) or 10,
		Suffix = opts.suffix,
		Function = function(val)
			wrapper.value = val
			if type(cb) == "function" then cb(val) end
		end,
	})
	wrapper._raw = vSlider
	wrapper.row = vSlider and vSlider.Object or nil
	function wrapper:set(val)
		if vSlider and type(vSlider.SetValue) == "function" then
			vSlider:SetValue(val)
		end
		wrapper.value = val
	end
	return wrapper
end

local function wrapRange(vapeMod, nameOrProps, propsMaybe)
	local name, opts = parseNameAndProps(nameOrProps, propsMaybe)
	local defMin = opts.defaultMin or opts.min or 0
	local defMax = opts.defaultMax or opts.max or 100
	local cb = opts.changed or opts.callback
	local wrapper = {
		min = defMin,
		max = defMax,
		minvalue = defMin,
		maxvalue = defMax,
		valueMin = defMin,
		valueMax = defMax,
	}
	local vTwo = vapeMod:CreateTwoSlider({
		Name = name,
		Tooltip = opts.about or opts.tooltip,
		Min = opts.min or 0,
		Max = opts.max or 100,
		DefaultMin = defMin,
		DefaultMax = defMax,
		Decimal = opts.decimal or 10,
		Function = function(minV, maxV)
			wrapper.min = minV
			wrapper.max = maxV
			wrapper.minvalue = minV
			wrapper.maxvalue = maxV
			wrapper.valueMin = minV
			wrapper.valueMax = maxV
			if type(cb) == "function" then cb(minV, maxV) end
		end,
	})
	wrapper._raw = vTwo
	wrapper.row = vTwo and vTwo.Object or nil
	function wrapper:set(minV, maxV)
		if vTwo and type(vTwo.SetValue) == "function" then
			if minV ~= nil then vTwo:SetValue(false, minV) end
			if maxV ~= nil then vTwo:SetValue(true, maxV) end
		end
		if minV ~= nil then wrapper.min = minV; wrapper.minvalue = minV; wrapper.valueMin = minV end
		if maxV ~= nil then wrapper.max = maxV; wrapper.maxvalue = maxV; wrapper.valueMax = maxV end
	end
	function wrapper:random()
		local lo = wrapper.minvalue or wrapper.min or 0
		local hi = wrapper.maxvalue or wrapper.max or lo
		if hi <= lo then return lo end
		return lo + math.random() * (hi - lo)
	end
	return wrapper
end

local function wrapDropdown(vapeMod, nameOrProps, propsMaybe)
	local name, opts = parseNameAndProps(nameOrProps, propsMaybe)
	local list = opts.choices or opts.list or {}
	local defaultVal = opts.default or list[1]
	local cb = opts.changed or opts.callback
	local wrapper = { value = defaultVal, choices = list, list = list }
	local vDrop = vapeMod:CreateDropdown({
		Name = name,
		Tooltip = opts.about or opts.tooltip,
		List = list,
		Default = defaultVal,
		Function = function(val)
			wrapper.value = val
			if type(cb) == "function" then cb(val) end
		end,
	})
	if defaultVal ~= nil and defaultVal ~= list[1] and vDrop and type(vDrop.SetValue) == "function" then
		vDrop:SetValue(defaultVal)
	end
	wrapper._raw = vDrop
	wrapper.row = vDrop and vDrop.Object or nil
	function wrapper:set(val)
		if vDrop and type(vDrop.SetValue) == "function" then
			vDrop:SetValue(val)
		end
		wrapper.value = val
	end
	function wrapper:setChoices(newList)
		newList = type(newList) == "table" and newList or {}
		wrapper.choices = newList
		wrapper.list = newList
		if vDrop and type(vDrop.Change) == "function" then
			vDrop:Change(newList)
		end
	end
	return wrapper
end

local function wrapColor(vapeMod, nameOrProps, propsMaybe)
	local name, opts = parseNameAndProps(nameOrProps, propsMaybe)
	local h, s, v = opts.hue, opts.sat, opts.value
	if h == nil or s == nil or v == nil then
		local defColor = opts.default or Color3.fromRGB(255, 255, 255)
		local dh, ds, dv = Color3.toHSV(defColor)
		h = h or dh
		s = s or ds
		v = v or dv
	end
	local opacity = opts.opacity or 1
	local cb = opts.changed or opts.callback
	local wrapper = {
		hue = h,
		sat = s,
		value = v,
		opacity = opacity,
		color = Color3.fromHSV(h, s, v),
	}
	local vColor = vapeMod:CreateColorSlider({
		Name = name,
		Tooltip = opts.about or opts.tooltip,
		DefaultHue = h,
		DefaultSat = s,
		DefaultValue = v,
		DefaultOpacity = opacity,
		Function = function(nh, ns, nv, nop)
			wrapper.hue = nh or wrapper.hue
			wrapper.sat = ns or wrapper.sat
			wrapper.value = nv or wrapper.value
			wrapper.opacity = nop or wrapper.opacity
			wrapper.color = Color3.fromHSV(wrapper.hue, wrapper.sat, wrapper.value)
			if type(cb) == "function" then cb(wrapper.hue, wrapper.sat, wrapper.value, wrapper.opacity) end
		end,
	})
	wrapper._raw = vColor
	wrapper.row = vColor and vColor.Object or nil
	function wrapper:set(a, b, c, d)
		local nh, ns, nv, nop = wrapper.hue, wrapper.sat, wrapper.value, wrapper.opacity
		if typeof(a) == "Color3" then
			nh, ns, nv = Color3.toHSV(a)
			nop = b or nop
		elseif type(a) == "table" then
			nh = a.hue or nh
			ns = a.sat or ns
			nv = a.value or nv
			nop = a.opacity or nop
		elseif type(a) == "number" then
			nh = a
			ns = b or ns
			nv = c or nv
			nop = d or nop
		end
		if vColor and type(vColor.SetValue) == "function" then
			vColor:SetValue(nh, ns, nv, nop)
		end
		wrapper.hue, wrapper.sat, wrapper.value, wrapper.opacity = nh, ns, nv, nop
		wrapper.color = Color3.fromHSV(nh, ns, nv)
	end
	return wrapper
end

local function wrapList(vapeMod, nameOrProps, propsMaybe)
	local name, opts = parseNameAndProps(nameOrProps, propsMaybe)
	local list = opts.default or opts.list or {}
	local cb = opts.changed or opts.callback
	local wrapper = { list = list, items = list, active = list }
	local vList = vapeMod:CreateTextList({
		Name = name,
		Tooltip = opts.about or opts.tooltip,
		Default = list,
		Function = function(newList)
			wrapper.list = newList or {}
			wrapper.items = wrapper.list
			wrapper.active = wrapper.list
			if type(cb) == "function" then cb(wrapper.list) end
		end,
	})
	wrapper._raw = vList
	wrapper.row = vList and vList.Object or nil
	function wrapper:set(newList)
		newList = type(newList) == "table" and newList or {}
		wrapper.list = newList
		wrapper.items = newList
		wrapper.active = newList
		if vList and type(vList.SetValue) == "function" then
			vList:SetValue(newList)
		end
	end
	return wrapper
end

local function wrapTargets(vapeMod, nameOrProps, propsMaybe)
	local name, opts = parseNameAndProps(nameOrProps, propsMaybe)
	local cb = opts.changed or opts.callback
	local wrapper = {
		players = { enabled = opts.players ~= false },
		npcs = { enabled = opts.npcs == true },
		walls = { enabled = opts.walls == true },
		milo = { enabled = opts.milo == true },
	}
	local vTargets = vapeMod:CreateTargets({
		Name = name,
		Tooltip = opts.about or opts.tooltip,
		Players = wrapper.players.enabled,
		NPCs = wrapper.npcs.enabled,
		Walls = wrapper.walls.enabled,
		Function = function(players, npcs, walls)
			if players ~= nil then wrapper.players.enabled = players == true end
			if npcs ~= nil then wrapper.npcs.enabled = npcs == true end
			if walls ~= nil then wrapper.walls.enabled = walls == true end
			if type(cb) == "function" then cb(players, npcs, walls) end
		end,
	})
	wrapper._raw = vTargets
	wrapper.row = vTargets and vTargets.Object or nil
	return wrapper
end

local function wrapKeybind(vapeMod, nameOrProps, propsMaybe)
	local name, opts = parseNameAndProps(nameOrProps, propsMaybe)
	local cb = opts.changed or opts.callback
	local defKeys = type(opts.default) == "table" and opts.default or (opts.default and { tostring(opts.default) } or {})
	local wrapper = { key = opts.default, keys = defKeys }
	local vBind = vapeMod:CreateBind({
		Name = name,
		Tooltip = opts.about or opts.tooltip,
		Default = defKeys,
		Function = function(key)
			wrapper.key = key
			if type(key) == "table" then wrapper.keys = key end
			if type(cb) == "function" then cb(key) end
		end,
	})
	wrapper._raw = vBind
	wrapper.row = vBind and vBind.Object or nil
	wrapper.triggered = (vBind and vBind.Triggered) or {
		Connect = function()
			return { Disconnect = function() end }
		end,
	}
	function wrapper:set(keys)
		keys = type(keys) == "table" and keys or (keys and { tostring(keys) } or {})
		wrapper.keys = keys
		if vBind and type(vBind.SetBind) == "function" then
			vBind:SetBind(keys)
		end
	end
	return wrapper
end

local function wrapTextBox(vapeMod, nameOrProps, propsMaybe)
	local name, opts = parseNameAndProps(nameOrProps, propsMaybe)
	local cb = opts.changed or opts.callback
	local wrapper = { value = opts.default or "" }
	local vBox
	vBox = vapeMod:CreateTextBox({
		Name = name,
		Tooltip = opts.about or opts.tooltip,
		Default = opts.default or "",
		Placeholder = opts.placeholder,
		Function = function(enter)
			local val = (vBox and vBox.Value) or wrapper.value or ""
			wrapper.value = val
			if type(cb) == "function" then cb(val, enter) end
		end,
	})
	wrapper._raw = vBox
	wrapper.row = vBox and vBox.Object or nil
	function wrapper:set(val)
		val = tostring(val or "")
		if vBox and type(vBox.SetValue) == "function" then
			vBox:SetValue(val)
		end
		wrapper.value = val
	end
	return wrapper
end

local function attachOptionMethods(target, vComp)
	target.options = type(target.options) == "table" and target.options or {}

	function target:toggle(oName, oOpts)
		local key = parseNameAndProps(oName, oOpts)
		local w = wrapToggle(vComp, oName, oOpts)
		target.options[key] = w
		return w
	end

	function target:slider(oName, oOpts)
		local key = parseNameAndProps(oName, oOpts)
		local w = wrapSlider(vComp, oName, oOpts)
		target.options[key] = w
		return w
	end

	function target:range(oName, oOpts)
		local key = parseNameAndProps(oName, oOpts)
		local w = wrapRange(vComp, oName, oOpts)
		target.options[key] = w
		return w
	end

	function target:dropdown(oName, oOpts)
		local key = parseNameAndProps(oName, oOpts)
		local w = wrapDropdown(vComp, oName, oOpts)
		target.options[key] = w
		return w
	end

	function target:color(oName, oOpts)
		local key = parseNameAndProps(oName, oOpts)
		local w = wrapColor(vComp, oName, oOpts)
		target.options[key] = w
		return w
	end

	function target:list(oName, oOpts)
		local key = parseNameAndProps(oName, oOpts)
		local w = wrapList(vComp, oName, oOpts)
		target.options[key] = w
		return w
	end

	function target:targets(oName, oOpts)
		local key = parseNameAndProps(oName, oOpts)
		local w = wrapTargets(vComp, oName, oOpts)
		target.options[key] = w
		return w
	end

	function target:keybind(oName, oOpts)
		local key = parseNameAndProps(oName, oOpts)
		local w = wrapKeybind(vComp, oName, oOpts)
		target.options[key] = w
		return w
	end

	function target:textbox(oName, oOpts)
		local key = parseNameAndProps(oName, oOpts)
		local w = wrapTextBox(vComp, oName, oOpts)
		target.options[key] = w
		return w
	end

	function target:button(oName, oOpts)
		local key, props = parseNameAndProps(oName, oOpts)
		local cb = props.callback or props.changed or props.Function
		if vComp and type(vComp.CreateButton) == "function" then
			local vBtn = vComp:CreateButton({
				Name = key,
				Tooltip = props.about or props.tooltip,
				Function = function()
					if type(cb) == "function" then cb() end
				end,
			})
			target.options[key] = { _raw = vBtn, row = vBtn and vBtn.Object or nil }
			return target.options[key]
		end
		return nil
	end

	function target:divider(oName, oOpts)
		local key = parseNameAndProps(oName, oOpts)
		if vComp and type(vComp.CreateDivider) == "function" then
			return vComp:CreateDivider({ Name = key })
		end
		return nil
	end
end

local function wrapModule(slinky, vCat, nameOrProps, propsMaybe, catName)
	local name, opts = parseNameAndProps(nameOrProps, propsMaybe)
	local cb = opts.toggled or opts.callback
	local mod = {
		name = name,
		category = catName or (vCat and vCat.Name) or nil,
		enabled = opts.default == true,
		options = {},
		_conns = {},
	}

	local vMod = vCat:CreateModule({
		Name = name,
		Tooltip = opts.about or opts.tooltip,
		Default = opts.default,
		ExtraText = opts.extraText,
		Function = function(on)
			mod.enabled = on
			if type(cb) == "function" then cb(on) end
		end,
	})
	mod._raw = vMod

	function mod:flip(forceState, silent)
		if forceState ~= nil then
			mod:set(forceState, silent)
			return
		end
		if vMod and type(vMod.Toggle) == "function" then
			vMod:Toggle(silent)
		end
	end

	function mod:set(on, silent)
		on = on == true
		if vMod and vMod.Enabled ~= on and type(vMod.Toggle) == "function" then
			vMod:Toggle(silent)
		end
		mod.enabled = on
	end

	function mod:clean(obj)
		if vMod and type(vMod.Clean) == "function" then
			vMod:Clean(obj)
		else
			slinky:clean(obj)
		end
		return obj
	end

	attachOptionMethods(mod, vMod)

	slinky.modules[name] = mod
	slinky.moduleCount = slinky.moduleCount + 1
	return mod
end

local M = {}

function M.Build(opts)
	opts = opts or {}
	local vape = loadVape()
	if opts.place ~= nil then
		vape.Place = opts.place
	end
	local slinky = {
		_vape = vape,
		gui = vape.MainGui or vape.gui,
		place = vape.Place,
		profile = vape.Profile or "default",
		menuOpen = false,
		loaded = false,
		modules = {},
		moduleCount = 0,
		categories = {},
		itemCatalog = {},
		libraries = vape.Libraries or {},
		_cleanups = {},
	}

	function slinky:setPlace(placeId)
		slinky.place = placeId
		vape.Place = placeId
	end

	function slinky:remove(name)
		local mod = slinky.modules[name]
		if not mod then return end
		slinky.modules[name] = nil
		slinky.moduleCount = math.max((slinky.moduleCount or 1) - 1, 0)
		if type(vape.Remove) == "function" then
			pcall(vape.Remove, vape, name)
		end
	end

	function slinky:load(profile)
		ensureProfileFolders()
		if slinky.place ~= nil then
			vape.Place = slinky.place
		end
		local hasCustom = type(profile) == "string" and profile ~= ""
		if hasCustom then
			vape.Profile = profile
			slinky.profile = profile
		end
		if type(vape.Load) == "function" then
			pcall(vape.Load, vape, nil, profile)
		end
		if hasCustom and (type(vape.Profile) ~= "string" or vape.Profile == "" or vape.Profile == "default") then
			vape.Profile = profile
		end
		vape.Loaded = true
		if type(vape.AllowSaving) == "function" then
			pcall(vape.AllowSaving, vape)
		else
			vape.SaveBlocked = nil
		end
		slinky.profile = vape.Profile or profile or slinky.profile
		return slinky.profile
	end

	function slinky:save()
		ensureProfileFolders()
		if type(vape.Save) ~= "function" then return false end
		if type(vape.CanSave) == "function" and not vape:CanSave() then return false end
		local ok, res = pcall(vape.Save, vape)
		return ok and res ~= false
	end

	function slinky:clean(obj)
		if type(vape.Clean) == "function" then
			vape:Clean(obj)
		else
			table.insert(slinky._cleanups, obj)
		end
		return obj
	end

	function slinky:notify(title, text, duration, nType)
		if type(vape.CreateNotification) == "function" then
			vape:CreateNotification(title or "SarHub", text or "", duration or 4, nType)
		end
	end

	function slinky:isMenuOpen()
		return (vape and vape.ClickGuiOpen == true) or slinky.menuOpen == true
	end

	function slinky:overlay(nameOrOpts, oOpts)
		local name, opts = parseNameAndProps(nameOrOpts, oOpts)
		local cb = opts.toggled or opts.Function
		local switchState = { enabled = false }
		local overlayWrapper = {
			name = name ~= "" and name or "Overlay",
			enabled = false,
			options = {},
			frame = nil,
		}
		local vOverlay = nil
		if type(vape.CreateOverlay) == "function" then
			vOverlay = vape:CreateOverlay({
				Name = overlayWrapper.name,
				CategorySize = opts.categorySize,
				Tooltip = opts.about or opts.Tooltip,
				Function = function(on)
					local active = on == true
					switchState.enabled = active
					overlayWrapper.enabled = active
					if type(cb) == "function" then cb(active) end
				end,
			})
			if vOverlay and not vOverlay.Pinned then
				if type(vOverlay.Pin) == "function" then
					pcall(vOverlay.Pin, vOverlay)
					if type(vOverlay.Update) == "function" then
						pcall(vOverlay.Update, vOverlay)
					end
				else
					vOverlay.Pinned = true
				end
			end
			overlayWrapper._raw = vOverlay
			overlayWrapper.frame = vOverlay and (vOverlay.Children or vOverlay.Object) or nil
		end
		overlayWrapper.switch = setmetatable({}, {
			__index = switchState,
			__newindex = function(_, k, v)
				if k == "enabled" then
					local on = v == true
					switchState.enabled = on
					overlayWrapper.enabled = on
					if vOverlay and vOverlay.Button and vOverlay.Button.Enabled ~= on and type(vOverlay.Button.Toggle) == "function" then
						vOverlay.Button:Toggle()
					end
				else
					switchState[k] = v
				end
			end,
		})
		function overlayWrapper:set(on)
			on = on == true
			if vOverlay and vOverlay.Button and vOverlay.Button.Enabled ~= on and type(vOverlay.Button.Toggle) == "function" then
				vOverlay.Button:Toggle()
			end
			switchState.enabled = on
			overlayWrapper.enabled = on
		end
		function overlayWrapper:flip(forceState)
			if forceState ~= nil then
				overlayWrapper:set(forceState)
			elseif vOverlay and vOverlay.Button and type(vOverlay.Button.Toggle) == "function" then
				vOverlay.Button:Toggle()
			end
		end
		function overlayWrapper:clean(obj)
			if overlayWrapper._raw and type(overlayWrapper._raw.Clean) == "function" then
				overlayWrapper._raw:Clean(obj)
			else
				slinky:clean(obj)
			end
			return obj
		end
		if vOverlay then
			attachOptionMethods(overlayWrapper, vOverlay)
		end
		if opts.registerModule then
			local regKey = opts.moduleKey or overlayWrapper.name
			slinky.modules[regKey] = overlayWrapper
		end
		return overlayWrapper
	end

	function slinky:updateOverlay()
		-- WrenchHub manages overlay layout internally
	end

	function slinky:addQuickAction(_label, _desc, _fn)
		-- Quick actions are handled via WrenchHub modules/binds
	end

	function slinky:uninject()
		slinky.loaded = nil
		restoreIdentity()
		if type(vape.Uninject) == "function" then
			pcall(vape.Uninject, vape)
		end
		for _, obj in ipairs(slinky._cleanups) do
			if typeof(obj) == "RBXScriptConnection" then
				pcall(function() obj:Disconnect() end)
			elseif typeof(obj) == "Instance" then
				pcall(function() obj:Destroy() end)
			elseif type(obj) == "function" then
				pcall(obj)
			end
		end
		slinky._cleanups = {}
	end

	local function getOrCreateCategory(catName)
		local existing = rawget(slinky.categories, catName)
		if existing then
			return existing
		end
		local vCat = vape.Categories and vape.Categories[catName]
		if not vCat and type(vape.CreateCategory) == "function" then
			vCat = vape:CreateCategory({ Name = catName })
		end
		if not vCat and vape.Categories then
			vCat = vape.Categories.Utility or vape.Categories.Combat
		end
		local cat = { name = catName, _raw = vCat }
		function cat:module(modName, modOpts)
			return wrapModule(slinky, vCat, modName, modOpts, catName)
		end
		rawset(slinky.categories, catName, cat)
		return cat
	end

	setmetatable(slinky.categories, {
		__index = function(_, key)
			return getOrCreateCategory(key)
		end,
	})

	for _, name in ipairs({ "Combat", "Blatant", "Render", "Utility", "World", "Minigames", "Exploit", "Legit", "Inventory" }) do
		getOrCreateCategory(name)
	end

	return slinky
end

return M
