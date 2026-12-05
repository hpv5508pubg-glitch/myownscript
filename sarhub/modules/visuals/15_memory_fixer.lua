-- 1:1 từ dump_14 [15722]: Tắt hiệu ứng nền gây lag (RbxCharacterSounds, 4 Weather Controllers & getconnections).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local EFFECT_TARGETS = {
	"base_weather_particle_controller",
	"drill_tablet_controller",
	"paint_shotgun_effects_controller",
	"carrot_cannon_effects_controller",
	"RbxCharacterSounds",
	"dodo_bird_animation_controller",
}

local CHARACTER_SOUND_NAMES = {
	Climbing = true,
	Died = true,
	FreeFalling = true,
	GettingUp = true,
	Jumping = true,
	Landing = true,
	Running = true,
	Splash = true,
	Swimming = true,
}

local WEATHER_CONTROLLERS = {
	"RainWeatherParticleController",
	"SnowWeatherParticleController",
	"SandstormWeatherParticleController",
	"WindWeatherParticleController",
}

local function InitMemoryFixer15722(categories, localPlayer, playersService, bedwars, notify, execCaps, runService)
	local targetPlayer = localPlayer or Players.LocalPlayer
	local players = playersService or Players
	local rs = runService or RunService

	local disabledConns = {}
	local generation = 0
	local saved = { weather = {} }
	local mod, connList

	local targetLookup = {}
	for _, name in ipairs(EFFECT_TARGETS) do
		targetLookup[name:lower():gsub("-", "_")] = true
	end

	local function restoreWeatherAndSounds()
		local soundScript = saved.sounds
		saved.sounds = nil
		if soundScript then
			pcall(function() soundScript.Enabled = true end)
		end
		for _, entry in ipairs(saved.weather) do
			pcall(function()
				local ctrl = entry.controller
				if ctrl.particleParent ~= entry.part or not ctrl.enabled then return end
				local cfg = ctrl.config or {}
				local rMin, rMax = cfg.rateMin or 20, cfg.rateMax or 400
				local emitter = ctrl.particleEmitters and ctrl.particleEmitters[1]
				local curRate = emitter and emitter.Rate or rMin
				local ratio = rMax > rMin and math.clamp((curRate - rMin) / (rMax - rMin), 0, 1) or 1
				ctrl:disable()
				ctrl:enable(ratio)
			end)
		end
		table.clear(saved.weather)
	end

	local function restoreAll()
		for _, conn in ipairs(disabledConns) do
			pcall(function() conn:Enable() end)
		end
		table.clear(disabledConns)
		restoreWeatherAndSounds()
	end

	local function matchesSelectedEffect(srcStr)
		if type(srcStr) ~= "string" or not connList then return false end
		local normSrc = srcStr:lower():gsub("-", "_")
		for _, activeName in ipairs(connList.active) do
			local normActive = tostring(activeName):lower():gsub("-", "_")
			if targetLookup[normActive] and normSrc:find(normActive, 1, true) then
				return true
			end
		end
		return false
	end

	local function stripCharacterSounds(char)
		for _, root in ipairs({ char and char:FindFirstChild("HumanoidRootPart") or false, char or false }) do
			if root then
				for _, child in ipairs(root:GetChildren()) do
					if (child.Name == "RbxCharacterSoundsEmitter" and child:IsA("AudioEmitter"))
						or (CHARACTER_SOUND_NAMES[child.Name] and not child.Archivable and (child:IsA("Sound") or child:IsA("AudioPlayer"))) then
						child:Destroy()
					end
				end
			end
		end
	end

	local function applyNonConnectionEffects(runGen)
		if not connList then return end
		local unsupported = {}
		local count = 0

		for _, rawName in ipairs(connList.active) do
			if runGen ~= generation or not mod.enabled then return end
			local norm = tostring(rawName):lower():gsub("-", "_")
			if norm == "rbxcharactersounds" then
				pcall(function()
					if saved.sounds then return end
					local ps = targetPlayer:FindFirstChild("PlayerScripts")
					local ls = ps and ps:FindFirstChild("RbxCharacterSounds")
					if not ls or not ls:IsA("LocalScript") or not ls.Enabled then return end
					ls.Enabled = false
					saved.sounds = ls
					for _, plr in ipairs(players:GetPlayers()) do
						stripCharacterSounds(plr.Character)
					end
				end)
				if saved.sounds then count += 1 end
			elseif norm == "base_weather_particle_controller" then
				pcall(function()
					local ctrls = bedwars.Knit and bedwars.Knit.Controllers
					for _, ctrlName in ipairs(WEATHER_CONTROLLERS) do
						local ctrl = ctrls and ctrls[ctrlName]
						local part = type(ctrl) == "table" and ctrl.enabled and ctrl.particleParent
						if typeof(part) == "Instance" and part.Parent then
							part.Parent = nil
							table.insert(saved.weather, { controller = ctrl, part = part })
						end
					end
				end)
				count += #saved.weather
			elseif targetLookup[norm] then
				table.insert(unsupported, tostring(rawName))
			end
		end

		if #unsupported > 0 then
			notify("MemoryFixer", "Turned off " .. count .. " of the selected effects. " .. table.concat(unsupported, ", ") .. " need getconnections, which this executor does not have.", 6, "warning")
		else
			notify("MemoryFixer", "Turned off " .. count .. " selected effects.", 5)
		end
	end

	local function applyAll(runGen)
		local hasConnCap = execCaps and execCaps.Connections
		if not hasConnCap or type(debug.getinfo) ~= "function" then
			applyNonConnectionEffects(runGen)
			return
		end
		if type(getconnections) ~= "function" then
			notify("MemoryFixer", "getconnections is not available in this executor.", 6, "warning")
			return
		end
		for _, sigName in ipairs({ "Heartbeat", "PreSimulation", "RenderStepped", "Stepped" }) do
			if runGen ~= generation or not mod.enabled then return end
			local ok, conns = pcall(getconnections, rs[sigName])
			if ok and conns then
				local step = 0
				for _, conn in ipairs(conns) do
					if runGen ~= generation or not mod.enabled then return end
					if type(conn.Function) == "function" then
						local infoOk, src = pcall(function() return debug.getinfo(conn.Function).source end)
						if infoOk and matchesSelectedEffect(src) then
							local disOk, isEnabled = pcall(function() return conn.Enabled end)
							if not (disOk and isEnabled == false) and pcall(function() conn:Disable() end) then
								table.insert(disabledConns, conn)
							end
						end
					end
					step += 1
					if step % 50 == 0 then task.wait() end
				end
			end
		end
		notify("MemoryFixer", "Disabled " .. #disabledConns .. " selected client connections.", 5)
	end

	local function trigger()
		generation += 1
		restoreAll()
		local g = generation
		task.spawn(function()
			task.wait()
			applyAll(g)
		end)
	end

	mod = categories.Utility:module("MemoryFixer", {
		toggled = function(enabled)
			generation += 1
			if not enabled then
				restoreAll()
				return
			end
			restoreAll()
			local g = generation
			task.spawn(function()
				task.wait()
				applyAll(g)
			end)
		end,
		about = "Turns off busy background effects to cut lag.\nCovers weather, some kit effects and character sounds you pick.",
	})
	connList = mod:list("Connections", {
		default = EFFECT_TARGETS,
		changed = function()
			if mod and mod.enabled then
				trigger()
			end
		end,
	})
end

return {
	EFFECT_TARGETS = EFFECT_TARGETS,
	CHARACTER_SOUND_NAMES = CHARACTER_SOUND_NAMES,
	WEATHER_CONTROLLERS = WEATHER_CONTROLLERS,
	InitMemoryFixer = InitMemoryFixer15722,
}
