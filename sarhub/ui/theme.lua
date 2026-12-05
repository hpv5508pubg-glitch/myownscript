-- sarhub/ui/theme.lua
-- Dark navy + electric blue palette and UI primitive helpers.

local THEME = {
	bg = Color3.fromRGB(10, 14, 23),
	sidebar = Color3.fromRGB(13, 18, 29),
	topbar = Color3.fromRGB(14, 19, 31),
	card = Color3.fromRGB(17, 23, 36),
	cardHover = Color3.fromRGB(22, 30, 46),
	cardActive = Color3.fromRGB(19, 28, 46),
	divider = Color3.fromRGB(26, 36, 56),
	stroke = Color3.fromRGB(34, 48, 74),
	accent = Color3.fromRGB(45, 130, 255),
	accentSoft = Color3.fromRGB(85, 158, 255),
	navActive = Color3.fromRGB(21, 39, 72),
	navHover = Color3.fromRGB(18, 27, 45),
	toggleOff = Color3.fromRGB(42, 52, 72),
	text = Color3.fromRGB(242, 246, 254),
	muted = Color3.fromRGB(134, 148, 174),
	dim = Color3.fromRGB(86, 100, 126),
	pill = Color3.fromRGB(21, 29, 44),
	danger = Color3.fromRGB(232, 74, 86),
	warn = Color3.fromRGB(245, 182, 66),
	ok = Color3.fromRGB(74, 212, 136),
}

local function corner(inst, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 8)
	c.Parent = inst
	return c
end

local function stroke(inst, color, transparency, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color or THEME.stroke
	s.Transparency = transparency ~= nil and transparency or 0.35
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

local function padBox(inst, l, r, t, b)
	local p = Instance.new("UIPadding")
	p.PaddingLeft = UDim.new(0, l or 0)
	p.PaddingRight = UDim.new(0, r or l or 0)
	p.PaddingTop = UDim.new(0, t or l or 0)
	p.PaddingBottom = UDim.new(0, b or t or l or 0)
	p.Parent = inst
	return p
end

return {
	THEME = THEME,
	corner = corner,
	stroke = stroke,
	padBox = padBox,
}
