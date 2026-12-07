--!strict
--[[
	MinigameService
	The plaza hosts one game at a time. It changes every hour. A one-time
	Robux unlock (MinigameChoice) lets a player open any game in the list
	whenever they like; that choice does not expire.

	Sky Climb is a real climb around the fountain. Its 5 hearts are granted
	once per player, and only while the climb is the hourly game or the
	player owns the choice.

	Guess Who can be free or a coin stake, against the house or a friend.
	Sudoku is a 4×4 board, alone or shared.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local MinigameRules = require(Shared.MinigameRules)
local Net = require(Shared.Net)

local DataService = require(script.Parent.DataService)

local MinigameService = {}

local IDS = { "obby", "guess", "sudoku" }
local currentId = IDS[math.random(1, #IDS)]
local nextChange = os.time() + Config.MINIGAME_ROTATE_SECONDS
local sessionChoice: { [Player]: boolean } = {}

type Guess = {
	kind: string,
	stake: number,
	board: { any },
	secret: number?,
	asks: number,
	room: string?,
	role: string?,
}

type Room = {
	code: string,
	kind: string,
	host: Player,
	guest: Player?,
	board: { any }?,
	secret: number?,
	puzzle: { { number } }?,
	attempt: { { number } }?,
	asks: number,
	stake: number,
}

local guesses: { [Player]: Guess } = {}
local sudokuSolo: { [Player]: { puzzle: { { number } }, attempt: { { number } } } } = {}
local rooms: { [string]: Room } = {}
local roomOf: { [Player]: string } = {}
local syncCallback: ((Player) -> ())? = nil
local lastObbyNote: { [Player]: number } = {}

function MinigameService.setSyncCallback(cb: (Player) -> ())
	syncCallback = cb
end

local function sync(player: Player)
	if syncCallback then
		syncCallback(player)
	end
end

local function push(player: Player, payload: { [string]: any })
	if player.Parent then
		Net.event("MinigamePush"):FireClient(player, payload)
	end
end

local function notify(player: Player, text: string, kind: string?)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local ev = remotes and remotes:FindFirstChild("Notify")
	if ev and ev:IsA("RemoteEvent") and player.Parent then
		ev:FireClient(player, text, kind or "info")
	end
end

function MinigameService.hasChoice(player: Player): boolean
	if sessionChoice[player] then
		return true
	end
	local profile = DataService.get(player)
	return profile ~= nil and profile.data.minigameChoice == true
end

function MinigameService.grantChoice(player: Player, studio: boolean?)
	if studio then
		sessionChoice[player] = true
	else
		local profile = DataService.get(player)
		if profile then
			profile.data.minigameChoice = true
			DataService.markDirty(player)
		end
	end
	sync(player)
	notify(player, "You can open any plaza game, whenever you like ♡", "good")
end

function MinigameService.publicState(): { [string]: any }
	return {
		id = currentId,
		secondsLeft = math.max(0, nextChange - os.time()),
	}
end

local function allowed(player: Player, gameId: string): boolean
	return gameId == currentId or MinigameService.hasChoice(player)
end

local function profileOf(player: Player)
	return DataService.get(player)
end

local ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
local function makeCode(): string
	for _ = 1, 20 do
		local code = ""
		for _ = 1, 4 do
			local i = math.random(1, #ALPHABET)
			code ..= string.sub(ALPHABET, i, i)
		end
		if not rooms[code] then
			return code
		end
	end
	return "PLAY"
end

local function leaveRoom(player: Player)
	local code = roomOf[player]
	local room = code and rooms[code]
	if not room then
		roomOf[player] = nil
		return
	end
	if room.host == player then
		if room.guest then
			roomOf[room.guest] = nil
			push(room.guest, { type = "closed", text = "Your friend left the game." })
		end
		rooms[code] = nil
	elseif room.guest == player then
		room.guest = nil
		push(room.host, { type = "closed", text = "Your friend left the game." })
	end
	roomOf[player] = nil
end

local function blankAttempt(): { { number } }
	local grid = {}
	for r = 1, 6 do
		grid[r] = { 0, 0, 0, 0, 0, 0 }
	end
	return grid
end

local function copyPuzzle(puzzle: { { number } }, attempt: { { number } }): { { number } }
	local grid = {}
	for r = 1, #puzzle do
		grid[r] = {}
		for c = 1, #puzzle[r] do
			grid[r][c] = puzzle[r][c] ~= 0 and puzzle[r][c] or (attempt[r] and attempt[r][c] or 0)
		end
	end
	return grid
end

function MinigameService.playerRemoving(player: Player)
	guesses[player] = nil
	sudokuSolo[player] = nil
	sessionChoice[player] = nil
	lastObbyNote[player] = nil
	leaveRoom(player)
end

local function startAiGuess(player: Player, stake: boolean, count: number): { [string]: any }
	if not allowed(player, "guess") then
		return { ok = false, err = "Guess Who isn't this hour's game.", needChoice = true }
	end
	local profile = profileOf(player)
	if not profile then
		return { ok = false, err = "Still loading…" }
	end
	local cost = 0
	if stake then
		cost = Config.GUESS_STAKE
		if profile.data.coins < cost then
			return { ok = false, err = "You need " .. tostring(cost) .. " coins to play for a prize." }
		end
		profile.data.coins -= cost
		DataService.markDirty(player)
	end
	if count ~= 16 then
		count = 24
	end
	local board = MinigameRules.makeBoard(Random.new(), count)
	guesses[player] = {
		kind = "ai",
		stake = cost,
		board = board,
		secret = math.random(1, #board),
		asks = 0,
	}
	sync(player)
	return { ok = true, board = board, asksLeft = 3, stake = cost }
end

local function ask(player: Player, questionId: any): { [string]: any }
	local g = guesses[player]
	if not g or not g.secret then
		return { ok = false, err = "Start a game first." }
	end
	if g.asks >= 3 then
		return { ok = false, err = "No questions left — time to guess." }
	end
	if g.kind == "friend" and not g.secret then
		return { ok = false, err = "Your friend is still choosing a squishy." }
	end
	if g.role == "host" then
		return { ok = false, err = "Your friend is the one asking." }
	end
	local answer, left = MinigameRules.ask(g.board, g.secret, tostring(questionId))
	if answer == nil then
		return { ok = false, err = "Unknown question." }
	end
	g.asks += 1
	return { ok = true, answer = answer, left = left, asksLeft = 3 - g.asks }
end

local function finishGuess(player: Player, won: boolean): { [string]: any }
	local g = guesses[player]
	local profile = profileOf(player)
	local prize = 0
	if profile and g and g.stake > 0 then
		if won then
			prize = Config.GUESS_PRIZE
			profile.data.coins += prize
			DataService.markDirty(player)
		end
	end
	guesses[player] = nil
	sync(player)
	return { ok = true, won = won, prize = prize, coins = profile and profile.data.coins or 0 }
end

local function guessIndex(player: Player, index: any): { [string]: any }
	local g = guesses[player]
	if not g or not g.secret then
		return { ok = false, err = "Start a game first." }
	end
	if g.role == "host" then
		return { ok = false, err = "Your friend guesses." }
	end
	if g.kind == "friend" and not g.secret then
		return { ok = false, err = "Your friend is still choosing a squishy." }
	end
	if type(index) ~= "number" then
		return { ok = false, err = "Pick a squishy." }
	end
	local won = math.floor(index) == g.secret
	local result = finishGuess(player, won)
	result.secret = g.secret
	if g.room then
		local room = rooms[g.room]
		local other = room and (room.host == player and room.guest or room.host)
		if other then
			push(other, { type = "guessOver", won = won, secret = g.secret })
		end
	end
	return result
end

function MinigameService.action(player: Player, action: any, payload: any): { [string]: any }
	if type(action) ~= "string" then
		return { ok = false, err = "Unknown action." }
	end
	payload = type(payload) == "table" and payload or {}
	if action == "state" then
		return {
			ok = true,
			current = currentId,
			secondsLeft = math.max(0, nextChange - os.time()),
			choice = MinigameService.hasChoice(player),
		}
	elseif action == "startGuess" then
		local cards = (type(payload.count) == "number" and payload.count < 20) and 16 or 24
		return startAiGuess(player, payload.stake == true, cards)
	elseif action == "ask" then
		return ask(player, payload.question)
	elseif action == "guess" then
		return guessIndex(player, payload.index)
	elseif action == "createRoom" then
		local kind = payload.kind == "sudoku" and "sudoku" or "guess"
		if not allowed(player, kind) then
			return { ok = false, err = "That game isn't open this hour.", needChoice = true }
		end
		leaveRoom(player)
		-- Drop any leftover solo/AI Guess Who state before hosting a table.
		guesses[player] = nil
		local code = makeCode()
		local room: Room = { code = code, kind = kind, host = player, guest = nil, asks = 0, stake = 0 }
		if kind == "guess" then
			room.board = MinigameRules.makeBoard(Random.new(), 24)
			guesses[player] = {
				kind = "friend",
				stake = 0,
				board = room.board,
				secret = nil,
				asks = 0,
				room = code,
				role = "host",
			}
		else
			local puzzle, _solution = MinigameRules.makeSudoku(Random.new())
			room.puzzle = puzzle
			room.attempt = blankAttempt()
		end
		rooms[code] = room
		roomOf[player] = code
		return { ok = true, code = code, kind = kind, board = room.board, puzzle = room.puzzle }
	elseif action == "joinRoom" then
		local code = type(payload.code) == "string" and string.upper(payload.code) or ""
		local room = rooms[code]
		if not room or room.guest ~= nil or room.host == player then
			return { ok = false, err = "That table isn't open." }
		end
		if not allowed(player, room.kind) then
			return { ok = false, err = "That game isn't open for you this hour.", needChoice = true }
		end
		local stake = 0
		if room.kind == "guess" and payload.stake == true then
			local profile = profileOf(player)
			if not profile or profile.data.coins < Config.GUESS_STAKE then
				return { ok = false, err = "You need " .. tostring(Config.GUESS_STAKE) .. " coins to stake." }
			end
			profile.data.coins -= Config.GUESS_STAKE
			DataService.markDirty(player)
			stake = Config.GUESS_STAKE
			sync(player)
		end
		leaveRoom(player)
		room.guest = player
		room.stake = stake
		roomOf[player] = code
		if room.kind == "guess" and room.board then
			guesses[player] = { kind = "friend", stake = stake, board = room.board, secret = room.secret, asks = 0, room = code, role = "guest" }
			local hostGuess = guesses[room.host]
			if hostGuess then
				hostGuess.room = code
			else
				guesses[room.host] = { kind = "friend", stake = 0, board = room.board, secret = room.secret, asks = 0, room = code, role = "host" }
			end
		end
		push(room.host, { type = "joined", name = player.DisplayName, kind = room.kind })
		return { ok = true, code = code, kind = room.kind, board = room.board, puzzle = room.puzzle, attempt = room.attempt }
	elseif action == "setSecret" then
		local code = roomOf[player]
		local room = code and rooms[code]
		local g = guesses[player]
		if not room or not g or g.role ~= "host" or room.kind ~= "guess" or not room.board then
			return { ok = false, err = "You're not hosting a Guess Who table." }
		end
		local index = type(payload.index) == "number" and math.floor(payload.index) or 0
		if index < 1 or index > #room.board then
			return { ok = false, err = "Pick one squishy to hide." }
		end
		room.secret = index
		if room.guest then
			local guestGuess = guesses[room.guest]
			if guestGuess then
				guestGuess.secret = index
			end
			push(room.guest, { type = "secretSet" })
		end
		g.secret = index
		return { ok = true }
	elseif action == "startSudoku" then
		if not allowed(player, "sudoku") then
			return { ok = false, err = "Sudoku isn't this hour's game.", needChoice = true }
		end
		local puzzle = MinigameRules.makeSudoku(Random.new())
		sudokuSolo[player] = { puzzle = puzzle, attempt = blankAttempt() }
		return { ok = true, puzzle = puzzle, attempt = sudokuSolo[player].attempt }
	elseif action == "setCell" then
		local r = type(payload.r) == "number" and math.floor(payload.r) or 0
		local c = type(payload.c) == "number" and math.floor(payload.c) or 0
		local n = type(payload.n) == "number" and math.floor(payload.n) or 0
		if r < 1 or r > 6 or c < 1 or c > 6 or n < 0 or n > 6 then
			return { ok = false, err = "That cell is off the board." }
		end
		local code = roomOf[player]
		local room = code and rooms[code]
		if room and room.kind == "sudoku" and room.puzzle and room.attempt then
			if room.puzzle[r][c] ~= 0 then
				return { ok = false, err = "That number is already printed." }
			end
			room.attempt[r][c] = n
			local other = room.host == player and room.guest or room.host
			if other then
				push(other, { type = "cell", r = r, c = c, n = n })
			end
			return { ok = true }
		end
		local solo = sudokuSolo[player]
		if not solo then
			return { ok = false, err = "Start a puzzle first." }
		end
		if solo.puzzle[r][c] ~= 0 then
			return { ok = false, err = "That number is already printed." }
		end
		solo.attempt[r][c] = n
		return { ok = true }
	elseif action == "checkSudoku" then
		local puzzle, attempt
		local code = roomOf[player]
		local room = code and rooms[code]
		if room and room.kind == "sudoku" and room.puzzle and room.attempt then
			puzzle, attempt = room.puzzle, room.attempt
		elseif sudokuSolo[player] then
			puzzle, attempt = sudokuSolo[player].puzzle, sudokuSolo[player].attempt
		end
		if not puzzle or not attempt then
			return { ok = false, err = "Start a puzzle first." }
		end
		local solved = MinigameRules.sudokuSolved(puzzle, copyPuzzle(puzzle, attempt))
		if solved then
			notify(player, "Sudoku complete ♡", "good")
		end
		return { ok = true, solved = solved }
	end
	return { ok = false, err = "Unknown action." }
end

local function onObbyTouch(hit: BasePart)
	local character = hit.Parent
	local player = character and Players:GetPlayerFromCharacter(character)
	if not player then
		local parentModel = character and character.Parent
		player = parentModel and Players:GetPlayerFromCharacter(parentModel)
	end
	if not player then
		return
	end
	local profile = profileOf(player)
	if not profile then
		return
	end
	if profile.data.obbyClaimed then
		return
	end
	if not allowed(player, "obby") then
		local now = os.clock()
		if (lastObbyNote[player] or 0) + 12 < now then
			lastObbyNote[player] = now
			notify(player, "The sky climb pays hearts when it is this hour's game. You can also unlock every game.")
		end
		return
	end
	profile.data.obbyClaimed = true
	profile.data.hearts += Config.OBBY_HEARTS
	DataService.markDirty(player)
	sync(player)
	notify(player, "You reached the sky! +5 hearts ♡", "good")
end

function MinigameService.start()
	task.spawn(function()
		local map = Workspace:WaitForChild("Map", 30)
		local top = map and map:FindFirstChild("ObbyTop", true)
		if top and top:IsA("BasePart") then
			top.Touched:Connect(onObbyTouch)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(5)
			if os.time() >= nextChange then
				local pick = currentId
				for _ = 1, 5 do
					local nextId = IDS[math.random(1, #IDS)]
					if nextId ~= currentId then
						pick = nextId
						break
					end
				end
				currentId = pick
				nextChange = os.time() + Config.MINIGAME_ROTATE_SECONDS
				for _, player in Players:GetPlayers() do
					sync(player)
					notify(player, "The plaza game is now " .. (MinigameRules.gameById(currentId) :: any).name .. ".")
				end
			end
		end
	end)
end

return MinigameService
