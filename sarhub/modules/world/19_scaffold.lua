-- 1:1 từ dump_14 [7260] + [1653]: Tạo ScaffoldCount HUD & vòng bước đặt block Scaffold (gồm Tower TouchGui 146 và Diagonal snap 45°).

local function CreateScaffoldCountUI7260(uiRoot)
	local frame = Instance.new("Frame")
	frame.Name = "ScaffoldCount"
	frame.Size = UDim2.new(0, 62, 0, 72)
	frame.Position = UDim2.new(0.5, -31, 0.5, 30)
	frame.BackgroundColor3 = Color3.fromRGB(10, 10, 10):Lerp(Color3.fromRGB(240, 122, 31), 0.1)
	frame.BackgroundTransparency = 0.3
	frame.BorderSizePixel = 0
	frame.ZIndex = 10

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame

	local border = Instance.new("UIStroke")
	border.Name = "Border"
	border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	border.Color = Color3.fromRGB(240, 122, 31)
	border.Transparency = 0.55
	border.Thickness = 1
	border.Parent = frame

	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.Size = UDim2.new(0, 38, 0, 38)
	icon.Position = UDim2.new(0.5, -19, 0, 9)
	icon.BackgroundTransparency = 1
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Image = ""
	icon.ZIndex = 11
	icon.Parent = frame

	local count = Instance.new("TextLabel")
	count.Name = "Count"
	count.Size = UDim2.new(1, 0, 0, 18)
	count.Position = UDim2.new(0, 0, 1, -22)
	count.BackgroundTransparency = 1
	count.Text = "0"
	count.TextColor3 = Color3.fromRGB(230, 230, 230)
	count.TextSize = 14
	uiRoot.libraries.fonts.track(count, "Bold")
	count.ZIndex = 11
	count.Parent = frame

	frame.Parent = uiRoot.gui
	return frame
end

local function StepScaffold1653(ctx)
	local counterUi = ctx.counterUi
	if counterUi then
		local shouldShow = ctx.scaffoldMod.enabled and not ctx.isUiHidden()
		if counterUi.Visible ~= shouldShow then
			counterUi.Visible = shouldShow
		end
		ctx.refreshCounterAppearance(counterUi)
	end

	if not ctx.entityLib.isAlive then return end

	local blockItem = ctx.getSelectedBlock()
	if ctx.mouseOnly.enabled then
		blockItem = ctx.userInputService:IsMouseButtonPressed(0) and blockItem or nil
	end

	local blockCount = ctx.getBlockCount()
	if counterUi then
		local overrideItem = type(ctx.getOverrideItem) == "function" and ctx.getOverrideItem() or ctx.overrideItem
		ctx.updateCounterLabel(counterUi, overrideItem or blockItem, blockCount)
	end

	if blockCount == 0 and ctx.autoDisableToggle and ctx.autoDisableToggle.enabled and ctx.scaffoldMod.enabled then
		local bridge = ctx.sharedState.AutoWinScaffoldBridge
		if not bridge or not bridge:IsBorrowed() then
			ctx.scaffoldMod:flip()
			return
		end
	end

	if not blockItem then return end

	local root = ctx.entityLib.character.RootPart
	local jumping = ctx.userInputService:IsKeyDown(Enum.KeyCode.Space)
	if not jumping and ctx.towerToggle.enabled and ctx.userInputService.TouchEnabled then
		pcall(function()
			jumping = ctx.localPlayer.PlayerGui.TouchGui.TouchControlFrame.JumpButton.ImageRectOffset.X == 146
		end)
	end

	if ctx.towerToggle.enabled and jumping and not ctx.userInputService:GetFocusedTextBox() then
		local vel = root.AssemblyLinearVelocity or root.Velocity
		root.AssemblyLinearVelocity = Vector3.new(vel.X, 38, vel.Z)
	end

	local expandSteps = math.max(0, math.floor(ctx.expandSlider.value or 0))
	for i = expandSteps, 0, -1 do
		local downDist = ctx.entityLib.character.HipHeight + ((ctx.downwardsToggle.enabled and ctx.userInputService:IsKeyDown(Enum.KeyCode.LeftShift)) and 4.5 or 1.5)
		local targetCell = ctx.toBlockPos(root.Position - Vector3.new(0, downDist, 0) + ctx.entityLib.character.Humanoid.MoveDirection * (i * 3))

		if ctx.diagonalToggle.enabled and ctx.prevCell ~= Vector3.zero then
			local md = ctx.entityLib.character.Humanoid.MoveDirection
			if md.Magnitude > 0 and math.abs(math.round(math.deg(math.atan2(-md.X, -md.Z)) / 45) * 45) % 90 == 45 then
				local diff = ctx.prevCell - targetCell
				if (diff.X == 0 and diff.Z ~= 0) or (diff.X ~= 0 and diff.Z == 0) then
					if ((ctx.prevCell * 3 - root.Position) * Vector3.new(1, 0, 1)).Magnitude < 2.5 then
						targetCell = ctx.prevCell
					end
				end
			end
		end

		local occupied, resolvedCell = ctx.isCellOccupied(targetCell)
		if not occupied then
			local worldPos = ctx.isPlaceable(resolvedCell * 3) and (resolvedCell * 3) or ctx.fallbackSpot(targetCell)
			if worldPos then
				task.spawn(ctx.placeBlock, worldPos, blockItem, false)
			end
		end
		ctx.prevCell = targetCell
	end
end

return {
	CreateScaffoldCountUI = CreateScaffoldCountUI7260,
	StepScaffold = StepScaffold1653,
}
