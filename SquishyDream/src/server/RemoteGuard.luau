--!strict
--[[
	RemoteGuard
	Wraps RemoteFunction handlers with:
	  * per-player, per-remote rate limiting (token bucket)
	  * a per-player busy lock so a spammed remote can't run twice in parallel
	  * pcall so a handler error returns a friendly result instead of hanging
	    the client
]]

local RemoteGuard = {}

type Bucket = { tokens: number, last: number }

local buckets: { [Player]: { [string]: Bucket } } = {}
local busy: { [Player]: { [string]: boolean } } = {}

local RATE = 6 -- tokens per second
local BURST = 10

local function take(player: Player, name: string): boolean
	local per = buckets[player]
	if not per then
		per = {}
		buckets[player] = per
	end
	local b = per[name]
	local now = os.clock()
	if not b then
		b = { tokens = BURST, last = now }
		per[name] = b
	end
	b.tokens = math.min(BURST, b.tokens + (now - b.last) * RATE)
	b.last = now
	if b.tokens < 1 then
		return false
	end
	b.tokens -= 1
	return true
end

function RemoteGuard.bind(rf: RemoteFunction, handler: (Player, ...any) -> { [string]: any })
	local name = rf.Name
	rf.OnServerInvoke = function(player: Player, ...)
		if not take(player, name) then
			return { ok = false, err = "Slow down a little ♡" }
		end
		local perBusy = busy[player]
		if not perBusy then
			perBusy = {}
			busy[player] = perBusy
		end
		if perBusy[name] then
			return { ok = false, err = "Still working on that…" }
		end
		perBusy[name] = true
		local ok, result = pcall(handler, player, ...)
		perBusy[name] = nil
		if not ok then
			warn("[RemoteGuard]", name, "error:", result)
			return { ok = false, err = "Something went wrong – please try again." }
		end
		return result
	end
end

function RemoteGuard.clear(player: Player)
	buckets[player] = nil
	busy[player] = nil
end

return RemoteGuard
