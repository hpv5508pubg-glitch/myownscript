-- 1:1 từ dump_14 [15506] + [15617] + [14462] + [10336]: AutoBank lifecycle, tick gửi đồ (Hold 20s + rate budget), dựng UI & cập nhật bộ đếm hotbar.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local function BuildAutoBankUI14462(bankState, uiRoot, getIcon)
	local rootFrame = Instance.new("Frame")
	rootFrame.Name = "AutoBank"
	rootFrame.Size = UDim2.new(1, 0, 0, 32)
	rootFrame.Position = UDim2.fromOffset(0, -240)
	rootFrame.BackgroundTransparency = 1
	rootFrame.Visible = false
	rootFrame.Parent = uiRoot.gui
	bankState.mod:clean(rootFrame)

	local box = Instance.new("Frame")
	box.Name = "Box"
	box.AnchorPoint = Vector2.new(0.5, 1)
	box.AutomaticSize = Enum.AutomaticSize.X
	box.BackgroundColor3 = Color3.fromRGB(10, 10, 10):Lerp(Color3.fromRGB(240, 122, 31), 0.1)
	box.BackgroundTransparency = 0.3
	box.BorderSizePixel = 0
	box.Position = UDim2.new(0.5, 0, 1, 0)
	box.Size = UDim2.fromOffset(0, 44)
	box.Parent = rootFrame

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = box

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.fromRGB(240, 122, 31)
	stroke.Thickness = 1
	stroke.Transparency = 0.55
	stroke.Parent = box

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = box

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.Parent = box

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = box

	local titleIcon = Instance.new("ImageLabel")
	titleIcon.Name = "Title"
	local ok, iconId = pcall(getIcon, { itemType = "personal_chest" }, true)
	titleIcon.Image = (ok and type(iconId) == "string" and iconId ~= "") and iconId or "rbxassetid://132426219930361"
	titleIcon.BackgroundTransparency = 1
	titleIcon.LayoutOrder = 0
	titleIcon.ScaleType = Enum.ScaleType.Fit
	titleIcon.Size = UDim2.fromOffset(28, 28)
	titleIcon.Parent = box

	bankState.UI = rootFrame
	bankState.Box = box
	bankState.Cap = sizeConstraint
	bankState.Sort = layout
	bankState.CounterKey = nil
	table.clear(bankState.Counters)
end

local function TickAutoBank15617(runGen, bankState, modeSetting, rangeSetting, ctx)
	local now = os.clock()
	local localPlr = (ctx and ctx.localPlayer) or Players.LocalPlayer
	local char = localPlr.Character
	local personalFolder = bankState.personalFolder()
	local obsVal = bankState.observedValue(char)
	local curObs = obsVal and obsVal.Value or nil
	local appOpen = bankState.chestAppOpen()
	local _, nearestDist = bankState.nearestChest(char)
	local inRange = nearestDist <= rangeSetting.value

	if appOpen and personalFolder and curObs == personalFolder and not bankState.Busy then
		bankState.Hold = true
		bankState.HoldClosedAt = nil
	elseif bankState.Hold and not appOpen then
		bankState.HoldClosedAt = bankState.HoldClosedAt or now
		if inRange then
			if (now - bankState.HoldClosedAt) >= 20 then
				bankState.Hold = false
				bankState.HoldClosedAt = nil
			end
		else
			bankState.Hold = false
			bankState.HoldClosedAt = nil
		end
	end

	if bankState.Busy then return end

	local req = bankState.Request
	if not req then
		if modeSetting.value ~= "Auto" or bankState.Hold or not (now >= bankState.NextPass) then
			return
		end
	end

	local reason = nil
	if #bankState.Chests == 0 then
		reason = "nochest"
	elseif not inRange then
		reason = "range"
	elseif not bankState.alive(char) then
		reason = "dead"
	elseif bankState.lockedByOther() then
		reason = "busy"
	elseif (curObs ~= nil and curObs ~= personalFolder) or (appOpen and curObs ~= personalFolder) then
		reason = "open"
	elseif bankState.budget("SetObservedChest") < 2 or bankState.budget("ChestGiveItem") < 1 then
		reason = "rate"
	else
		local invFolder = bankState.inventoryFolder(char)
		if not personalFolder or not invFolder or not obsVal then
			reason = "unavailable"
		elseif not bankState.nextItem(invFolder, {}, req ~= nil, now) then
			reason = "empty"
		end
	end

	if reason then
		if req and (reason == "empty" or reason == "nochest" or reason == "unavailable" or now >= req.Until) then
			bankState.Request = nil
			bankState.notify(bankState.reasonText(reason), 3)
		end
		return
	end

	bankState.Request = nil
	bankState.Busy = true
	bankState.NextPass = now + 1.5
	task.spawn(bankState.run, runGen, req ~= nil)
end

local function DrawAutoBankDisplay10336(autoBankMod, bankState, sharedState, localPlayer, guiService, isUiHidden)
	local targetPlr = localPlayer or Players.LocalPlayer
	local gService = guiService or GuiService

	if not (autoBankMod.enabled and #bankState.Chests > 0) then
		if bankState.UI then
			bankState.UI:Destroy()
			bankState.UI = nil
			bankState.Box = nil
			bankState.Cap = nil
			bankState.Sort = nil
			table.clear(bankState.Counters)
			bankState.CounterKey = nil
		end
		sharedState.AutoBankTop = nil
		return
	end

	if not bankState.UI then
		bankState.buildDisplay()
	end

	local uiFrame, box, displayTypes = bankState.UI, bankState.Box, bankState.displayTypes()
	local joinedKey = table.concat(displayTypes, ",")
	if joinedKey ~= bankState.CounterKey then
		for _, counter in pairs(bankState.Counters) do
			counter.Frame:Destroy()
		end
		table.clear(bankState.Counters)
		for idx, itemType in ipairs(displayTypes) do
			bankState.addCounter(itemType, idx)
		end
		bankState.CounterKey = joinedKey
	end

	local counts = {}
	local personalFolder = bankState.personalFolder()
	if personalFolder then
		for _, child in ipairs(personalFolder:GetChildren()) do
			if child:IsA("Accessory") then
				counts[child.Name] = (counts[child.Name] or 0) + bankState.amount(child)
			end
		end
	end

	for itemType, counter in pairs(bankState.Counters) do
		local qty = counts[itemType] or 0
		local txt = tostring(qty)
		if counter.Text ~= txt then
			counter.Text = txt
			counter.Label.Text = txt
			counter.Label.TextTransparency = qty > 0 and 0 or 0.45
		end
	end

	local playerGui = targetPlr:FindFirstChildOfClass("PlayerGui")
	local hotbar = playerGui and playerGui:FindFirstChild("hotbar")
	local slot1 = hotbar and hotbar:FindFirstChild("1")
	local anchorY = nil
	if slot1 and slot1:IsA("GuiObject") then
		anchorY = slot1.AbsolutePosition.Y + gService:GetGuiInset().Y - slot1.AbsoluteSize.Y * 0.885
		local targetPos = UDim2.fromOffset(0, math.floor(anchorY - 6 - uiFrame.Size.Y.Offset))
		if uiFrame.Position ~= targetPos then
			uiFrame.Position = targetPos
		end
	end

	local visible = #displayTypes > 0 and not isUiHidden()
	if uiFrame.Visible ~= visible then
		uiFrame.Visible = visible
	end

	local cam = Workspace.CurrentCamera
	local capX = math.floor(math.max((cam and cam.ViewportSize.X or 1280) * 0.55, 200))
	if bankState.Cap.MaxSize.X ~= capX then
		bankState.Cap.MaxSize = Vector2.new(capX, math.huge)
	end

	if visible then
		local totalWidth = 8
		for _, child in ipairs(box:GetChildren()) do
			if child:IsA("GuiObject") then
				totalWidth += child.AbsoluteSize.X + 8
			end
		end
		local wraps = totalWidth > capX
		if bankState.Sort.Wraps ~= wraps then
			bankState.Sort.Wraps = wraps
			box.AutomaticSize = wraps and Enum.AutomaticSize.Y or Enum.AutomaticSize.X
		end
		local boxWidth = wraps and capX or 0
		if box.Size.X.Offset ~= boxWidth then
			box.Size = UDim2.fromOffset(boxWidth, 44)
		end
	end

	local topY = nil
	if #displayTypes > 0 then
		local boxH = math.max(box.Size.Y.Offset, math.floor(box.AbsoluteSize.Y + 0.5))
		if anchorY then
			topY = math.floor(anchorY - 6) - boxH
		elseif uiFrame.Position.Y.Offset > 0 then
			topY = uiFrame.Position.Y.Offset + uiFrame.Size.Y.Offset - boxH
		end
	end
	sharedState.AutoBankTop = topY
end

local function RunAutoBank15506(enabled, bankState, watchChests, autoBankMod, keybindToggle, uiRoot, logFn, sharedState)
	bankState.Gen += 1
	local runGen = bankState.Gen
	bankState.Request = nil
	bankState.Hold = false
	bankState.HoldClosedAt = nil
	table.clear(bankState.Remotes)

	if enabled then
		bankState.Chests = watchChests({ "personal-chest", "chest" }, autoBankMod, bankState.addChest, bankState.removeChest)
		local function onTriggered(arg)
			if arg ~= false then
				bankState.press(runGen)
			end
		end
		autoBankMod:clean(keybindToggle.triggered:Connect(onTriggered))

		local scaledGui = uiRoot.gui:FindFirstChild("ScaledGui")
		local clickGui = scaledGui and scaledGui:FindFirstChild("ClickGui")
		if clickGui then
			local queued = false
			autoBankMod:clean(clickGui:GetPropertyChangedSignal("Visible"):Connect(function()
				if queued then return end
				queued = true
				task.defer(function()
					queued = false
					if uiRoot.threadFix then
						setthreadidentity(8)
					end
					if bankState.UI and bankState.live(runGen) then
						bankState.UI.Visible = (bankState.CounterKey or "") ~= "" and not clickGui.Visible
					end
				end)
			end))
		end

		while true do
			local okTick, errTick = pcall(bankState.tick, runGen)
			local okDraw, errDraw = pcall(bankState.drawDisplay)
			if not (okTick and okDraw) and not bankState.Warned then
				bankState.Warned = true
				logFn("warn", "autobank.loop", tostring(errTick or errDraw))
			end
			task.wait(0.1)
			if not bankState.live(runGen) then
				break
			end
		end
	else
		if bankState.UI then
			bankState.UI:Destroy()
		end
		bankState.UI = nil
		bankState.Box = nil
		bankState.Cap = nil
		bankState.Sort = nil
		table.clear(bankState.Counters)
		bankState.CounterKey = nil
		bankState.Chests = {}
		sharedState.AutoBankTop = nil
	end
end

return {
	RunAutoBank = RunAutoBank15506,
	TickAutoBank = TickAutoBank15617,
	BuildAutoBankUI = BuildAutoBankUI14462,
	DrawAutoBankDisplay = DrawAutoBankDisplay10336,
}
