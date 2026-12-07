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
	{ id = "guess", name = "Guess Who?", blurb = "Flip the board with yes or no questions, then pick the secret card." },
	{ id = "sudoku", name = "Sudoku", blurb = "A medium 6×6. Fill each row, column and box with 1–6." },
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

-- Face-up cards, like the Milton Bradley board. 24 on a wide screen, 16 on a phone.
function MinigameRules.makeBoard(rng: Random, count: number?): { any }
	local want = count or 24
	if want < 16 then
		want = 16
	elseif want > 24 then
		want = 24
	end
	local molds = {}
	for _, m in Catalog.shop("Molds") do
		table.insert(molds, m.id)
	end
	shuffle(rng, molds)
	local board = {}
	local i = 0
	while #board < want do
		i += 1
		local mold = molds[((i - 1) % #molds) + 1]
		local color = Catalog.Colors[rng:NextInteger(1, #Catalog.Colors)]
		local traits = MinigameRules.traits(mold, color.id)
		table.insert(board, {
			mold = mold,
			color = color.id,
			animal = traits.animal,
			food = traits.food,
			warm = traits.warm,
		})
		if i > want * 3 then
			break
		end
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

-- 6×6 sudoku with six 2×3 boxes. Medium leaves 15 givens (about 14–16).
local SUDOKU = 6

function MinigameRules.makeSudoku(rng: Random): ({ { number } }, { { number } })
	local grid = {}
	for r = 1, SUDOKU do
		grid[r] = { 0, 0, 0, 0, 0, 0 }
	end
	local function ok(r: number, c: number, n: number): boolean
		for i = 1, SUDOKU do
			if grid[r][i] == n or grid[i][c] == n then
				return false
			end
		end
		local br = math.floor((r - 1) / 2) * 2
		local bc = math.floor((c - 1) / 3) * 3
		for rr = br + 1, br + 2 do
			for cc = bc + 1, bc + 3 do
				if grid[rr][cc] == n then
					return false
				end
			end
		end
		return true
	end
	local function fill(pos: number): boolean
		if pos == SUDOKU * SUDOKU then
			return true
		end
		local r = math.floor(pos / SUDOKU) + 1
		local c = (pos % SUDOKU) + 1
		local nums = { 1, 2, 3, 4, 5, 6 }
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
	for r = 1, SUDOKU do
		solution[r] = { grid[r][1], grid[r][2], grid[r][3], grid[r][4], grid[r][5], grid[r][6] }
		puzzle[r] = { grid[r][1], grid[r][2], grid[r][3], grid[r][4], grid[r][5], grid[r][6] }
		for c = 1, SUDOKU do
			table.insert(holes, { r, c })
		end
	end
	shuffle(rng, holes)
	for i = 1, 21 do
		local cell = holes[i]
		puzzle[cell[1]][cell[2]] = 0
	end
	return puzzle, solution
end

function MinigameRules.sudokuConflict(grid: { { number } }, r: number, c: number): boolean
	local n = grid[r] and grid[r][c]
	if type(n) ~= "number" or n < 1 then
		return false
	end
	for i = 1, SUDOKU do
		if i ~= c and grid[r][i] == n then
			return true
		end
		if i ~= r and grid[i][c] == n then
			return true
		end
	end
	local br = math.floor((r - 1) / 2) * 2
	local bc = math.floor((c - 1) / 3) * 3
	for rr = br + 1, br + 2 do
		for cc = bc + 1, bc + 3 do
			if (rr ~= r or cc ~= c) and grid[rr][cc] == n then
				return true
			end
		end
	end
	return false
end

function MinigameRules.sudokuSolved(puzzle: { { number } }, attempt: any): boolean
	if type(attempt) ~= "table" or type(puzzle) ~= "table" then
		return false
	end
	local grid = {}
	for r = 1, SUDOKU do
		if type(attempt[r]) ~= "table" or type(puzzle[r]) ~= "table" then
			return false
		end
		grid[r] = {}
		for c = 1, SUDOKU do
			local n = attempt[r][c]
			if type(n) ~= "number" or n ~= math.floor(n) or n < 1 or n > SUDOKU then
				return false
			end
			if puzzle[r][c] ~= 0 and puzzle[r][c] ~= n then
				return false
			end
			grid[r][c] = n
		end
	end
	for r = 1, SUDOKU do
		for c = 1, SUDOKU do
			if MinigameRules.sudokuConflict(grid, r, c) then
				return false
			end
		end
	end
	return true
end

return MinigameRules
