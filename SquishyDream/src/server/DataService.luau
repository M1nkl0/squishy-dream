--!strict
--[[
	DataService
	Loads / saves player progress with DataStoreService.

	Safety rules:
	  * Retries with backoff on every DataStore call.
	  * A lightweight session lock (jobId + timestamp) stops two servers from
	    overwriting each other when a player hops servers quickly.
	  * Fresh locks are never stolen. After retries, load fails closed
	    (canSave = false) so another live session keeps ownership.
	  * If loading FAILS we never save for that player in this session
	    (canSave = false) so a temporary blank profile can't overwrite real
	    progress. The player is told their progress won't be saved this time.
	  * Saves snapshot data before UpdateAsync and only clear dirty when that
	    generation was the one written (mutations during a save stay dirty).
	  * Saves happen on an interval, on leave and on shutdown (BindToClose).
]]

local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Catalog = require(Shared.Catalog)
local Progress = require(Shared.Progress)
local SessionLock = require(Shared.SessionLock)

local DataService = {}

export type Data = {
	version: number,
	coins: number,
	owned: { [string]: boolean },
	level: number,
	stats: { orders: number, coinsEarned: number, perfect: number },
	settings: { music: number, sfx: number, ambience: number, graphics: number },
	lastDaily: number,
	tutorialDone: boolean,
	purchases: { string }, -- processed developer-product PurchaseIds (most recent 50)
	hearts: number,
	perfectStreak: number,
	shelfOwned: boolean,
	shelf: { any },
	carrying: any,
	collection: { [string]: boolean },
	storeName: string,
	donatedRobux: number,
	minigameChoice: boolean,
	obbyClaimed: boolean,
}

export type Profile = {
	player: Player,
	data: Data,
	canSave: boolean,
	dirty: boolean,
	dirtyGen: number,
	ready: boolean,
	saving: boolean,
	lockLost: boolean,
}

local LOCK_TIMEOUT = 150 -- seconds; locks older than this are considered stale
local LOAD_LOCK_ATTEMPTS = 4
local LOAD_LOCK_RETRY_WAIT = 5

local store: DataStore? = nil
local storeOk = pcall(function()
	store = DataStoreService:GetDataStore(Config.DATASTORE_NAME)
end)

local profiles: { [Player]: Profile } = {}
local changed = Instance.new("BindableEvent")
DataService.Changed = changed.Event -- (player)
local loadedEvent = Instance.new("BindableEvent")
DataService.Loaded = loadedEvent.Event -- (player, profile)

local function defaultData(): Data
	return {
		version = Config.DATA_VERSION,
		coins = Config.STARTING_COINS,
		owned = Catalog.starterUnlocks(),
		level = 1,
		stats = { orders = 0, coinsEarned = 0, perfect = 0 },
		settings = { music = 0.5, sfx = 0.8, ambience = 0.6, graphics = 0 },
		lastDaily = 0,
		tutorialDone = false,
		purchases = {},
		hearts = 0,
		perfectStreak = 0,
		shelfOwned = false,
		shelf = {},
		carrying = nil,
		collection = {},
		storeName = "",
		donatedRobux = 0,
		minigameChoice = false,
		obbyClaimed = false,
	}
end

-- Fill in anything missing from older saves and sanitise types.
local function reconcile(raw: any): Data
	local d = defaultData()
	if type(raw) ~= "table" then
		return d
	end
	if type(raw.coins) == "number" and raw.coins == raw.coins then
		d.coins = math.max(0, math.floor(raw.coins))
	end
	if type(raw.owned) == "table" then
		for k, v in raw.owned do
			if type(k) == "string" and v == true then
				d.owned[k] = true
			end
		end
	end
	if type(raw.level) == "number" then
		d.level = math.clamp(math.floor(raw.level), 1, #Catalog.Upgrades)
	end
	if type(raw.stats) == "table" then
		d.stats.orders = tonumber(raw.stats.orders) or 0
		d.stats.coinsEarned = tonumber(raw.stats.coinsEarned) or 0
		d.stats.perfect = tonumber(raw.stats.perfect) or 0
	end
	if type(raw.settings) == "table" then
		for _, key in { "music", "sfx", "ambience" } do
			local v = raw.settings[key]
			if type(v) == "number" and v == v then
				(d.settings :: any)[key] = math.clamp(v, 0, 1)
			end
		end
		local g = raw.settings.graphics
		if g == 0 or g == 1 or g == 2 then
			d.settings.graphics = g
		end
	end
	if type(raw.lastDaily) == "number" then
		d.lastDaily = raw.lastDaily
	end
	d.tutorialDone = raw.tutorialDone == true
	if type(raw.hearts) == "number" and raw.hearts == raw.hearts then
		d.hearts = math.max(0, math.floor(raw.hearts))
	end
	if type(raw.perfectStreak) == "number" and raw.perfectStreak == raw.perfectStreak then
		d.perfectStreak = math.max(0, math.floor(raw.perfectStreak))
	end
	d.shelfOwned = raw.shelfOwned == true
	d.minigameChoice = raw.minigameChoice == true
	d.obbyClaimed = raw.obbyClaimed == true
	if type(raw.donatedRobux) == "number" and raw.donatedRobux == raw.donatedRobux then
		d.donatedRobux = math.max(0, math.floor(raw.donatedRobux))
	end
	if type(raw.storeName) == "string" then
		d.storeName = string.sub(raw.storeName, 1, 24)
	end
	if type(raw.collection) == "table" then
		for k, v in raw.collection do
			if type(k) == "string" and v == true and Catalog.get("Molds", k) then
				d.collection[k] = true
			end
		end
	end
	if type(raw.shelf) == "table" then
		for _, entry in raw.shelf do
			local spec = Progress.sanitizeSpec(entry)
			if spec and #d.shelf < Config.SHELF_SLOTS then
				table.insert(d.shelf, spec)
			end
		end
	end
	local carried = Progress.sanitizeSpec(raw.carrying)
	if carried then
		if #d.shelf < Config.SHELF_SLOTS then
			table.insert(d.shelf, carried)
		end
		d.carrying = nil
	end
	if type(raw.purchases) == "table" then
		for _, id in raw.purchases do
			if type(id) == "string" then
				table.insert(d.purchases, id)
			end
		end
	end
	return d
end

local function retry<T>(attempts: number, fn: () -> T): (boolean, any)
	local lastErr: any = nil
	for i = 1, attempts do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		-- Studio without "Enable Studio Access to API Services": don't wait around.
		if string.find(tostring(result), "StudioAccessToApisNotAllowed", 1, true) or string.find(tostring(result), "403", 1, true) then
			break
		end
		if i < attempts then
			task.wait(math.min(1.5 * i, 6))
		end
	end
	return false, lastErr
end

local function keyFor(player: Player): string
	return "player_" .. player.UserId
end

local function notify(player: Player, text: string, kind: string?)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local ev = remotes and remotes:FindFirstChild("Notify")
	if ev and ev:IsA("RemoteEvent") and player.Parent then
		ev:FireClient(player, text, kind or "info")
	end
end

-- Studio JobId is empty; one stable id for this process so load and save agree.
local studioJobId = "studio-" .. tostring(os.clock()) .. "-" .. tostring(math.random(1, 1_000_000_000))

local function currentJobId(): string
	if game.JobId ~= "" then
		return game.JobId
	end
	return studioJobId
end

function DataService.load(player: Player): Profile
	local profile: Profile = {
		player = player,
		data = defaultData(),
		canSave = false,
		dirty = false,
		dirtyGen = 0,
		ready = false,
		saving = false,
		lockLost = false,
	}
	profiles[player] = profile

	if not storeOk or not store then
		warn("[DataService] DataStore unavailable – progress will not be saved this session.")
		profile.ready = true
		notify(player, "Saving is unavailable right now – your progress this visit won't be saved.", "warn")
		loadedEvent:Fire(player, profile)
		return profile
	end

	local jobId = currentJobId()
	local loadedData: any = nil
	local success = false
	local blockedByLock = false
	for _attempt = 1, LOAD_LOCK_ATTEMPTS do
		local heldByOther = false
		local ok, result = retry(3, function()
			return (store :: DataStore):UpdateAsync(keyFor(player), function(old: any)
				-- Callback may run more than once; reset the flag each time.
				heldByOther = false
				old = old or {}
				local lock = old.__lock
				if SessionLock.shouldAbortLoadClaim(lock, jobId, os.time(), LOCK_TIMEOUT) then
					heldByOther = true
					return nil -- abort write; another live session still owns this key
				end
				old.__lock = SessionLock.makeLock(jobId, os.time())
				return old
			end)
		end)
		if not ok then
			warn("[DataService] Load failed for", player.Name, result)
			break
		end
		if not heldByOther then
			loadedData = result
			success = true
			break
		end
		blockedByLock = true
		task.wait(LOAD_LOCK_RETRY_WAIT) -- previous server is probably still saving
		if not player.Parent then
			break
		end
	end

	if not player.Parent then
		profiles[player] = nil
		return profile
	end

	if success then
		profile.data = reconcile(loadedData)
		profile.canSave = true
	else
		local msg = if blockedByLock
			then "Your progress is still open in another server. You can play, but this visit won't be saved."
			else "Couldn't load your saved progress. You can still play, but this visit won't be saved."
		notify(player, msg, "warn")
	end
	profile.ready = true
	loadedEvent:Fire(player, profile)
	return profile
end

function DataService.get(player: Player): Profile?
	local p = profiles[player]
	if p and p.ready then
		return p
	end
	return nil
end

function DataService.markDirty(player: Player)
	local p = profiles[player]
	if p then
		p.dirty = true
		p.dirtyGen += 1
		changed:Fire(player)
	end
end

-- Save; `release` drops the session lock (on leave / shutdown).
function DataService.save(player: Player, release: boolean?): boolean
	local p = profiles[player]
	if not p or not p.canSave or not store or p.lockLost then
		return false
	end
	while p.saving do
		task.wait(0.1)
	end
	p.saving = true
	local jobId = currentJobId()
	local savedGen = p.dirtyGen
	local snapshot = SessionLock.snapshotData(p.data)
	local wrote = false
	local ok, err = retry(3, function()
		return (store :: DataStore):UpdateAsync(keyFor(player), function(old: any)
			-- Callback may run more than once; only the final accepted return counts.
			wrote = false
			old = old or {}
			local lock = old.__lock
			if SessionLock.shouldAbortSave(lock, jobId, os.time(), LOCK_TIMEOUT) then
				p.lockLost = true
				return nil -- another server owns this profile now; don't clobber it
			end
			local out = snapshot
			out.__lock = if release then nil else SessionLock.makeLock(jobId, os.time())
			wrote = true
			return out
		end)
	end)
	p.saving = false
	if ok and SessionLock.shouldClearDirty(wrote, p.lockLost, savedGen, p.dirtyGen) then
		p.dirty = false
	elseif not ok then
		warn("[DataService] Save failed for", player.Name, err)
	end
	return ok and wrote and not p.lockLost
end

function DataService.release(player: Player)
	if profiles[player] then
		DataService.save(player, true)
		profiles[player] = nil
	end
end

function DataService.isSaving(player: Player): boolean
	local p = profiles[player]
	return p ~= nil and p.canSave
end

function DataService.start()
	task.spawn(function()
		while true do
			task.wait(Config.AUTOSAVE_INTERVAL)
			for player, p in profiles do
				if p.dirty and p.ready then
					task.spawn(DataService.save, player, false)
				end
			end
		end
	end)

	game:BindToClose(function()
		if RunService:IsStudio() and not store then
			return
		end
		local pending = 0
		for player in profiles do
			pending += 1
			task.spawn(function()
				DataService.save(player, true)
				pending -= 1
			end)
		end
		local t0 = os.clock()
		while pending > 0 and os.clock() - t0 < 25 do
			task.wait(0.2)
		end
	end)
end

return DataService
