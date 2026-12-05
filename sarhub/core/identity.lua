-- Thread identity preservation for Velocity / executor require() calls.
local identity = {}

function identity.restoreIdentity(targetId)
	if type(setthreadidentity) == "function" then
		pcall(setthreadidentity, targetId or 8)
	end
end

function identity.safeRequire(mod)
	if typeof(mod) ~= "Instance" or type(require) ~= "function" then
		return nil
	end
	local prevId = 8
	if type(getthreadidentity) == "function" then
		local okId, cur = pcall(getthreadidentity)
		if okId and type(cur) == "number" and cur >= 6 then
			prevId = cur
		end
	end
	local ok, res = pcall(require, mod)
	identity.restoreIdentity(prevId)
	return ok and res or nil
end

return identity
