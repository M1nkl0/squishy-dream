-- Offline tests for the pure game rules (run: lune run tests/run_tests.luau)
local fs = require("@lune/fs")
local luau = require("@lune/luau")

-- Minimal Random shim (Roblox datatype) for offline runs
local RandomShim = {}
RandomShim.__index = RandomShim
function RandomShim.new(seed)
	return setmetatable({ s = seed or 1 }, RandomShim)
end
function RandomShim:NextNumber()
	self.s = (self.s * 1103515245 + 12345) % 2147483648
	return self.s / 2147483648
end
function RandomShim:NextInteger(a, b)
	return a + math.floor(self:NextNumber() * (b - a + 1))
end

local cache = {}
local function load(name)
	if cache[name] then
		return cache[name]
	end
	local src = fs.readFile("src/shared/" .. name .. ".luau")
	local fakeScript = { Parent = setmetatable({}, { __index = function(_, k)
		return { __module = k }
	end }) }
	local env = setmetatable({
		script = fakeScript,
		Random = RandomShim,
		require = function(m)
			return load(m.__module)
		end,
	}, { __index = _G })
	local fn = luau.load(src, { debugName = name, environment = env })
	cache[name] = fn()
	return cache[name]
end

local Catalog = load("Catalog")
local Config = load("Config")
local Rules = load("OrderRules")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. name)
	end
end

-- catalog sanity ---------------------------------------------------------------
local starter = Catalog.starterUnlocks()
check("starter has bear mold", starter["Molds:bear"])
check("starter has 6 molds", (function()
	local n = 0
	for k in starter do
		if k:sub(1, 6) == "Molds:" then
			n += 1
		end
	end
	return n == 6
end)())
check("starter lacks bunny", not starter["Molds:bunny"])
check("starter lacks premium sakura", not starter["Molds:sakura"])
check("starter has spoon", starter["Tools:spoon"])
check("starter has cloth", starter["Tools:cloth"])
check("starter has dumpling mold", starter["Molds:dumpling"])
check("starter lacks gooball", not starter["Molds:gooball"])
check("starter has none face (legacy)", starter["Faces:none"])
check("starter has kraft wrap", starter["Wraps:kraft"])
check("colours always owned", Catalog.isOwned(starter, "Colors", "lilac"))
check("ribbons always owned", Catalog.isOwned(starter, "Ribbons", "gold"))
check("unknown colour not owned", not Catalog.isOwned(starter, "Colors", "nope"))
for _, cat in { "Colors", "Bases", "Textures", "Scents", "Molds", "Coatings", "Faces", "Toppers", "Wraps", "Tools" } do
	local seen = {}
	for _, it in Catalog[cat] do
		check("unique id " .. cat .. ":" .. it.id, not seen[it.id])
		seen[it.id] = true
		check("price set " .. cat .. ":" .. it.id, type(it.price) == "number" and it.price >= 0)
	end
end
check("lock reason for unowned item", Catalog.lockReason(starter, "Molds", "bunny") ~= nil)
check("lock reason mentions price", string.find(Catalog.lockReason(starter, "Molds", "bunny"), "300", 1, true) ~= nil)
check("lock reason premium", string.find(Catalog.lockReason(starter, "Molds", "sakura", { PremiumMolds = "Sakura Dream Molds" }), "Sakura Dream Molds", 1, true) ~= nil)
check("no lock reason when owned", Catalog.lockReason(starter, "Molds", "bear") == nil)

-- generated orders -------------------------------------------------------------
local rng = RandomShim.new(42)
local wishTotals = {}
for i = 1, 800 do
	local o = Rules.generate(rng, starter, 1, i)
	local wishes = Rules.wishes(o)
	check("at least 2 wishes " .. i, #wishes >= 2)
	for _, w in wishes do
		check("wish owned " .. i .. " " .. w.field, Catalog.isOwned(starter, w.cat, w.id))
		check("wish not none " .. i, w.id ~= "none")
		wishTotals[w.field] = (wishTotals[w.field] or 0) + 1
	end
	check("no face wishes " .. i, o.face == nil)
	check("no topper wishes " .. i, o.topper == nil)
	check("payment int " .. i, o.payment == math.floor(o.payment) and o.payment >= Config.ORDER_BASE_PAY)
	check("payment deterministic " .. i, o.payment == Rules.computePayment(o, 1))
end
for _, f in { "mold", "color", "coating", "scent", "wrap", "base", "texture" } do
	check("variety: some orders wish for " .. f, (wishTotals[f] or 0) > 10)
end
check("no orders wish for face", (wishTotals.face or 0) == 0)
check("no orders wish for topper", (wishTotals.topper or 0) == 0)

-- featured (newly unlocked) items show up in the order
local owned2 = table.clone(starter)
owned2["Molds:hamster"] = true
local fo = Rules.generate(RandomShim.new(7), owned2, 1, 1, { cat = "Molds", id = "hamster" })
check("featured mold wished", fo.mold == "hamster")
check("featured flag", fo.featured and fo.featured.id == "hamster")
owned2["Wraps:polka"] = true
local fw = Rules.generate(RandomShim.new(3), owned2, 1, 3, { cat = "Wraps", id = "polka" })
check("featured wrap wished", fw.wrap == "polka")
local fnot = Rules.generate(RandomShim.new(3), starter, 1, 4, { cat = "Molds", id = "bunny" })
check("unowned featured ignored", fnot.featured == nil)

-- level multiplier raises pay
local sample = { mold = "bear", coating = "gloss" }
check("lv5 pays more", Rules.computePayment(sample, 5) > Rules.computePayment(sample, 1))

-- wishes & payout ---------------------------------------------------------------
local order = { id = "O1", npc = "Hana", message = "", mold = "bear", coating = "gloss", color = "sakura", scent = "vanilla", payment = 100 }
local m, t, missed = Rules.matchWishes(order, { mold = "bear", coating = "gloss", color = { kind = "palette", id = "sakura" }, scent = "vanilla" })
check("all wishes matched", m == 4 and t == 4 and #missed == 0)
check("full payout", Rules.payout(order.payment, #missed) == 100)
m, t, missed = Rules.matchWishes(order, { mold = "heart", coating = "gloss", color = { kind = "custom", r = 1, g = 0, b = 0 }, scent = "vanilla" })
check("two wishes missed", m == 2 and #missed == 2)
local sakura = Catalog.get("Colors", "sakura")
local near = {
	kind = "custom",
	r = (sakura.rgb[1] + 8) / 255,
	g = (sakura.rgb[2] - 6) / 255,
	b = (sakura.rgb[3] + 4) / 255,
}
check("close custom colour matches the wish", Rules.colorMatchesWish("sakura", near))
check("far custom colour does not match", not Rules.colorMatchesWish("sakura", { kind = "custom", r = 0, g = 0, b = 1 }))
local matchedNear = Rules.matchWishes(order, { mold = "bear", coating = "gloss", color = near, scent = "vanilla" })
check("close custom colour counts as the swatch", matchedNear == 4)
check("payout drops 15% per miss", Rules.payout(100, 2) == 70)
check("payout floor", Rules.payout(100, 10) == math.floor(100 * Config.MIN_PAY_FRACTION + 0.5))

-- stage order --------------------------------------------------------------------
check("next of Base is Mix", Rules.nextStage("Base") == "Mix")
check("next of Coat is Finished", Rules.nextStage("Coat") == "Finished")
check("Decorate stage removed", Rules.stageIndex("Decorate") == nil)
check("unknown -> Finished", Rules.nextStage("???") == "Finished")

-- validation: free choice, ownership enforced ------------------------------------
local good = { base = "silicone", texture = "smooth", color = { kind = "palette", id = "mint" }, scent = "vanilla" }
local ok, err, clean = Rules.validateStage("Base", good, starter, {})
check("any owned base/colour passes (no wish lock)", ok)
check("clean keeps scent", clean and clean.scent == "vanilla")
ok, err = Rules.validateStage("Base", { base = "jelly", texture = "smooth", color = { kind = "palette", id = "sakura" }, scent = "vanilla" }, starter, {})
check("unowned base rejected", not ok)
check("rejection explains why", type(err) == "string" and string.find(err, "isn't available yet", 1, true) ~= nil)
ok = Rules.validateStage("Base", { base = "silicone", texture = "smooth", color = { kind = "palette", id = "sakura" }, scent = "peach" }, starter, {})
check("unowned scent rejected", not ok)
local ok2, _, clean2 = Rules.validateStage("Base", { base = "foam", texture = "matte", color = { kind = "custom", r = 2, g = -1, b = 0.5 }, scent = "milktea" }, starter, {})
check("custom colour allowed", ok2)
check("custom colour clamped", clean2 and clean2.color.r == 1 and clean2.color.g == 0)
ok = Rules.validateStage("Base", { base = "foam", texture = "matte", color = { kind = "custom", r = 0 / 0, g = 0, b = 0 }, scent = "vanilla" }, starter, {})
check("NaN colour rejected", not ok)
ok = Rules.validateStage("Base", "garbage", starter, {})
check("garbage payload rejected", not ok)
check("any owned mold ok", Rules.validateStage("Mold", { mold = "heart" }, starter, {}))
check("unowned mold rejected", not Rules.validateStage("Mold", { mold = "bunny" }, starter, {}))
check("premium mold rejected without pass", not Rules.validateStage("Mold", { mold = "sakura" }, starter, {}))
check("any owned coating ok", Rules.validateStage("Coat", { coating = "matteveil" }, starter, {}))
check("unowned coating rejected", not Rules.validateStage("Coat", { coating = "glitter" }, starter, {}))
check("Decorate stage rejected", not Rules.validateStage("Decorate", { face = "happy", topper = "bow" }, starter, { mold = "mochi" }))
for _, m in Catalog.Molds do
	check("mold has baked face: " .. m.id, m.faceless == false)
	check("mold has a library model: " .. m.id, type(m.lib) == "string")
end
check("viral molds visible", Catalog.get("Molds", "dumpling").hidden ~= true and Catalog.get("Molds", "capybara").hidden ~= true)
check("coatings stay soft plastic", Catalog.get("Coatings", "crystal").shell.material == "SmoothPlastic")
check("unknown stage rejected", not Rules.validateStage("Ship", {}, starter, {}))
local okP, _, pack = Rules.validatePacking({ wrap = "pinkbox", ribbon = "mint" }, starter)
check("owned wrap ok", okP and pack.wrap == "pinkbox" and pack.ribbon == "mint")
check("unowned wrap rejected", not Rules.validatePacking({ wrap = "golden", ribbon = "pink" }, starter))
local _, _, pack2 = Rules.validatePacking({ wrap = "kraft", ribbon = "???" }, starter)
check("bad ribbon falls back", pack2 and pack2.ribbon == "pink")

-- simulated server session: exactly-once payout under duplicate requests
local session = { stage = "Base" }
local coins = 0
local function complete(stage)
	if stage ~= session.stage then
		return false
	end
	session.stage = Rules.nextStage(stage)
	return true
end
local function ship()
	if not session or session.stage ~= "Finished" then
		return false
	end
	local pay = order.payment
	session = nil
	coins += pay
	return true
end
check("ship before finish fails", not ship())
check("skip stage fails", not complete("Mix"))
for _, st in Rules.STAGES do
	check("complete " .. st, complete(st))
	check("duplicate " .. st .. " ignored", not complete(st))
end
check("ship ok", ship())
check("second ship ignored", not ship())
check("paid exactly once", coins == order.payment)

-- best tool
local owned = table.clone(starter)
check("best mix tool = spoon", Catalog.bestTool("Mix", owned).id == "spoon")
owned["Tools:whisk"] = true
check("best mix tool = whisk after buying", Catalog.bestTool("Mix", owned).id == "whisk")
check("best polish tool = cloth", Catalog.bestTool("Polish", owned).id == "cloth")

-- every premium key in the catalog maps to a configured slot + a pack name
local packKeys = {}
for _, p in Config.PREMIUM_PACKS do
	packKeys[p.key] = true
end
for _, cat in Catalog.Categories do
	for _, it in Catalog[cat] do
		if it.premium then
			check("premium key known " .. it.id, Config.GAME_PASSES[it.premium] ~= nil or Config.DEV_PRODUCTS[it.premium] ~= nil)
			check("premium key has pack name " .. it.id, packKeys[it.premium] == true)
		end
	end
end
-- molds that use a library model are listed
for _, mold in Catalog.Molds do
	check("mold has lib or procedural " .. mold.id, mold.lib ~= nil or ({ heart = true, star = true, cloud = true, paw = true })[mold.id] == true)
end

local Progress = load("Progress")
local SessionLock = load("SessionLock")
local Mini = load("MinigameRules")

-- session lock / save snapshot rules ------------------------------------------
local TIMEOUT = 150
local now = 1_000_000
check("nil lock is claimable", not SessionLock.shouldAbortLoadClaim(nil, "job-a", now, TIMEOUT))
check("own lock is claimable", not SessionLock.shouldAbortLoadClaim({ job = "job-a", t = now }, "job-a", now, TIMEOUT))
check("fresh other lock blocks claim", SessionLock.shouldAbortLoadClaim({ job = "job-b", t = now - 10 }, "job-a", now, TIMEOUT))
check("stale other lock is claimable", not SessionLock.shouldAbortLoadClaim({ job = "job-b", t = now - TIMEOUT - 1 }, "job-a", now, TIMEOUT))
-- Regression: a 4th load attempt must still refuse to steal a fresh lock.
for attempt = 1, 4 do
	local abort = SessionLock.shouldAbortLoadClaim({ job = "job-b", t = now - 1 }, "job-a", now, TIMEOUT)
	check("attempt " .. attempt .. " never steals fresh lock", abort == true)
end
check("save aborts for foreign fresh lock", SessionLock.shouldAbortSave({ job = "job-b", t = now - 5 }, "job-a", now, TIMEOUT))
check("save allows own lock", not SessionLock.shouldAbortSave({ job = "job-a", t = now - 5 }, "job-a", now, TIMEOUT))
check("dirty clears only when gen matches write", SessionLock.shouldClearDirty(true, false, 3, 3))
check("dirty kept when newer mutations landed", not SessionLock.shouldClearDirty(true, false, 3, 4))
check("dirty kept when write aborted", not SessionLock.shouldClearDirty(false, false, 3, 3))
check("dirty kept when lock lost", not SessionLock.shouldClearDirty(true, true, 3, 3))
local live = {
	coins = 10,
	owned = { ["Molds:bear"] = true },
	stats = { orders = 1 },
	shelf = { { mold = "bear" } },
	__lock = { job = "leak", t = 1 },
}
local snap = SessionLock.snapshotData(live)
live.coins = 99
live.owned["Molds:star"] = true
live.stats.orders = 50
live.shelf[1].mold = "changed"
check("snapshot is deep for nested tables", snap.coins == 10 and snap.owned["Molds:bear"] == true and snap.owned["Molds:star"] == nil)
check("snapshot nested stats isolated", snap.stats.orders == 1)
check("snapshot nested shelf isolated", snap.shelf[1].mold == "bear")
check("snapshot strips __lock", snap.__lock == nil)
local streak, hearts = Progress.applyStreak(0, true)
check("one perfect is not yet a heart", streak == 1 and hearts == 0)
streak, hearts = Progress.applyStreak(4, true)
check("fifth perfect grants a heart", streak == 5 and hearts == 1)
streak, hearts = Progress.applyStreak(5, false)
check("a miss clears the streak", streak == 0 and hearts == 0)
check("shelf needs 10 hearts", not Progress.canBuyShelf(9, false))
check("shelf can be bought at 10", Progress.canBuyShelf(10, false))
check("shelf bought once", not Progress.canBuyShelf(10, true))
local spec = Progress.sanitizeSpec({
	mold = "bear", base = "silicone", texture = "smooth", scent = "vanilla",
	coating = "gloss", face = "happy", topper = "bow",
	color = { kind = "palette", id = "sakura" },
})
check("shelf spec kept", spec ~= nil and spec.mold == "bear")
local specBare = Progress.sanitizeSpec({
	mold = "dumpling", base = "silicone", texture = "smooth", scent = "vanilla",
	coating = "gloss",
	color = { kind = "palette", id = "sakura" },
})
check("shelf spec without face/topper defaults none", specBare ~= nil and specBare.face == "none" and specBare.topper == "none")
check("junk shelf spec dropped", Progress.sanitizeSpec({ mold = "nope" }) == nil)

local board = Mini.makeBoard(RandomShim.new(3))
check("guess who board has 24", #board == 24)
check("phone board has 16", #Mini.makeBoard(RandomShim.new(3), 16) == 16)
local answer, left = Mini.ask(board, 1, "animal")
check("guess who answers", answer ~= nil and #left >= 1)
local puzzle, solution = Mini.makeSudoku(RandomShim.new(5))
check("sudoku solution accepted", Mini.sudokuSolved(puzzle, solution))
local broken = { { 1, 1, 1, 1 }, { 2, 2, 2, 2 }, { 3, 3, 3, 3 }, { 4, 4, 4, 4 } }
check("bad sudoku rejected", not Mini.sudokuSolved(puzzle, broken))
local givens = 0
for r = 1, 6 do
	for c = 1, 6 do
		if puzzle[r][c] ~= 0 then
			givens += 1
		end
	end
end
check("sudoku gives 15 numbers", givens == 15)

local first = Rules.generate(RandomShim.new(1), starter, 1, 1, nil, true)
check("first order is Hana's bear", first.npc == "Hana" and first.mold == "bear" and first.color == "sakura" and first.coating == "gloss")
check("first order has no face wish", first.face == nil)

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then
	error("tests failed")
end
