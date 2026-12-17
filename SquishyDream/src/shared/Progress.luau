--!strict
--[[
	Progress
	Pure rules for hearts, the shelf and the collection book.
	Shared by the server and the offline tests. No Roblox services.
]]

local Catalog = require(script.Parent.Catalog)
local Config = require(script.Parent.Config)

local Progress = {}

export type SquishySpec = {
	mold: string,
	base: string,
	texture: string,
	scent: string,
	coating: string,
	face: string, -- legacy; molds bake faces in now
	topper: string, -- legacy
	color: { [string]: any },
}

-- Perfect ships in a row. Every 5th adds one heart. A miss clears the streak.
function Progress.applyStreak(streak: number, perfect: boolean): (number, number)
	if not perfect then
		return 0, 0
	end
	local nextStreak = math.max(0, math.floor(streak)) + 1
	local hearts = 0
	if nextStreak % Config.PERFECTS_PER_HEART == 0 then
		hearts = 1
	end
	return nextStreak, hearts
end

function Progress.canBuyShelf(hearts: number, owned: boolean): (boolean, string?)
	if owned then
		return false, "You already have a shelf ♡"
	end
	if hearts < Config.SHELF_HEART_COST then
		return false, "You need " .. tostring(Config.SHELF_HEART_COST) .. " hearts. You have " .. tostring(hearts) .. "."
	end
	return true, nil
end

local function finite01(n: any): number?
	if type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge then
		return math.clamp(n, 0, 1)
	end
	return nil
end

-- A squishy the player is allowed to keep: every id must exist, colour is a
-- palette swatch or a custom triple. Returns nil when the spec is junk.
function Progress.sanitizeSpec(raw: any): SquishySpec?
	if type(raw) ~= "table" then
		return nil
	end
	local function id(cat: string, value: any, allowNone: boolean?): string?
		if type(value) ~= "string" or not Catalog.get(cat, value) then
			return nil
		end
		if not allowNone and value == "none" then
			return nil
		end
		return value
	end
	local mold = id("Molds", raw.mold)
	local base = id("Bases", raw.base)
	local texture = id("Textures", raw.texture)
	local scent = id("Scents", raw.scent)
	local coating = id("Coatings", raw.coating)
	-- Face/topper are optional legacy fields (Decorate stage removed).
	local face = id("Faces", raw.face, true) or "none"
	local topper = id("Toppers", raw.topper, true) or "none"
	if not (mold and base and texture and scent and coating) then
		return nil
	end
	local color = raw.color
	local cleanColor: { [string]: any }? = nil
	if type(color) == "table" and color.kind == "palette" and Catalog.get("Colors", color.id) then
		cleanColor = { kind = "palette", id = color.id }
	elseif type(color) == "table" and color.kind == "custom" then
		local r, g, b = finite01(color.r), finite01(color.g), finite01(color.b)
		if r and g and b then
			cleanColor = { kind = "custom", r = r, g = g, b = b }
		end
	end
	if not cleanColor then
		return nil
	end
	return {
		mold = mold,
		base = base,
		texture = texture,
		scent = scent,
		coating = coating,
		face = face,
		topper = topper,
		color = cleanColor,
	}
end

function Progress.specFromChoices(choices: { [string]: any }): SquishySpec?
	return Progress.sanitizeSpec(choices)
end

return Progress
