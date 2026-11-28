--!strict
--[[
	OrderService
	Authoritative order + crafting state machine.

	offers   : orders waiting on the PC (listed payment fixed at generation)
	session  : the one order a player is crafting right now
	           stage ∈ Base → Mix → Mold → Trim → Coat → Decorate → Finished

	Players choose freely; wishes (★) are only compared at shipping time and
	the payout follows OrderRules.payout (always shown before shipping).

	New unlocks: OrderService.featureNew() immediately swaps one waiting offer
	for a new order that wishes for the newly unlocked item, so it shows up in
	the very next order.

	Exactly-once payout: ShipOrder checks stage == Finished, clears the session
	and adds coins in the same non-yielding block, so repeated / parallel
	requests can never pay twice. Cancel or death returns the order to the
	PC list without penalty.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Catalog = require(Shared.Catalog)
local OrderRules = require(Shared.OrderRules)
local Progress = require(Shared.Progress)
local DataService = require(script.Parent.DataService)
local MonetizationService = require(script.Parent.MonetizationService)
local PlotService = require(script.Parent.PlotService)
local ShelfService = require(script.Parent.ShelfService)
local NpcService = require(script.Parent.NpcService)

local OrderService = {}

type Session = {
	order: any,
	stage: string,
	stageStarted: number,
	choices: { [string]: any },
}

type State = {
	offers: { any },
	session: Session?,
	serial: number,
	rng: Random,
	featured: { { cat: string, id: string } },
}

local states: { [Player]: State } = {}
local syncCallback: ((Player) -> ())? = nil

function OrderService.setSyncCallback(cb: (Player) -> ())
	syncCallback = cb
end

local function sync(player: Player)
	if syncCallback then
		syncCallback(player)
	end
end

local function rootOf(player: Player): BasePart?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function humanoidOf(player: Player): Humanoid?
	local char = player.Character
	return char and char:FindFirstChildOfClass("Humanoid") or nil
end

local function maxOffers(player: Player): number
	local profile = DataService.get(player)
	local level = profile and profile.data.level or 1
	return Catalog.getUpgrade(level).offers
end

local function newOrder(player: Player, st: State, featured: { cat: string, id: string }?): any
	local profile = DataService.get(player)
	local level = profile and profile.data.level or 1
	st.serial += 1
	local tutorialFirst = (profile and profile.data.stats.orders or 0) == 0 and st.serial == 1 and featured == nil
	return OrderRules.generate(st.rng, MonetizationService.ownedSet(player), level, st.serial, featured, tutorialFirst)
end

local function fillOffers(player: Player)
	local st = states[player]
	local profile = DataService.get(player)
	if not st or not profile then
		return
	end
	local reserved = st.session and 1 or 0
	while #st.offers + reserved < maxOffers(player) do
		local featured = table.remove(st.featured, 1)
		table.insert(st.offers, newOrder(player, st, featured))
	end
end
OrderService.fillOffers = fillOffers

-- A new item was unlocked: make sure it appears in the next order right away.
function OrderService.featureNew(player: Player, category: string, id: string)
	local st = states[player]
	if not st or not Catalog.wishFieldFor(category) or id == "none" then
		return
	end
	local featured = { cat = category, id = id }
	-- replace the last waiting offer (never the one being crafted)
	if #st.offers > 0 then
		table.remove(st.offers, #st.offers)
		table.insert(st.offers, 1, newOrder(player, st, featured))
	else
		table.insert(st.featured, featured)
		fillOffers(player)
	end
	sync(player)
end

-- Lock / unlock the character at the workbench.
local function freeze(player: Player, frozen: boolean)
	local hum = humanoidOf(player)
	if not hum then
		return
	end
	if frozen then
		if hum:GetAttribute("SD_WalkSpeed") == nil then
			hum:SetAttribute("SD_WalkSpeed", hum.WalkSpeed)
			hum:SetAttribute("SD_JumpPower", hum.JumpPower)
			hum:SetAttribute("SD_JumpHeight", hum.JumpHeight)
		end
		hum.WalkSpeed = 0
		hum.JumpPower = 0
		hum.JumpHeight = 0
	else
		local ws = hum:GetAttribute("SD_WalkSpeed")
		if ws ~= nil then
			hum.WalkSpeed = ws :: number
			hum.JumpPower = (hum:GetAttribute("SD_JumpPower") :: number?) or 50
			hum.JumpHeight = (hum:GetAttribute("SD_JumpHeight") :: number?) or 7.2
			hum:SetAttribute("SD_WalkSpeed", nil)
			hum:SetAttribute("SD_JumpPower", nil)
			hum:SetAttribute("SD_JumpHeight", nil)
		end
	end
end

function OrderService.publicState(player: Player): { [string]: any }
	local st = states[player]
	if not st then
		return { offers = {}, session = nil }
	end
	local session = nil
	if st.session then
		session = {
			order = st.session.order,
			stage = st.session.stage,
			choices = st.session.choices,
		}
	end
	return { offers = st.offers, session = session }
end

function OrderService.playerReady(player: Player)
	states[player] = {
		offers = {},
		session = nil,
		serial = 0,
		rng = Random.new(),
		featured = {},
	}
	fillOffers(player)
end

local function endSession(player: Player, returnOrder: boolean)
	local st = states[player]
	if not st or not st.session then
		return
	end
	local order = st.session.order
	st.session = nil
	if returnOrder then
		table.insert(st.offers, 1, order)
	end
	local plot = PlotService.plotFor(player)
	if plot then
		NpcService.clearCustomer(plot)
	end
	freeze(player, false)
	fillOffers(player)
end

function OrderService.playerRemoving(player: Player)
	states[player] = nil
end

function OrderService.characterReset(player: Player)
	local st = states[player]
	if st and st.session then
		endSession(player, true)
		sync(player)
	end
end

function OrderService.isCrafting(player: Player): boolean
	local st = states[player]
	return st ~= nil and st.session ~= nil
end

-- Remote handlers --------------------------------------------------------------

function OrderService.accept(player: Player, orderId: any): { [string]: any }
	local st = states[player]
	if not st or not DataService.get(player) then
		return { ok = false, err = "Still loading your shop…" }
	end
	if not PlotService.plotFor(player) then
		return { ok = false, err = "Every shop in this server is taken." }
	end
	if st.session then
		return { ok = false, err = "Finish your current order first." }
	end
	if type(orderId) ~= "string" then
		return { ok = false, err = "Unknown order." }
	end
	local index: number? = nil
	for i, o in st.offers do
		if o.id == orderId then
			index = i
		end
	end
	if not index then
		return { ok = false, err = "That order is no longer available." }
	end
	local root = rootOf(player)
	local pc = PlotService.part(player, "PCDesk", "InteractPoint")
	if not root or not pc or (root.Position - pc.Position).Magnitude > Config.PC_INTERACT_DISTANCE then
		return { ok = false, err = "Walk up to the PC desk to accept orders." }
	end
	local order = table.remove(st.offers, index)
	st.session = {
		order = order,
		stage = "Base",
		stageStarted = os.clock(),
		choices = {},
	}
	-- move to the workbench and hold still while crafting
	local stand = PlotService.part(player, "Workbench", "StandPoint")
	local char = player.Character
	if stand and char then
		char:PivotTo(stand.CFrame + Vector3.new(0, 3, 0))
	end
	local plot = PlotService.plotFor(player)
	if plot then
		NpcService.spawnCustomer(plot, order.npc, order.message)
	end
	freeze(player, true)
	sync(player)
	return { ok = true, session = OrderService.publicState(player).session }
end

function OrderService.completeStage(player: Player, stage: any, payload: any): { [string]: any }
	local st = states[player]
	local session = st and st.session
	if not st or not session then
		return { ok = false, err = "No active order." }
	end
	if type(stage) ~= "string" or stage ~= session.stage then
		-- duplicate/out-of-order request: tell the client where we really are
		return { ok = false, err = "Out of step.", stage = session.stage }
	end
	local minTime = Config.MIN_STAGE_SECONDS[stage] or 0
	if os.clock() - session.stageStarted < minTime then
		return { ok = false, err = "Take your time ♡", stage = session.stage }
	end
	local owned = MonetizationService.ownedSet(player)
	local ok, err, clean = OrderRules.validateStage(stage, payload, owned, session.choices)
	if not ok then
		return { ok = false, err = err, stage = session.stage }
	end
	for k, v in clean :: any do
		session.choices[k] = v
	end
	session.stage = OrderRules.nextStage(stage)
	session.stageStarted = os.clock()
	return { ok = true, stage = session.stage, choices = session.choices }
end

function OrderService.cancel(player: Player): { [string]: any }
	local st = states[player]
	if not st or not st.session then
		freeze(player, false)
		return { ok = true }
	end
	endSession(player, true)
	sync(player)
	return { ok = true }
end

-- Exact payout preview for given packing choices (shown on the Ship button).
function OrderService.quote(player: Player, packing: any): { [string]: any }
	local st = states[player]
	local session = st and st.session
	if not session then
		return { ok = false, err = "No active order." }
	end
	local choices = table.clone(session.choices)
	if type(packing) == "table" and type(packing.wrap) == "string" then
		choices.wrap = packing.wrap
	end
	local matched, total, missed = OrderRules.matchWishes(session.order, choices)
	return { ok = true, matched = matched, total = total, missed = missed, paid = OrderRules.payout(session.order.payment, #missed) }
end

function OrderService.ship(player: Player, packing: any): { [string]: any }
	local st = states[player]
	local profile = DataService.get(player)
	local session = st and st.session
	if not st or not profile or not session then
		return { ok = false, err = "Nothing to ship." }
	end
	if session.stage ~= OrderRules.FINISHED then
		return { ok = false, err = "This squishy isn't finished yet.", stage = session.stage }
	end
	local okPack, packErr, pack = OrderRules.validatePacking(packing, MonetizationService.ownedSet(player))
	if not okPack or not pack then
		return { ok = false, err = packErr or "Pick a wrapping.", stage = session.stage }
	end
	-- === atomic block (no yields) ===
	local choices = table.clone(session.choices)
	choices.wrap = pack.wrap
	local _, _, missed = OrderRules.matchWishes(session.order, choices)
	local payment = OrderRules.payout(session.order.payment, #missed)
	st.session = nil
	local perfect = #missed == 0
	profile.data.coins += payment
	profile.data.stats.orders += 1
	profile.data.stats.coinsEarned += payment
	if perfect then
		profile.data.stats.perfect = (profile.data.stats.perfect or 0) + 1
	end
	local streak, heartsGained = Progress.applyStreak(profile.data.perfectStreak, perfect)
	profile.data.perfectStreak = streak
	profile.data.hearts += heartsGained
	local collectionCoins = 0
	local moldId = choices.mold
	if type(moldId) == "string" and profile.data.collection[moldId] ~= true then
		profile.data.collection[moldId] = true
		collectionCoins = Config.COLLECTION_COINS
		profile.data.coins += collectionCoins
		profile.data.stats.coinsEarned += collectionCoins
	end
	local kept = false
	if type(packing) == "table" and packing.keep == true then
		kept = ShelfService.tryKeep(player, choices)
	end
	-- ================================
	DataService.markDirty(player)
	freeze(player, false)
	local plot = PlotService.plotFor(player)
	if plot then
		NpcService.thank(plot, perfect)
	end
	fillOffers(player)
	sync(player)
	return {
		ok = true,
		paid = payment,
		missed = #missed,
		coins = profile.data.coins,
		hearts = profile.data.hearts,
		heartsGained = heartsGained,
		streak = streak,
		collectionCoins = collectionCoins,
		kept = kept,
	}
end

return OrderService
