--!strict
--[[
	OrderRules
	Pure, side-effect-free rules for orders and the crafting state machine.
	Shared by the server (authoritative) and client (UI hints), and unit-tested
	offline. No Roblox services are used here.

	Orders carry optional ★ wishes (mold, color, base, texture, scent, coating,
	face, topper, wrap). The player is free to choose anything they own; the
	listed payment is paid in full when every ★ wish is followed, and each
	ignored wish lowers it by Config.MISSED_WISH_PENALTY (never below
	Config.MIN_PAY_FRACTION). The exact amount is always shown before shipping.
]]

local Catalog = require(script.Parent.Catalog)
local Config = require(script.Parent.Config)

local OrderRules = {}

OrderRules.STAGES = { "Base", "Mix", "Mold", "Trim", "Coat", "Decorate" }
OrderRules.FINISHED = "Finished"

export type Order = {
	id: string,
	npc: string,
	message: string,
	payment: number,
	featured: { cat: string, id: string }?,
	mold: string?,
	color: string?,
	base: string?,
	texture: string?,
	scent: string?,
	coating: string?,
	face: string?,
	topper: string?,
	wrap: string?,
	[string]: any,
}

local NPCS = {
	{ name = "Hana", line = "Something soft to hug during exams, please!" },
	{ name = "Yuki", line = "A gift for my little sister's birthday~" },
	{ name = "Sora", line = "My desk needs a tiny friend." },
	{ name = "Riku", line = "Stress-relief squishy, extra squeezy!" },
	{ name = "Momo", line = "Matching my pastel room aesthetic ♡" },
	{ name = "Aiko", line = "For my café counter display." },
	{ name = "Kenta", line = "My cat keeps stealing mine, need a new one." },
	{ name = "Nana", line = "Something cute for hanami season!" },
	{ name = "Haru", line = "A thank-you present for my teacher." },
	{ name = "Mei", line = "I collect these! Make it a pretty one." },
	{ name = "Ren", line = "Surprise me – but please follow my wishes ⭐" },
	{ name = "Koharu", line = "A cosy squishy for rainy days." },
	{ name = "Daichi", line = "For my gaming desk, something chill." },
	{ name = "Emi", line = "Graduation gift for my best friend!" },
}

-- Probability that an order includes a wish for each field.
local WISH_WEIGHTS: { [string]: number } = {
	mold = 0.8,
	coating = 0.65,
	color = 0.6,
	base = 0.3,
	texture = 0.3,
	scent = 0.35,
	topper = 0.35,
	face = 0.45, -- only when the wished mold is faceless
	wrap = 0.3,
}

local function stageIndex(stage: string): number?
	for i, s in OrderRules.STAGES do
		if s == stage then
			return i
		end
	end
	return nil
end
OrderRules.stageIndex = stageIndex

function OrderRules.nextStage(stage: string): string
	local i = stageIndex(stage)
	if not i then
		return OrderRules.FINISHED
	end
	return OrderRules.STAGES[i + 1] or OrderRules.FINISHED
end

-- List of { field, cat, id } wishes on an order.
function OrderRules.wishes(order: any): { { field: string, cat: string, id: string } }
	local out = {}
	if type(order) ~= "table" then
		return out
	end
	for _, w in Catalog.WishFields do
		local v = order[w.field]
		if type(v) == "string" and Catalog.get(w.cat, v) then
			table.insert(out, { field = w.field, cat = w.cat, id = v })
		end
	end
	return out
end

-- Listed payment: fixed when the order is generated, shown before accepting.
function OrderRules.computePayment(order: any, level: number): number
	local raw = Config.ORDER_BASE_PAY
	for _, w in OrderRules.wishes(order) do
		local item = Catalog.get(w.cat, w.id)
		raw += (item and item.value or 0) + Config.PAY_PER_WISH
	end
	local mult = Catalog.getUpgrade(level).payMult
	return math.floor(raw * mult + 0.5)
end

-- A custom mix counts when it sits close to the wished swatch.
function OrderRules.colorMatchesWish(wishId: string, choice: any): boolean
	if type(choice) ~= "table" then
		return false
	end
	if choice.kind == "palette" then
		return choice.id == wishId
	end
	if choice.kind ~= "custom" then
		return false
	end
	local item = Catalog.get("Colors", wishId)
	local rgb = item and item.rgb
	if type(rgb) ~= "table" or type(choice.r) ~= "number" or type(choice.g) ~= "number" or type(choice.b) ~= "number" then
		return false
	end
	local dr = choice.r * 255 - rgb[1]
	local dg = choice.g * 255 - rgb[2]
	local db = choice.b * 255 - rgb[3]
	local limit = Config.COLOR_MATCH_DISTANCE
	return dr * dr + dg * dg + db * db <= limit * limit
end

-- Compare final choices with the wishes. Colour wishes match palette picks
-- and custom mixes that are close to that swatch.
function OrderRules.matchWishes(order: any, choices: any): (number, number, { string })
	local wishes = OrderRules.wishes(order)
	local missed = {}
	local matched = 0
	choices = type(choices) == "table" and choices or {}
	for _, w in wishes do
		local chosen: any
		if w.field == "color" then
			local c = choices.color
			if OrderRules.colorMatchesWish(w.id, c) then
				chosen = w.id
			end
		else
			chosen = choices[w.field]
		end
		if chosen == w.id then
			matched += 1
		else
			table.insert(missed, w.field)
		end
	end
	return matched, #wishes, missed
end

-- Exact amount paid on shipping for a given number of missed wishes.
function OrderRules.payout(payment: number, missedCount: number): number
	if missedCount <= 0 then
		return payment
	end
	local frac = math.max(Config.MIN_PAY_FRACTION, 1 - Config.MISSED_WISH_PENALTY * missedCount)
	return math.floor(payment * frac + 0.5)
end

local function ownedList(category: string, owned: { [string]: boolean }, filter: ((any) -> boolean)?): { string }
	local list = {}
	for _, item in (Catalog :: any)[category] do
		if item.hidden ~= true and Catalog.isOwned(owned, category, item.id) and item.id ~= "none" and (not filter or filter(item)) then
			table.insert(list, item.id)
		end
	end
	return list
end

local function pick(rng: Random, list: { string }): string?
	if #list == 0 then
		return nil
	end
	return list[rng:NextInteger(1, #list)]
end

--[[
	Generate an order. Wishes only ever name items the player already owns, so
	every order can be completed perfectly without spending anything.
	`featured` (optional) forces a wish for a newly unlocked item.
]]
function OrderRules.generate(rng: Random, owned: { [string]: boolean }, level: number, serial: number, featured: { cat: string, id: string }?, tutorialFirst: boolean?): Order
	if tutorialFirst then
		local order: Order = {
			id = "O" .. tostring(serial),
			npc = "Hana",
			message = "My first squishy! A sakura-pink bear with a happy face, please ♡",
			payment = 0,
			mold = "bear",
			color = "sakura",
			face = "happy",
		}
		order.payment = OrderRules.computePayment(order, level)
		return order
	end
	local npc = NPCS[rng:NextInteger(1, #NPCS)]
	local order: Order = {
		id = "O" .. tostring(serial),
		npc = npc.name,
		message = npc.line,
		payment = 0,
	}
	local function set(field: string, cat: string, id: string?)
		if id and Catalog.get(cat, id) then
			(order :: any)[field] = id
		end
	end
	-- the featured item first (so other wishes stay compatible with it)
	local featuredField: string? = nil
	if featured and Catalog.get(featured.cat, featured.id) and Catalog.isOwned(owned, featured.cat, featured.id) and featured.id ~= "none" then
		featuredField = Catalog.wishFieldFor(featured.cat)
		if featuredField then
			set(featuredField, featured.cat, featured.id)
			order.featured = { cat = featured.cat, id = featured.id }
			local item = Catalog.get(featured.cat, featured.id)
			order.message = "I heard you can make things with " .. item.name .. " now – may I have one? ♡"
		end
	end
	-- a face wish needs a faceless mold
	if order.face and not order.mold then
		set("mold", "Molds", pick(rng, ownedList("Molds", owned, function(it)
			return it.faceless == true
		end)))
	end
	if not order.mold and rng:NextNumber() < WISH_WEIGHTS.mold then
		set("mold", "Molds", pick(rng, ownedList("Molds", owned)))
	end
	-- other wishes: 1..3 extra on top of the mold, more at higher levels
	local extras = rng:NextInteger(1, 2) + (level >= 3 and 1 or 0)
	local fields = { "coating", "color", "base", "texture", "scent", "topper", "face", "wrap" }
	-- shuffle
	for i = #fields, 2, -1 do
		local j = rng:NextInteger(1, i)
		fields[i], fields[j] = fields[j], fields[i]
	end
	local added = 0
	for _, field in fields do
		if added >= extras then
			break
		end
		if (order :: any)[field] == nil and rng:NextNumber() < WISH_WEIGHTS[field] * 1.6 then
			local cat = Catalog.categoryForField(field) :: string
			local id: string? = nil
			if field == "face" then
				local mold = order.mold and Catalog.get("Molds", order.mold)
				if mold and mold.faceless then
					id = pick(rng, ownedList("Faces", owned))
				end
			else
				id = pick(rng, ownedList(cat, owned))
			end
			if id then
				set(field, cat, id)
				added += 1
			end
		end
	end
	-- always at least two wishes so orders feel personal
	if #OrderRules.wishes(order) < 2 then
		if not order.coating then
			set("coating", "Coatings", pick(rng, ownedList("Coatings", owned)))
		end
		if #OrderRules.wishes(order) < 2 and not order.color then
			set("color", "Colors", Catalog.Colors[rng:NextInteger(1, #Catalog.Colors)].id)
		end
	end
	order.payment = OrderRules.computePayment(order, level)
	return order
end

local function isFiniteNumber(x: any): boolean
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

--[[
	Validate the payload a client sends when finishing a stage.
	Wishes are NOT enforced (the player may choose freely); only ownership is.
	Returns ok, errorMessage, sanitizedChoices (only whitelisted fields).
]]
function OrderRules.validateStage(stage: string, payload: any, owned: { [string]: boolean }, choicesSoFar: { [string]: any }?): (boolean, string?, { [string]: any }?)
	if type(payload) ~= "table" then
		payload = {}
	end
	local function need(cat: string, id: any): string?
		if type(id) ~= "string" or not Catalog.get(cat, id) then
			return "Please pick an option."
		end
		return Catalog.lockReason(owned, cat, id)
	end
	if stage == "Base" then
		local base, texture, color, scent = payload.base, payload.texture, payload.color, payload.scent
		local err = need("Bases", base) or need("Textures", texture) or need("Scents", scent)
		if err then
			return false, err, nil
		end
		if type(color) ~= "table" then
			return false, "Pick a colour.", nil
		end
		local clean: { [string]: any }
		if color.kind == "palette" and Catalog.get("Colors", color.id) then
			clean = { kind = "palette", id = color.id }
		elseif color.kind == "custom" then
			local r, g, b = color.r, color.g, color.b
			if not (isFiniteNumber(r) and isFiniteNumber(g) and isFiniteNumber(b)) then
				return false, "Invalid colour.", nil
			end
			clean = { kind = "custom", r = math.clamp(r, 0, 1), g = math.clamp(g, 0, 1), b = math.clamp(b, 0, 1) }
		else
			return false, "Pick a colour.", nil
		end
		return true, nil, { base = base, texture = texture, color = clean, scent = scent }
	elseif stage == "Mix" then
		return true, nil, {}
	elseif stage == "Mold" then
		local err = need("Molds", payload.mold)
		if err then
			return false, err, nil
		end
		return true, nil, { mold = payload.mold }
	elseif stage == "Trim" then
		return true, nil, {}
	elseif stage == "Coat" then
		local err = need("Coatings", payload.coating)
		if err then
			return false, err, nil
		end
		return true, nil, { coating = payload.coating }
	elseif stage == "Decorate" then
		local face = payload.face
		local topper = payload.topper
		local err = need("Faces", face) or need("Toppers", topper)
		if err then
			return false, err, nil
		end
		local moldId = choicesSoFar and choicesSoFar.mold
		local mold = moldId and Catalog.get("Molds", moldId)
		if face ~= "none" and not (mold and mold.faceless) then
			face = "none" -- this mold already has its own face
		end
		return true, nil, { face = face, topper = topper }
	end
	return false, "Unknown stage.", nil
end

-- Packing choices sent with ShipOrder.
function OrderRules.validatePacking(payload: any, owned: { [string]: boolean }): (boolean, string?, { [string]: any }?)
	if type(payload) ~= "table" then
		payload = {}
	end
	local wrap = payload.wrap
	if type(wrap) ~= "string" or not Catalog.get("Wraps", wrap) then
		return false, "Pick a wrapping.", nil
	end
	local reason = Catalog.lockReason(owned, "Wraps", wrap)
	if reason then
		return false, reason, nil
	end
	local ribbon = payload.ribbon
	if type(ribbon) ~= "string" or not Catalog.get("Ribbons", ribbon) then
		ribbon = "pink"
	end
	return true, nil, { wrap = wrap, ribbon = ribbon }
end

-- Pick a daily gift amount from a random index.
function OrderRules.dailyGiftAmount(rng: Random): number
	local list = Config.DAILY_GIFT_COINS
	return list[rng:NextInteger(1, #list)]
end

return OrderRules
