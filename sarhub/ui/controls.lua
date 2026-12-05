-- sarhub/ui/controls.lua
-- Option builders (divider, toggle, slider, range, dropdown, color, list, targets, keybind, textbox, itemCatalog).

return function(themeMod, fontsMod, animMod)
	local UserInputService = game:GetService("UserInputService")
	local THEME = themeMod.THEME
	local corner, stroke, padBox = themeMod.corner, themeMod.stroke, themeMod.padBox
	local applyFont = fontsMod.applyFont
	local TWEEN_FAST, tween = animMod.TWEEN_FAST, animMod.tween

	local function createSignal()
		local listeners = {}
		local sig = {}
		function sig:Connect(fn)
			table.insert(listeners, fn)
			return {
				Disconnect = function()
					for i = #listeners, 1, -1 do
						if listeners[i] == fn then table.remove(listeners, i) end
					end
				end,
			}
		end
		function sig:Fire(...)
			for _, fn in ipairs(table.clone(listeners)) do
				task.spawn(fn, ...)
			end
		end
		return sig
	end

	local function clamp01(n)
		return math.clamp(n, 0, 1)
	end

	local function roundStep(val, step)
		if not step or step <= 0 then return val end
		return math.floor((val / step) + 0.5) * step
	end

	local function formatNumber(n)
		if math.abs(n - math.round(n)) < 0.001 then
			return tostring(math.round(n))
		end
		return string.format("%.2f", n):gsub("0+$", ""):gsub("%.$", "")
	end

local function parseNameAndProps(nameOrProps, propsMaybe, defaultName)
	if type(nameOrProps) == "table" then
		local p = table.clone(nameOrProps)
		return tostring(p.name or defaultName or "Option"), p
	end
	local p = type(propsMaybe) == "table" and table.clone(propsMaybe) or {}
	return tostring(nameOrProps or p.name or defaultName or "Option"), p
end

local function formatNumber(v)
	local n = tonumber(v) or 0
	if math.abs(n - math.round(n)) < 0.001 then
		return tostring(math.round(n))
	end
	return string.format("%.2f", n):gsub("0+$", ""):gsub("%.$", "")
end

	local function createToggleSwitchWidget(parentFrame, initialEnabled, onFlip, mini)
		local w = mini and 34 or 40
		local h = mini and 18 or 22
		local k = mini and 12 or 16
		local track = Instance.new("TextButton")
		track.Size = UDim2.fromOffset(w, h)
		track.Position = UDim2.new(1, -(w + 4), 0.5, -h / 2)
		track.BackgroundColor3 = initialEnabled and THEME.accent or THEME.toggleOff
		track.BorderSizePixel = 0
		track.AutoButtonColor = false
		track.Text = ""
		track.Parent = parentFrame
		corner(track, math.floor(h / 2))

		local knob = Instance.new("Frame")
		knob.Size = UDim2.fromOffset(k, k)
		knob.Position = initialEnabled and UDim2.fromOffset(w - k - 3, 3) or UDim2.fromOffset(3, 3)
		knob.BackgroundColor3 = Color3.new(1, 1, 1)
		knob.BorderSizePixel = 0
		knob.Parent = track
		corner(knob, math.floor(k / 2))

		local function syncVisual(enabled, animate)
			local col = enabled and THEME.accent or THEME.toggleOff
			local pos = enabled and UDim2.fromOffset(w - k - 3, 3) or UDim2.fromOffset(3, 3)
			if animate then
				tween(track, TWEEN_FAST, { BackgroundColor3 = col })
				tween(knob, TWEEN_FAST, { Position = pos })
			else
				track.BackgroundColor3 = col
				knob.Position = pos
			end
		end

		track.MouseButton1Click:Connect(function()
			if type(onFlip) == "function" then
				onFlip()
			end
		end)

		return track, syncVisual
	end

	local function attachOptionBuilders(component, drawer, slinky)
		local rowOrder = 0
		local function nextRow(height)
			rowOrder += 1
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, 0, 0, height or 28)
			row.LayoutOrder = rowOrder
			row.BackgroundTransparency = 1
			row.Parent = drawer
			return row
		end

		function component:divider(labelText)
			local row = nextRow(20)
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, 0, 1, 0)
			lbl.BackgroundTransparency = 1
			applyFont(lbl, "Bold")
			lbl.TextSize = 10
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextColor3 = THEME.accentSoft
			lbl.Text = tostring(labelText or ""):upper()
			lbl.Parent = row
			return { row = row }
		end

		function component:toggle(nameOrProps, propsMaybe)
			local optName, props = parseNameAndProps(nameOrProps, propsMaybe, "Toggle")
			local row = nextRow(28)
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, -46, 1, 0)
			lbl.BackgroundTransparency = 1
			applyFont(lbl, "Medium")
			lbl.TextSize = 11
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextColor3 = THEME.text
			lbl.Text = optName
			lbl.Parent = row

			local opt = {
				name = optName,
				enabled = props.default == true,
				row = row,
				visible = props.visible ~= false,
			}
			row.Visible = opt.visible

			local _, syncVis = createToggleSwitchWidget(row, opt.enabled, function()
				opt:flip()
			end, true)

			function opt:flip(forceState, silent)
				local nextVal = (forceState ~= nil) and (forceState == true) or (not self.enabled)
				if self.enabled == nextVal then return end
				self.enabled = nextVal
				syncVis(nextVal, true)
				if not silent and type(props.changed) == "function" then
					task.spawn(props.changed, nextVal)
				end
			end

			function opt:set(val, silent)
				self:flip(val == true, silent)
			end

			self.options[optName] = opt
			return opt
		end

		function component:slider(nameOrProps, propsMaybe)
			local optName, props = parseNameAndProps(nameOrProps, propsMaybe, "Slider")
			local minVal = tonumber(props.min) or 0
			local maxVal = tonumber(props.max) or 100
			if maxVal <= minVal then maxVal = minVal + 1 end
			local dec = tonumber(props.decimal)
			local inc = tonumber(props.inc or props.increment) or (dec and dec > 0 and (1 / dec) or nil)
			local val = math.clamp(tonumber(props.default) or minVal, minVal, maxVal)
			local function formatSliderVal(v)
				local s = formatNumber(v)
				if type(props.suffix) == "function" then
					local ok, res = pcall(props.suffix, v)
					if ok and res ~= nil then return tostring(res) end
				elseif type(props.suffix) == "string" and props.suffix ~= "" then
					return s .. props.suffix
				end
				return s
			end

			local row = nextRow(38)
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, -64, 0, 16)
			lbl.BackgroundTransparency = 1
			applyFont(lbl, "Medium")
			lbl.TextSize = 11
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextColor3 = THEME.text
			lbl.Text = optName
			lbl.Parent = row

			local valLbl = Instance.new("TextLabel")
			valLbl.Size = UDim2.fromOffset(56, 16)
			valLbl.Position = UDim2.new(1, -56, 0, 0)
			valLbl.BackgroundColor3 = THEME.pill
			applyFont(valLbl, "Medium", true)
			valLbl.TextSize = 10
			valLbl.TextColor3 = THEME.accentSoft
			valLbl.Text = formatSliderVal(val)
			valLbl.Parent = row
			corner(valLbl, 4)

			local barBg = Instance.new("TextButton")
			barBg.Size = UDim2.new(1, 0, 0, 6)
			barBg.Position = UDim2.fromOffset(0, 24)
			barBg.BackgroundColor3 = THEME.toggleOff
			barBg.BorderSizePixel = 0
			barBg.AutoButtonColor = false
			barBg.Text = ""
			barBg.Parent = row
			corner(barBg, 3)

			local ratio0 = clamp01((val - minVal) / (maxVal - minVal))
			local fill = Instance.new("Frame")
			fill.Size = UDim2.fromScale(ratio0, 1)
			fill.BackgroundColor3 = THEME.accent
			fill.BorderSizePixel = 0
			fill.Parent = barBg
			corner(fill, 3)

			local handle = Instance.new("Frame")
			handle.Size = UDim2.fromOffset(12, 12)
			handle.AnchorPoint = Vector2.new(0.5, 0.5)
			handle.Position = UDim2.new(ratio0, 0, 0.5, 0)
			handle.BackgroundColor3 = Color3.new(1, 1, 1)
			handle.BorderSizePixel = 0
			handle.Parent = barBg
			corner(handle, 6)

			local opt = {
				name = optName,
				value = val,
				min = minVal,
				max = maxVal,
				row = row,
				visible = props.visible ~= false,
			}
			row.Visible = opt.visible

			function opt:set(newVal, silent)
				local clamped = math.clamp(roundStep(tonumber(newVal) or minVal, inc), minVal, maxVal)
				self.value = clamped
				valLbl.Text = formatSliderVal(clamped)
				local r = clamp01((clamped - minVal) / (maxVal - minVal))
				fill.Size = UDim2.fromScale(r, 1)
				handle.Position = UDim2.new(r, 0, 0.5, 0)
				if not silent and type(props.changed) == "function" then
					task.spawn(props.changed, clamped)
				end
			end

			local dragging = false
			local function applyInputX(absX)
				local bw = math.max(1, barBg.AbsoluteSize.X)
				local pct = clamp01((absX - barBg.AbsolutePosition.X) / bw)
				opt:set(minVal + (maxVal - minVal) * pct)
			end
			barBg.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					dragging = true
					applyInputX(input.Position.X)
				end
			end)
			UserInputService.InputChanged:Connect(function(input)
				if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
					applyInputX(input.Position.X)
				end
			end)
			UserInputService.InputEnded:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					dragging = false
				end
			end)

			self.options[optName] = opt
			return opt
		end

		function component:range(nameOrProps, propsMaybe)
			local optName, props = parseNameAndProps(nameOrProps, propsMaybe, "Range")
			local minVal = tonumber(props.min) or 0
			local maxVal = tonumber(props.max) or 100
			if maxVal <= minVal then maxVal = minVal + 1 end
			local dec = tonumber(props.decimal)
			local inc = tonumber(props.inc or props.increment) or (dec and dec > 0 and (1 / dec) or nil)
			local defMin = math.clamp(tonumber(props.defaultMin or props.defaultmin or props.minValue) or minVal, minVal, maxVal)
			local defMax = math.clamp(tonumber(props.defaultMax or props.defaultmax or props.maxValue) or maxVal, defMin, maxVal)
			local function formatRangeVal(a, b)
				local s = formatNumber(a) .. " - " .. formatNumber(b)
				if type(props.suffix) == "string" and props.suffix ~= "" then
					return s .. props.suffix
				end
				return s
			end

			local row = nextRow(38)
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, -86, 0, 16)
			lbl.BackgroundTransparency = 1
			applyFont(lbl, "Medium")
			lbl.TextSize = 11
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextColor3 = THEME.text
			lbl.Text = optName
			lbl.Parent = row

			local valLbl = Instance.new("TextLabel")
			valLbl.Size = UDim2.fromOffset(78, 16)
			valLbl.Position = UDim2.new(1, -78, 0, 0)
			valLbl.BackgroundColor3 = THEME.pill
			applyFont(valLbl, "Medium", true)
			valLbl.TextSize = 10
			valLbl.TextColor3 = THEME.accentSoft
			valLbl.Text = formatNumber(defMin) .. " - " .. formatNumber(defMax)
			valLbl.Parent = row
			corner(valLbl, 4)

			local barBg = Instance.new("TextButton")
			barBg.Size = UDim2.new(1, 0, 0, 6)
			barBg.Position = UDim2.fromOffset(0, 24)
			barBg.BackgroundColor3 = THEME.toggleOff
			barBg.BorderSizePixel = 0
			barBg.AutoButtonColor = false
			barBg.Text = ""
			barBg.Parent = row
			corner(barBg, 3)

			local fill = Instance.new("Frame")
			fill.BackgroundColor3 = THEME.accent
			fill.BorderSizePixel = 0
			fill.Parent = barBg
			corner(fill, 3)

			local opt = {
				name = optName,
				minvalue = defMin,
				maxvalue = defMax,
				minValue = defMin,
				maxValue = defMax,
				row = row,
				visible = props.visible ~= false,
			}
			row.Visible = opt.visible

			local function syncFill()
				local r1 = clamp01((opt.minvalue - minVal) / (maxVal - minVal))
				local r2 = clamp01((opt.maxvalue - minVal) / (maxVal - minVal))
				fill.Position = UDim2.fromScale(r1, 0)
				fill.Size = UDim2.fromScale(math.max(0.02, r2 - r1), 1)
				valLbl.Text = formatRangeVal(opt.minvalue, opt.maxvalue)
			end
			syncFill()

			function opt:set(a, b, silent)
				local nMin = math.clamp(roundStep(tonumber(a) or minVal, inc), minVal, maxVal)
				local nMax = math.clamp(roundStep(tonumber(b) or nMin, inc), nMin, maxVal)
				self.minvalue, self.minValue = nMin, nMin
				self.maxvalue, self.maxValue = nMax, nMax
				syncFill()
				if not silent and type(props.changed) == "function" then
					task.spawn(props.changed, nMin, nMax)
				end
			end

			function opt:random()
				local lo, hi = self.minvalue, self.maxvalue
				if hi <= lo then return lo end
				local r = lo + math.random() * (hi - lo)
				return inc and roundStep(r, inc) or r
			end

			local draggingSide = nil
			local function applyRangeX(absX)
				local bw = math.max(1, barBg.AbsoluteSize.X)
				local pct = clamp01((absX - barBg.AbsolutePosition.X) / bw)
				local picked = roundStep(minVal + (maxVal - minVal) * pct, tonumber(props.inc))
				if draggingSide == "min" then
					opt:set(math.min(picked, opt.maxvalue), opt.maxvalue)
				else
					opt:set(opt.minvalue, math.max(picked, opt.minvalue))
				end
			end
			barBg.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					local bw = math.max(1, barBg.AbsoluteSize.X)
					local pct = clamp01((input.Position.X - barBg.AbsolutePosition.X) / bw)
					local picked = minVal + (maxVal - minVal) * pct
					draggingSide = (math.abs(picked - opt.minvalue) <= math.abs(picked - opt.maxvalue)) and "min" or "max"
					applyRangeX(input.Position.X)
				end
			end)
			UserInputService.InputChanged:Connect(function(input)
				if draggingSide and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
					applyRangeX(input.Position.X)
				end
			end)
			UserInputService.InputEnded:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					draggingSide = nil
				end
			end)

			self.options[optName] = opt
			return opt
		end

		function component:dropdown(nameOrProps, propsMaybe)
			local optName, props = parseNameAndProps(nameOrProps, propsMaybe, "Dropdown")
			local list = type(props.choices) == "table" and props.choices or (type(props.list) == "table" and props.list or {})
			local current = props.default or list[1] or "None"

			local row = nextRow(30)
			row.AutomaticSize = Enum.AutomaticSize.Y
			local rLayout = Instance.new("UIListLayout")
			rLayout.SortOrder = Enum.SortOrder.LayoutOrder
			rLayout.Padding = UDim.new(0, 4)
			rLayout.Parent = row

			local head = Instance.new("TextButton")
			head.LayoutOrder = 1
			head.Size = UDim2.new(1, 0, 0, 28)
			head.BackgroundColor3 = THEME.pill
			head.BorderSizePixel = 0
			head.AutoButtonColor = false
			head.Text = ""
			head.Parent = row
			corner(head, 6)
			stroke(head, THEME.stroke, 0.25, 1)

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(0.55, 0, 1, 0)
			lbl.Position = UDim2.fromOffset(10, 0)
			lbl.BackgroundTransparency = 1
			applyFont(lbl, "Medium")
			lbl.TextSize = 11
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextColor3 = THEME.text
			lbl.Text = optName
			lbl.Parent = head

			local valLbl = Instance.new("TextLabel")
			valLbl.Size = UDim2.new(0.45, -24, 1, 0)
			valLbl.Position = UDim2.new(0.55, 0, 0, 0)
			valLbl.BackgroundTransparency = 1
			applyFont(valLbl, "SemiBold")
			valLbl.TextSize = 11
			valLbl.TextXAlignment = Enum.TextXAlignment.Right
			valLbl.TextColor3 = THEME.accentSoft
			valLbl.Text = tostring(current)
			valLbl.Parent = head

			local chev = Instance.new("TextLabel")
			chev.Size = UDim2.fromOffset(16, 28)
			chev.Position = UDim2.new(1, -20, 0, 0)
			chev.BackgroundTransparency = 1
			applyFont(chev, "Bold")
			chev.TextSize = 11
			chev.TextColor3 = THEME.muted
			chev.Text = "v"
			chev.Parent = head

			local itemsWrap = Instance.new("Frame")
			itemsWrap.LayoutOrder = 2
			itemsWrap.Size = UDim2.new(1, 0, 0, 0)
			itemsWrap.AutomaticSize = Enum.AutomaticSize.Y
			itemsWrap.BackgroundColor3 = THEME.bg
			itemsWrap.Visible = false
			itemsWrap.Parent = row
			corner(itemsWrap, 6)
			padBox(itemsWrap, 4, 4, 4, 4)

			local itemLayout = Instance.new("UIListLayout")
			itemLayout.Padding = UDim.new(0, 3)
			itemLayout.Parent = itemsWrap

			local opt = {
				name = optName,
				value = current,
				list = list,
				row = row,
				visible = props.visible ~= false,
			}
			row.Visible = opt.visible

			function opt:set(newVal, silent)
				self.value = newVal
				valLbl.Text = tostring(newVal)
				if not silent and type(props.changed) == "function" then
					task.spawn(props.changed, newVal)
				end
			end

			function opt:refresh(newList)
				self.list = newList or {}
				for _, ch in ipairs(itemsWrap:GetChildren()) do
					if ch:IsA("TextButton") then ch:Destroy() end
				end
				for _, entry in ipairs(self.list) do
					local ib = Instance.new("TextButton")
					ib.Size = UDim2.new(1, 0, 0, 24)
					ib.BackgroundColor3 = THEME.pill
					ib.BackgroundTransparency = (entry == self.value) and 0.15 or 1
					ib.BorderSizePixel = 0
					ib.AutoButtonColor = false
					applyFont(ib, "Medium")
					ib.TextSize = 11
					ib.TextColor3 = (entry == self.value) and THEME.accentSoft or THEME.muted
					ib.Text = tostring(entry)
					ib.Parent = itemsWrap
					corner(ib, 5)
					ib.MouseEnter:Connect(function()
						tween(ib, TWEEN_FAST, { BackgroundTransparency = 0.25, TextColor3 = THEME.text })
					end)
					ib.MouseLeave:Connect(function()
						tween(ib, TWEEN_FAST, {
							BackgroundTransparency = (entry == self.value) and 0.15 or 1,
							TextColor3 = (entry == self.value) and THEME.accentSoft or THEME.muted,
						})
					end)
					ib.MouseButton1Click:Connect(function()
						self:set(entry)
						itemsWrap.Visible = false
						tween(chev, TWEEN_FAST, { Rotation = 0 })
					end)
				end
			end

			opt.setChoices = opt.refresh
			opt:refresh(list)
			head.MouseButton1Click:Connect(function()
				itemsWrap.Visible = not itemsWrap.Visible
				tween(chev, TWEEN_FAST, { Rotation = itemsWrap.Visible and 180 or 0 })
			end)

			self.options[optName] = opt
			return opt
		end

		function component:color(nameOrProps, propsMaybe)
			local optName, props = parseNameAndProps(nameOrProps, propsMaybe, "Color")
			local h0 = tonumber(props.hue or props.h) or 0.60
			local s0 = tonumber(props.sat or props.s) or 0.85
			local v0 = tonumber(props.value or props.v) or 1.0
			local o0 = tonumber(props.opacity or props.o) or 1.0

			local row = nextRow(30)
			row.AutomaticSize = Enum.AutomaticSize.Y
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, -48, 0, 26)
			lbl.BackgroundTransparency = 1
			applyFont(lbl, "Medium")
			lbl.TextSize = 11
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextColor3 = THEME.text
			lbl.Text = optName
			lbl.Parent = row

			local preview = Instance.new("TextButton")
			preview.Size = UDim2.fromOffset(36, 18)
			preview.Position = UDim2.new(1, -40, 0, 4)
			preview.BackgroundColor3 = Color3.fromHSV(h0, s0, v0)
			preview.BorderSizePixel = 0
			preview.AutoButtonColor = false
			preview.Text = ""
			preview.Parent = row
			corner(preview, 5)
			stroke(preview, THEME.stroke, 0.1, 1)

			local hueBar = Instance.new("TextButton")
			hueBar.Size = UDim2.new(1, 0, 0, 10)
			hueBar.Position = UDim2.fromOffset(0, 30)
			hueBar.BackgroundColor3 = Color3.new(1, 1, 1)
			hueBar.BorderSizePixel = 0
			hueBar.AutoButtonColor = false
			hueBar.Visible = false
			hueBar.Text = ""
			hueBar.Parent = row
			corner(hueBar, 4)
			local grad = Instance.new("UIGradient")
			grad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromHSV(0, 1, 1)),
				ColorSequenceKeypoint.new(0.2, Color3.fromHSV(0.2, 1, 1)),
				ColorSequenceKeypoint.new(0.4, Color3.fromHSV(0.4, 1, 1)),
				ColorSequenceKeypoint.new(0.6, Color3.fromHSV(0.6, 1, 1)),
				ColorSequenceKeypoint.new(0.8, Color3.fromHSV(0.8, 1, 1)),
				ColorSequenceKeypoint.new(1, Color3.fromHSV(1, 1, 1)),
			})
			grad.Parent = hueBar

			local opt = {
				name = optName,
				hue = h0,
				sat = s0,
				value = v0,
				opacity = o0,
				rainbow = props.rainbow == true,
				row = row,
				visible = props.visible ~= false,
			}
			row.Visible = opt.visible

			function opt:set(h, s, v, o, silent)
				if type(o) == "boolean" and silent == nil then
					silent = o
					o = nil
				end
				if type(h) == "table" then
					o = h.opacity or h[4] or self.opacity
					h, s, v = h.hue or h[1] or self.hue, h.sat or h[2] or self.sat, h.value or h[3] or self.value
				end
				self.hue = clamp01(tonumber(h) or self.hue)
				self.sat = clamp01(tonumber(s) or self.sat)
				self.value = clamp01(tonumber(v) or self.value)
				if o ~= nil then
					self.opacity = clamp01(tonumber(o) or self.opacity)
				end
				preview.BackgroundColor3 = Color3.fromHSV(self.hue, self.sat, self.value)
				if not silent and type(props.changed) == "function" then
					task.spawn(props.changed, self.hue, self.sat, self.value, self.opacity)
				end
			end

			preview.MouseButton1Click:Connect(function()
				hueBar.Visible = not hueBar.Visible
			end)
			hueBar.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 then
					local bw = math.max(1, hueBar.AbsoluteSize.X)
					local pct = clamp01((input.Position.X - hueBar.AbsolutePosition.X) / bw)
					opt:set(pct, opt.sat, opt.value)
				end
			end)

			self.options[optName] = opt
			return opt
		end

		function component:list(nameOrProps, propsMaybe)
			local optName, props = parseNameAndProps(nameOrProps, propsMaybe, "List")
			local active = {}
			for _, v in ipairs(type(props.default) == "table" and props.default or {}) do
				table.insert(active, v)
			end
			local row = nextRow(48)
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, 0, 0, 16)
			lbl.BackgroundTransparency = 1
			applyFont(lbl, "Medium")
			lbl.TextSize = 11
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextColor3 = THEME.text
			lbl.Text = optName
			lbl.Parent = row

			local box = Instance.new("TextBox")
			box.Size = UDim2.new(1, 0, 0, 26)
			box.Position = UDim2.fromOffset(0, 19)
			box.BackgroundColor3 = THEME.pill
			box.ClearTextOnFocus = false
			applyFont(box, "Medium", true)
			box.TextSize = 10.5
			box.TextXAlignment = Enum.TextXAlignment.Left
			box.TextColor3 = THEME.text
			box.PlaceholderColor3 = THEME.dim
			box.PlaceholderText = tostring(props.placeholder or "comma-separated values")
			box.Text = table.concat(active, ", ")
			box.Parent = row
			corner(box, 6)
			local bStroke = stroke(box, THEME.stroke, 0.25, 1)
			padBox(box, 8, 8, 0, 0)

			box.Focused:Connect(function() tween(bStroke, TWEEN_FAST, { Color = THEME.accent, Transparency = 0.1 }) end)
			box.FocusLost:Connect(function() tween(bStroke, TWEEN_FAST, { Color = THEME.stroke, Transparency = 0.25 }) end)

			local opt = {
				name = optName,
				active = active,
				items = active,
				row = row,
				visible = props.visible ~= false,
			}
			row.Visible = opt.visible
			function opt:set(newList, silent)
				table.clear(self.active)
				for _, entry in ipairs(newList) do
					table.insert(self.active, entry)
				end
				box.Text = table.concat(self.active, ", ")
				if not silent and type(props.changed) == "function" then
					task.spawn(props.changed, self.active)
				end
			end
			box.FocusLost:Connect(function()
				local parsed = {}
				for tok in string.gmatch(box.Text, "[^,]+") do
					local trimmed = tok:match("^%s*(.-)%s*$")
					if trimmed ~= "" then table.insert(parsed, trimmed) end
				end
				opt:set(parsed)
			end)
			self.options[optName] = opt
			return opt
		end

		function component:targets(nameOrProps, propsMaybe)
			local optName, props = parseNameAndProps(nameOrProps, propsMaybe, "Targets")
			return {
				name = optName,
				players = self:toggle(optName .. " Players", { default = props.players ~= false }),
				npcs = self:toggle(optName .. " NPCs", { default = props.npcs == true }),
				walls = self:toggle(optName .. " Walls", { default = props.walls == true }),
				milo = self:toggle(optName .. " Milo", { default = props.milo == true }),
			}
		end

		function component:keybind(nameOrProps, propsMaybe)
			local optName, props = parseNameAndProps(nameOrProps, propsMaybe, "Keybind")
			local row = nextRow(28)
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, -90, 1, 0)
			lbl.BackgroundTransparency = 1
			applyFont(lbl, "Medium")
			lbl.TextSize = 11
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextColor3 = THEME.text
			lbl.Text = optName
			lbl.Parent = row

			local bindBtn = Instance.new("TextButton")
			bindBtn.Size = UDim2.fromOffset(78, 22)
			bindBtn.Position = UDim2.new(1, -82, 0, 3)
			bindBtn.BackgroundColor3 = THEME.pill
			applyFont(bindBtn, "Medium", true)
			bindBtn.TextSize = 10
			bindBtn.TextColor3 = THEME.accentSoft
			bindBtn.Text = tostring(props.default or "None")
			bindBtn.Parent = row
			corner(bindBtn, 5)
			local kStroke = stroke(bindBtn, THEME.stroke, 0.25, 1)

			local opt = {
				name = optName,
				keys = props.default and { tostring(props.default) } or {},
				triggered = createSignal(),
				row = row,
				visible = props.visible ~= false,
			}
			row.Visible = opt.visible
			local waitingBind = false
			bindBtn.MouseButton1Click:Connect(function()
				waitingBind = true
				bindBtn.Text = "..."
				tween(kStroke, TWEEN_FAST, { Color = THEME.accent, Transparency = 0.05 })
			end)
			local conn = UserInputService.InputBegan:Connect(function(input, gp)
				if gp then return end
				if waitingBind and input.UserInputType == Enum.UserInputType.Keyboard then
					waitingBind = false
					opt.keys = { input.KeyCode.Name }
					bindBtn.Text = input.KeyCode.Name
					tween(kStroke, TWEEN_FAST, { Color = THEME.stroke, Transparency = 0.25 })
					return
				end
				if #opt.keys > 0 and input.KeyCode.Name == opt.keys[1] then
					opt.triggered:Fire(true)
				end
			end)
			table.insert(slinky.cleanups, conn)
			self.options[optName] = opt
			return opt
		end

		function component:textbox(nameOrProps, propsMaybe)
			local optName, props = parseNameAndProps(nameOrProps, propsMaybe, "Text")
			local row = nextRow(48)
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, 0, 0, 16)
			lbl.BackgroundTransparency = 1
			applyFont(lbl, "Medium")
			lbl.TextSize = 11
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextColor3 = THEME.text
			lbl.Text = optName
			lbl.Parent = row

			local box = Instance.new("TextBox")
			box.Size = UDim2.new(1, 0, 0, 26)
			box.Position = UDim2.fromOffset(0, 19)
			box.BackgroundColor3 = THEME.pill
			box.ClearTextOnFocus = false
			applyFont(box, "Medium", true)
			box.TextSize = 10.5
			box.TextXAlignment = Enum.TextXAlignment.Left
			box.TextColor3 = THEME.text
			box.PlaceholderColor3 = THEME.dim
			box.PlaceholderText = tostring(props.placeholder or "")
			box.Text = tostring(props.default or "")
			box.Parent = row
			corner(box, 6)
			local tStroke = stroke(box, THEME.stroke, 0.25, 1)
			padBox(box, 8, 8, 0, 0)

			box.Focused:Connect(function() tween(tStroke, TWEEN_FAST, { Color = THEME.accent, Transparency = 0.1 }) end)

			local opt = {
				name = optName,
				value = box.Text,
				row = row,
				visible = props.visible ~= false,
			}
			row.Visible = opt.visible
			function opt:set(newVal, silent)
				local str = tostring(newVal or "")
				self.value = str
				box.Text = str
				if not silent and type(props.changed) == "function" then
					task.spawn(props.changed, str)
				end
			end
			box.FocusLost:Connect(function()
				tween(tStroke, TWEEN_FAST, { Color = THEME.stroke, Transparency = 0.25 })
				opt:set(box.Text)
			end)
			self.options[optName] = opt
			return opt
		end

		component.itemCatalog = component.list
	end

	return {
		parseNameAndProps = parseNameAndProps,
		createToggleSwitchWidget = createToggleSwitchWidget,
		attachOptionBuilders = attachOptionBuilders,
	}
end
