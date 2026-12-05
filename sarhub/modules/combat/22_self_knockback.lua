-- 1:1 từ dump_14 [8191]: Xử lý sự kiện tự ném Fireball/TNT nhận knockback & tính xung đẩy (2.5s window).

local function OnSelfExplosionKnockback8191(dmgEvent, ctx)
	if dmgEvent.entityInstance ~= ctx.localPlayer.Character or dmgEvent.fromEntity ~= ctx.localPlayer.Character then
		return
	end
	local kbMult = dmgEvent.knockbackMultiplier
	local enabled = kbMult and (not kbMult.disabled) or (not kbMult)
	if not enabled then return end

	local mode = ctx.modeSetting.value
	if mode ~= "fireball" and mode ~= "tnt" then
		mode = ((kbMult and kbMult.horizontal or 1) >= 2) and "tnt" or "fireball"
	end
	if not ctx.hasItem(mode) then return end

	local power = ctx.getPower(mode)
	if power >= ctx.bestPower.value then
		local srcPos = (dmgEvent.fromPosition and Vector3.new(dmgEvent.fromPosition.X, dmgEvent.fromPosition.Y, dmgEvent.fromPosition.Z))
			or (dmgEvent.fromEntity and dmgEvent.fromEntity.PrimaryPart and dmgEvent.fromEntity.PrimaryPart.Position)
		if not srcPos then return end
		local vec = ctx.entityLib.character.RootPart.Position - srcPos
		ctx.bestPower.value = power
		ctx.expireClock.value = os.clock() + 2.5
		ctx.impulseVec.value = ctx.computeImpulse(vec)
	end
end

return {
	OnSelfExplosionKnockback = OnSelfExplosionKnockback8191,
}
