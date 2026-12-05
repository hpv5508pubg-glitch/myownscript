-- sarhub/ui/fonts.lua
-- BuilderSans / RobotoMono font hierarchy with safe Gotham/Code fallbacks.

local FONT_CACHE = {}

local function resolveFontFace(weightName)
	if FONT_CACHE[weightName] ~= nil then
		return FONT_CACHE[weightName]
	end
	local face = nil
	if type(Font) == "table" and type(Font.new) == "function" and Enum.FontWeight then
		local w = Enum.FontWeight.Medium
		if weightName == "Bold" then
			w = Enum.FontWeight.Bold
		elseif weightName == "SemiBold" then
			w = Enum.FontWeight.SemiBold
		elseif weightName == "Regular" then
			w = Enum.FontWeight.Regular
		end
		local ok, f = pcall(Font.new, "rbxasset://fonts/families/BuilderSans.json", w, Enum.FontStyle.Normal)
		if ok and f then face = f end
	end
	FONT_CACHE[weightName] = face or false
	return face
end

local function applyFont(inst, weightName, mono)
	if not inst then return end
	if mono then
		if type(Font) == "table" and type(Font.new) == "function" and Enum.FontWeight then
			local ok, f = pcall(Font.new, "rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Medium, Enum.FontStyle.Normal)
			if ok and f then
				local okSet = pcall(function() inst.FontFace = f end)
				if okSet then return end
			end
		end
		pcall(function() inst.Font = Enum.Font.Code end)
		return
	end

	local face = resolveFontFace(weightName or "Medium")
	if face then
		local okSet = pcall(function() inst.FontFace = face end)
		if okSet then return end
	end
	pcall(function()
		if weightName == "Bold" then
			inst.Font = Enum.Font.GothamBold
		elseif weightName == "SemiBold" then
			inst.Font = Enum.Font.GothamSemibold
		else
			inst.Font = Enum.Font.GothamMedium
		end
	end)
end

return {
	resolveFontFace = resolveFontFace,
	applyFont = applyFont,
}
