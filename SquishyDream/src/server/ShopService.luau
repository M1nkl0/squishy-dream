--!strict
--[[
	ShopService
	Coin purchases (tools, molds, materials), workshop upgrades, the free daily
	gift, and saving player settings. All prices come from the shared Catalog
	on the server – the client only sends *what* it wants to buy.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Catalog = require(Shared.Catalog)
local OrderRules = require(Shared.OrderRules)
local DataService = require(script.Parent.DataService)
local MonetizationService = require(script.Parent.MonetizationService)
local OrderService = require(script.Parent.OrderService)
local PlotService = require(script.Parent.PlotService)

local ShopService = {}

local syncCallback: ((Player) -> ())? = nil
function ShopService.setSyncCallback(cb: (Player) -> ())
	syncCallback = cb
end
local function sync(player: Player)
	if syncCallback then
		syncCallback(player)
	end
end

local rng = Random.new()

function ShopService.buyItem(player: Player, category: any, id: any): { [string]: any }
	local profile = DataService.get(player)
	if not profile then
		return { ok = false, err = "Still loading…" }
	end
	if type(category) ~= "string" or not table.find(Catalog.Categories, category) then
		return { ok = false, err = "Unknown item." }
	end
	local item = Catalog.get(category, id)
	if not item then
		return { ok = false, err = "Unknown item." }
	end
	if item.premium then
		return { ok = false, err = "This is a premium item." }
	end
	local key = Catalog.key(category, item.id)
	if MonetizationService.ownedSet(player)[key] then
		return { ok = false, err = "You already own " .. item.name .. "." }
	end
	if profile.data.coins < item.price then
		return { ok = false, err = "Not enough coins yet – fulfil a few more orders ♡" }
	end
	profile.data.coins -= item.price
	profile.data.owned[key] = true
	DataService.markDirty(player)
	-- the next order will wish for the new item (tools aren't wished for)
	OrderService.featureNew(player, category, item.id)
	sync(player)
	return { ok = true, coins = profile.data.coins, featured = Catalog.wishFieldFor(category) ~= nil }
end

function ShopService.buyUpgrade(player: Player): { [string]: any }
	local profile = DataService.get(player)
	if not profile then
		return { ok = false, err = "Still loading…" }
	end
	local nextLevel = profile.data.level + 1
	local up = Catalog.Upgrades[nextLevel]
	if not up then
		return { ok = false, err = "Your workshop is fully upgraded ♡" }
	end
	if profile.data.coins < up.price then
		return { ok = false, err = "Not enough coins yet." }
	end
	profile.data.coins -= up.price
	profile.data.level = nextLevel
	DataService.markDirty(player)
	PlotService.applyLevel(player)
	OrderService.fillOffers(player)
	sync(player)
	return { ok = true, level = nextLevel, coins = profile.data.coins }
end

function ShopService.claimDaily(player: Player): { [string]: any }
	local profile = DataService.get(player)
	if not profile then
		return { ok = false, err = "Still loading…" }
	end
	local now = os.time()
	local waitLeft = profile.data.lastDaily + Config.DAILY_GIFT_COOLDOWN - now
	if waitLeft > 0 then
		return { ok = false, err = "Next gift is ready soon ♡", wait = waitLeft }
	end
	local amount = OrderRules.dailyGiftAmount(rng)
	profile.data.lastDaily = now
	profile.data.coins += amount
	DataService.markDirty(player)
	sync(player)
	return { ok = true, amount = amount, coins = profile.data.coins }
end

function ShopService.saveSettings(player: Player, settings: any): { [string]: any }
	local profile = DataService.get(player)
	if not profile or type(settings) ~= "table" then
		return { ok = false }
	end
	for _, key in { "music", "sfx", "ambience" } do
		local v = settings[key]
		if type(v) == "number" and v == v then
			(profile.data.settings :: any)[key] = math.clamp(v, 0, 1)
		end
	end
	local g = settings.graphics
	if g == 0 or g == 1 or g == 2 then
		(profile.data.settings :: any).graphics = g
	end
	DataService.markDirty(player)
	return { ok = true }
end

function ShopService.finishTutorial(player: Player): { [string]: any }
	local profile = DataService.get(player)
	if profile and not profile.data.tutorialDone then
		profile.data.tutorialDone = true
		DataService.markDirty(player)
	end
	return { ok = true }
end

return ShopService
