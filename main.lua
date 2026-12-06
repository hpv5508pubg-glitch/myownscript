--[[
    WrenchHub / main.lua — Modular Loader (guis / libraries / games)
    Loadstring: loadstring(game:HttpGet("https://raw.githubusercontent.com/hpv5508pubg-glitch/myownscript/main/main.lua", true))()
]]

local BUILD_ID = "2026.11.28.01"
local REPO_BASE = "https://raw.githubusercontent.com/hpv5508pubg-glitch/myownscript/main/"
local customMain = type(shared.WrenchHubMainUrl) == "string" and shared.WrenchHubMainUrl ~= "" and shared.WrenchHubMainUrl or nil
if customMain then
	REPO_BASE = customMain:match("^(https?://.*/)[^/]+$") or REPO_BASE
end
local MAIN_URL = customMain or (REPO_BASE .. "main.lua")
shared.WrenchHubMainUrl = MAIN_URL

local BEDWARS_GAME_ID = 2619619496
local LOBBY_PLACE_ID = 6872265039
local MATCH_PLACE_ID = 6872274481
local MATCH_PLACES = {
	[6872274481] = true,
	[8444591321] = true,
	[8560631822] = true,
}

local function resolveBedWarsPlace()
	local pid = tonumber(game.PlaceId) or 0
	local gid = tonumber(game.GameId) or 0
	local isLobby = (pid == LOBBY_PLACE_ID)
	local isMatch = (not isLobby) and (MATCH_PLACES[pid] == true or gid == BEDWARS_GAME_ID)
	return {
		placeId = pid,
		gameId = gid,
		place = isLobby and LOBBY_PLACE_ID or (isMatch and MATCH_PLACE_ID or pid),
		branch = isLobby and "lobby" or (isMatch and "match" or "universal"),
		isBedWars = isLobby or isMatch,
		isLobby = isLobby,
		isMatch = isMatch,
	}
end

local function resolveQueueOnTeleport()
	local direct = queue_on_teleport
		or queueonteleport
		or queueteleport
		or (type(syn) == "table" and syn.queue_on_teleport)
		or (type(fluxus) == "table" and fluxus.queue_on_teleport)
	if type(direct) == "function" then
		return direct
	end
	local envs = type(_G) == "table" and { _G } or {}
	for _, getter in ipairs({ getgenv, getrenv }) do
		if type(getter) == "function" then
			local ok, envTbl = pcall(getter)
			if ok and type(envTbl) == "table" then
				table.insert(envs, envTbl)
			end
		end
	end
	for _, e in ipairs(envs) do
		for _, key in ipairs({ "queue_on_teleport", "queueonteleport", "queueteleport" }) do
			if type(e[key]) == "function" then
				return e[key]
			end
		end
		for _, ns in ipairs({ "syn", "fluxus" }) do
			local tbl = e[ns]
			if type(tbl) == "table" and type(tbl.queue_on_teleport) == "function" then
				return tbl.queue_on_teleport
			end
		end
	end
	return nil
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local StatsService = game:GetService("Stats")

local env = (getgenv and getgenv()) or _G
if env.__WrenchHub and env.__WrenchHub.Unload then pcall(env.__WrenchHub.Unload) end
if shared.vape then pcall(function() shared.vape:Uninject() end) end
if shared.__WrenchHubTeleportConn and type(shared.__WrenchHubTeleportConn.Disconnect) == "function" then
	pcall(function() shared.__WrenchHubTeleportConn:Disconnect() end)
end
shared.__WrenchHubTeleportConn = nil

local LP = Players.LocalPlayer
local function cam() return workspace.CurrentCamera end

if type(isfolder) == "function" and type(makefolder) == "function" then
    for _, dir in {
        "pistonware",
        "pistonware/profiles",
        "pistonware/assets",
        "pistonware/assets/fonts",
        "pistonware/assets/icons",
        "pistonware/exports",
        "wrenchhub",
        "wrenchhub/guis",
        "wrenchhub/libraries",
        "wrenchhub/games",
    } do
        local ok, exists = pcall(isfolder, dir)
        if not (ok and exists) then
            pcall(makefolder, dir)
        end
    end
end

if type(shared.PistonwareDevHttpGet) ~= "function" then
    shared.PistonwareDevHttpGet = function(url, nocache)
        local rewritten = tostring(url):gsub(
            "https://raw%.githubusercontent%.com/themagicpiston/pistonware/main/",
            "https://raw.githubusercontent.com/hpv5508pubg-glitch/pistonsource/main/"
        )
        return game:HttpGet(rewritten, nocache)
    end
end

local hasFS = (type(isfile) == "function" and type(readfile) == "function" and type(writefile) == "function")
local versionFile = "wrenchhub/version.txt"
local cacheFresh = false
if hasFS then
    local okVer, diskVer = pcall(function()
        return isfile(versionFile) and readfile(versionFile) or ""
    end)
    if okVer and type(diskVer) == "string" and diskVer == BUILD_ID then
        cacheFresh = true
    end
end

local function fetchModule(relPath)
    local cachePath = "wrenchhub/" .. relPath
    if cacheFresh and hasFS then
        local okRead, body = pcall(function()
            return isfile(cachePath) and readfile(cachePath) or nil
        end)
        if okRead and type(body) == "string" and body ~= "" then
            local okCompile, chunk = pcall(loadstring, body, relPath)
            if okCompile and type(chunk) == "function" then
                return chunk
            end
        end
    end

    local content, compiledChunk
    for attempt = 1, 3 do
        local okGet, res = pcall(game.HttpGet, game, REPO_BASE .. relPath, true)
        if okGet and type(res) == "string" and res ~= "" and res ~= "404: Not Found" then
            local okCompile, chunk = pcall(loadstring, res, relPath)
            if okCompile and type(chunk) == "function" then
                content = res
                compiledChunk = chunk
                break
            end
        end
        if attempt < 3 then task.wait(0.6 * attempt) end
    end

    if not compiledChunk and type(readfile) == "function" then
        for _, localPath in ipairs({ relPath, "myownscript-repo/" .. relPath, cachePath }) do
            local exists = (type(isfile) ~= "function") or select(2, pcall(isfile, localPath)) == true
            if exists then
                local okRead, body = pcall(readfile, localPath)
                if okRead and type(body) == "string" and body ~= "" then
                    local okCompile, chunk = pcall(loadstring, body, relPath)
                    if okCompile and type(chunk) == "function" then
                        compiledChunk = chunk
                        break
                    end
                end
            end
        end
    end

    if not compiledChunk then
        error("[WrenchHub] Failed to load module: " .. relPath)
    end
    if hasFS and content then
        pcall(writefile, cachePath, content)
    end
    return compiledChunk
end

local placeInfo = resolveBedWarsPlace()
local guiChunk = fetchModule("guis/newgui.lua")
local assetsChunk, entityChunk, predictionChunk, bedwarsChunk
if placeInfo.isBedWars then
    assetsChunk = fetchModule("libraries/assets.lua")
    entityChunk = fetchModule("libraries/entity.lua")
    predictionChunk = fetchModule("libraries/prediction.lua")
    bedwarsChunk = fetchModule("games/bedwars.lua")
end

if hasFS and not cacheFresh then
    pcall(writefile, versionFile, BUILD_ID)
end

local vape = guiChunk()
vape.Place = placeInfo.place
local customProfile = shared.SlinkyCustomProfile or shared.VapeCustomProfile
if type(customProfile) == "string" and customProfile ~= "" then
    vape.Profile = customProfile
end
shared.vape = vape

local function Notify(title, body, duration, force)
    if vape and vape.CreateNotification then
        pcall(function()
            vape:CreateNotification(tostring(title or "WrenchHub"), tostring(body or ""), duration or 3, force and "alert" or nil)
        end)
    end
end

local T = {
    white = Color3.new(1, 1, 1),
    danger = Color3.fromRGB(220, 20, 60),
    good = Color3.fromRGB(75, 215, 120),
    warn = Color3.fromRGB(255, 195, 45),
    accent = Color3.fromRGB(243, 93, 18),
    cardBg = Color3.fromRGB(16, 16, 16),
}
local Center, Left = Enum.TextXAlignment.Center, Enum.TextXAlignment.Left

local guiParent
do
    local ok, p = pcall(function() return (gethui and gethui()) or game:GetService("CoreGui") end)
    guiParent = ok and p or LP:WaitForChild("PlayerGui")
end

local function make(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    if parent then o.Parent = parent end
    return o
end
local function corner(p, r, s)
    return make("UICorner", { CornerRadius = UDim.new(s or 0, r) }, p)
end
local function textLabel(parent, str, size, color, align, pos, sz)
    return make("TextLabel", {
        BackgroundTransparency = 1, BorderSizePixel = 0, Font = Enum.Font.GothamBold, Text = str, TextSize = size,
        TextColor3 = color, TextXAlignment = align or Left, Position = pos or UDim2.new(),
        Size = sz or UDim2.fromScale(1, 1), TextTruncate = Enum.TextTruncate.AtEnd,
    }, parent)
end

local OverlayGui = make("ScreenGui", {
    Name = "WrenchHubOverlays", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 1,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, guiParent)
local OverlayL = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0 }, OverlayGui)

local CoreMaid = { tasks = {} }
function CoreMaid:give(x)
    if x ~= nil then table.insert(self.tasks, x) end
    return x
end
function CoreMaid:clean()
    for i = #self.tasks, 1, -1 do
        local t = self.tasks[i]
        self.tasks[i] = nil
        local ty = typeof(t)
        if ty == "RBXScriptConnection" then pcall(function() t:Disconnect() end)
        elseif ty == "Instance" then pcall(function() t:Destroy() end)
        elseif ty == "function" then pcall(t) end
    end
end

do
	local uid = tostring((LP and LP.UserId) or 0)
	local tokenPath = "wrenchhub/tp_" .. uid .. ".txt"
	local fallbackTokenPath = "wrenchhub_tp_" .. uid .. ".txt"
	local teleportedServers = false

	CoreMaid:give(function()
		shared.__WrenchHubTeleportConn = nil
		if not teleportedServers and type(writefile) == "function" then
			pcall(writefile, tokenPath, "")
			pcall(writefile, fallbackTokenPath, "")
		end
	end)

	local function buildTeleportPayload(activeTokenPath, tokenValue)
		local tpId = tostring(game.JobId or "") .. "-" .. tostring(os.clock()) .. "-" .. tostring(math.random(1, 2147483647))
		local parts = {
			"shared.vapereload = true",
			"shared.slinkyreload = true",
			"shared.WrenchHubMainUrl = " .. string.format("%q", MAIN_URL),
		}
		local prof = (vape and vape.Profile) or customProfile
		if type(prof) == "string" and prof ~= "" then
			local qProf = string.format("%q", prof)
			table.insert(parts, "shared.VapeCustomProfile = " .. qProf)
			table.insert(parts, "shared.SlinkyCustomProfile = " .. qProf)
		end
		table.insert(parts, string.format(
			"if shared.__WrenchHubLastTp == %q then return end; shared.__WrenchHubLastTp = %q",
			tpId, tpId
		))
		if type(activeTokenPath) == "string" and type(tokenValue) == "string" then
			local qPath, qTok = string.format("%q", activeTokenPath), string.format("%q", tokenValue)
			table.insert(parts, string.format(
				"if type(readfile) == 'function' then local okT, curT = pcall(readfile, %s); if okT and curT ~= %s then return end; if type(writefile) == 'function' then pcall(writefile, %s, '') end end",
				qPath, qTok, qPath
			))
		end
		table.insert(parts, [=[
do
	local url = shared.WrenchHubMainUrl or "https://raw.githubusercontent.com/hpv5508pubg-glitch/myownscript/main/main.lua"
	local chunk
	for attempt = 1, 3 do
		local ok, body = pcall(function() return game:HttpGet(url, true) end)
		if ok and type(body) == "string" and body ~= "" and body ~= "404: Not Found" then
			local okC, fn = pcall(loadstring, body, "WrenchHub/main.lua")
			if okC and type(fn) == "function" then chunk = fn; break end
		end
		if attempt < 3 and task and task.wait then task.wait(attempt) end
	end
	if not chunk and type(readfile) == "function" then
		for _, p in ipairs({ "wrenchhub/main.lua", "main.lua", "myownscript-repo/main.lua" }) do
			local okEx = (type(isfile) ~= "function") or select(2, pcall(isfile, p)) == true
			if okEx then
				local okR, body = pcall(readfile, p)
				if okR and type(body) == "string" and body ~= "" then
					local okC, fn = pcall(loadstring, body, p)
					if okC and type(fn) == "function" then chunk = fn; break end
				end
			end
		end
	end
	if chunk then return chunk() end
end]=])
		return table.concat(parts, "\n")
	end

	if LP and LP.OnTeleport and type(LP.OnTeleport.Connect) == "function" then
		local tpConn = LP.OnTeleport:Connect(function(teleportState)
			local tpEnum = Enum and Enum.TeleportState
			if teleportState == (tpEnum and tpEnum.Failed) or teleportState == "Failed" then
				return
			end
			if teleportedServers or shared.VapeIndependent or shared.SlinkyIndependent then
				return
			end
			teleportedServers = true

			local activeTokenPath, tokenValue = nil, nil
			if type(writefile) == "function" then
				local candidate = tostring(game.JobId or "") .. "-" .. tostring(os.clock()) .. "-" .. tostring(math.random(1, 2147483647))
				if pcall(writefile, tokenPath, candidate) then
					activeTokenPath, tokenValue = tokenPath, candidate
				elseif pcall(writefile, fallbackTokenPath, candidate) then
					activeTokenPath, tokenValue = fallbackTokenPath, candidate
				end
			end

			local queueFn = resolveQueueOnTeleport()
			if type(queueFn) == "function" then
				pcall(queueFn, buildTeleportPayload(activeTokenPath, tokenValue))
			else
				Notify("WrenchHub", "queue_on_teleport unavailable -- re-run loadstring after teleport.", 10, true)
			end

			if vape and type(vape.CanSave) == "function" and vape:CanSave() and type(vape.Save) == "function" then
				pcall(function() vape:Save() end)
			end
		end)
		shared.__WrenchHubTeleportConn = tpConn
		CoreMaid:give(tpConn)
	end
end

local ctx = {
	BuildId = BUILD_ID,
	PlaceInfo = placeInfo,
	Branch = placeInfo.branch,
	Place = placeInfo.place,
	IsBedWars = placeInfo.isBedWars,
	IsLobby = placeInfo.isLobby,
	IsMatch = placeInfo.isMatch,
	Profile = customProfile,
	Players = Players,
	RunService = RunService,
	UserInputService = UserInputService,
	ReplicatedStorage = ReplicatedStorage,
	CollectionService = CollectionService,
	HttpService = HttpService,
	Lighting = Lighting,
	StatsService = StatsService,
	LP = LP,
	cam = cam,
	vape = vape,
	env = env,
	Notify = Notify,
	CoreMaid = CoreMaid,
	T = T,
	Center = Center,
	Left = Left,
	make = make,
	corner = corner,
	textLabel = textLabel,
	OverlayGui = OverlayGui,
	OverlayL = OverlayL,
}

if placeInfo.isBedWars then
	ctx.Assets = assetsChunk()
	ctx.Entity = entityChunk(ctx)
	ctx.Prediction = predictionChunk(ctx)
	bedwarsChunk(ctx)
else
	if type(vape.Clean) == "function" then
		vape:Clean(function()
			pcall(function() CoreMaid:clean() end)
			pcall(function() OverlayGui:Destroy() end)
			env.__WrenchHub = nil
		end)
	end
	if type(vape.Load) == "function" then
		pcall(function() vape:Load(nil, customProfile) end)
	end
	if type(customProfile) == "string" and customProfile ~= "" and (type(vape.Profile) ~= "string" or vape.Profile == "" or vape.Profile == "default") then
		vape.Profile = customProfile
	end
	vape.Loaded = true
	if type(vape.AllowSaving) == "function" then vape:AllowSaving() else vape.SaveBlocked = nil end
	env.__WrenchHub = {
		Unload = function()
			if shared.vape and type(shared.vape.Uninject) == "function" then
				pcall(function() shared.vape:Uninject() end)
			end
		end,
		Notify = Notify,
		Vape = vape,
	}
	Notify("WrenchHub", "Loaded universal mode (PlaceId=" .. tostring(placeInfo.placeId) .. ")", 4)
end
