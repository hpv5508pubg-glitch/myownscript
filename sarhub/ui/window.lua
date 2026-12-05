-- sarhub/ui/window.lua
-- 3-column SarHub window, sidebar navigation, search, profile/FPS/ping card, Quick panel, and toasts.

return function(themeMod, fontsMod, animMod, controlsMod)
	local CoreGui = game:GetService("CoreGui")
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local Stats = game:GetService("Stats")
	local UserInputService = game:GetService("UserInputService")
	local LocalPlayer = Players.LocalPlayer

	local THEME = themeMod.THEME
	local corner, stroke, padBox = themeMod.corner, themeMod.stroke, themeMod.padBox
	local applyFont = fontsMod.applyFont
	local TWEEN_FAST, TWEEN_MED, TWEEN_POP = animMod.TWEEN_FAST, animMod.TWEEN_MED, animMod.TWEEN_POP
	local withElevated, tween = animMod.withElevated, animMod.tween
	local parseNameAndProps = controlsMod.parseNameAndProps
	local createToggleSwitchWidget = controlsMod.createToggleSwitchWidget
	local attachOptionBuilders = controlsMod.attachOptionBuilders

	local function getGuiParent()
		if type(gethui) == "function" then
			local ok, h = pcall(gethui)
			if ok and h then return h end
		end
		return CoreGui
	end


local TAB_META = {
	Home = { label = "Home", glyph = "H", order = 1 },
	Combat = { label = "Combat", glyph = "C", order = 2 },
	Move = { label = "Move", glyph = "M", order = 3 },
	Visuals = { label = "Visuals", glyph = "V", order = 4 },
	World = { label = "World", glyph = "W", order = 5 },
	Utility = { label = "Utility", glyph = "U", order = 6 },
	Kits = { label = "Kits", glyph = "K", order = 7 },
	Settings = { label = "Settings", glyph = "S", order = 8 },
}

local function buildSarHubUI(opts)
	opts = opts or {}
	if type(setthreadidentity) == "function" then
		pcall(setthreadidentity, 8)
	end

	local parentGui = getGuiParent()
	if parentGui then
		local existing = parentGui:FindFirstChild("SarHubCleanUI")
		if existing then
			pcall(function() existing:Destroy() end)
		end
	end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "SarHubCleanUI"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.DisplayOrder = 1000
	screenGui.Parent = parentGui

	-- Pistonware ESP/NameHider compat anchors
	local scaledGui = Instance.new("Frame")
	scaledGui.Name = "ScaledGui"
	scaledGui.Size = UDim2.fromScale(1, 1)
	scaledGui.BackgroundTransparency = 1
	scaledGui.Parent = screenGui

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 1
	uiScale.Parent = scaledGui

	local WINDOW_W, WINDOW_H = 770, 500
	local TOPBAR_H = 46
	local SIDEBAR_W = 162
	local QUICK_W = 188

	local mainFrame = Instance.new("Frame")
	mainFrame.Name = "ClickGui"
	mainFrame.Size = UDim2.fromOffset(WINDOW_W, WINDOW_H)
	mainFrame.Position = UDim2.new(0.5, -WINDOW_W / 2, 0.5, -WINDOW_H / 2)
	mainFrame.BackgroundColor3 = THEME.bg
	mainFrame.BorderSizePixel = 0
	mainFrame.ClipsDescendants = true
	mainFrame.Active = true
	mainFrame.Parent = scaledGui
	corner(mainFrame, 12)
	local mainStroke = stroke(mainFrame, THEME.stroke, 0.15, 1.2)

	local windowScale = Instance.new("UIScale")
	windowScale.Scale = 0.94
	windowScale.Parent = mainFrame
	tween(windowScale, TWEEN_POP, { Scale = 1 })

	-- Smooth Draggable Topbar
	local dragState = { active = false, startInput = nil, startPos = nil }

	local topbar = Instance.new("Frame")
	topbar.Name = "Topbar"
	topbar.Size = UDim2.new(1, 0, 0, TOPBAR_H)
	topbar.BackgroundColor3 = THEME.topbar
	topbar.BorderSizePixel = 0
	topbar.Parent = mainFrame

	local topSep = Instance.new("Frame")
	topSep.Size = UDim2.new(1, 0, 0, 1)
	topSep.Position = UDim2.new(0, 0, 1, -1)
	topSep.BackgroundColor3 = THEME.divider
	topSep.BorderSizePixel = 0
	topSep.Parent = topbar

	local brandHolder = Instance.new("Frame")
	brandHolder.Size = UDim2.new(1, -120, 1, 0)
	brandHolder.Position = UDim2.fromOffset(14, 0)
	brandHolder.BackgroundTransparency = 1
	brandHolder.Parent = topbar

	local brandLayout = Instance.new("UIListLayout")
	brandLayout.FillDirection = Enum.FillDirection.Horizontal
	brandLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	brandLayout.SortOrder = Enum.SortOrder.LayoutOrder
	brandLayout.Padding = UDim.new(0, 10)
	brandLayout.Parent = brandHolder

	local badge = Instance.new("TextLabel")
	badge.LayoutOrder = 1
	badge.Size = UDim2.fromOffset(28, 28)
	badge.BackgroundColor3 = THEME.accent
	applyFont(badge, "Bold")
	badge.TextSize = 15
	badge.TextColor3 = Color3.new(1, 1, 1)
	badge.Text = "S"
	badge.Parent = brandHolder
	corner(badge, 7)

	local badgeGrad = Instance.new("UIGradient")
	badgeGrad.Color = ColorSequence.new(Color3.fromRGB(66, 152, 255), Color3.fromRGB(28, 92, 212))
	badgeGrad.Rotation = 135
	badgeGrad.Parent = badge

	local hubTitle = Instance.new("TextLabel")
	hubTitle.LayoutOrder = 2
	hubTitle.Size = UDim2.fromOffset(0, 28)
	hubTitle.AutomaticSize = Enum.AutomaticSize.X
	hubTitle.BackgroundTransparency = 1
	applyFont(hubTitle, "Bold")
	hubTitle.TextSize = 15
	hubTitle.TextColor3 = THEME.text
	hubTitle.Text = opts.title or "SarHub"
	hubTitle.Parent = brandHolder

	local versionPill = Instance.new("TextLabel")
	versionPill.LayoutOrder = 3
	versionPill.Size = UDim2.fromOffset(0, 20)
	versionPill.AutomaticSize = Enum.AutomaticSize.X
	versionPill.BackgroundColor3 = Color3.fromRGB(22, 35, 58)
	applyFont(versionPill, "SemiBold")
	versionPill.TextSize = 10
	versionPill.TextColor3 = THEME.accentSoft
	versionPill.Text = "BEDWARS CLEAN"
	versionPill.Parent = brandHolder
	corner(versionPill, 5)
	padBox(versionPill, 8, 8, 0, 0)
	stroke(versionPill, THEME.accent, 0.65, 1)

	local topBtns = Instance.new("Frame")
	topBtns.Size = UDim2.fromOffset(72, TOPBAR_H)
	topBtns.Position = UDim2.new(1, -82, 0, 0)
	topBtns.BackgroundTransparency = 1
	topBtns.Parent = topbar

	local function makeTopBtn(txt, posX, hoverCol)
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(28, 28)
		b.Position = UDim2.fromOffset(posX, 9)
		b.BackgroundColor3 = THEME.pill
		b.BackgroundTransparency = 1
		b.AutoButtonColor = false
		applyFont(b, "Bold")
		b.TextSize = 14
		b.TextColor3 = THEME.muted
		b.Text = txt
		b.Parent = topBtns
		corner(b, 7)
		b.MouseEnter:Connect(function()
			tween(b, TWEEN_FAST, { BackgroundTransparency = 0.15, TextColor3 = hoverCol or THEME.text })
		end)
		b.MouseLeave:Connect(function()
			tween(b, TWEEN_FAST, { BackgroundTransparency = 1, TextColor3 = THEME.muted })
		end)
		return b
	end

	local minBtn = makeTopBtn("-", 4, THEME.text)
	local closeBtn = makeTopBtn("x", 38, THEME.danger)

	topbar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragState.active = true
			dragState.startInput = input.Position
			dragState.startPos = mainFrame.Position
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragState.active and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragState.startInput
			local targetPos = UDim2.new(
				dragState.startPos.X.Scale,
				dragState.startPos.X.Offset + delta.X,
				dragState.startPos.Y.Scale,
				dragState.startPos.Y.Offset + delta.Y
			)
			mainFrame.Position = targetPos
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragState.active = false
		end
	end)

	-- Main 3-Column Body
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.new(1, 0, 1, -TOPBAR_H)
	body.Position = UDim2.fromOffset(0, TOPBAR_H)
	body.BackgroundTransparency = 1
	body.ClipsDescendants = true
	body.Parent = mainFrame

	-- 1) Left Sidebar
	local sidebar = Instance.new("Frame")
	sidebar.Size = UDim2.new(0, SIDEBAR_W, 1, 0)
	sidebar.BackgroundColor3 = THEME.sidebar
	sidebar.BorderSizePixel = 0
	sidebar.Parent = body

	local sideSep = Instance.new("Frame")
	sideSep.Size = UDim2.new(0, 1, 1, 0)
	sideSep.Position = UDim2.new(1, -1, 0, 0)
	sideSep.BackgroundColor3 = THEME.divider
	sideSep.BorderSizePixel = 0
	sideSep.Parent = sidebar

	local navScroll = Instance.new("ScrollingFrame")
	navScroll.Size = UDim2.new(1, -16, 1, -46)
	navScroll.Position = UDim2.fromOffset(8, 12)
	navScroll.BackgroundTransparency = 1
	navScroll.BorderSizePixel = 0
	navScroll.ScrollBarThickness = 2
	navScroll.ScrollBarImageColor3 = THEME.stroke
	navScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	navScroll.CanvasSize = UDim2.new()
	navScroll.Parent = sidebar

	local navItems = Instance.new("Frame")
	navItems.Size = UDim2.new(1, 0, 0, 0)
	navItems.AutomaticSize = Enum.AutomaticSize.Y
	navItems.BackgroundTransparency = 1
	navItems.Parent = navScroll

	local navList = Instance.new("UIListLayout")
	navList.SortOrder = Enum.SortOrder.LayoutOrder
	navList.Padding = UDim.new(0, 4)
	navList.Parent = navItems

	-- Smooth sliding vertical indicator inside navScroll (sibling of navItems so UIListLayout doesn't steal it)
	local navSlideBar = Instance.new("Frame")
	navSlideBar.Size = UDim2.fromOffset(3, 18)
	navSlideBar.Position = UDim2.fromOffset(0, 8)
	navSlideBar.BackgroundColor3 = THEME.accent
	navSlideBar.BorderSizePixel = 0
	navSlideBar.ZIndex = 4
	navSlideBar.Visible = false
	navSlideBar.Parent = navScroll
	corner(navSlideBar, 2)

	local keyHint = Instance.new("TextLabel")
	keyHint.Size = UDim2.new(1, -16, 0, 24)
	keyHint.Position = UDim2.new(0, 8, 1, -30)
	keyHint.BackgroundColor3 = THEME.pill
	keyHint.BackgroundTransparency = 0.35
	applyFont(keyHint, "Medium", true)
	keyHint.TextSize = 10
	keyHint.TextColor3 = THEME.dim
	keyHint.Text = "RightShift · Hide UI"
	keyHint.Parent = sidebar
	corner(keyHint, 6)

	-- 2) Center Column
	local center = Instance.new("Frame")
	center.Size = UDim2.new(1, -(SIDEBAR_W + QUICK_W), 1, 0)
	center.Position = UDim2.fromOffset(SIDEBAR_W, 0)
	center.BackgroundTransparency = 1
	center.ClipsDescendants = true
	center.Parent = body

	local centerTop = Instance.new("Frame")
	centerTop.Size = UDim2.new(1, -24, 0, 30)
	centerTop.Position = UDim2.fromOffset(12, 10)
	centerTop.BackgroundTransparency = 1
	centerTop.Parent = center

	local sectionPill = Instance.new("Frame")
	sectionPill.Size = UDim2.fromOffset(0, 28)
	sectionPill.AutomaticSize = Enum.AutomaticSize.X
	sectionPill.BackgroundColor3 = THEME.pill
	sectionPill.Parent = centerTop
	corner(sectionPill, 7)
	stroke(sectionPill, THEME.stroke, 0.2, 1)
	padBox(sectionPill, 10, 12, 0, 0)

	local pillLayout = Instance.new("UIListLayout")
	pillLayout.FillDirection = Enum.FillDirection.Horizontal
	pillLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	pillLayout.Padding = UDim.new(0, 5)
	pillLayout.Parent = sectionPill

	local hashLbl = Instance.new("TextLabel")
	hashLbl.Size = UDim2.fromOffset(9, 28)
	hashLbl.BackgroundTransparency = 1
	applyFont(hashLbl, "Bold")
	hashLbl.TextSize = 12
	hashLbl.TextColor3 = THEME.accent
	hashLbl.Text = "#"
	hashLbl.Parent = sectionPill

	local sectionNameLbl = Instance.new("TextLabel")
	sectionNameLbl.Size = UDim2.fromOffset(0, 28)
	sectionNameLbl.AutomaticSize = Enum.AutomaticSize.X
	sectionNameLbl.BackgroundTransparency = 1
	applyFont(sectionNameLbl, "SemiBold")
	sectionNameLbl.TextSize = 12
	sectionNameLbl.TextColor3 = THEME.text
	sectionNameLbl.Text = "home"
	sectionNameLbl.Parent = sectionPill

	-- Search box inside Center header
	local searchWrap = Instance.new("Frame")
	searchWrap.Size = UDim2.fromOffset(168, 28)
	searchWrap.Position = UDim2.new(1, -168, 0, 0)
	searchWrap.BackgroundColor3 = THEME.pill
	searchWrap.Parent = centerTop
	corner(searchWrap, 7)
	local searchStroke = stroke(searchWrap, THEME.stroke, 0.25, 1)

	local searchBox = Instance.new("TextBox")
	searchBox.Size = UDim2.new(1, -16, 1, 0)
	searchBox.Position = UDim2.fromOffset(9, 0)
	searchBox.BackgroundTransparency = 1
	searchBox.ClearTextOnFocus = false
	applyFont(searchBox, "Medium")
	searchBox.TextSize = 11
	searchBox.TextXAlignment = Enum.TextXAlignment.Left
	searchBox.TextColor3 = THEME.text
	searchBox.PlaceholderColor3 = THEME.dim
	searchBox.PlaceholderText = "Search modules..."
	searchBox.Text = ""
	searchBox.Parent = searchWrap

	searchBox.Focused:Connect(function()
		tween(searchStroke, TWEEN_FAST, { Color = THEME.accent, Transparency = 0.1 })
	end)
	searchBox.FocusLost:Connect(function()
		tween(searchStroke, TWEEN_FAST, { Color = THEME.stroke, Transparency = 0.25 })
	end)

	local pageHolder = Instance.new("Frame")
	pageHolder.Size = UDim2.new(1, -24, 1, -134)
	pageHolder.Position = UDim2.fromOffset(12, 48)
	pageHolder.BackgroundTransparency = 1
	pageHolder.ClipsDescendants = true
	pageHolder.Parent = center

	-- Bottom Profile & Telemetry Card
	local profileCard = Instance.new("Frame")
	profileCard.Size = UDim2.new(1, -24, 0, 54)
	profileCard.Position = UDim2.new(0, 12, 1, -80)
	profileCard.BackgroundColor3 = THEME.card
	profileCard.BorderSizePixel = 0
	profileCard.Parent = center
	corner(profileCard, 9)
	stroke(profileCard, THEME.stroke, 0.2, 1)

	local avatarImg = Instance.new("ImageLabel")
	avatarImg.Size = UDim2.fromOffset(36, 36)
	avatarImg.Position = UDim2.fromOffset(10, 9)
	avatarImg.BackgroundColor3 = THEME.pill
	avatarImg.Image = ""
	avatarImg.Parent = profileCard
	corner(avatarImg, 8)
	stroke(avatarImg, THEME.accent, 0.45, 1.2)

	if LocalPlayer then
		task.spawn(function()
			local okThumb, url = pcall(function()
				return Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
			end)
			if okThumb and type(url) == "string" and avatarImg.Parent then
				avatarImg.Image = url
			end
		end)
	end

	local playerDisplay = Instance.new("TextLabel")
	playerDisplay.Size = UDim2.new(1, -150, 0, 18)
	playerDisplay.Position = UDim2.fromOffset(56, 8)
	playerDisplay.BackgroundTransparency = 1
	applyFont(playerDisplay, "Bold")
	playerDisplay.TextSize = 13
	playerDisplay.TextTruncate = Enum.TextTruncate.AtEnd
	playerDisplay.TextXAlignment = Enum.TextXAlignment.Left
	playerDisplay.TextColor3 = THEME.text
	playerDisplay.Text = LocalPlayer and LocalPlayer.DisplayName or "LocalUser"
	playerDisplay.Parent = profileCard

	local playerHandle = Instance.new("TextLabel")
	playerHandle.Size = UDim2.new(1, -150, 0, 16)
	playerHandle.Position = UDim2.fromOffset(56, 27)
	playerHandle.BackgroundTransparency = 1
	applyFont(playerHandle, "Medium")
	playerHandle.TextSize = 11
	playerHandle.TextTruncate = Enum.TextTruncate.AtEnd
	playerHandle.TextXAlignment = Enum.TextXAlignment.Left
	playerHandle.TextColor3 = THEME.muted
	playerHandle.Text = "@" .. (LocalPlayer and LocalPlayer.Name or "player")
	playerHandle.Parent = profileCard

	local fpsPill = Instance.new("TextLabel")
	fpsPill.Size = UDim2.fromOffset(66, 18)
	fpsPill.Position = UDim2.new(1, -78, 0, 8)
	fpsPill.BackgroundColor3 = THEME.pill
	applyFont(fpsPill, "Medium", true)
	fpsPill.TextSize = 10
	fpsPill.TextColor3 = THEME.ok
	fpsPill.Text = "60 FPS"
	fpsPill.Parent = profileCard
	corner(fpsPill, 5)

	local pingPill = Instance.new("TextLabel")
	pingPill.Size = UDim2.fromOffset(66, 18)
	pingPill.Position = UDim2.new(1, -78, 0, 28)
	pingPill.BackgroundColor3 = THEME.pill
	applyFont(pingPill, "Medium", true)
	pingPill.TextSize = 10
	pingPill.TextColor3 = THEME.accentSoft
	pingPill.Text = "0 ms"
	pingPill.Parent = profileCard
	corner(pingPill, 5)

	local footerBrand = Instance.new("TextLabel")
	footerBrand.Size = UDim2.new(1, -24, 0, 16)
	footerBrand.Position = UDim2.new(0, 12, 1, -21)
	footerBrand.BackgroundTransparency = 1
	applyFont(footerBrand, "SemiBold")
	footerBrand.TextSize = 10
	footerBrand.TextColor3 = THEME.dim
	footerBrand.Text = "SARHUB  ·  BEDWARS STANDALONE"
	footerBrand.Parent = center

	-- 3) Right Quick Panel
	local quickPanel = Instance.new("Frame")
	quickPanel.Size = UDim2.new(0, QUICK_W, 1, 0)
	quickPanel.Position = UDim2.new(1, -QUICK_W, 0, 0)
	quickPanel.BackgroundColor3 = THEME.sidebar
	quickPanel.BorderSizePixel = 0
	quickPanel.Parent = body

	local quickSep = Instance.new("Frame")
	quickSep.Size = UDim2.new(0, 1, 1, 0)
	quickSep.BackgroundColor3 = THEME.divider
	quickSep.BorderSizePixel = 0
	quickSep.Parent = quickPanel

	local quickTitle = Instance.new("TextLabel")
	quickTitle.Size = UDim2.new(1, -24, 0, 28)
	quickTitle.Position = UDim2.fromOffset(14, 10)
	quickTitle.BackgroundTransparency = 1
	applyFont(quickTitle, "Bold")
	quickTitle.TextSize = 13
	quickTitle.TextXAlignment = Enum.TextXAlignment.Left
	quickTitle.TextColor3 = THEME.text
	quickTitle.Text = "⚡ Quick"
	quickTitle.Parent = quickPanel

	local quickScroll = Instance.new("ScrollingFrame")
	quickScroll.Size = UDim2.new(1, -20, 1, -50)
	quickScroll.Position = UDim2.fromOffset(10, 44)
	quickScroll.BackgroundTransparency = 1
	quickScroll.BorderSizePixel = 0
	quickScroll.ScrollBarThickness = 2
	quickScroll.ScrollBarImageColor3 = THEME.stroke
	quickScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	quickScroll.CanvasSize = UDim2.new()
	quickScroll.Parent = quickPanel

	local quickList = Instance.new("UIListLayout")
	quickList.SortOrder = Enum.SortOrder.LayoutOrder
	quickList.Padding = UDim.new(0, 8)
	quickList.Parent = quickScroll

	-- Toast Notification Stack (bottom-right)
	local toastHolder = Instance.new("Frame")
	toastHolder.Size = UDim2.fromOffset(300, 260)
	toastHolder.Position = UDim2.new(1, -316, 1, -276)
	toastHolder.BackgroundTransparency = 1
	toastHolder.Parent = screenGui

	local toastLayout = Instance.new("UIListLayout")
	toastLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	toastLayout.Padding = UDim.new(0, 8)
	toastLayout.Parent = toastHolder

	local slinky = {
		accent = { hue = 0.60, sat = 0.82, value = 1.0 },
		categories = {},
		modules = {},
		moduleOrder = {},
		moduleCount = 0,
		libraries = {
			uipallet = {
				Main = THEME.bg,
				Text = THEME.text,
				accent = { hue = 0.60, sat = 0.82, value = 1.0 },
			},
			fonts = {
				track = function(lbl, weight)
					if typeof(lbl) == "Instance" and (lbl:IsA("TextLabel") or lbl:IsA("TextButton")) then
						applyFont(lbl, weight == "Bold" and "Bold" or "SemiBold")
					end
				end,
			},
		},
		gui = screenGui,
		guiscale = uiScale,
		loaded = false,
		menuOpen = true,
		threadFix = type(setthreadidentity) == "function",
		windows = {},
		cleanups = {},
		logs = {},
		tabPages = {},
		tabButtons = {},
		activeTab = nil,
		menuKey = Enum.KeyCode.RightShift,
	}

	function slinky:clean(item)
		table.insert(self.cleanups, item)
		return item
	end

	function slinky:overlay(name, props)
		props = type(props) == "table" and props or {}
		local width = props.categorySize or 280
		local height = props.height or 64
		local overlayFrame = Instance.new("Frame")
		overlayFrame.Name = tostring(name or "Overlay") .. "Overlay"
		overlayFrame.BackgroundTransparency = 1
		overlayFrame.BorderSizePixel = 0
		overlayFrame.Size = UDim2.fromOffset(width, height)
		overlayFrame.Position = props.position or UDim2.new(0.5, -math.floor(width / 2), 0.72, 0)
		overlayFrame.Visible = true
		overlayFrame.Active = false
		overlayFrame.Parent = scaledGui

		local overlayObj = {
			name = name,
			frame = overlayFrame,
			switch = { enabled = false },
			_cleanups = {},
		}

		function overlayObj:clean(item)
			table.insert(self._cleanups, item)
			return slinky:clean(item)
		end

		function overlayObj:Destroy()
			for _, c in ipairs(self._cleanups) do
				if typeof(c) == "RBXScriptConnection" then
					pcall(function() c:Disconnect() end)
				elseif type(c) == "function" then
					pcall(c)
				end
			end
			table.clear(self._cleanups)
			if overlayFrame and overlayFrame.Parent then
				overlayFrame:Destroy()
			end
		end

		table.insert(self.windows, overlayObj)
		return overlayObj
	end

	function slinky:notify(title, text, duration, kind)
		withElevated(function()
			local card = Instance.new("Frame")
			card.Size = UDim2.new(1, 0, 0, 56)
			card.BackgroundColor3 = THEME.card
			card.BorderSizePixel = 0
			card.ClipsDescendants = true
			card.Parent = toastHolder
			corner(card, 9)
			local accentCol = kind == "alert" and THEME.danger or (kind == "warning" and THEME.warn or THEME.accent)
			stroke(card, accentCol, 0.25, 1)

			local tScale = Instance.new("UIScale")
			tScale.Scale = 0.92
			tScale.Parent = card
			tween(tScale, TWEEN_POP, { Scale = 1 })

			local tLbl = Instance.new("TextLabel")
			tLbl.Size = UDim2.new(1, -18, 0, 18)
			tLbl.Position = UDim2.fromOffset(10, 7)
			tLbl.BackgroundTransparency = 1
			applyFont(tLbl, "Bold")
			tLbl.TextSize = 12
			tLbl.TextXAlignment = Enum.TextXAlignment.Left
			tLbl.TextColor3 = accentCol
			tLbl.Text = tostring(title or "SarHub")
			tLbl.Parent = card

			local bLbl = Instance.new("TextLabel")
			bLbl.Size = UDim2.new(1, -18, 0, 22)
			bLbl.Position = UDim2.fromOffset(10, 25)
			bLbl.BackgroundTransparency = 1
			applyFont(bLbl, "Medium")
			bLbl.TextSize = 11
			bLbl.TextWrapped = true
			bLbl.TextXAlignment = Enum.TextXAlignment.Left
			bLbl.TextColor3 = THEME.text
			bLbl.Text = tostring(text or "")
			bLbl.Parent = card

			local bar = Instance.new("Frame")
			bar.Size = UDim2.new(1, 0, 0, 2)
			bar.Position = UDim2.new(0, 0, 1, -2)
			bar.BackgroundColor3 = accentCol
			bar.BorderSizePixel = 0
			bar.Parent = card

			local dur = duration or 4
			tween(bar, TweenInfo.new(dur, Enum.EasingStyle.Linear), { Size = UDim2.new(0, 0, 0, 2) })
			task.delay(dur, function()
				if card and card.Parent then
					tween(tScale, TWEEN_FAST, { Scale = 0.9 })
					tween(card, TWEEN_FAST, { BackgroundTransparency = 1 })
					task.delay(0.18, function()
						if card and card.Parent then card:Destroy() end
					end)
				end
			end)
		end)
	end

	local function createTabPage(tabName, displayLabel, orderIdx)
		if slinky.tabPages[tabName] then
			return slinky.tabPages[tabName]
		end

		local meta = TAB_META[tabName] or { label = displayLabel or tabName, glyph = tabName:sub(1, 1):upper(), order = orderIdx or 50 }
		local navBtn = Instance.new("TextButton")
		navBtn.Name = "Nav_" .. tabName
		navBtn.Size = UDim2.new(1, 0, 0, 34)
		navBtn.LayoutOrder = orderIdx or meta.order
		navBtn.BackgroundColor3 = THEME.navActive
		navBtn.BackgroundTransparency = 1
		navBtn.AutoButtonColor = false
		navBtn.BorderSizePixel = 0
		navBtn.Text = ""
		navBtn.Parent = navItems
		corner(navBtn, 8)

		local iconBox = Instance.new("TextLabel")
		iconBox.Size = UDim2.fromOffset(20, 20)
		iconBox.Position = UDim2.fromOffset(12, 7)
		iconBox.BackgroundColor3 = THEME.pill
		iconBox.BackgroundTransparency = 0.2
		applyFont(iconBox, "Bold")
		iconBox.TextSize = 10
		iconBox.TextColor3 = THEME.muted
		iconBox.Text = meta.glyph
		iconBox.Parent = navBtn
		corner(iconBox, 5)

		local txtLbl = Instance.new("TextLabel")
		txtLbl.Size = UDim2.new(1, -44, 1, 0)
		txtLbl.Position = UDim2.fromOffset(40, 0)
		txtLbl.BackgroundTransparency = 1
		applyFont(txtLbl, "SemiBold")
		txtLbl.TextSize = 12
		txtLbl.TextXAlignment = Enum.TextXAlignment.Left
		txtLbl.TextColor3 = THEME.muted
		txtLbl.Text = meta.label
		txtLbl.Parent = navBtn

		navBtn.MouseEnter:Connect(function()
			if slinky.activeTab ~= tabName then
				tween(navBtn, TWEEN_FAST, { BackgroundColor3 = THEME.navHover, BackgroundTransparency = 0.25 })
				tween(txtLbl, TWEEN_FAST, { TextColor3 = THEME.text })
			end
		end)
		navBtn.MouseLeave:Connect(function()
			if slinky.activeTab ~= tabName then
				tween(navBtn, TWEEN_FAST, { BackgroundTransparency = 1 })
				tween(txtLbl, TWEEN_FAST, { TextColor3 = THEME.muted })
			end
		end)

		local page = Instance.new("ScrollingFrame")
		page.Name = "Page_" .. tabName
		page.Size = UDim2.fromScale(1, 1)
		page.BackgroundTransparency = 1
		page.BorderSizePixel = 0
		page.ScrollBarThickness = 3
		page.ScrollBarImageColor3 = THEME.accent
		page.AutomaticCanvasSize = Enum.AutomaticSize.Y
		page.CanvasSize = UDim2.new()
		page.Visible = false
		page.Parent = pageHolder
		padBox(page, 0, 6, 0, 4)

		local layout = Instance.new("UIListLayout")
		layout.Padding = UDim.new(0, 8)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = page

		slinky.tabPages[tabName] = page
		slinky.tabButtons[tabName] = { btn = navBtn, icon = iconBox, txt = txtLbl, order = navBtn.LayoutOrder }

		navBtn.MouseButton1Click:Connect(function()
			slinky:selectTab(tabName)
		end)
		return page
	end

	local function applySearchFilter(queryText)
		local q = string.lower((queryText or ""):match("^%s*(.-)%s*$") or "")
		for _, mod in ipairs(slinky.moduleOrder) do
			if mod and mod.frame then
				if q == "" then
					mod.frame.Visible = true
				else
					local titleMatch = string.find(string.lower(mod.displayName or mod.name), q, 1, true) ~= nil
					local descMatch = string.find(string.lower(mod.about or ""), q, 1, true) ~= nil
					mod.frame.Visible = titleMatch or descMatch
				end
			end
		end
	end
	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		applySearchFilter(searchBox.Text)
	end)

	function slinky:selectTab(tabName)
		local activeNav = self.tabButtons[tabName]
		for name, page in pairs(self.tabPages) do
			local active = name == tabName
			if active then
				page.Position = UDim2.fromOffset(0, 8)
				page.Visible = true
				tween(page, TWEEN_MED, { Position = UDim2.fromOffset(0, 0) })
			else
				page.Visible = false
			end
			local nav = self.tabButtons[name]
			if nav then
				tween(nav.btn, TWEEN_FAST, {
					BackgroundColor3 = active and THEME.navActive or THEME.navHover,
					BackgroundTransparency = active and 0 or 1,
				})
				tween(nav.txt, TWEEN_FAST, { TextColor3 = active and THEME.text or THEME.muted })
				tween(nav.icon, TWEEN_FAST, {
					BackgroundColor3 = active and THEME.accent or THEME.pill,
					BackgroundTransparency = active and 0 or 0.2,
					TextColor3 = active and Color3.new(1, 1, 1) or THEME.muted,
				})
			end
		end
		if activeNav and activeNav.btn then
			navSlideBar.Visible = true
			local targetY = activeNav.btn.Position.Y.Offset
			-- Fallback index math when layout hasn't populated Position.Y yet
			if targetY == 0 and activeNav.order > 1 then
				targetY = (activeNav.order - 1) * 38
			end
			tween(navSlideBar, TWEEN_MED, { Position = UDim2.fromOffset(0, targetY + 8) })
		end
		self.activeTab = tabName
		sectionNameLbl.Text = tostring(tabName):lower()
	end

	function slinky:addQuickAction(titleText, descText, callback)
		return withElevated(function()
			local btn = Instance.new("TextButton")
			btn.Size = UDim2.new(1, 0, 0, 56)
			btn.BackgroundColor3 = THEME.navActive
			btn.AutoButtonColor = false
			btn.BorderSizePixel = 0
			btn.Text = ""
			btn.Parent = quickScroll
			corner(btn, 9)
			local qStroke = stroke(btn, THEME.accent, 0.55, 1)

			local qGrad = Instance.new("UIGradient")
			qGrad.Color = ColorSequence.new(Color3.fromRGB(25, 48, 86), Color3.fromRGB(16, 28, 52))
			qGrad.Rotation = 135
			qGrad.Parent = btn

			local t = Instance.new("TextLabel")
			t.Size = UDim2.new(1, -28, 0, 18)
			t.Position = UDim2.fromOffset(11, 9)
			t.BackgroundTransparency = 1
			applyFont(t, "Bold")
			t.TextSize = 11.5
			t.TextXAlignment = Enum.TextXAlignment.Left
			t.TextColor3 = THEME.text
			t.Text = tostring(titleText)
			t.Parent = btn

			local d = Instance.new("TextLabel")
			d.Size = UDim2.new(1, -28, 0, 22)
			d.Position = UDim2.fromOffset(11, 28)
			d.BackgroundTransparency = 1
			applyFont(d, "Medium")
			d.TextSize = 9.5
			d.TextWrapped = true
			d.TextXAlignment = Enum.TextXAlignment.Left
			d.TextYAlignment = Enum.TextYAlignment.Top
			d.TextColor3 = THEME.muted
			d.Text = tostring(descText or "")
			d.Parent = btn

			local arrow = Instance.new("TextLabel")
			arrow.Size = UDim2.fromOffset(16, 56)
			arrow.Position = UDim2.new(1, -18, 0, 0)
			arrow.BackgroundTransparency = 1
			applyFont(arrow, "Bold")
			arrow.TextSize = 14
			arrow.TextColor3 = THEME.accentSoft
			arrow.Text = ">"
			arrow.Parent = btn

			btn.MouseEnter:Connect(function()
				tween(qStroke, TWEEN_FAST, { Transparency = 0.1 })
				tween(arrow, TWEEN_FAST, { Position = UDim2.new(1, -15, 0, 0), TextColor3 = THEME.text })
			end)
			btn.MouseLeave:Connect(function()
				tween(qStroke, TWEEN_FAST, { Transparency = 0.55 })
				tween(arrow, TWEEN_FAST, { Position = UDim2.new(1, -18, 0, 0), TextColor3 = THEME.accentSoft })
			end)
			btn.MouseButton1Click:Connect(function()
				tween(arrow, TweenInfo.new(0.08), { Position = UDim2.new(1, -12, 0, 0) })
				task.delay(0.09, function()
					if arrow.Parent then tween(arrow, TWEEN_FAST, { Position = UDim2.new(1, -18, 0, 0) }) end
				end)
				if type(callback) == "function" then
					pcall(callback)
				end
			end)
			return btn
		end)
	end


	local CATEGORY_TAB_MAP = {
		Combat = "Combat",
		Blatant = "Move",
		Render = "Visuals",
		Visual = "Visuals",
		Visuals = "Visuals",
		World = "World",
		Inventory = "World",
		Utility = "Utility",
		Minigames = "Kits",
	}

	local function createCategory(catName)
		local tabName = CATEGORY_TAB_MAP[catName] or catName
		local page = slinky.tabPages[tabName] or createTabPage(tabName, tabName, 20)
		local catObj = { name = catName, modules = {} }

		function catObj:divider(labelText)
			return withElevated(function()
				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.new(1, 0, 0, 22)
				lbl.BackgroundTransparency = 1
				applyFont(lbl, "Bold")
				lbl.TextSize = 10.5
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.TextColor3 = THEME.accentSoft
				lbl.Text = tostring(labelText or ""):upper()
				lbl.Parent = page
				return { row = lbl }
			end)
		end

		function catObj:module(nameOrProps, propsMaybe)
			return withElevated(function()
				local modName, props = parseNameAndProps(nameOrProps, propsMaybe, "Module")
				local targetTab = props.tab and (CATEGORY_TAB_MAP[props.tab] or props.tab) or tabName
				local targetPage = slinky.tabPages[targetTab] or createTabPage(targetTab, targetTab, 30)
				local displayName = tostring(props.label or modName)
				local aboutText = tostring(props.about or "BedWars module"):gsub("\n", " ")

				local card = Instance.new("Frame")
				card.Name = "Card_" .. modName
				card.Size = UDim2.new(1, 0, 0, 62)
				card.AutomaticSize = Enum.AutomaticSize.Y
				card.BackgroundColor3 = (props.default == true) and THEME.cardActive or THEME.card
				card.BorderSizePixel = 0
				card.Parent = targetPage
				corner(card, 9)
				local cardStroke = stroke(card, (props.default == true) and THEME.accent or THEME.stroke, (props.default == true) and 0.45 or 0.25, 1)
				padBox(card, 14, 12, 10, 10)

				local cardLayout = Instance.new("UIListLayout")
				cardLayout.Padding = UDim.new(0, 8)
				cardLayout.SortOrder = Enum.SortOrder.LayoutOrder
				cardLayout.Parent = card

				local header = Instance.new("TextButton")
				header.Size = UDim2.new(1, 0, 0, 40)
				header.BackgroundTransparency = 1
				header.AutoButtonColor = false
				header.Text = ""
				header.LayoutOrder = 1
				header.Parent = card

				local titleLbl = Instance.new("TextLabel")
				titleLbl.Size = UDim2.new(1, -86, 0, 20)
				titleLbl.BackgroundTransparency = 1
				applyFont(titleLbl, "Bold")
				titleLbl.TextSize = 13
				titleLbl.TextXAlignment = Enum.TextXAlignment.Left
				titleLbl.TextColor3 = THEME.text
				titleLbl.Text = displayName
				titleLbl.Parent = header

				local descLbl = Instance.new("TextLabel")
				descLbl.Size = UDim2.new(1, -86, 0, 16)
				descLbl.Position = UDim2.fromOffset(0, 21)
				descLbl.BackgroundTransparency = 1
				applyFont(descLbl, "Medium")
				descLbl.TextSize = 10.5
				descLbl.TextXAlignment = Enum.TextXAlignment.Left
				descLbl.TextTruncate = Enum.TextTruncate.AtEnd
				descLbl.TextColor3 = THEME.muted
				descLbl.Text = aboutText
				descLbl.Parent = header

				local expandBtn = Instance.new("TextButton")
				expandBtn.Size = UDim2.fromOffset(24, 24)
				expandBtn.Position = UDim2.new(1, -76, 0.5, -12)
				expandBtn.BackgroundColor3 = THEME.pill
				expandBtn.BorderSizePixel = 0
				expandBtn.AutoButtonColor = false
				applyFont(expandBtn, "Bold")
				expandBtn.TextSize = 11
				expandBtn.TextColor3 = THEME.muted
				expandBtn.Text = "v"
				expandBtn.Visible = false
				expandBtn.Parent = header
				corner(expandBtn, 6)

				local drawer = Instance.new("Frame")
				drawer.Size = UDim2.new(1, 0, 0, 0)
				drawer.AutomaticSize = Enum.AutomaticSize.Y
				drawer.BackgroundTransparency = 1
				drawer.Visible = false
				drawer.LayoutOrder = 2
				drawer.Parent = card

				local sep = Instance.new("Frame")
				sep.Size = UDim2.new(1, 0, 0, 1)
				sep.LayoutOrder = 0
				sep.BackgroundColor3 = THEME.divider
				sep.BorderSizePixel = 0
				sep.Parent = drawer

				local drawerLayout = Instance.new("UIListLayout")
				drawerLayout.Padding = UDim.new(0, 6)
				drawerLayout.SortOrder = Enum.SortOrder.LayoutOrder
				drawerLayout.Parent = drawer

				drawer.ChildAdded:Connect(function(ch)
					if ch ~= sep then
						expandBtn.Visible = true
					end
				end)

				local modCleanups = {}
				local mod = {
					name = modName,
					displayName = displayName,
					about = aboutText,
					enabled = props.default == true,
					options = {},
					row = card,
					frame = card,
				}

				local _, syncVis = createToggleSwitchWidget(header, mod.enabled, function()
					mod:flip()
				end, false)

				local drawerOpen = false
				drawer.ClipsDescendants = true
				local function toggleDrawer()
					if not expandBtn.Visible then return end
					drawerOpen = not drawerOpen
					if drawerOpen then
						drawer.AutomaticSize = Enum.AutomaticSize.Y
						drawer.Visible = true
						local targetH = math.max(12, drawer.AbsoluteSize.Y)
						drawer.AutomaticSize = Enum.AutomaticSize.None
						drawer.Size = UDim2.new(1, 0, 0, 0)
						tween(drawer, TWEEN_FAST, { Size = UDim2.new(1, 0, 0, targetH) })
						task.delay(0.17, function()
							if drawerOpen and drawer.Parent then
								drawer.AutomaticSize = Enum.AutomaticSize.Y
							end
						end)
					else
						local curH = drawer.AbsoluteSize.Y
						drawer.AutomaticSize = Enum.AutomaticSize.None
						drawer.Size = UDim2.new(1, 0, 0, curH)
						tween(drawer, TWEEN_FAST, { Size = UDim2.new(1, 0, 0, 0) })
						task.delay(0.17, function()
							if not drawerOpen and drawer.Parent then
								drawer.Visible = false
							end
						end)
					end
					tween(expandBtn, TWEEN_FAST, {
						Rotation = drawerOpen and 180 or 0,
						TextColor3 = drawerOpen and THEME.accentSoft or THEME.muted,
					})
				end
				expandBtn.MouseButton1Click:Connect(toggleDrawer)
				header.MouseButton1Click:Connect(toggleDrawer)

				card.MouseEnter:Connect(function()
					tween(card, TWEEN_FAST, { BackgroundColor3 = THEME.cardHover })
					tween(cardStroke, TWEEN_FAST, { Color = THEME.accentSoft, Transparency = 0.25 })
				end)
				card.MouseLeave:Connect(function()
					tween(card, TWEEN_FAST, { BackgroundColor3 = mod.enabled and THEME.cardActive or THEME.card })
					tween(cardStroke, TWEEN_FAST, {
						Color = mod.enabled and THEME.accent or THEME.stroke,
						Transparency = mod.enabled and 0.35 or 0.25,
					})
				end)

				local function runCleanups()
					for _, item in ipairs(modCleanups) do
						if type(item) == "function" then
							pcall(item)
						elseif typeof(item) == "RBXScriptConnection" then
							pcall(function() item:Disconnect() end)
						elseif typeof(item) == "Instance" then
							pcall(function() item:Destroy() end)
						elseif type(item) == "table" and type(item.Disconnect) == "function" then
							pcall(item.Disconnect, item)
						end
					end
					table.clear(modCleanups)
				end

				function mod:clean(item)
					table.insert(modCleanups, item)
					return item
				end

				function mod:flip(forceState, silent)
					local nextEnabled = (forceState ~= nil) and (forceState == true) or (not self.enabled)
					if self.enabled == nextEnabled then return end
					self.enabled = nextEnabled
					syncVis(nextEnabled, true)
					tween(card, TWEEN_FAST, { BackgroundColor3 = nextEnabled and THEME.cardActive or THEME.card })
					tween(cardStroke, TWEEN_FAST, {
						Color = nextEnabled and THEME.accent or THEME.stroke,
						Transparency = nextEnabled and 0.4 or 0.25,
					})
					if not nextEnabled then
						runCleanups()
					end
					if not silent and type(props.toggled) == "function" then
						task.spawn(props.toggled, nextEnabled)
					end
				end

				function mod:Destroy()
					runCleanups()
					if card and card.Parent then card:Destroy() end
				end

				attachOptionBuilders(mod, drawer, slinky)

				slinky.modules[modName] = mod
				slinky.moduleCount += 1
				table.insert(slinky.moduleOrder, mod)
				catObj.modules[modName] = mod

				if mod.enabled and type(props.toggled) == "function" then
					task.defer(props.toggled, true)
				end
				return mod
			end)
		end

		slinky.categories[catName] = catObj
		return catObj
	end

	-- Create Tabs strictly in Order 1..8
	local homePage = createTabPage("Home", "Home", 1)
	createTabPage("Combat", "Combat", 2)
	createTabPage("Move", "Move", 3)
	createTabPage("Visuals", "Visuals", 4)
	createTabPage("World", "World", 5)
	createTabPage("Utility", "Utility", 6)
	createTabPage("Kits", "Kits", 7)
	local settingsPage = createTabPage("Settings", "Settings", 8)

	for _, catName in ipairs({ "Combat", "Blatant", "Render", "World", "Inventory", "Utility", "Minigames" }) do
		createCategory(catName)
	end

	-- Home Overview Card
	local homeSummary = Instance.new("Frame")
	homeSummary.Size = UDim2.new(1, 0, 0, 96)
	homeSummary.BackgroundColor3 = THEME.card
	homeSummary.BorderSizePixel = 0
	homeSummary.Parent = homePage
	corner(homeSummary, 9)
	stroke(homeSummary, THEME.stroke, 0.2, 1)
	padBox(homeSummary, 14, 14, 12, 12)

	local homeText = Instance.new("TextLabel")
	homeText.Size = UDim2.fromScale(1, 1)
	homeText.BackgroundTransparency = 1
	applyFont(homeText, "Medium")
	homeText.TextSize = 12
	homeText.TextWrapped = true
	homeText.TextXAlignment = Enum.TextXAlignment.Left
	homeText.TextYAlignment = Enum.TextYAlignment.Top
	homeText.TextColor3 = THEME.text
	homeText.Text = "SarHub Clean · BedWars Standalone\nLoading modules..."
	homeText.Parent = homeSummary
	slinky.homeSummaryLabel = homeText

	-- Settings Runtime Log Panel
	local logCard = Instance.new("Frame")
	logCard.Size = UDim2.new(1, 0, 0, 260)
	logCard.BackgroundColor3 = THEME.card
	logCard.BorderSizePixel = 0
	logCard.ClipsDescendants = true
	logCard.Parent = settingsPage
	corner(logCard, 9)
	stroke(logCard, THEME.stroke, 0.2, 1)
	padBox(logCard, 10, 10, 10, 10)

	local logBox = Instance.new("TextBox")
	logBox.Size = UDim2.fromScale(1, 1)
	logBox.BackgroundTransparency = 1
	logBox.ClearTextOnFocus = false
	logBox.TextEditable = false
	logBox.MultiLine = true
	logBox.TextWrapped = true
	applyFont(logBox, "Medium", true)
	logBox.TextSize = 10.5
	logBox.TextXAlignment = Enum.TextXAlignment.Left
	logBox.TextYAlignment = Enum.TextYAlignment.Top
	logBox.TextColor3 = THEME.muted
	logBox.Text = "[SarHub] Ready."
	logBox.Parent = logCard

	function slinky:appendLog(line)
		table.insert(self.logs, line)
		pcall(withElevated, function()
			local startIdx = math.max(1, #self.logs - 45)
			logBox.Text = table.concat(self.logs, "\n", startIdx, #self.logs)
		end)
	end

	function slinky:updateOverlay()
		-- No-op hook for modules (e.g. Killaura) that request an overlay refresh
	end

	-- Live FPS & Ping Telemetry Updater
	local fpsEma = 60
	local lastTelemetry = 0
	table.insert(slinky.cleanups, RunService.RenderStepped:Connect(function(dt)
		if dt > 0 then
			fpsEma = fpsEma + ((1 / dt) - fpsEma) * 0.1
		end
		local now = os.clock()
		if (now - lastTelemetry) >= 0.5 then
			lastTelemetry = now
			local fpsVal = math.round(fpsEma)
			local pingMs = 0
			pcall(function()
				local item = Stats.Network.ServerStatsItem["Data Ping"]
				if item then pingMs = math.round(item:GetValue()) end
			end)
			if pingMs == 0 and LocalPlayer then
				pcall(function() pingMs = math.round(LocalPlayer:GetNetworkPing() * 1000) end)
			end
			fpsPill.Text = string.format("%d FPS", fpsVal)
			fpsPill.TextColor3 = fpsVal >= 45 and THEME.ok or (fpsVal >= 25 and THEME.warn or THEME.danger)
			pingPill.Text = string.format("%d ms", pingMs)
			pingPill.TextColor3 = pingMs <= 90 and THEME.accentSoft or (pingMs <= 160 and THEME.warn or THEME.danger)
		end
	end))

	-- Animated Show / Hide / Minimize
	local function setMenuVisible(show)
		slinky.menuOpen = show
		if show then
			windowScale.Scale = 0.94
			mainFrame.BackgroundTransparency = 0.35
			mainFrame.Visible = true
			tween(windowScale, TWEEN_POP, { Scale = 1 })
			tween(mainFrame, TWEEN_FAST, { BackgroundTransparency = 0 })
			tween(mainStroke, TWEEN_FAST, { Transparency = 0.15 })
		else
			tween(windowScale, TWEEN_FAST, { Scale = 0.94 })
			tween(mainFrame, TWEEN_FAST, { BackgroundTransparency = 0.35 })
			tween(mainStroke, TWEEN_FAST, { Transparency = 0.65 })
			task.delay(0.15, function()
				if not slinky.menuOpen and mainFrame.Parent then
					mainFrame.Visible = false
				end
			end)
		end
	end

	local minimized = false
	minBtn.MouseButton1Click:Connect(function()
		minimized = not minimized
		body.Visible = not minimized
		tween(mainFrame, TWEEN_MED, {
			Size = minimized and UDim2.fromOffset(WINDOW_W, TOPBAR_H) or UDim2.fromOffset(WINDOW_W, WINDOW_H),
		})
	end)
	closeBtn.MouseButton1Click:Connect(function()
		setMenuVisible(false)
	end)
	table.insert(slinky.cleanups, UserInputService.InputBegan:Connect(function(input, gp)
		if gp then return end
		if input.KeyCode == slinky.menuKey then
			setMenuVisible(not slinky.menuOpen)
		end
	end))

	function slinky:uninject()
		self.loaded = nil
		for _, mod in ipairs(self.moduleOrder) do
			if mod.enabled then
				pcall(mod.flip, mod, false, true)
			end
		end
		withElevated(function()
			for _, item in ipairs(self.cleanups) do
				if type(item) == "function" then
					pcall(item)
				elseif typeof(item) == "RBXScriptConnection" then
					pcall(function() item:Disconnect() end)
				elseif typeof(item) == "Instance" then
					pcall(function() item:Destroy() end)
				elseif type(item) == "table" and type(item.Disconnect) == "function" then
					pcall(item.Disconnect, item)
				end
			end
			table.clear(self.cleanups)
			if screenGui and screenGui.Parent then
				pcall(function() screenGui:Destroy() end)
			end
		end)
	end

	slinky:selectTab("Home")
	return slinky
end


return {
	Build = buildSarHubUI,
	THEME = THEME,
}
end
