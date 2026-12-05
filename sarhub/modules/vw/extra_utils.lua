-- Clean Voidware-inspired BedWars utility modules (no telemetry/Luarmor).
local extraUtils = {}

function extraUtils.Wire(ctx)
	local slinky = ctx and ctx.slinky
	if not slinky or not slinky.categories then return end
	local utilCat = slinky.categories.Utility or slinky.categories.World
	local moveCat = slinky.categories.Blatant or slinky.categories.Combat

	-- InfiniteJump: safe JumpRequest handler
	if moveCat then
		local infJumpConn
		moveCat:module("InfiniteJump", function(enabled)
			if infJumpConn then
				pcall(function() infJumpConn:Disconnect() end)
				infJumpConn = nil
			end
			if not enabled then return end
			infJumpConn = ctx.inputService.JumpRequest:Connect(function()
				local char = ctx.lplr and ctx.lplr.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 then
					hum:ChangeState(Enum.HumanoidStateType.Jumping)
				end
			end)
		end, { desc = "Jump mid-air (Voidware port)" })
	end

	-- LeaveParty: one-shot party leave remote
	if utilCat then
		utilCat:module("LeaveParty", function(enabled)
			if not enabled then return end
			local ok, err = pcall(function()
				local client = ctx.bedwars and ctx.bedwars.Client
				if client and type(client.Get) == "function" then
					client:Get("LeaveParty"):SendToServer()
				end
			end)
			if not ok then
				ctx.notif("LeaveParty", "Failed: " .. tostring(err), 3)
			else
				ctx.notif("LeaveParty", "Sent LeaveParty request.", 2)
			end
		end, { desc = "Leave current BedWars party" })
	end
end

return extraUtils
