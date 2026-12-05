-- Ported Visuals / Render modules from Pistonware into Slinky UI.
-- Exposes: return { Init = function(ctx) ... end }

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local VisualsExtra = {}

local function getCategory(slinky, name)
	if type(slinky) ~= "table" or type(slinky.categories) ~= "table" then
		return nil
	end
	return slinky.categories[name]
end

local function hasModule(slinky, name)
	return type(slinky) == "table" and type(slinky.modules) == "table" and slinky.modules[name] ~= nil
end

local function getColor(colorOpt, fallback)
	if type(colorOpt) == "table" and type(colorOpt.hue) == "number" and type(colorOpt.sat) == "number" and type(colorOpt.value) == "number" then
		return Color3.fromHSV(colorOpt.hue, colorOpt.sat, colorOpt.value)
	end
	return fallback
end

local function destroyInstances(list)
	for _, inst in ipairs(list) do
		pcall(function()
			if typeof(inst) == "Instance" then
				inst:Destroy()
			elseif type(inst) == "table" and type(inst.Remove) == "function" then
				inst:Remove()
			end
		end)
	end
	table.clear(list)
end

function VisualsExtra.Init(ctx)
	if type(ctx) ~= "table" or type(ctx.slinky) ~= "table" then
		return
	end

	local slinky = ctx.slinky
	local RunLoops = ctx.RunLoops
	local entitylib = ctx.entitylib
	local lplr = ctx.lplr or Players.LocalPlayer
	local renderCat = getCategory(slinky, "Render")
	if not renderCat then
		return
	end

	-- =========================================================================
	-- 1. BedESP (Render)
	-- =========================================================================
	if not hasModule(slinky, "BedESP") then
		local colorOpt
		local highlights = {}
		local mod
		mod = renderCat:module("BedESP", {
			about = "Highlights enemy beds through walls.",
			toggled = function(enabled)
				if not enabled then
					destroyInstances(highlights)
					return
				end
				local function refresh()
					pcall(function()
						destroyInstances(highlights)
						if not mod.enabled then
							return
						end
						local myTeam = lplr and lplr:GetAttribute("Team")
						for _, bed in ipairs(CollectionService:GetTagged("bed")) do
							if bed:IsA("BasePart") and bed.Parent then
								local teamAttr = bed:GetAttribute("Team")
								if teamAttr == nil or myTeam == nil or teamAttr ~= myTeam then
									local hl = Instance.new("Highlight")
									hl.FillColor = getColor(colorOpt, Color3.fromRGB(255, 75, 75))
									hl.OutlineColor = Color3.new(1, 1, 1)
									hl.FillTransparency = 0.5
									hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
									hl.Adornee = bed
									hl.Parent = bed
									table.insert(highlights, hl)
								end
							end
						end
					end)
				end
				refresh()
				local conn = CollectionService:GetInstanceAddedSignal("bed"):Connect(refresh)
				mod:clean(conn)
				mod:clean(function()
					destroyInstances(highlights)
				end)
			end,
		})
		colorOpt = mod:color({ name = "Color", hue = 0, sat = 0.85, value = 1, opacity = 0.5 })
	end

	-- =========================================================================
	-- 2. StorageESP (Render)
	-- =========================================================================
	if not hasModule(slinky, "StorageESP") then
		local highlights = {}
		local mod
		mod = renderCat:module("StorageESP", {
			about = "Highlights chests and storage containers.",
			toggled = function(enabled)
				if not enabled then
					destroyInstances(highlights)
					return
				end
				local function refresh()
					pcall(function()
						destroyInstances(highlights)
						if not mod.enabled then
							return
						end
						for _, chest in ipairs(CollectionService:GetTagged("chest")) do
							if chest:IsA("BasePart") and chest.Parent then
								local hl = Instance.new("Highlight")
								hl.FillColor = Color3.fromRGB(255, 200, 60)
								hl.OutlineColor = Color3.new(1, 1, 1)
								hl.FillTransparency = 0.55
								hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
								hl.Adornee = chest
								hl.Parent = chest
								table.insert(highlights, hl)
							end
						end
					end)
				end
				refresh()
				local conn = CollectionService:GetInstanceAddedSignal("chest"):Connect(refresh)
				mod:clean(conn)
				mod:clean(function()
					destroyInstances(highlights)
				end)
			end,
		})
	end

	-- =========================================================================
	-- 3. Health (Render)
	-- =========================================================================
	if not hasModule(slinky, "Health") then
		local healthGui
		local mod
		mod = renderCat:module("Health", {
			about = "Displays a clean numeric health indicator on screen.",
			toggled = function(enabled)
				if not enabled then
					if healthGui then
						pcall(function()
							healthGui:Destroy()
						end)
						healthGui = nil
					end
					return
				end
				pcall(function()
					local pg = lplr and lplr:FindFirstChildOfClass("PlayerGui")
					if not pg then
						return
					end
					local sg = Instance.new("ScreenGui")
					sg.Name = "PW_HealthHUD"
					sg.ResetOnSpawn = false
					sg.Parent = pg
					local lbl = Instance.new("TextLabel")
					lbl.Size = UDim2.fromOffset(140, 32)
					lbl.Position = UDim2.new(0.5, -70, 0.72, 0)
					lbl.BackgroundTransparency = 0.4
					lbl.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
					lbl.TextColor3 = Color3.fromRGB(110, 255, 130)
					lbl.Font = Enum.Font.GothamBold
					lbl.TextSize = 16
					lbl.Text = "HP: --"
					lbl.Parent = sg
					healthGui = sg

					if RunLoops and RunLoops.BindToHeartbeat then
						local conn = RunLoops:BindToHeartbeat("PW_HealthHUD", function()
							pcall(function()
								if not mod.enabled or not lbl.Parent then
									return
								end
								local char = lplr and lplr.Character
								local hum = char and char:FindFirstChildOfClass("Humanoid")
								if hum then
									lbl.Text = string.format("HP: %d / %d", math.floor(hum.Health + 0.5), math.floor(hum.MaxHealth + 0.5))
								end
							end)
						end)
						if conn then
							mod:clean(conn)
						end
					end
				end)
				mod:clean(function()
					if healthGui then
						pcall(function()
							healthGui:Destroy()
						end)
						healthGui = nil
					end
				end)
			end,
		})
	end

	-- =========================================================================
	-- 4. KitESP (Render)
	-- =========================================================================
	if not hasModule(slinky, "KitESP") then
		local billboards = {}
		local mod
		mod = renderCat:module("KitESP", {
			about = "Shows each player's equipped kit above their head.",
			toggled = function(enabled)
				if not enabled then
					destroyInstances(billboards)
					return
				end
				local lastScan = 0
				if RunLoops and RunLoops.BindToHeartbeat then
					local conn = RunLoops:BindToHeartbeat("PW_KitESP", function()
						pcall(function()
							if not mod.enabled then
								return
							end
							local now = os.clock()
							if now - lastScan < 1.0 then
								return
							end
							lastScan = now
							destroyInstances(billboards)
							for _, plr in ipairs(Players:GetPlayers()) do
								if plr ~= lplr and plr.Character then
									local head = plr.Character:FindFirstChild("Head")
									local kit = plr:GetAttribute("PlayingAsKit") or plr:GetAttribute("Kit")
									if head and kit then
										local bb = Instance.new("BillboardGui")
										bb.Size = UDim2.fromOffset(100, 24)
										bb.StudsOffset = Vector3.new(0, 2.8, 0)
										bb.AlwaysOnTop = true
										bb.Adornee = head
										bb.Parent = head
										local txt = Instance.new("TextLabel")
										txt.Size = UDim2.fromScale(1, 1)
										txt.BackgroundTransparency = 1
										txt.TextColor3 = Color3.fromRGB(255, 225, 110)
										txt.TextStrokeTransparency = 0.4
										txt.Font = Enum.Font.GothamSemibold
										txt.TextSize = 13
										txt.Text = tostring(kit)
										txt.Parent = bb
										table.insert(billboards, bb)
									end
								end
							end
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
				mod:clean(function()
					destroyInstances(billboards)
				end)
			end,
		})
	end

	-- =========================================================================
	-- 5. Transparency (Render)
	-- =========================================================================
	if not hasModule(slinky, "Transparency") then
		local saved = {}
		local alphaSlider
		local mod
		local function restore()
			for part, orig in pairs(saved) do
				pcall(function()
					if part and part.Parent then
						part.LocalTransparencyModifier = orig
					end
				end)
			end
			table.clear(saved)
		end
		mod = renderCat:module("Transparency", {
			about = "Makes your own character semi-transparent in third person.",
			toggled = function(enabled)
				if not enabled then
					restore()
					return
				end
				if RunLoops and RunLoops.BindToRenderStep then
					local conn = RunLoops:BindToRenderStep("PW_Transparency", function()
						pcall(function()
							if not mod.enabled then
								return
							end
							local char = lplr and lplr.Character
							if not char then
								return
							end
							for _, part in ipairs(char:GetDescendants()) do
								if part:IsA("BasePart") then
									if saved[part] == nil then
										saved[part] = part.LocalTransparencyModifier
									end
									part.LocalTransparencyModifier = alphaSlider.value
								end
							end
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
				mod:clean(restore)
			end,
		})
		alphaSlider = mod:slider({ name = "Amount", min = 0.1, max = 0.95, default = 0.5, decimal = 10 })
	end

	-- =========================================================================
	-- 6. Fullbright (Render)
	-- =========================================================================
	if not hasModule(slinky, "Fullbright") then
		local savedLighting = {}
		local mod
		local function restoreLighting()
			pcall(function()
				for k, v in pairs(savedLighting) do
					Lighting[k] = v
				end
				table.clear(savedLighting)
			end)
		end
		mod = renderCat:module("Fullbright", {
			about = "Removes darkness and shadows for full visibility.",
			toggled = function(enabled)
				if not enabled then
					restoreLighting()
					return
				end
				pcall(function()
					savedLighting.Brightness = Lighting.Brightness
					savedLighting.ClockTime = Lighting.ClockTime
					savedLighting.GlobalShadows = Lighting.GlobalShadows
					savedLighting.Ambient = Lighting.Ambient
					Lighting.Brightness = 2
					Lighting.ClockTime = 14
					Lighting.GlobalShadows = false
					Lighting.Ambient = Color3.new(1, 1, 1)
				end)
				mod:clean(restoreLighting)
			end,
		})
	end

	-- =========================================================================
	-- 7. Chams (Render)
	-- =========================================================================
	if not hasModule(slinky, "Chams") then
		local chamsList = {}
		local colorOpt
		local mod
		mod = renderCat:module("Chams", {
			about = "Renders colored highlights on enemy players through walls.",
			toggled = function(enabled)
				if not enabled then
					destroyInstances(chamsList)
					return
				end
				local lastRefresh = 0
				if RunLoops and RunLoops.BindToHeartbeat then
					local conn = RunLoops:BindToHeartbeat("PW_Chams", function()
						pcall(function()
							if not mod.enabled then
								return
							end
							local now = os.clock()
							if now - lastRefresh < 0.75 then
								return
							end
							lastRefresh = now
							destroyInstances(chamsList)
							for _, plr in ipairs(Players:GetPlayers()) do
								if plr ~= lplr and plr.Character and (not plr.Team or plr.Team ~= lplr.Team) then
									local hl = Instance.new("Highlight")
									hl.FillColor = getColor(colorOpt, Color3.fromRGB(255, 80, 120))
									hl.OutlineColor = Color3.new(1, 1, 1)
									hl.FillTransparency = 0.5
									hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
									hl.Adornee = plr.Character
									hl.Parent = plr.Character
									table.insert(chamsList, hl)
								end
							end
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
				mod:clean(function()
					destroyInstances(chamsList)
				end)
			end,
		})
		colorOpt = mod:color({ name = "Color", hue = 0.92, sat = 0.85, value = 1, opacity = 0.5 })
	end

	-- =========================================================================
	-- 8. Tracers (Render)
	-- =========================================================================
	if not hasModule(slinky, "Tracers") then
		local lines = {}
		local colorOpt
		local mod
		local function clearLines()
			for _, line in ipairs(lines) do
				pcall(function()
					line.Visible = false
					line:Remove()
				end)
			end
			table.clear(lines)
		end
		mod = renderCat:module("Tracers", {
			about = "Draws lines from screen bottom to enemy players.",
			toggled = function(enabled)
				if not enabled then
					clearLines()
					return
				end
				if type(Drawing) ~= "table" and type(Drawing) ~= "function" then
					return
				end
				if RunLoops and RunLoops.BindToRenderStep then
					local conn = RunLoops:BindToRenderStep("PW_Tracers", function()
						pcall(function()
							if not mod.enabled then
								return
							end
							local cam = Workspace.CurrentCamera
							if not cam then
								return
							end
							local vp = cam.ViewportSize
							local idx = 0
							for _, plr in ipairs(Players:GetPlayers()) do
								if plr ~= lplr and plr.Character and (not plr.Team or plr.Team ~= lplr.Team) then
									local root = plr.Character:FindFirstChild("HumanoidRootPart")
									if root then
										local pos, onScreen = cam:WorldToViewportPoint(root.Position)
										if onScreen then
											idx += 1
											local line = lines[idx]
											if not line then
												line = Drawing.new("Line")
												line.Thickness = 1.5
												lines[idx] = line
											end
											line.From = Vector2.new(vp.X / 2, vp.Y)
											line.To = Vector2.new(pos.X, pos.Y)
											line.Color = getColor(colorOpt, Color3.fromRGB(255, 95, 95))
											line.Visible = true
										end
									end
								end
							end
							for i = idx + 1, #lines do
								if lines[i] then
									lines[i].Visible = false
								end
							end
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
				mod:clean(clearLines)
			end,
		})
		colorOpt = mod:color({ name = "Color", hue = 0, sat = 0.85, value = 1, opacity = 1 })
	end

	-- =========================================================================
	-- 9. Waypoints (Render)
	-- =========================================================================
	if not hasModule(slinky, "Waypoints") then
		local markers = {}
		local mod
		mod = renderCat:module("Waypoints", {
			about = "Marks team beds and diamond/emerald generators.",
			toggled = function(enabled)
				if not enabled then
					destroyInstances(markers)
					return
				end
				pcall(function()
					for _, bed in ipairs(CollectionService:GetTagged("bed")) do
						if bed:IsA("BasePart") then
							local bb = Instance.new("BillboardGui")
							bb.Size = UDim2.fromOffset(80, 20)
							bb.StudsOffset = Vector3.new(0, 3, 0)
							bb.AlwaysOnTop = true
							bb.Adornee = bed
							bb.Parent = bed
							local lbl = Instance.new("TextLabel")
							lbl.Size = UDim2.fromScale(1, 1)
							lbl.BackgroundTransparency = 1
							lbl.TextColor3 = Color3.fromRGB(255, 130, 130)
							lbl.Font = Enum.Font.GothamBold
							lbl.TextSize = 12
							lbl.Text = "BED"
							lbl.Parent = bb
							table.insert(markers, bb)
						end
					end
				end)
				mod:clean(function()
					destroyInstances(markers)
				end)
			end,
		})
	end

	-- =========================================================================
	-- 10. Crosshair (Render)
	-- =========================================================================
	if not hasModule(slinky, "Crosshair") then
		local sizeSlider, colorOpt
		local crossLines = {}
		local mod
		local function clearCross()
			for _, l in ipairs(crossLines) do
				pcall(function()
					l.Visible = false
					l:Remove()
				end)
			end
			table.clear(crossLines)
		end
		mod = renderCat:module("Crosshair", {
			about = "Draws a custom crosshair in the center of the screen.",
			toggled = function(enabled)
				if not enabled then
					clearCross()
					return
				end
				if type(Drawing) ~= "table" and type(Drawing) ~= "function" then
					return
				end
				local hLine = Drawing.new("Line")
				local vLine = Drawing.new("Line")
				hLine.Thickness = 1.5
				vLine.Thickness = 1.5
				crossLines = { hLine, vLine }
				if RunLoops and RunLoops.BindToRenderStep then
					local conn = RunLoops:BindToRenderStep("PW_Crosshair", function()
						pcall(function()
							if not mod.enabled then
								return
							end
							local cam = Workspace.CurrentCamera
							if not cam then
								return
							end
							local cx, cy = cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2
							local sz = sizeSlider.value
							local col = getColor(colorOpt, Color3.new(1, 1, 1))
							hLine.From = Vector2.new(cx - sz, cy)
							hLine.To = Vector2.new(cx + sz, cy)
							hLine.Color = col
							hLine.Visible = true
							vLine.From = Vector2.new(cx, cy - sz)
							vLine.To = Vector2.new(cx, cy + sz)
							vLine.Color = col
							vLine.Visible = true
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
				mod:clean(clearCross)
			end,
		})
		sizeSlider = mod:slider({ name = "Size", min = 4, max = 24, default = 8, suffix = "px" })
		colorOpt = mod:color({ name = "Color", hue = 0, sat = 0, value = 1, opacity = 1 })
	end

	-- =========================================================================
	-- 11. Viewmodel (Render)
	-- =========================================================================
	if not hasModule(slinky, "Viewmodel") then
		local xSlider, ySlider, zSlider
		local mod
		mod = renderCat:module("Viewmodel", {
			about = "Offsets the first-person viewmodel position.",
			toggled = function(enabled)
				if not enabled then
					return
				end
				if RunLoops and RunLoops.BindToRenderStep then
					local conn = RunLoops:BindToRenderStep("PW_Viewmodel", function()
						pcall(function()
							if not mod.enabled then
								return
							end
							local cam = Workspace.CurrentCamera
							local vm = cam and cam:FindFirstChild("Viewmodel")
							local root = vm and vm:FindFirstChild("HumanoidRootPart")
							if root then
								root.CFrame = root.CFrame * CFrame.new(xSlider.value, ySlider.value, zSlider.value)
							end
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
			end,
		})
		xSlider = mod:slider({ name = "Offset X", min = -2, max = 2, default = 0, decimal = 10 })
		ySlider = mod:slider({ name = "Offset Y", min = -2, max = 2, default = 0, decimal = 10 })
		zSlider = mod:slider({ name = "Offset Z", min = -2, max = 2, default = 0, decimal = 10 })
	end

	-- =========================================================================
	-- 12. FOV (Render)
	-- =========================================================================
	if not hasModule(slinky, "FOV") then
		local fovSlider
		local origFov
		local mod
		local function restoreFov()
			pcall(function()
				local cam = Workspace.CurrentCamera
				if cam and origFov then
					cam.FieldOfView = origFov
				end
				origFov = nil
			end)
		end
		mod = renderCat:module("FOV", {
			about = "Overrides the camera Field of View.",
			toggled = function(enabled)
				if not enabled then
					restoreFov()
					return
				end
				local cam = Workspace.CurrentCamera
				if cam then
					origFov = cam.FieldOfView
				end
				if RunLoops and RunLoops.BindToRenderStep then
					local conn = RunLoops:BindToRenderStep("PW_FOV", function()
						pcall(function()
							if not mod.enabled then
								return
							end
							local c = Workspace.CurrentCamera
							if c then
								c.FieldOfView = fovSlider.value
							end
						end)
					end)
					if conn then
						mod:clean(conn)
					end
				end
				mod:clean(restoreFov)
			end,
		})
		fovSlider = mod:slider({ name = "FOV", min = 50, max = 120, default = 90 })
	end
end

return VisualsExtra
