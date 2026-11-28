--!strict
--[[
	MonetizationService
	Optional Robux purchases – cosmetic only, never required to play.

	* Game passes (Config.GAME_PASSES): ownership is checked with Roblox
	  (UserOwnsGamePassAsync) on join and after a successful purchase prompt.
	  Pass items are never written to the save – Roblox is the source of truth.
	* Developer products (Config.DEV_PRODUCTS): one-time permanent unlocks
	  granted in ProcessReceipt. The PurchaseId is stored in the player's save;
	  PurchaseGranted is only returned after that save succeeds, so a purchase
	  can never be lost or granted twice.
	* An ID of 0 means "not configured":
	    - live servers refuse the prompt with a clear message;
	    - in Studio only, the pack is granted for this play session so the
	      flow can be tested (never saved, no Robux involved).
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local GAME_PASSES: { [string]: number } = Config.GAME_PASSES :: any
local DEV_PRODUCTS: { [string]: number } = Config.DEV_PRODUCTS :: any
local DISPLAY_FALLBACK: { [string]: string } = Config.DISPLAY_ROBUX_FALLBACK :: any
local Catalog = require(Shared.Catalog)
local DataService = require(script.Parent.DataService)

local MonetizationService = {}

local passOwnership: { [Player]: { [string]: boolean } } = {}
local studioGrants: { [Player]: { [string]: boolean } } = {}
local onChanged: ((Player) -> ())? = nil
local onGranted: ((Player, { { cat: string, id: string } }) -> ())? = nil
local productHandlers: { [string]: (Player, boolean?) -> () } = {}

local function passKeyForId(id: number): string?
	for key, passId in GAME_PASSES do
		if passId ~= 0 and passId == id then
			return key
		end
	end
	return nil
end

-- Items unlocked by a premium key (pass or product).
local function itemsForPremium(key: string): { { cat: string, id: string } }
	local list = {}
	for _, cat in Catalog.Categories do
		for _, item in (Catalog :: any)[cat] do
			if item.premium == key then
				table.insert(list, { cat = cat, id = item.id })
			end
		end
	end
	return list
end
MonetizationService.itemsForPremium = itemsForPremium

function MonetizationService.setChangedCallback(cb: (Player) -> ())
	onChanged = cb
end

-- Called with the list of newly unlocked items (used to feature them in orders).
function MonetizationService.setGrantedCallback(cb: (Player, { { cat: string, id: string } }) -> ())
	onGranted = cb
end

function MonetizationService.setProductHandler(key: string, handler: (Player, boolean?) -> ())
	productHandlers[key] = handler
end

local function changed(player: Player, key: string?)
	if key and onGranted then
		onGranted(player, itemsForPremium(key))
	end
	if onChanged then
		onChanged(player)
	end
end

-- Merged ownership: saved unlocks + live game-pass entitlements (+ Studio tests).
function MonetizationService.ownedSet(player: Player): { [string]: boolean }
	local profile = DataService.get(player)
	local set: { [string]: boolean } = {}
	if profile then
		for k, v in profile.data.owned do
			set[k] = v
		end
	else
		for k, v in Catalog.starterUnlocks() do
			set[k] = v
		end
	end
	local function merge(source: { [string]: boolean }?)
		if not source then
			return
		end
		for key, owns in source do
			if owns then
				for _, it in itemsForPremium(key) do
					set[it.cat .. ":" .. it.id] = true
				end
			end
		end
	end
	merge(passOwnership[player])
	merge(studioGrants[player])
	return set
end

function MonetizationService.passes(player: Player): { [string]: boolean }
	local out: { [string]: boolean } = {}
	local a = passOwnership[player]
	if a then
		for k, v in a do
			out[k] = v
		end
	end
	local b = studioGrants[player]
	if b then
		for k, v in b do
			out[k] = v
		end
	end
	return out
end

local function refreshPasses(player: Player)
	local owned: { [string]: boolean } = {}
	for key, id in GAME_PASSES do
		if id ~= 0 then
			local ok, result = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, id)
			owned[key] = ok and result == true
		end
	end
	passOwnership[player] = owned
end

function MonetizationService.playerAdded(player: Player)
	task.spawn(function()
		refreshPasses(player)
		if onChanged then
			onChanged(player)
		end
	end)
end

function MonetizationService.playerRemoving(player: Player)
	passOwnership[player] = nil
	studioGrants[player] = nil
end

local function ownsAll(player: Player, key: string): boolean
	local owned = MonetizationService.ownedSet(player)
	for _, it in itemsForPremium(key) do
		if not owned[it.cat .. ":" .. it.id] then
			return false
		end
	end
	return true
end

-- Studio-only test grant for unconfigured (ID 0) packs. Session only.
local function studioTest(player: Player, key: string): { [string]: any }
	studioGrants[player] = studioGrants[player] or {}
	studioGrants[player][key] = true
	changed(player, key)
	return { ok = true, studioTest = true, msg = "[Studio test] Unlocked for this session only – no Robux, not saved. Set the real ID in Config before publishing." }
end

-- Called from the client via the PromptPremium remote.
function MonetizationService.prompt(player: Player, key: any): { [string]: any }
	if type(key) ~= "string" then
		return { ok = false, err = "Unknown item." }
	end
	local passId = GAME_PASSES[key]
	local productId = DEV_PRODUCTS[key]
	if passId == nil and productId == nil then
		return { ok = false, err = "Unknown item." }
	end
	local repeatable = Config.REPEAT_PRODUCTS[key] == true
	local flagName = Config.FLAG_PRODUCTS[key]
	if flagName then
		local profile = DataService.get(player)
		if (profile and (profile.data :: any)[flagName] == true) or (studioGrants[player] and studioGrants[player][key]) then
			return { ok = false, err = "You already unlocked this ♡" }
		end
	elseif not repeatable and ownsAll(player, key) then
		return { ok = false, err = "You already own this ♡" }
	end
	if passId ~= nil then
		if passId == 0 then
			if RunService:IsStudio() then
				return studioTest(player, key)
			end
			return { ok = false, err = "This pack isn't available yet." }
		end
		MarketplaceService:PromptGamePassPurchase(player, passId)
		return { ok = true }
	end
	if productId == 0 then
		if RunService:IsStudio() then
			if repeatable or flagName then
				local handler = productHandlers[key]
				if handler then
					handler(player, true)
				end
				if flagName then
					studioGrants[player] = studioGrants[player] or {}
					studioGrants[player][key] = true
				end
				return { ok = true, studioTest = true, msg = "[Studio test] No Robux was charged. Create the developer product before release." }
			end
			return studioTest(player, key)
		end
		return { ok = false, err = "This item isn't available yet." }
	end
	local profile = DataService.get(player)
	if not profile or not profile.canSave then
		return { ok = false, err = "Purchases are paused while saving is unavailable." }
	end
	MarketplaceService:PromptProductPurchase(player, productId :: number)
	return { ok = true }
end

-- Live Robux prices for configured items.
function MonetizationService.priceInfo(): { [string]: string }
	local out: { [string]: string } = {}
	for key, id in GAME_PASSES do
		out[key] = DISPLAY_FALLBACK[key] or "R$ —"
		if id ~= 0 then
			local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, id, Enum.InfoType.GamePass)
			if ok and info and info.PriceInRobux then
				out[key] = "R$ " .. tostring(info.PriceInRobux)
			end
		end
	end
	for key, id in DEV_PRODUCTS do
		out[key] = DISPLAY_FALLBACK[key] or "R$ —"
		if id ~= 0 then
			local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, id, Enum.InfoType.Product)
			if ok and info and info.PriceInRobux then
				out[key] = "R$ " .. tostring(info.PriceInRobux)
			end
		end
	end
	return out
end

local cachedPrices: { [string]: string }? = nil
function MonetizationService.prices(): { [string]: string }
	if not cachedPrices then
		cachedPrices = MonetizationService.priceInfo()
	end
	return cachedPrices :: { [string]: string }
end

-- Which premium keys can be bought in this server ("live"), tested ("studio")
-- or neither ("off").
function MonetizationService.availability(): { [string]: string }
	local out: { [string]: string } = {}
	local studio = RunService:IsStudio()
	for key, id in GAME_PASSES do
		out[key] = id ~= 0 and "live" or (studio and "studio" or "off")
	end
	for key, id in DEV_PRODUCTS do
		out[key] = id ~= 0 and "live" or (studio and "studio" or "off")
	end
	return out
end

function MonetizationService.start()
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
		if not purchased then
			return -- cancelled or failed: nothing granted, nothing changes
		end
		local key = passKeyForId(passId)
		if not key then
			return
		end
		passOwnership[player] = passOwnership[player] or {}
		passOwnership[player][key] = true
		changed(player, key)
	end)

	MarketplaceService.ProcessReceipt = function(receipt: any)
		local player = Players:GetPlayerByUserId(receipt.PlayerId)
		if not player then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local profile = DataService.get(player)
		if not profile or not profile.canSave then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local purchaseId = tostring(receipt.PurchaseId)
		if table.find(profile.data.purchases, purchaseId) then
			return Enum.ProductPurchaseDecision.PurchaseGranted -- already granted earlier
		end
		local key: string? = nil
		for k, id in DEV_PRODUCTS do
			if id ~= 0 and id == receipt.ProductId then
				key = k
			end
		end
		if not key then
			warn("[Monetization] Unknown product", receipt.ProductId)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local flagName = Config.FLAG_PRODUCTS[key]
		local repeatable = Config.REPEAT_PRODUCTS[key] == true
		if flagName or repeatable then
			table.insert(profile.data.purchases, purchaseId)
			while #profile.data.purchases > 50 do
				table.remove(profile.data.purchases, 1)
			end
			if flagName then
				(profile.data :: any)[flagName] = true
			end
			if key == "CafeDonation" then
				profile.data.donatedRobux += Config.DONATION_ROBUX
			end
			DataService.markDirty(player)
			if DataService.save(player, false) then
				local handler = productHandlers[key]
				if handler then
					handler(player, false)
				end
				changed(player, nil)
				return Enum.ProductPurchaseDecision.PurchaseGranted
			end
			local idx = table.find(profile.data.purchases, purchaseId)
			if idx then
				table.remove(profile.data.purchases, idx)
			end
			if flagName then
				(profile.data :: any)[flagName] = false
			end
			if key == "CafeDonation" then
				profile.data.donatedRobux = math.max(0, profile.data.donatedRobux - Config.DONATION_ROBUX)
			end
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		-- grant
		local granted = {}
		for _, it in itemsForPremium(key) do
			local k = it.cat .. ":" .. it.id
			if not profile.data.owned[k] then
				profile.data.owned[k] = true
				table.insert(granted, k)
			end
		end
		table.insert(profile.data.purchases, purchaseId)
		while #profile.data.purchases > 50 do
			table.remove(profile.data.purchases, 1)
		end
		DataService.markDirty(player)
		if DataService.save(player, false) then
			changed(player, key)
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		-- save failed: roll back and let Roblox retry later
		for _, k in granted do
			profile.data.owned[k] = nil
		end
		local idx = table.find(profile.data.purchases, purchaseId)
		if idx then
			table.remove(profile.data.purchases, idx)
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
end

return MonetizationService
