-- 1:1 từ dump_14 [10244]: Bộ lọc & tối ưu FPS (ánh sáng, vụ nổ, hiệu ứng, decal/texture & block màu phẳng).

local FLAT_BLOCK_COLORS = {
	grass = Color3.fromRGB(88, 152, 60),
	spirit_grass = Color3.fromRGB(104, 148, 168),
	void_grass = Color3.fromRGB(96, 72, 128),
	moss_block = Color3.fromRGB(76, 124, 60),
	dirt = Color3.fromRGB(122, 88, 60),
	void_dirt = Color3.fromRGB(72, 56, 88),
	void_growth = Color3.fromRGB(88, 64, 112),
	sand = Color3.fromRGB(219, 205, 155),
	red_sand = Color3.fromRGB(184, 108, 68),
	snow = Color3.fromRGB(238, 244, 248),
	ice = Color3.fromRGB(172, 208, 232),
	clay = Color3.fromRGB(160, 160, 172),
	stone = Color3.fromRGB(126, 126, 126),
	cobblestone = Color3.fromRGB(112, 112, 112),
	stone_brick = Color3.fromRGB(122, 122, 122),
	stone_brick_builder = Color3.fromRGB(122, 122, 122),
	stone_pillar = Color3.fromRGB(130, 130, 130),
	stone_slab = Color3.fromRGB(130, 130, 130),
	stone_tiles = Color3.fromRGB(118, 118, 118),
	slate_brick = Color3.fromRGB(84, 88, 96),
	slate_tiles = Color3.fromRGB(78, 82, 90),
	andesite = Color3.fromRGB(136, 136, 136),
	andesite_polished = Color3.fromRGB(148, 148, 148),
	diorite = Color3.fromRGB(206, 206, 206),
	diorite_polished = Color3.fromRGB(216, 216, 216),
	granite = Color3.fromRGB(154, 106, 88),
	granite_polished = Color3.fromRGB(166, 116, 96),
	marble = Color3.fromRGB(226, 226, 222),
	marble_pillar = Color3.fromRGB(232, 232, 228),
	obsidian = Color3.fromRGB(38, 32, 52),
	volatile_stone = Color3.fromRGB(96, 88, 96),
	void_block = Color3.fromRGB(48, 36, 68),
	sandstone = Color3.fromRGB(216, 202, 152),
	sandstone_polished = Color3.fromRGB(222, 210, 162),
	sandstone_smooth = Color3.fromRGB(226, 214, 168),
	red_sandstone = Color3.fromRGB(178, 104, 62),
	red_sandstone_polished = Color3.fromRGB(184, 112, 70),
	red_sandstone_smooth = Color3.fromRGB(188, 118, 76),
	oak_log = Color3.fromRGB(106, 82, 50),
	birch_log = Color3.fromRGB(198, 188, 158),
	spruce_log = Color3.fromRGB(78, 58, 34),
	maple_log = Color3.fromRGB(120, 76, 48),
	hickory_log = Color3.fromRGB(112, 88, 56),
	wood_plank_oak = Color3.fromRGB(162, 130, 78),
	wood_plank_oak_builder = Color3.fromRGB(162, 130, 78),
	wood_plank_birch = Color3.fromRGB(214, 200, 160),
	wood_plank_spruce = Color3.fromRGB(104, 78, 48),
	wood_plank_maple = Color3.fromRGB(150, 96, 62),
	wood_plank_hickory = Color3.fromRGB(140, 112, 74),
	bookshelf = Color3.fromRGB(152, 122, 74),
	cherry_foliage = Color3.fromRGB(226, 154, 190),
	spirit_foliage = Color3.fromRGB(120, 168, 176),
	brick = Color3.fromRGB(150, 96, 80),
	galactite_brick = Color3.fromRGB(96, 108, 156),
	galactite = Color3.fromRGB(88, 100, 148),
	ceramic = Color3.fromRGB(196, 176, 152),
	iron_block = Color3.fromRGB(206, 206, 206),
	iron_ore_mesh_block = Color3.fromRGB(178, 168, 158),
	steel_block = Color3.fromRGB(160, 166, 172),
	guilded_iron = Color3.fromRGB(202, 178, 118),
	gold_block = Color3.fromRGB(238, 202, 82),
	copper_block = Color3.fromRGB(190, 114, 76),
	diamond_block = Color3.fromRGB(108, 216, 214),
	emerald_block = Color3.fromRGB(74, 190, 108),
	clay_white = Color3.fromRGB(226, 222, 214),
	clay_black = Color3.fromRGB(48, 44, 44),
	clay_gray = Color3.fromRGB(126, 122, 118),
	clay_red = Color3.fromRGB(166, 74, 62),
	clay_orange = Color3.fromRGB(198, 122, 58),
	clay_yellow = Color3.fromRGB(214, 184, 76),
	clay_green = Color3.fromRGB(108, 158, 72),
	clay_dark_green = Color3.fromRGB(76, 112, 56),
	clay_light_green = Color3.fromRGB(140, 190, 100),
	clay_blue = Color3.fromRGB(88, 118, 178),
	clay_purple = Color3.fromRGB(126, 88, 158),
	clay_pink = Color3.fromRGB(212, 142, 168),
	clay_tan = Color3.fromRGB(196, 166, 126),
	clay_light_brown = Color3.fromRGB(164, 128, 90),
	clay_dark_brown = Color3.fromRGB(110, 82, 58),
	glass = Color3.fromRGB(196, 220, 232),
	magic_glass = Color3.fromRGB(178, 200, 232),
	concrete_green = Color3.fromRGB(84, 140, 72),
	slime_block = Color3.fromRGB(126, 194, 104),
	melon = Color3.fromRGB(112, 158, 62),
	wool_builder = Color3.fromRGB(228, 228, 228),
}

local function ProcessVisualInstance10244(inst, ctx)
	local kind = ctx.classify(inst)
	if not kind then return end
	if not ctx.isAllowedKind(kind) then return end
	if not ctx.masterToggle.enabled and ctx.isIgnoredByDefault(inst) then
		return
	end

	if kind == "effect" then
		if inst:IsA("Highlight") and inst:GetAttribute("PistonwareSelf") then
			return
		end
		local shouldHide = ctx.hideEffectsToggle.enabled
		if inst:IsA("Light") then
			shouldHide = ctx.hideLightsToggle.enabled
		elseif inst:IsA("Explosion") then
			shouldHide = ctx.hideExplosionsToggle.enabled
		end
		shouldHide = shouldHide or (ctx.hideCustomPartToggle.enabled and ctx.isCustomPart(inst))
		if shouldHide then
			if inst:IsA("Explosion") then
				ctx.setProp(inst, "Visible", false)
			else
				ctx.setProp(inst, "Enabled", false)
			end
		end
		return
	end

	local stripTextures = ctx.stripTexturesToggle.enabled and (ctx.stripAllToggle.enabled or not ctx.isProtectedTexture(inst))
	if kind == "image" then
		if stripTextures then
			ctx.setProp(inst, "ImageTransparency", 1)
		end
		return
	end

	if stripTextures then
		if kind == "face" then
			local parent = inst.Parent
			if not parent or not parent:GetAttribute("BlockCamera") then
				ctx.setProp(inst, "Transparency", 1)
			end
		elseif inst:IsA("MeshPart") then
			ctx.setProp(inst, "TextureID", "")
		end
	end

	local white = Color3.fromRGB(255, 255, 255)
	if ctx.simplifyMapToggle.enabled and ctx.mapContainer then
		local mapRoot = ctx.mapContainer
		if inst:IsA("BasePart") and inst:IsDescendantOf(mapRoot) then
			ctx.setProp(inst, "Reflectance", 0)
			ctx.setProp(inst, "CastShadow", false)
			if ctx.potatoModeToggle.enabled and inst:IsA("MeshPart") then
				ctx.setProp(inst, "RenderFidelity", Enum.RenderFidelity.Performance)
			end
			local targetColor = ctx.potatoModeToggle.enabled and white or FLAT_BLOCK_COLORS[inst.Name]
			if targetColor then
				ctx.setProp(inst, "MaterialVariant", "")
				ctx.setProp(inst, "Material", Enum.Material.SmoothPlastic)
				ctx.setProp(inst, "Color", targetColor)
				if inst:GetAttribute("BlockCamera") then
					ctx.setProp(inst, "Transparency", 0)
				end
			end
		end
		if (inst:IsA("Texture") or inst:IsA("Decal")) and inst.Parent then
			if (ctx.potatoModeToggle.enabled or FLAT_BLOCK_COLORS[inst.Parent.Name] ~= nil) and inst.Parent:IsDescendantOf(mapRoot) then
				ctx.setProp(inst, "Transparency", 1)
			end
		end
	end

	if kind == "part" then
		if ctx.hideCustomPartToggle.enabled and ctx.isCustomPart(inst) then
			ctx.setProp(inst, "LocalTransparencyModifier", 1)
			ctx.setProp(inst, "CastShadow", false)
		end
		if ctx.hideAccessoryToggle.enabled and inst:FindFirstAncestorWhichIsA("Accessory") then
			ctx.setProp(inst, "LocalTransparencyModifier", 1)
			ctx.setProp(inst, "CastShadow", false)
		end
		if ctx.clearReflectanceToggle.enabled and inst.Reflectance > 0 then
			ctx.setProp(inst, "Reflectance", 0)
		end
	end
end

return {
	FLAT_BLOCK_COLORS = FLAT_BLOCK_COLORS,
	ProcessVisualInstance = ProcessVisualInstance10244,
}
