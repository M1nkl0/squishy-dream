--!strict
--[[
	Catalog
	Every craftable option and purchasable item. Pure data (no Roblox types) so
	the server, client and the offline unit tests can all share it.

	price      = coin price (0 = free starter item)
	premium    = key into Config.GAME_PASSES / Config.DEV_PRODUCTS (Robux, optional)
	value      = how much the item adds to an order's payment when it is a ★ wish
	lib        = name of the custom low-poly model in ReplicatedStorage.AssetLibrary
	             (SquishyBuilder falls back to a procedural shape if it's missing)
	faceless   = legacy flag (kept for old saves); all molds now bake faces in as Detail
]]

export type Item = {
	id: string,
	name: string,
	price: number,
	value: number,
	premium: string?,
	desc: string?,
	[string]: any,
}

local Catalog: { [string]: any } = {}

-- Colours are free for everyone (RGB 0-255 triples).
Catalog.Colors = ({
	{ id = "sakura", name = "Sakura Pink", rgb = { 247, 168, 196 }, price = 0, value = 3 },
	{ id = "blush", name = "Blush", rgb = { 255, 200, 214 }, price = 0, value = 3 },
	{ id = "strawberry", name = "Strawberry", rgb = { 242, 122, 138 }, price = 0, value = 3 },
	{ id = "coral", name = "Coral", rgb = { 255, 150, 140 }, price = 0, value = 3 },
	{ id = "peach", name = "Peach", rgb = { 248, 180, 160 }, price = 0, value = 3 },
	{ id = "lemon", name = "Lemon", rgb = { 251, 231, 161 }, price = 0, value = 3 },
	{ id = "vanilla", name = "Vanilla", rgb = { 255, 244, 214 }, price = 0, value = 3 },
	{ id = "cream", name = "Milk Cream", rgb = { 251, 233, 218 }, price = 0, value = 3 },
	{ id = "mint", name = "Mint", rgb = { 181, 232, 200 }, price = 0, value = 3 },
	{ id = "matcha", name = "Matcha", rgb = { 170, 200, 130 }, price = 0, value = 3 },
	{ id = "aqua", name = "Aqua", rgb = { 170, 232, 230 }, price = 0, value = 3 },
	{ id = "sky", name = "Sky Blue", rgb = { 169, 212, 245 }, price = 0, value = 3 },
	{ id = "lavender", name = "Lavender", rgb = { 201, 167, 240 }, price = 0, value = 3 },
	{ id = "lilac", name = "Lilac", rgb = { 225, 196, 250 }, price = 0, value = 3 },
	{ id = "cocoa", name = "Cocoa", rgb = { 200, 149, 122 }, price = 0, value = 3 },
	{ id = "snow", name = "Snow", rgb = { 250, 250, 252 }, price = 0, value = 3 },
	-- brighter picks
	{ id = "hotpink", name = "Hot Pink", rgb = { 255, 79, 163 }, price = 0, value = 3 },
	{ id = "sunshine", name = "Sunshine", rgb = { 255, 214, 51 }, price = 0, value = 3 },
	{ id = "tangerine", name = "Tangerine", rgb = { 255, 150, 64 }, price = 0, value = 3 },
	{ id = "ocean", name = "Ocean", rgb = { 64, 170, 255 }, price = 0, value = 3 },
	{ id = "grape", name = "Grape", rgb = { 150, 96, 235 }, price = 0, value = 3 },
	{ id = "lime", name = "Lime", rgb = { 150, 222, 80 }, price = 0, value = 3 },
} :: { any })

Catalog.Bases = ({
	{ id = "silicone", name = "Silicone", price = 0, value = 4, desc = "Smooth, slow-rising and stretchy." },
	{ id = "foam", name = "Foam", price = 0, value = 4, desc = "Soft and airy, classic squishy." },
	{ id = "dough", name = "Mochi Dough", price = 150, value = 7, desc = "Extra stretchy and chewy-soft." },
	{ id = "jelly", name = "Jelly Silicone", price = 300, value = 10, desc = "See-through and wobbly (the only clear base)." },
	{ id = "cloudfoam", name = "Cloud Foam", price = 450, value = 12, desc = "Extra slow-rise, marshmallow soft." },
} :: { any })

-- material = Roblox Enum.Material name used for the squishy surface.
Catalog.Textures = ({
	{ id = "smooth", name = "Smooth", price = 0, value = 2, material = "SmoothPlastic" },
	{ id = "matte", name = "Matte", price = 0, value = 2, material = "Plastic" },
	{ id = "sugar", name = "Sugar Sparkle", price = 200, value = 8, material = "Sand" },
	{ id = "frosted", name = "Frosted", price = 250, value = 8, material = "Ice" },
	{ id = "velvet", name = "Fluffy Velvet", price = 350, value = 10, material = "Fabric" },
	{ id = "marble", name = "Marble Swirl", price = 400, value = 11, material = "Marble" },
} :: { any })

-- Scents: a drop added while mixing. rgb = colour of the little scent wisps.
Catalog.Scents = ({
	{ id = "vanilla", name = "Vanilla", price = 0, value = 3, rgb = { 255, 236, 200 } },
	{ id = "strawberry", name = "Strawberry", price = 0, value = 3, rgb = { 255, 150, 170 } },
	{ id = "milktea", name = "Milk Tea", price = 0, value = 3, rgb = { 230, 200, 170 } },
	{ id = "peach", name = "Peach", price = 120, value = 5, rgb = { 255, 190, 160 } },
	{ id = "lavender", name = "Lavender", price = 180, value = 6, rgb = { 210, 180, 250 } },
	{ id = "matcha", name = "Matcha", price = 220, value = 6, rgb = { 180, 215, 140 } },
	{ id = "cottoncandy", name = "Cotton Candy", price = 300, value = 8, rgb = { 200, 225, 255 } },
} :: { any })

-- Molds: custom low-poly (models/sd_models.py → AssetLibrary) with baked faces.
-- Marketplace IDs (when set) replace the mesh; faces stay on the market model.
Catalog.Molds = ({
	{ id = "bear", name = "Bear", price = 0, value = 6, lib = "bear", faceless = false },
	{ id = "mochi", name = "Mochi", price = 0, value = 5, lib = "mochi", faceless = false },
	{ id = "bean", name = "Jelly Bean", price = 0, value = 5, lib = "bean", faceless = false },
	{ id = "heart", name = "Heart", price = 0, value = 5, lib = "heart", faceless = false },
	{ id = "strawberry", name = "Strawberry", price = 0, value = 6, lib = "strawberry", faceless = false },
	{ id = "dumpling", name = "Dumpling", price = 0, value = 6, lib = "dumpling", faceless = false },
	{ id = "gooball", name = "Goo Ball", price = 180, value = 5, lib = "gooball", faceless = false },
	{ id = "star", name = "Star", price = 150, value = 8, lib = "star", faceless = false },
	{ id = "hamster", name = "Hamster", price = 250, value = 10, lib = "hamster", faceless = false },
	{ id = "birdie", name = "Birdie", price = 200, value = 9, lib = "birdie", faceless = false },
	{ id = "toast", name = "Toast", price = 200, value = 9, lib = "toast", faceless = false },
	{ id = "butter", name = "Butter Block", price = 250, value = 10, lib = "butter", faceless = false },
	{ id = "cheese", name = "Cheese Wedge", price = 280, value = 10, lib = "cheese", faceless = false },
	{ id = "bunny", name = "Bunny", price = 300, value = 11, lib = "bunny", faceless = false },
	{ id = "banana", name = "Banana", price = 300, value = 11, lib = "banana", faceless = false },
	{ id = "cat", name = "Kitty", price = 350, value = 12, lib = "cat", faceless = false },
	{ id = "peach", name = "Peach", price = 350, value = 12, lib = "peach", faceless = false },
	{ id = "axolotl", name = "Axolotl", price = 400, value = 13, lib = "axolotl", faceless = false },
	{ id = "donut", name = "Donut", price = 400, value = 12, lib = "donut", faceless = false },
	{ id = "cloud", name = "Cloud", price = 450, value = 13, lib = "cloud", faceless = false },
	{ id = "chocolate", name = "Choco Bar", price = 450, value = 13, lib = "chocolate", faceless = false },
	{ id = "capybara", name = "Capybara", price = 520, value = 15, lib = "capybara", faceless = false },
	{ id = "chick", name = "Chick", price = 500, value = 14, lib = "chick", faceless = false },
	{ id = "seal", name = "Seal Pup", price = 550, value = 15, lib = "seal", faceless = false },
	{ id = "avocado", name = "Avocado", price = 600, value = 16, lib = "avocado", faceless = false },
	{ id = "dango", name = "Hanami Dango", price = 650, value = 16, lib = "dango", faceless = false },
	{ id = "paw", name = "Cat Paw", price = 700, value = 16, lib = "paw", faceless = false },
	{ id = "sakura", name = "Sakura Blossom", price = 0, value = 20, premium = "PremiumMolds", lib = "sakura", faceless = false },
	{ id = "pudding", name = "Custard Pudding", price = 0, value = 20, premium = "PremiumMolds", lib = "pudding", faceless = false },
	{ id = "teddy", name = "Teddy", price = 0, value = 20, premium = "PremiumMolds", lib = "teddy", faceless = false },
} :: { any })

-- Marketplace models replace custom meshes. Shop/orders only show market molds
-- plus the original starter set and the new viral shapes (all with baked faces).
local MARKET_IDS = {
	bear = 5212969463,
	strawberry = 2885449720,
	bunny = 119466817404308,
	seal = 9859389063,
	cat = 13797950130,
	donut = 5588378116,
}
local MARKET_NAMES = {
	bear = "Pink Bear",
	strawberry = "Strawberry",
	bunny = "Plush Bunny",
	seal = "Seal of Approval",
	cat = "Kawaii Plush",
	donut = "Donut",
}
local VISIBLE_MOLDS = {
	bear = true,
	mochi = true,
	bean = true,
	heart = true,
	strawberry = true,
	dumpling = true,
	hamster = true,
	cheese = true,
	axolotl = true,
	capybara = true,
}
for _, mold in Catalog.Molds do
	local assetId = MARKET_IDS[mold.id]
	if assetId then
		mold.market = assetId
		mold.name = MARKET_NAMES[mold.id] or mold.name
		mold.hidden = false
	else
		mold.hidden = VISIBLE_MOLDS[mold.id] ~= true
	end
end

-- shell = coating look; gloss = 0..1 soft-plastic shine after polishing.
-- Soft toy finish: SmoothPlastic + gentle reflectance (no Neon / Glass shells).
Catalog.Coatings = ({
	{ id = "gloss", name = "Clear Gloss", price = 0, value = 3, gloss = 1,
		shell = { rgb = { 255, 255, 255 }, transparency = 0.9, reflectance = 0.18, material = "SmoothPlastic" } },
	{ id = "matteveil", name = "Matte Veil", price = 0, value = 3, gloss = 0,
		shell = { rgb = { 255, 246, 240 }, transparency = 0.92, reflectance = 0, material = "Plastic" } },
	{ id = "pearl", name = "Pearl Shimmer", price = 0, value = 4, gloss = 0.7, fx = "pearl",
		shell = { rgb = { 255, 240, 250 }, transparency = 0.86, reflectance = 0.14, material = "SmoothPlastic" } },
	{ id = "sugarglaze", name = "Sugar Glaze", price = 200, value = 7, gloss = 0.4, fx = "flecks",
		shell = { rgb = { 255, 252, 246 }, transparency = 0.86, reflectance = 0.08, material = "Sand" } },
	{ id = "honey", name = "Honey Drizzle", price = 300, value = 9, gloss = 0.85, fx = "drips",
		shell = { rgb = { 255, 200, 110 }, transparency = 0.78, reflectance = 0.16, material = "SmoothPlastic" } },
	{ id = "glitter", name = "Glitter", price = 400, value = 12, gloss = 0.75, fx = "glitter",
		shell = { rgb = { 255, 230, 245 }, transparency = 0.88, reflectance = 0.14, material = "SmoothPlastic" } },
	{ id = "choco", name = "Choco Dip", price = 450, value = 12, gloss = 0.85, fx = "dip",
		shell = { rgb = { 120, 78, 62 }, transparency = 0.48, reflectance = 0.12, material = "SmoothPlastic" } },
	{ id = "crystal", name = "Crystal", price = 500, value = 14, gloss = 1,
		shell = { rgb = { 220, 238, 255 }, transparency = 0.82, reflectance = 0.22, material = "SmoothPlastic" } },
	{ id = "rainbow", name = "Rainbow", price = 650, value = 16, gloss = 0.75, fx = "rainbow",
		shell = { rgb = { 255, 200, 220 }, transparency = 0.8, reflectance = 0.12, material = "SmoothPlastic" } },
	{ id = "holo", name = "Holo Pearl", price = 0, value = 20, premium = "DreamyCoatings", gloss = 1, fx = "holo",
		shell = { rgb = { 220, 200, 255 }, transparency = 0.7, reflectance = 0.18, material = "SmoothPlastic" } },
	{ id = "petal", name = "Sakura Petal Glaze", price = 0, value = 20, premium = "DreamyCoatings", gloss = 0.85, fx = "petal",
		shell = { rgb = { 255, 190, 215 }, transparency = 0.8, reflectance = 0.14, material = "SmoothPlastic" } },
	{ id = "starlight", name = "Starlight Galaxy", price = 0, value = 22, premium = "StarlightCoating", gloss = 1, fx = "stars",
		shell = { rgb = { 110, 90, 170 }, transparency = 0.68, reflectance = 0.16, material = "SmoothPlastic" } },
} :: { any })

-- Legacy decorate options (kept for old shelf saves; hidden from the shop).
Catalog.Faces = ({
	{ id = "none", name = "No Face", price = 0, value = 0, hidden = true },
	{ id = "happy", name = "Happy", price = 0, value = 4, hidden = true },
	{ id = "sleepy", name = "Sleepy", price = 0, value = 4, hidden = true },
	{ id = "blushy", name = "Blushy", price = 0, value = 4, hidden = true },
	{ id = "wink", name = "Wink", price = 150, value = 6, hidden = true },
	{ id = "kitty", name = "Kitty ω", price = 250, value = 8, hidden = true },
	{ id = "hearteyes", name = "Heart Eyes", price = 400, value = 10, hidden = true },
	{ id = "starry", name = "Starry Eyes", price = 0, value = 14, premium = "RoyalDecor", hidden = true },
} :: { any })

Catalog.Toppers = ({
	{ id = "none", name = "No Topper", price = 0, value = 0, hidden = true },
	{ id = "bow", name = "Ribbon Bow", price = 0, value = 4, hidden = true },
	{ id = "sprout", name = "Little Sprout", price = 0, value = 4, hidden = true },
	{ id = "flower", name = "Daisy", price = 200, value = 7, hidden = true },
	{ id = "sprinkles", name = "Sprinkles", price = 250, value = 8, hidden = true },
	{ id = "cherry", name = "Cherry", price = 300, value = 9, hidden = true },
	{ id = "starclip", name = "Star Clip", price = 350, value = 10, hidden = true },
	{ id = "crown", name = "Tiny Crown", price = 0, value = 14, premium = "RoyalDecor", hidden = true },
	{ id = "halo", name = "Angel Halo", price = 0, value = 14, premium = "RoyalDecor", hidden = true },
} :: { any })

-- Packing ---------------------------------------------------------------------
-- rgb = box colour, pattern = decoration drawn on the box sides.
Catalog.Wraps = ({
	{ id = "kraft", name = "Kraft Box", price = 0, value = 3, rgb = { 222, 184, 140 }, pattern = "none" },
	{ id = "pinkbox", name = "Pink Box", price = 0, value = 3, rgb = { 252, 200, 220 }, pattern = "none" },
	{ id = "polka", name = "Polka Dots", price = 150, value = 6, rgb = { 255, 236, 244 }, pattern = "dots" },
	{ id = "sakuragift", name = "Sakura Gift", price = 300, value = 8, rgb = { 255, 248, 250 }, pattern = "petals" },
	{ id = "starry", name = "Starry Night", price = 450, value = 10, rgb = { 120, 120, 190 }, pattern = "stars" },
	{ id = "golden", name = "Golden Gift", price = 0, value = 14, premium = "RoyalDecor", rgb = { 255, 214, 120 }, pattern = "stripes" },
} :: { any })
-- Ribbon colours for the box (always free).
Catalog.Ribbons = ({
	{ id = "pink", name = "Pink", rgb = { 240, 120, 165 } },
	{ id = "lavender", name = "Lavender", rgb = { 170, 130, 230 } },
	{ id = "sky", name = "Sky", rgb = { 120, 180, 235 } },
	{ id = "mint", name = "Mint", rgb = { 110, 190, 140 } },
	{ id = "gold", name = "Gold", rgb = { 235, 180, 70 } },
} :: { any })

-- Tools change animation speed, look and sound. slot = which step uses it.
-- speed multiplies progress gained per input (higher = fewer motions needed).
Catalog.Tools = ({
	{ id = "spoon", name = "Wooden Spoon", slot = "Mix", price = 0, value = 0, speed = 1.0 },
	{ id = "whisk", name = "Steel Whisk", slot = "Mix", price = 350, value = 0, speed = 1.45 },
	{ id = "handpress", name = "Hand Press", slot = "Mold", price = 0, value = 0, speed = 1.0 },
	{ id = "springpress", name = "Sakura Spring Press", slot = "Mold", price = 500, value = 0, speed = 1.5 },
	{ id = "knife", name = "Craft Knife", slot = "Trim", price = 0, value = 0, speed = 1.0 },
	{ id = "scissors", name = "Snip Scissors", slot = "Trim", price = 300, value = 0, speed = 1.5 },
	{ id = "cloth", name = "Soft Cloth", slot = "Polish", price = 0, value = 0, speed = 1.0 },
	{ id = "silkbuffer", name = "Silk Buffer", slot = "Polish", price = 400, value = 0, speed = 1.5 },
} :: { any })

-- Workshop upgrades: raise the payout multiplier and number of order offers,
-- and add visible decor inside the Main Shop where you craft.
Catalog.Upgrades = ({
	{ level = 1, name = "Cozy Corner", price = 0, payMult = 1.0, offers = 3, decor = "A simple, cosy workbench corner." },
	{ level = 2, name = "Fairy Lights", price = 500, payMult = 1.15, offers = 3, decor = "Twinkly fairy lights, a fluffy rug and floor cushions." },
	{ level = 3, name = "Plushie Gallery", price = 1200, payMult = 1.3, offers = 4, decor = "A big shelf of squishy plushies and pastel posters." },
	{ level = 4, name = "Sakura Garden Room", price = 2500, payMult = 1.5, offers = 4, decor = "An indoor sakura tree, flower boxes and paper lanterns." },
	{ level = 5, name = "Dream Studio", price = 5000, payMult = 1.75, offers = 5, decor = "Neon sign, balloons and a sparkling display podium." },
} :: { any })

-- Categories the player can own (coins / premium).
-- Faces/Toppers stay indexed for old saves, but are not craft unlocks anymore.
Catalog.Categories = { "Bases", "Textures", "Scents", "Molds", "Coatings", "Wraps", "Tools" }

-- Order "wish" fields: which order field maps to which catalog category.
Catalog.WishFields = ({
	{ field = "mold", cat = "Molds", label = "Shape" },
	{ field = "color", cat = "Colors", label = "Colour" },
	{ field = "base", cat = "Bases", label = "Base" },
	{ field = "texture", cat = "Textures", label = "Texture" },
	{ field = "scent", cat = "Scents", label = "Scent" },
	{ field = "coating", cat = "Coatings", label = "Coating" },
	{ field = "wrap", cat = "Wraps", label = "Wrapping" },
} :: { any })

-- Index helpers --------------------------------------------------------------
local index: { [string]: { [string]: any } } = {}
for _, cat in { "Colors", "Bases", "Textures", "Scents", "Molds", "Coatings", "Faces", "Toppers", "Wraps", "Ribbons", "Tools" } do
	local map = {}
	for i, item in (Catalog :: any)[cat] do
		item.order = item.order or i
		map[item.id] = item
	end
	index[cat] = map
end

function Catalog.shop(category: string): { any }
	local list = {}
	for _, item in (Catalog :: any)[category] do
		if item.hidden ~= true then
			table.insert(list, item)
		end
	end
	return list
end

function Catalog.get(category: string, id: any): any
	if type(id) ~= "string" then
		return nil
	end
	local map = index[category]
	return map and map[id] or nil
end

function Catalog.getUpgrade(level: number)
	return Catalog.Upgrades[math.clamp(level, 1, #Catalog.Upgrades)]
end

function Catalog.wishFieldFor(category: string): string?
	for _, w in Catalog.WishFields do
		if w.cat == category then
			return w.field
		end
	end
	return nil
end

function Catalog.categoryForField(field: string): string?
	for _, w in Catalog.WishFields do
		if w.field == field then
			return w.cat
		end
	end
	return nil
end

-- Items every player owns from the start.
-- Hidden free molds (legacy library shapes) are not auto-granted.
function Catalog.starterUnlocks(): { [string]: boolean }
	local owned = {}
	for _, cat in Catalog.Categories do
		for _, item in (Catalog :: any)[cat] do
			if item.price == 0 and not item.premium and item.hidden ~= true then
				owned[cat .. ":" .. item.id] = true
			end
		end
	end
	-- Legacy shelf specs still expect these ids to resolve as owned.
	owned["Faces:none"] = true
	owned["Toppers:none"] = true
	return owned
end

function Catalog.key(category: string, id: string): string
	return category .. ":" .. id
end

-- Colours and ribbons are always free; everything else needs ownership.
function Catalog.isOwned(owned: { [string]: boolean }, category: string, id: string): boolean
	if category == "Colors" or category == "Ribbons" then
		return Catalog.get(category, id) ~= nil
	end
	return owned[category .. ":" .. id] == true
end

-- Best owned tool for a step (highest speed).
function Catalog.bestTool(slot: string, owned: { [string]: boolean }): any
	local best = nil
	for _, tool in Catalog.Tools do
		if tool.slot == slot and owned["Tools:" .. tool.id] then
			if not best or tool.speed > best.speed then
				best = tool
			end
		end
	end
	return best
end

-- Human-readable reason an item can't be used right now (nil = usable).
function Catalog.lockReason(owned: { [string]: boolean }, category: string, id: string, packNames: { [string]: string }?): string?
	local item = Catalog.get(category, id)
	if not item then
		return "That option doesn't exist."
	end
	if Catalog.isOwned(owned, category, id) then
		return nil
	end
	if item.premium then
		local pack = packNames and packNames[item.premium] or "a premium pack"
		return item.name .. " isn't available yet – it's part of " .. pack .. " (Shop → Premium)."
	end
	return item.name .. " isn't available yet – unlock it in your shop for " .. tostring(item.price) .. " coins."
end

return Catalog
