--!strict
--[[
	Config
	Global tunables for Squishy Dream. Everything a designer may want to tweak
	without touching gameplay code lives here.

	IMPORTANT – IDs that must be filled in on the Roblox side are clearly marked.
	A value of 0 means "not configured": in a live server the related purchase
	stays safely disabled. In Studio only, a 0 ID lets you *test* the flow – the
	item is granted for that play session only (never saved, never charged).
]]

local Config = {}

Config.GAME_NAME = "Squishy Dream"
Config.DATASTORE_NAME = "SquishyDream_PlayerData_v1"
Config.DATA_VERSION = 3
Config.DONATION_STORE = "SquishyDream_Donations_v1"

-- Economy -------------------------------------------------------------------
Config.STARTING_COINS = 60
Config.ORDER_BASE_PAY = 45 -- every order pays at least this before multipliers
Config.PAY_PER_WISH = 4 -- each ★ wish adds this on top of the item's own value
Config.MISSED_WISH_PENALTY = 0.15 -- pay drops 15% per ★ wish you chose not to follow
Config.MIN_PAY_FRACTION = 0.4 -- …but never below 40% of the listed payment

-- Minimum seconds the server requires between entering a stage and completing
-- it. These are deliberately LOWER than the real animation time (even with
-- the fastest tools) so honest players are never rejected; they only stop
-- scripted instant-completion.
Config.MIN_STAGE_SECONDS = {
	Base = 3.0,
	Mix = 2.0,
	Mold = 2.5,
	Trim = 1.5,
	Coat = 2.5,
	Decorate = 0.5,
}

-- Distance checks (studs) ----------------------------------------------------
Config.PC_INTERACT_DISTANCE = 16
Config.SHOP_INTERACT_DISTANCE = 18
Config.CAFE_INTERACT_DISTANCE = 14

-- Daily gift ------------------------------------------------------------------
Config.DAILY_GIFT_COOLDOWN = 20 * 60 * 60 -- 20 hours
Config.DAILY_GIFT_COINS = { 60, 80, 100, 120, 150 } -- free, coins only, shown before claiming

-- Hearts, shelf, collection ---------------------------------------------------
-- A heart is earned for every 5 perfect ships IN A ROW. A missed wish resets
-- the streak. Ten hearts buy one shelf at the player's own shop.
Config.PERFECTS_PER_HEART = 5
Config.SHELF_HEART_COST = 10
Config.SHELF_SLOTS = 6
Config.COLLECTION_COINS = 5 -- first time a mold is shipped
Config.OBBY_HEARTS = 5 -- once, from the top of the sky climb
Config.GUESS_STAKE = 20
Config.GUESS_PRIZE = 40
Config.MINIGAME_ROTATE_SECONDS = 60 * 60
-- A custom colour counts as the wished swatch when it is at least this close
-- (Euclidean distance in 0–255 RGB).
Config.COLOR_MATCH_DISTANCE = 36

-- How many player shops the island has. Extra players can walk and play
-- minigames, but they need a free shop to craft.
Config.PLOT_COUNT = 10

-- Monetization (fill these in after creating them on the Creator Dashboard) ---
-- Game passes: permanent cosmetic packs. 0 = not configured.
Config.GAME_PASSES = {
	PremiumMolds = 0, -- "Sakura Dream Molds": Sakura Blossom + Custard Pudding + Teddy molds
	DreamyCoatings = 0, -- "Dreamy Coatings": Holo Pearl + Sakura Petal Glaze
	RoyalDecor = 0, -- "Royal Decor": Crown + Halo toppers, Starry Eyes face, Golden Gift wrap
}
-- Developer products: one-time permanent cosmetic unlocks, granted in
-- ProcessReceipt with purchase-id de-duplication. 0 = not configured.
Config.DEV_PRODUCTS = {
	StarlightCoating = 0, -- "Starlight Galaxy" coating
	CafeDonation = 0, -- repeatable 15 Robux café donation (create before release)
	MinigameChoice = 0, -- one-time: play any minigame, not only the hourly one
}
-- Developer products that can be bought again (each receipt still grants once).
Config.REPEAT_PRODUCTS = {
	CafeDonation = true,
}
-- Developer products that set a saved flag instead of unlocking a catalog item.
Config.FLAG_PRODUCTS = {
	MinigameChoice = "minigameChoice",
}
Config.DONATION_ROBUX = 15
Config.MINIGAME_CHOICE_ROBUX = 25 -- display price; the dashboard price is what is charged
-- What each premium key is called in the UI (display only).
Config.PREMIUM_PACKS = {
	{ key = "PremiumMolds", name = "Sakura Dream Molds", kind = "Game pass" },
	{ key = "DreamyCoatings", name = "Dreamy Coatings", kind = "Game pass" },
	{ key = "RoyalDecor", name = "Royal Decor", kind = "Game pass" },
	{ key = "StarlightCoating", name = "Starlight Galaxy Coating", kind = "One-time unlock" },
}
-- Display prices only (the real price is whatever you set on the dashboard;
-- the UI fetches the live price via MarketplaceService when IDs are set).
Config.DISPLAY_ROBUX_FALLBACK = {
	PremiumMolds = "R$ —",
	DreamyCoatings = "R$ —",
	RoyalDecor = "R$ —",
	StarlightCoating = "R$ —",
	CafeDonation = "R$ 15",
	MinigameChoice = "R$ 25",
}

-- Autosave ---------------------------------------------------------------------
Config.AUTOSAVE_INTERVAL = 120

return Config
