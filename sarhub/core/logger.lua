-- Non-throwing auto file error logger (pistonware_clean_logs/sarhub_*.log) + clipboard copy.
local logger = {}

local LOG_DIR = "pistonware_clean_logs"

function logger.new(slinkyGetter)
	local state = {
		path = nil,
		lines = {},
		errCount = 0,
		seenLoopErrAt = {},
	}

	local function withTrace(err)
		local msg = tostring(err)
		if debug and type(debug.traceback) == "function" then
			return debug.traceback(msg, 2)
		end
		return msg
	end

	local function initLogFile()
		if type(writefile) ~= "function" then return nil end
		if type(isfolder) == "function" and type(makefolder) == "function" then
			pcall(function()
				if not isfolder(LOG_DIR) then makefolder(LOG_DIR) end
			end)
		end
		local path = string.format("%s/sarhub_%s.log", LOG_DIR, os.date("%Y%m%d_%H%M%S"))
		local header = string.format("=== SarHub Clean Log (%s | PlaceId=%s) ===\n", os.date("%Y-%m-%d %H:%M:%S"), tostring(game.PlaceId))
		local ok = pcall(writefile, path, header)
		if not ok then
			path = "sarhub_latest.log"
			ok = pcall(writefile, path, header)
		end
		return ok and path or nil
	end

	local function logMsg(level, tag, text)
		local line = string.format("[%s][%s][%s] %s", os.date("%H:%M:%S"), level, tag, tostring(text))
		table.insert(state.lines, line)
		if level == "ERR" then
			state.errCount += 1
		end
		if state.path then
			if type(appendfile) == "function" then
				local ok = pcall(appendfile, state.path, line .. "\n")
				if not ok and type(writefile) == "function" then
					pcall(writefile, state.path, table.concat(state.lines, "\n") .. "\n")
				end
			elseif type(writefile) == "function" then
				pcall(writefile, state.path, table.concat(state.lines, "\n") .. "\n")
			end
		end
		local slinky = type(slinkyGetter) == "function" and slinkyGetter() or nil
		if slinky and type(slinky.appendLog) == "function" then
			pcall(slinky.appendLog, slinky, line)
		end
		if level == "ERR" then
			warn("[SarHub] " .. line)
		end
	end

	local function copyToClipboard()
		local clipFn = setclipboard or toclipboard
		if type(clipFn) == "function" then
			clipFn(table.concat(state.lines, "\n"))
			return true, "Copied logs to clipboard."
		end
		return false, "Log saved at: " .. tostring(state.path or "memory")
	end

	state.path = initLogFile()

	return {
		state = state,
		withTrace = withTrace,
		logMsg = logMsg,
		copyToClipboard = copyToClipboard,
	}
end

return logger
