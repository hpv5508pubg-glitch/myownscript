-- Ported Visuals & World modules (List B) from Pistonware into Slinky UI.
-- Exposes: return { Init = function(ctx) ... end }

local CoreGui = game:GetService("CoreGui")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local VisualsB = {}

local function getCategory(slinky, name)
	if type(slinky) ~= "table" or type(slinky.categories) ~= "table" then
		return nil
	end
	return slinky.categories[name]
end

local function hasModule(slinky, name)
	return type(slinky) == "table" and type(slinky.modules) == "table" and slinky.modules[name] ~= nil
end

local function getColor(opt, fallback)
	if type(opt) == "table" and type(opt.hue) == "number" and type(opt.sat) == "number" and type(opt.value) == "number" then
		return Color3.fromHSV(opt.hue, opt.sat, opt.value)
	end
	return fallback
end

local function createHudLabel(name, defaultText, parentFrame)
	if typeof(parentFrame) == "Instance" then
		local lbl = Instance.new("TextLabel")
		lbl.Name = name .. "_Label"
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
		lbl.BackgroundTransparency = 0.25
		lbl.TextColor3 = Color3.fromRGB(240, 240, 245)
		lbl.TextSize = 14
		lbl.Font = Enum.Font.GothamSemibold
		lbl.Text = defaultText
		lbl.Parent = parentFrame
		return lbl, nil
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "SarHub_" .. name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	pcall(function()
		gui.Parent = CoreGui
	end)
	if not gui.Parent then
		local lp = Players.LocalPlayer
		if lp then
			gui.Parent = lp:FindFirstChildOfClass("PlayerGui")
		end
	end

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromOffset(110, 32)
	lbl.Position = UDim2.new(0, 12, 0, 52)
	lbl.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
	lbl.BackgroundTransparency = 0.25
	lbl.TextColor3 = Color3.fromRGB(240, 240, 245)
	lbl.TextSize = 14
	lbl.Font = Enum.Font.GothamSemibold
	lbl.Text = defaultText
	lbl.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = lbl

	return lbl, gui
end

function VisualsB.Init(ctx)
	if type(ctx) ~= "table" or type(ctx.slinky) ~= "table" then
		return
	end

	local slinky = ctx.slinky
	local entitylib = ctx.entitylib
	local lplr = ctx.lplr or Players.LocalPlayer
	local renderCat = getCategory(slinky, "Render")
	if not renderCat then
		return
	end
	local worldCat = getCategory(slinky, "World") or renderCat

	-- =========================================================================
	-- 1. ESP (Render)
	-- =========================================================================
	if not hasModule(slinky, "ESP") then
		local mod
		local rangeSlider
		local enemyColor
		local boxes = {}

		local function clearESP()
			for _, obj in pairs(boxes) do
				pcall(function() obj:Remove() end)
			end
			table.clear(boxes)
		end

		mod = renderCat:module("ESP", {
			toggled = function(on)
				if not on then
					clearESP()
					return
				end
				if type(Drawing) ~= "table" and type(Drawing) ~= "userdata" then
					pcall(function() mod:flip() end)
					return
				end
				mod:clean(RunService.RenderStepped:Connect(function()
					local cam = Workspace.CurrentCamera
					if not cam then
						return
					end
					local col = getColor(enemyColor, Color3.fromRGB(255, 80, 80))
					local seen = {}
					for _, plr in ipairs(Players:GetPlayers()) do
						if plr ~= lplr and plr.Character then
							local hrp = plr.Character:FindFirstChild("HumanoidRootPart")
							local hum = plr.Character:FindFirstChildOfClass("Humanoid")
							if hrp and hum and hum.Health > 0 then
								local dist = (hrp.Position - cam.CFrame.Position).Magnitude
								if dist <= rangeSlider.value then
									local pos, onScreen = cam:WorldToViewportPoint(hrp.Position)
									if onScreen then
										seen[plr] = true
										local box = boxes[plr]
										if not box then
											local ok, sq = pcall(Drawing.new, "Square")
											if ok and sq then
												sq.Thickness = 1.5
												sq.Filled = false
												boxes[plr] = sq
												box = sq
											end
										end
										if box then
											local h = math.clamp(2200 / math.max(pos.Z, 1), 16, 260)
											local w = h * 0.6
											box.Size = Vector2.new(w, h)
											box.Position = Vector2.new(pos.X - w / 2, pos.Y - h / 2)
											box.Color = col
											box.Visible = true
										end
									end
								end
							end
						end
					end
					for plr, box in pairs(boxes) do
						if not seen[plr] then
							box.Visible = false
						end
					end
				end))
				mod:clean(clearESP)
			end,
			about = "Shows 2D boxes around other players."
		})
		rangeSlider = mod:slider("Range", { min = 8, max = 1024, default = 1024 })
		enemyColor = mod:color("Player Color", { hue = 0, sat = 0.85, value = 1 })
	end

	-- =========================================================================
	-- 2. NameTags (Render)
	-- =========================================================================
	if not hasModule(slinky, "NameTags") then
		local mod
		local scaleSlider
		local healthToggle
		local distToggle
		local tags = {}

		local function clearTags()
			for _, bb in pairs(tags) do
				pcall(function() bb:Destroy() end)
			end
			table.clear(tags)
		end

		mod = renderCat:module("NameTags", {
			toggled = function(on)
				if not on then
					clearTags()
					return
				end
				mod:clean(RunService.RenderStepped:Connect(function()
					local cam = Workspace.CurrentCamera
					for _, plr in ipairs(Players:GetPlayers()) do
						if plr ~= lplr and plr.Character then
							local head = plr.Character:FindFirstChild("Head")
							local hum = plr.Character:FindFirstChildOfClass("Humanoid")
							if head and hum and hum.Health > 0 then
								local bb = tags[plr]
								if not bb or bb.Parent ~= head then
									if bb then pcall(function() bb:Destroy() end) end
									bb = Instance.new("BillboardGui")
									bb.Name = "SarHub_NameTag"
									bb.AlwaysOnTop = true
									bb.Size = UDim2.fromOffset(140 * scaleSlider.value, 28 * scaleSlider.value)
									bb.StudsOffset = Vector3.new(0, 2.5, 0)
									bb.Adornee = head
									bb.Parent = head

									local lbl = Instance.new("TextLabel")
									lbl.Name = "Label"
									lbl.Size = UDim2.fromScale(1, 1)
									lbl.BackgroundTransparency = 0.4
									lbl.BackgroundColor3 = Color3.fromRGB(15, 15, 20)
									lbl.TextColor3 = Color3.new(1, 1, 1)
									lbl.TextScaled = true
									lbl.Font = Enum.Font.GothamBold
									lbl.Parent = bb
									tags[plr] = bb
								end
								local lbl = bb:FindFirstChild("Label")
								if lbl then
									local text = plr.DisplayName
									if healthToggle.enabled then
										text = text .. " [" .. math.floor(hum.Health) .. "]"
									end
									if distToggle.enabled and cam then
										local d = math.floor((head.Position - cam.CFrame.Position).Magnitude)
										text = text .. " (" .. d .. "m)"
									end
									lbl.Text = text
								end
							end
						end
					end
				end))
				mod:clean(clearTags)
			end,
			about = "Shows clear name tags above other players."
		})
		scaleSlider = mod:slider("Scale", { min = 0.5, max = 2, default = 1, decimal = 10 })
		healthToggle = mod:toggle("Health", { default = true })
		distToggle = mod:toggle("Distance", { default = true })
	end

	-- =========================================================================
	-- 3. Arrows (Render)
	-- =========================================================================
	if not hasModule(slinky, "Arrows") then
		local mod
		local rangeSlider
		local radiusSlider
		local arrows = {}

		local function clearArrows()
			for _, tri in pairs(arrows) do
				pcall(function() tri:Remove() end)
			end
			table.clear(arrows)
		end

		mod = renderCat:module("Arrows", {
			toggled = function(on)
				if not on then
					clearArrows()
					return
				end
				if type(Drawing) ~= "table" and type(Drawing) ~= "userdata" then
					pcall(function() mod:flip() end)
					return
				end
				mod:clean(RunService.RenderStepped:Connect(function()
					local cam = Workspace.CurrentCamera
					if not cam then
						return
					end
					local center = cam.ViewportSize / 2
					local r = radiusSlider.value
					local seen = {}
					for _, plr in ipairs(Players:GetPlayers()) do
						if plr ~= lplr and plr.Character then
							local hrp = plr.Character:FindFirstChild("HumanoidRootPart")
							if hrp and (hrp.Position - cam.CFrame.Position).Magnitude <= rangeSlider.value then
								local _, onScreen = cam:WorldToViewportPoint(hrp.Position)
								if not onScreen then
									seen[plr] = true
									local tri = arrows[plr]
									if not tri then
										local ok, t = pcall(Drawing.new, "Triangle")
										if ok and t then
											t.Filled = true
											t.Color = Color3.fromRGB(255, 80, 80)
											arrows[plr] = t
											tri = t
										end
									end
									if tri then
										local rel = cam.CFrame:PointToObjectSpace(hrp.Position)
										local angle = math.atan2(rel.X, -rel.Z)
										local dir = Vector2.new(math.sin(angle), -math.cos(angle))
										local tip = center + dir * r
										local perp = Vector2.new(-dir.Y, dir.X) * 7
										local base = center + dir * (r - 14)
										tri.PointA = tip
										tri.PointB = base + perp
										tri.PointC = base - perp
										tri.Visible = true
									end
								end
							end
						end
					end
					for plr, tri in pairs(arrows) do
						if not seen[plr] then
							tri.Visible = false
						end
					end
				end))
				mod:clean(clearArrows)
			end,
			about = "Draws pointers around your crosshair towards off-screen players."
		})
		rangeSlider = mod:slider("Max Range", { min = 8, max = 1024, default = 512 })
		radiusSlider = mod:slider("Ring Radius", { min = 20, max = 300, default = 100 })
	end

	-- =========================================================================
	-- 4. Atmosphere (Render)
	-- =========================================================================
	if not hasModule(slinky, "Atmosphere") then
		local mod
		local tintColor
		local densitySlider
		local created = {}

		local function clearAtmo()
			for _, inst in ipairs(created) do
				pcall(function() inst:Destroy() end)
			end
			table.clear(created)
		end

		mod = renderCat:module("Atmosphere", {
			toggled = function(on)
				if not on then
					clearAtmo()
					return
				end
				pcall(function()
					local atmo = Instance.new("Atmosphere")
					atmo.Density = densitySlider.value
					atmo.Color = getColor(tintColor, Color3.fromRGB(180, 200, 255))
					atmo.Parent = Lighting
					table.insert(created, atmo)
				end)
				mod:clean(clearAtmo)
			end,
			about = "Applies a custom Atmosphere effect in Lighting."
		})
		tintColor = mod:color("Color", {
			hue = 0.6,
			sat = 0.3,
			value = 1,
			changed = function(h, s, v)
				for _, inst in ipairs(created) do
					if inst:IsA("Atmosphere") then
						inst.Color = Color3.fromHSV(h, s, v)
					end
				end
			end
		})
		densitySlider = mod:slider("Density", {
			min = 0,
			max = 1,
			default = 0.3,
			decimal = 10,
			changed = function(val)
				for _, inst in ipairs(created) do
					if inst:IsA("Atmosphere") then
						inst.Density = val
					end
				end
			end
		})
	end

	-- =========================================================================
	-- 5. Breadcrumbs (Render)
	-- =========================================================================
	if not hasModule(slinky, "Breadcrumbs") then
		local mod
		local fadeIn
		local fadeOut
		local lifetimeSlider
		local trail

		mod = renderCat:module("Breadcrumbs", {
			toggled = function(on)
				if not on then
					trail = nil
					return
				end
				local function attach(char)
					local hrp = char and char:FindFirstChild("HumanoidRootPart")
					if not hrp then
						return
					end
					local a0 = Instance.new("Attachment")
					a0.Position = Vector3.new(0, 0.5, 0)
					a0.Parent = hrp
					local a1 = Instance.new("Attachment")
					a1.Position = Vector3.new(0, -0.5, 0)
					a1.Parent = hrp
					trail = Instance.new("Trail")
					trail.Attachment0 = a0
					trail.Attachment1 = a1
					trail.Lifetime = lifetimeSlider.value
					trail.Color = ColorSequence.new(getColor(fadeIn, Color3.new(0.2, 0.8, 1)), getColor(fadeOut, Color3.new(1, 1, 1)))
					trail.FaceCamera = true
					trail.Parent = hrp
					mod:clean(trail)
					mod:clean(a0)
					mod:clean(a1)
				end
				if lplr and lplr.Character then
					attach(lplr.Character)
				end
				if lplr then
					mod:clean(lplr.CharacterAdded:Connect(function(char)
						if mod.enabled then
							task.wait(0.2)
							attach(char)
						end
					end))
				end
			end,
			about = "Leaves a trail behind your character as you move."
		})
		fadeIn = mod:color("Fade In", { hue = 0.55, sat = 0.8, value = 1 })
		fadeOut = mod:color("Fade Out", { hue = 0.8, sat = 0.5, value = 1 })
		lifetimeSlider = mod:slider("Lifetime", { min = 0.5, max = 5, default = 2.5, decimal = 10 })
	end

	-- =========================================================================
	-- 6. Cape (Render)
	-- =========================================================================
	if not hasModule(slinky, "Cape") then
		local mod
		local colorOpt

		mod = renderCat:module("Cape", {
			toggled = function(on)
				if not on then
					return
				end
				local function attachCape(char)
					local torso = char and (char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso"))
					if not torso then
						return
					end
					local part = Instance.new("Part")
					part.Name = "SarHub_Cape"
					part.Size = Vector3.new(2, 3.6, 0.1)
					part.CanCollide = false
					part.CanQuery = false
					part.Massless = true
					part.Material = Enum.Material.SmoothPlastic
					part.Color = getColor(colorOpt, Color3.fromRGB(30, 30, 40))
					part.CFrame = torso.CFrame * CFrame.new(0, -1, 0.6)
					part.Parent = char
					local weld = Instance.new("WeldConstraint")
					weld.Part0 = torso
					weld.Part1 = part
					weld.Parent = part
					mod:clean(part)
				end
				if lplr and lplr.Character then
					attachCape(lplr.Character)
				end
				if lplr then
					mod:clean(lplr.CharacterAdded:Connect(function(char)
						if mod.enabled then
							task.wait(0.2)
							attachCape(char)
						end
					end))
				end
			end,
			about = "Gives your character a cape."
		})
		colorOpt = mod:color("Color", { hue = 0.65, sat = 0.5, value = 0.25 })
	end

	-- =========================================================================
	-- 7. China Hat (Render)
	-- =========================================================================
	if not hasModule(slinky, "China Hat") then
		local mod
		local colorOpt

		mod = renderCat:module("China Hat", {
			toggled = function(on)
				if not on then
					return
				end
				local function attachHat(char)
					local head = char and char:FindFirstChild("Head")
					if not head then
						return
					end
					local hat = Instance.new("Part")
					hat.Name = "SarHub_ChinaHat"
					hat.Size = Vector3.new(3, 0.7, 3)
					hat.CanCollide = false
					hat.CanQuery = false
					hat.Massless = true
					hat.Material = Enum.Material.ForceField
					hat.Color = getColor(colorOpt, Color3.fromRGB(120, 200, 255))
					hat.Transparency = 1 - (colorOpt.opacity or 0.7)
					hat.CFrame = head.CFrame * CFrame.new(0, 1, 0)
					hat.Parent = Workspace.CurrentCamera or char
					local mesh = Instance.new("SpecialMesh")
					mesh.MeshType = Enum.MeshType.FileMesh
					mesh.MeshId = "http://www.roblox.com/asset/?id=1778999"
					mesh.Scale = Vector3.new(1.5, 0.7, 1.5)
					mesh.Parent = hat
					local weld = Instance.new("WeldConstraint")
					weld.Part0 = hat
					weld.Part1 = head
					weld.Parent = hat
					mod:clean(hat)
				end
				if lplr and lplr.Character then
					attachHat(lplr.Character)
				end
				if lplr then
					mod:clean(lplr.CharacterAdded:Connect(function(char)
						if mod.enabled then
							task.wait(0.2)
							attachHat(char)
						end
					end))
				end
			end,
			about = "Puts a china hat on your head."
		})
		colorOpt = mod:color("Hat Color", { hue = 0.55, sat = 0.6, value = 1, opacity = 0.7 })
	end

	-- =========================================================================
	-- 8. Clean Kit (Render)
	-- =========================================================================
	if not hasModule(slinky, "Clean Kit") then
		local mod
		local oldSpawnOrb

		mod = renderCat:module("Clean Kit", {
			toggled = function(on)
				pcall(function()
					local bw = shared.bedwars
					local ctrl = bw and bw.WindWalkerController
					if on then
						if ctrl then
							oldSpawnOrb = rawget(ctrl, "spawnOrb")
							ctrl.spawnOrb = function() end
						end
						local pg = lplr and lplr:FindFirstChildOfClass("PlayerGui")
						if pg then
							local eff = pg:FindFirstChild("WindWalkerEffect", true)
							if eff and eff:IsA("GuiObject") then
								eff.Visible = false
							end
						end
					else
						if ctrl and oldSpawnOrb then
							ctrl.spawnOrb = oldSpawnOrb
						end
						oldSpawnOrb = nil
					end
				end)
			end,
			about = "Hides Zephyr orbs and status indicator."
		})
	end

	-- =========================================================================
	-- 9. Clock (Render)
	-- =========================================================================
	if not hasModule(slinky, "Clock") then
		local mod
		local tfToggle
		local label
		local gui

		mod = renderCat:module("Clock", {
			toggled = function(on)
				if on then
					label, gui = createHudLabel("Clock", "0:00 PM", mod.frame)
					if gui then
						mod:clean(gui)
					elseif label then
						mod:clean(label)
					end
					task.spawn(function()
						while mod.enabled do
							pcall(function()
								if label then
									label.Text = DateTime.now():FormatLocalTime("LT", tfToggle.enabled and "zh-cn" or "en-us")
								end
							end)
							task.wait(1)
						end
					end)
				else
					label = nil
					gui = nil
				end
			end,
			about = "Shows your local time on screen."
		})
		tfToggle = mod:toggle("24 Hour Clock", { default = false })
	end

	-- =========================================================================
	-- 10. Damage Indicator (Render)
	-- =========================================================================
	if not hasModule(slinky, "Damage Indicator") then
		local mod
		local colorOpt
		local sizeSlider

		mod = renderCat:module("Damage Indicator", {
			toggled = function(on)
				pcall(function()
					local bw = shared.bedwars
					local di = bw and bw.DamageIndicator
					if type(di) == "table" and on then
						di.textSize = sizeSlider.value
						di.baseColor = getColor(colorOpt, Color3.new(1, 0.2, 0.2))
					end
				end)
			end,
			about = "Restyles the damage numbers that pop up on hits."
		})
		colorOpt = mod:color("Color", { hue = 0, sat = 0.85, value = 1 })
		sizeSlider = mod:slider("Size", { min = 1, max = 32, default = 24 })
	end

	-- =========================================================================
	-- 11. Hit Color (Render)
	-- =========================================================================
	if not hasModule(slinky, "Hit Color") then
		local mod
		local colorOpt
		local done = {}

		mod = renderCat:module("Hit Color", {
			toggled = function(on)
				if on then
					task.spawn(function()
						while mod.enabled do
							local fill = getColor(colorOpt, Color3.new(1, 0, 0))
							local trans = colorOpt.opacity or 0.4
							for _, plr in ipairs(Players:GetPlayers()) do
								local hl = plr.Character and plr.Character:FindFirstChild("_DamageHighlight_")
								if hl and hl:IsA("Highlight") then
									done[hl] = true
									hl.FillColor = fill
									hl.FillTransparency = trans
								end
							end
							task.wait(0.1)
						end
					end)
				else
					for hl in pairs(done) do
						pcall(function()
							hl.FillColor = Color3.new(1, 0, 0)
							hl.FillTransparency = 0.4
						end)
					end
					table.clear(done)
				end
			end,
			about = "Recolors the red highlight players get when hit."
		})
		colorOpt = mod:color("Color", { hue = 0, sat = 1, value = 1, opacity = 0.4 })
	end

	-- =========================================================================
	-- 12. Interface (Render)
	-- =========================================================================
	if not hasModule(slinky, "Interface") then
		local mod
		local healthColor

		mod = renderCat:module("Interface", {
			toggled = function(on)
				if on then
					pcall(function()
						local pg = lplr and lplr:FindFirstChildOfClass("PlayerGui")
						local hotbar = pg and pg:FindFirstChild("hotbar")
						local wrapper = hotbar and hotbar:FindFirstChild("HealthbarProgressWrapper", true)
						if wrapper and wrapper:FindFirstChild("1") then
							wrapper["1"].BackgroundColor3 = getColor(healthColor, Color3.fromRGB(80, 220, 120))
						end
					end)
				end
			end,
			about = "Restyles the BedWars hotbar and health bar."
		})
		healthColor = mod:color("Health Color", { hue = 0.35, sat = 0.7, value = 0.9 })
	end

	-- =========================================================================
	-- 13. Keystrokes (Render)
	-- =========================================================================
	if not hasModule(slinky, "Keystrokes") then
		local mod
		local label
		local gui

		mod = renderCat:module("Keystrokes", {
			toggled = function(on)
				if on then
					label, gui = createHudLabel("Keystrokes", "W A S D", mod.frame)
					if gui then
						mod:clean(gui)
					elseif label then
						mod:clean(label)
					end
					mod:clean(RunService.RenderStepped:Connect(function()
						if not label then
							return
						end
						local parts = {}
						for _, k in ipairs({ Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.Space }) do
							if UserInputService:IsKeyDown(k) then
								table.insert(parts, k == Enum.KeyCode.Space and "SPC" or k.Name)
							end
						end
						label.Text = #parts > 0 and table.concat(parts, " ") or "-"
					end))
				else
					label = nil
					gui = nil
				end
			end,
			about = "Shows your movement keys on screen."
		})
	end

	-- =========================================================================
	-- 14. Kill Effect (Render)
	-- =========================================================================
	if not hasModule(slinky, "Kill Effect") then
		local mod
		local modeDrop

		mod = renderCat:module("Kill Effect", {
			toggled = function(on)
				pcall(function()
					if lplr then
						lplr:SetAttribute("KillEffectType", on and modeDrop.value or "default")
					end
				end)
			end,
			about = "Plays your chosen effect when you get a final kill."
		})
		modeDrop = mod:dropdown("Mode", {
			choices = { "default", "Gravity", "Lightning", "Delete" }
		})
	end

	-- =========================================================================
	-- 15. Bed Break Effect (Render)
	-- =========================================================================
	if not hasModule(slinky, "Bed Break Effect") then
		local mod
		local effectDrop

		mod = renderCat:module("Bed Break Effect", {
			toggled = function(on)
				if not on then
					return
				end
				pcall(function()
					local bw = shared.bedwars
					if bw and lplr then
						lplr:SetAttribute("BedBreakEffectType", effectDrop.value)
					end
				end)
			end,
			about = "Plays an effect of your choice when a bed is broken."
		})
		effectDrop = mod:dropdown("Effect", {
			choices = { "default", "explode", "fireworks" }
		})
	end

	-- =========================================================================
	-- 16. MotionBlur (Render)
	-- =========================================================================
	if not hasModule(slinky, "MotionBlur") then
		local mod
		local strengthSlider

		mod = renderCat:module("MotionBlur", {
			toggled = function(on)
				if not on then
					return
				end
				local blur = Instance.new("BlurEffect")
				blur.Size = 0
				blur.Parent = Lighting
				mod:clean(blur)
				local lastLook
				mod:clean(RunService.RenderStepped:Connect(function(dt)
					local cam = Workspace.CurrentCamera
					if not cam then
						return
					end
					local look = cam.CFrame.LookVector
					if lastLook then
						local angle = math.deg(math.atan2(look:Cross(lastLook).Magnitude, look:Dot(lastLook)))
						local target = math.clamp((angle / math.max(dt, 1e-4)) * 0.02 * (strengthSlider.value / 100), 0, 12)
						blur.Size = target
					end
					lastLook = look
				end))
			end,
			about = "Blurs the screen on fast camera turns."
		})
		strengthSlider = mod:slider("Strength", { min = 10, max = 100, default = 50 })
	end

	-- =========================================================================
	-- 17. PlayerModel (Render)
	-- =========================================================================
	if not hasModule(slinky, "PlayerModel") then
		local mod
		local scaleSlider
		local models = {}

		local function clearModels()
			for _, part in pairs(models) do
				pcall(function() part:Destroy() end)
			end
			table.clear(models)
		end

		mod = renderCat:module("PlayerModel", {
			toggled = function(on)
				if not on then
					clearModels()
					return
				end
				mod:clean(RunService.Heartbeat:Connect(function()
					for _, plr in ipairs(Players:GetPlayers()) do
						if plr ~= lplr and plr.Character then
							local hrp = plr.Character:FindFirstChild("HumanoidRootPart")
							if hrp and not models[plr] then
								local p = Instance.new("Part")
								p.Name = "SarHub_PlayerModel"
								p.Size = Vector3.new(2, 4, 2) * scaleSlider.value
								p.CanCollide = false
								p.CanQuery = false
								p.Massless = true
								p.Material = Enum.Material.ForceField
								p.Color = Color3.fromRGB(100, 180, 255)
								p.CFrame = hrp.CFrame
								p.Parent = plr.Character
								local w = Instance.new("WeldConstraint")
								w.Part0 = hrp
								w.Part1 = p
								w.Parent = p
								models[plr] = p
							end
						end
					end
				end))
				mod:clean(clearModels)
			end,
			about = "Puts a custom 3D model on other players."
		})
		scaleSlider = mod:slider("Scale", { min = 0.5, max = 2, default = 1, decimal = 10 })
	end

	-- =========================================================================
	-- 18. Reach Display (Render)
	-- =========================================================================
	if not hasModule(slinky, "Reach Display") then
		local mod
		local label
		local gui

		mod = renderCat:module("Reach Display", {
			toggled = function(on)
				if on then
					label, gui = createHudLabel("ReachDisplay", "0.00 studs", mod.frame)
					if gui then
						mod:clean(gui)
					elseif label then
						mod:clean(label)
					end
					task.spawn(function()
						while mod.enabled do
							pcall(function()
								local bw = shared.bedwars
								local val = bw and bw.lastAttackReach or "0.00"
								if label then
									label.Text = tostring(val) .. " studs"
								end
							end)
							task.wait(0.4)
						end
					end)
				else
					label = nil
					gui = nil
				end
			end,
			about = "Shows the distance of your last hit."
		})
	end

	-- =========================================================================
	-- 19. Search (Render)
	-- =========================================================================
	if not hasModule(slinky, "Search") then
		local mod
		local partBox
		local colorOpt
		local highlights = {}

		local function clearSearch()
			for _, box in pairs(highlights) do
				pcall(function() box:Destroy() end)
			end
			table.clear(highlights)
		end

		mod = renderCat:module("Search", {
			toggled = function(on)
				if not on then
					clearSearch()
					return
				end
				local targetName = tostring(partBox.value or "")
				if targetName ~= "" then
					for _, inst in ipairs(Workspace:GetDescendants()) do
						if inst:IsA("BasePart") and inst.Name == targetName then
							local box = Instance.new("SelectionBox")
							box.Adornee = inst
							box.Color3 = getColor(colorOpt, Color3.new(0, 1, 0))
							box.Parent = inst
							highlights[inst] = box
						end
					end
				end
				mod:clean(clearSearch)
			end,
			about = "Shows boxes around parts you name."
		})
		partBox = mod:textbox("Part Name", { placeholder = "Part name" })
		colorOpt = mod:color("Color", { hue = 0.33, sat = 0.9, value = 1 })
	end

	-- =========================================================================
	-- 20. SoundChanger (Render)
	-- =========================================================================
	if not hasModule(slinky, "SoundChanger") then
		local mod
		local idBox
		local oldPlay

		mod = renderCat:module("SoundChanger", {
			toggled = function(on)
				pcall(function()
					local bw = shared.bedwars
					local audio = bw and bw.AudioManager
					if type(audio) ~= "table" then
						return
					end
					if on then
						oldPlay = oldPlay or audio.playAudio
						if type(oldPlay) == "function" then
							audio.playAudio = function(self, soundId, ...)
								local custom = tostring(idBox.value or "")
								if custom ~= "" then
									soundId = "rbxassetid://" .. custom
								end
								return oldPlay(self, soundId, ...)
							end
						end
					elseif oldPlay then
						audio.playAudio = oldPlay
						oldPlay = nil
					end
				end)
			end,
			about = "Replaces game sounds with your chosen asset id."
		})
		idBox = mod:textbox("Asset Id", { placeholder = "rbxassetid" })
	end

	-- =========================================================================
	-- 21. Speedmeter (Render)
	-- =========================================================================
	if not hasModule(slinky, "Speedmeter") then
		local mod
		local label
		local gui

		mod = renderCat:module("Speedmeter", {
			toggled = function(on)
				if on then
					label, gui = createHudLabel("Speedmeter", "0 sps", mod.frame)
					if gui then
						mod:clean(gui)
					elseif label then
						mod:clean(label)
					end
					task.spawn(function()
						while mod.enabled do
							local hrp = lplr and lplr.Character and lplr.Character:FindFirstChild("HumanoidRootPart")
							local p1 = hrp and (hrp.Position * Vector3.new(1, 0, 1)) or Vector3.zero
							local dt = task.wait(0.2)
							local hrp2 = lplr and lplr.Character and lplr.Character:FindFirstChild("HumanoidRootPart")
							local p2 = hrp2 and (hrp2.Position * Vector3.new(1, 0, 1)) or Vector3.zero
							if label then
								label.Text = tostring(math.round(((p1 - p2) / math.max(dt, 0.01)).Magnitude)) .. " sps"
							end
						end
					end)
				else
					label = nil
					gui = nil
				end
			end,
			about = "Shows how fast you are moving in studs per second."
		})
	end

	-- =========================================================================
	-- 22. Time Changer (Render)
	-- =========================================================================
	if not hasModule(slinky, "Time Changer") then
		local mod
		local timeSlider
		local oldTime

		mod = renderCat:module("Time Changer", {
			toggled = function(on)
				if on then
					oldTime = Lighting.TimeOfDay
					Lighting.TimeOfDay = tostring(math.floor(timeSlider.value)) .. ":00:00"
				elseif oldTime then
					Lighting.TimeOfDay = oldTime
					oldTime = nil
				end
			end,
			about = "Sets the time of day to the hour you choose."
		})
		timeSlider = mod:slider("Time", {
			min = 0,
			max = 24,
			default = 12,
			changed = function(val)
				if mod.enabled then
					Lighting.TimeOfDay = tostring(math.floor(val)) .. ":00:00"
				end
			end
		})
	end

	-- =========================================================================
	-- 23. UI Cleanup (Render)
	-- =========================================================================
	if not hasModule(slinky, "UI Cleanup") then
		local mod
		local tabListToggle

		mod = renderCat:module("UI Cleanup", {
			toggled = function(on)
				pcall(function()
					if tabListToggle.enabled then
						StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, on)
					end
				end)
			end,
			about = "Tidies up the BedWars HUD and removes clutter."
		})
		tabListToggle = mod:toggle("Old Tab List", { default = false })
	end

	-- =========================================================================
	-- 24. WinEffect (Render)
	-- =========================================================================
	if not hasModule(slinky, "WinEffect") then
		local mod
		local effectDrop

		mod = renderCat:module("WinEffect", {
			toggled = function(on)
				pcall(function()
					if lplr then
						lplr:SetAttribute("WinEffectType", on and effectDrop.value or "default")
					end
				end)
			end,
			about = "Plays the win effect of your choice when a match ends."
		})
		effectDrop = mod:dropdown("Effects", {
			choices = { "default", "fireworks", "confetti" }
		})
	end

	-- =========================================================================
	-- 25. Xray (World)
	-- =========================================================================
	if not hasModule(slinky, "Xray") then
		local mod
		local modified = {}

		local function applyXray(inst)
			if inst:IsA("BasePart") and not inst:IsDescendantOf(lplr and lplr.Character or Workspace) then
				if modified[inst] == nil then
					modified[inst] = inst.LocalTransparencyModifier
					inst.LocalTransparencyModifier = 0.7
				end
			end
		end

		mod = worldCat:module("Xray", {
			toggled = function(on)
				if on then
					for _, inst in ipairs(Workspace:GetDescendants()) do
						applyXray(inst)
					end
					mod:clean(Workspace.DescendantAdded:Connect(applyXray))
					mod:clean(function()
						for inst, orig in pairs(modified) do
							pcall(function() inst.LocalTransparencyModifier = orig end)
						end
						table.clear(modified)
					end)
				end
			end,
			about = "Makes the world see-through so you can look past walls."
		})
	end

	-- =========================================================================
	-- 26. ZoomUnlocker (Render)
	-- =========================================================================
	if not hasModule(slinky, "ZoomUnlocker") then
		local mod
		local maxZoomSlider
		local origMax

		mod = renderCat:module("ZoomUnlocker", {
			toggled = function(on)
				if not lplr then
					return
				end
				if on then
					origMax = lplr.CameraMaxZoomDistance
					lplr.CameraMaxZoomDistance = maxZoomSlider.value
					mod:clean(lplr:GetPropertyChangedSignal("CameraMaxZoomDistance"):Connect(function()
						if mod.enabled and lplr.CameraMinZoomDistance < lplr.CameraMaxZoomDistance then
							lplr.CameraMaxZoomDistance = maxZoomSlider.value
						end
					end))
				elseif origMax then
					lplr.CameraMaxZoomDistance = origMax
					origMax = nil
				end
			end,
			about = "Lets you zoom your camera further out."
		})
		maxZoomSlider = mod:slider("Max Zoom Distance", {
			min = 14,
			max = 1000,
			default = 100,
			changed = function(val)
				if mod.enabled and lplr then
					lplr.CameraMaxZoomDistance = val
				end
			end
		})
	end
end

return VisualsB
