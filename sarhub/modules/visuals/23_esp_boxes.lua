-- 1:1 từ dump_14 [3609] + [6184]: Tạo ItemBox ESP & pool 10 BoxHandleAdornment cho Player ESP.

local function CreateItemBox3609(part, boxFolder)
	local sz = part.Size
	local dim = math.clamp(math.max(sz.X, sz.Y, sz.Z) * 1.15, 1, 2.5)
	local box = Instance.new("BoxHandleAdornment")
	box.Name = "ItemBox"
	box.AlwaysOnTop = true
	box.ZIndex = 0
	box.Size = Vector3.new(dim, dim, dim)
	box.Adornee = part
	box.Visible = false
	box.Parent = boxFolder
	return box, dim
end

local function ToggleTenPlayerBoxes6184(enabled, boxPool, rows, uiRoot)
	rows[1].Visible = enabled
	rows[2].Visible = enabled
	for _, box in ipairs(boxPool) do
		pcall(function() box:Destroy() end)
	end
	table.clear(boxPool)
	if enabled then
		for i = 1, 10 do
			local box = Instance.new("BoxHandleAdornment")
			box.Adornee = nil
			box.AlwaysOnTop = true
			box.Size = Vector3.new(3, 5, 3)
			box.CFrame = CFrame.new(0, -0.5, 0)
			box.ZIndex = 0
			box.Parent = uiRoot.gui
			boxPool[i] = box
		end
	end
end

return {
	CreateItemBox = CreateItemBox3609,
	ToggleTenPlayerBoxes = ToggleTenPlayerBoxes6184,
}
