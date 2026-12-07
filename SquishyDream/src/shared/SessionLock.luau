--!strict
--[[
	SessionLock
	Pure helpers for DataStore session ownership and save snapshots.
	Kept free of Roblox services so offline tests can cover the rules.
]]

local SessionLock = {}

export type Lock = {
	job: string,
	t: number,
}

-- True when another live session still holds the lease.
function SessionLock.isHeldByOther(lock: any, jobId: string, now: number, timeout: number): boolean
	return type(lock) == "table"
		and type(lock.job) == "string"
		and lock.job ~= jobId
		and type(lock.t) == "number"
		and (now - lock.t) < timeout
end

-- Load must never steal a fresh lock. Only claim when unlocked, ours, or stale.
function SessionLock.shouldAbortLoadClaim(lock: any, jobId: string, now: number, timeout: number): boolean
	return SessionLock.isHeldByOther(lock, jobId, now, timeout)
end

-- Save must refuse to write while another live session owns the key.
function SessionLock.shouldAbortSave(lock: any, jobId: string?, now: number, timeout: number): boolean
	if not jobId then
		return false
	end
	return SessionLock.isHeldByOther(lock, jobId, now, timeout)
end

-- Clear dirty only when this save actually wrote the generation that was dirty.
function SessionLock.shouldClearDirty(wrote: boolean, lockLost: boolean, savedGen: number, currentGen: number): boolean
	return wrote and not lockLost and savedGen == currentGen
end

local function deepClone(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in value do
		out[k] = deepClone(v)
	end
	return out
end

-- Snapshot player data for UpdateAsync without sharing nested table refs.
-- Strips any accidental __lock field from the live profile table.
function SessionLock.snapshotData(data: any): any
	local snap = deepClone(data)
	if type(snap) == "table" then
		snap.__lock = nil
	end
	return snap
end

function SessionLock.makeLock(jobId: string, now: number): Lock
	return { job = jobId, t = now }
end

return SessionLock
