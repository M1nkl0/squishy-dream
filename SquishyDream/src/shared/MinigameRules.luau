--!strict
--[[
	MinigameRules
	Pure data for the three plaza games: the hourly list, Guess Who boards,
	and a 4×4 sudoku. No Roblox services, so the offline tests can run them.
]]

local Catalog = require(script.Parent.Catalog)

local MinigameRules = {}

MinigameRules.GAMES = {
	{ id = "obby", name = "Sky Climb", blurb = "Climb around the fountain into the sky. The top gives 5 hearts, once." },
	{ id = "guess", name = "Guess Who?", blurb = "Find the secret squishy. Play free, or stake coins. A friend can set the secret, or the café cat can." },
	{ id = "sudoku", name = "Sudoku", blurb = "A gentle 4×4 puzzle. Fill it alone, or share a board with a friend." },
}

local ANIMAL = { bear = true, birdie = true, bunny = true, cat = true, chick = true, seal = true, teddy = true, paw = true }
local FOOD = {
	mochi = true, bean = true, strawberry = true, toast = true, butter = true, banana = true,
	peach = true, donut = true, chocolate = true, pudding = true, dango = true, avocado = true,
}
local WARM = {
	sakura = true, blush = true, strawberry = true, coral = true, peach = true, lemon = true,
	tangerine = true, hotpink = true, sunshine = true, cocoa = true, vanilla = true, cream = true,
}

MinigameRules.QUESTIONS = {
	{ id = "animal", label = "Is it an animal?" },
	{ id = "food", label = "Is it something you could eat?" },
	{ id = "warm", label = "Is the colour warm?" },
}

local function shuffle(rng: Random, list: { any })
	for i = #list, 2, -1 do
		local j = rng:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

function MinigameRules.traits(moldId: string, colorId: string): { [string]: boolean }
	return {
		animal = ANIMAL[moldId] == true,
		food = FOOD[moldId] == true,
		warm = WARM[colorId] == true,
	}
end

-- Eight different molds, each with a colour and three yes/no traits.
function MinigameRules.makeBoard(rng: Random): { any }
	local molds = {}
	for _, m in Catalog.Molds do
		table.insert(molds, m.id)
	end
	shuffle(rng, molds)
	local board = {}
	for i = 1, math.min(8, #molds) do
		local color = Catalog.Colors[rng:NextInteger(1, #Catalog.Colors)]
		local traits = MinigameRules.traits(molds[i], color.id)
		table.insert(board, {
			mold = molds[i],
			color = color.id,
			animal = traits.animal,
			food = traits.food,
			warm = traits.warm,
		})
	end
	return board
end

-- answer is the secret's trait. `left` is the indexes that stay possible.
function MinigameRules.ask(board: { any }, secretIndex: number, questionId: string): (boolean?, { number })
	local secret = board[secretIndex]
	if not secret or (questionId ~= "animal" and questionId ~= "food" and questionId ~= "warm") then
		return nil, {}
	end
	local answer = secret[questionId] == true
	local left = {}
	for i, suspect in board do
		if (suspect[questionId] == true) == answer then
			table.insert(left, i)
		end
	end
	return answer, left
end

function MinigameRules.gameById(id: string): any
	for _, g in MinigameRules.GAMES do
		if g.id == id then
			return g
		end
	end
	return nil
end

-- 4×4 sudoku. `puzzle` has 0 for an empty cell. `solution` is the filled grid.
function MinigameRules.makeSudoku(rng: Random): ({ { number } }, { { number } })
	local grid = {
		{ 0, 0, 0, 0 },
		{ 0, 0, 0, 0 },
		{ 0, 0, 0, 0 },
		{ 0, 0, 0, 0 },
	}
	local function ok(r: number, c: number, n: number): boolean
		for i = 1, 4 do
			if grid[r][i] == n or grid[i][c] == n then
				return false
			end
		end
		local br = math.floor((r - 1) / 2) * 2
		local bc = math.floor((c - 1) / 2) * 2
		for rr = br + 1, br + 2 do
			for cc = bc + 1, bc + 2 do
				if grid[rr][cc] == n then
					return false
				end
			end
		end
		return true
	end
	local function fill(pos: number): boolean
		if pos == 16 then
			return true
		end
		local r = math.floor(pos / 4) + 1
		local c = (pos % 4) + 1
		local nums = { 1, 2, 3, 4 }
		shuffle(rng, nums)
		for _, n in nums do
			if ok(r, c, n) then
				grid[r][c] = n
				if fill(pos + 1) then
					return true
				end
				grid[r][c] = 0
			end
		end
		return false
	end
	fill(0)
	local solution = {}
	local puzzle = {}
	local holes = {}
	for r = 1, 4 do
		solution[r] = { grid[r][1], grid[r][2], grid[r][3], grid[r][4] }
		puzzle[r] = { grid[r][1], grid[r][2], grid[r][3], grid[r][4] }
		for c = 1, 4 do
			table.insert(holes, { r, c })
		end
	end
	shuffle(rng, holes)
	for i = 1, 8 do
		local cell = holes[i]
		puzzle[cell[1]][cell[2]] = 0
	end
	return puzzle, solution
end

function MinigameRules.sudokuSolved(puzzle: { { number } }, attempt: any): boolean
	if type(attempt) ~= "table" then
		return false
	end
	local grid = {}
	for r = 1, 4 do
		if type(attempt[r]) ~= "table" then
			return false
		end
		grid[r] = {}
		for c = 1, 4 do
			local n = attempt[r][c]
			if type(n) ~= "number" or n ~= math.floor(n) or n < 1 or n > 4 then
				return false
			end
			if puzzle[r][c] ~= 0 and puzzle[r][c] ~= n then
				return false
			end
			grid[r][c] = n
		end
	end
	local function seenOk(nums: { number }): boolean
		local seen = {}
		for _, n in nums do
			if seen[n] then
				return false
			end
			seen[n] = true
		end
		return true
	end
	for i = 1, 4 do
		if not seenOk(grid[i]) or not seenOk({ grid[1][i], grid[2][i], grid[3][i], grid[4][i] }) then
			return false
		end
	end
	for br = 0, 1 do
		for bc = 0, 1 do
			local box = {}
			for r = 1, 2 do
				for c = 1, 2 do
					table.insert(box, grid[br * 2 + r][bc * 2 + c])
				end
			end
			if not seenOk(box) then
				return false
			end
		end
	end
	return true
end

return MinigameRules
