--!strict
--[[
	MinigameUI
	The plaza kiosk. One game is free each hour. Paying for MinigameChoice
	(once) opens any of them with no time limit.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local Catalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Catalog"))
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MinigameRules"))
local Kit = require(script.Parent.Kit)
local Window = require(script.Parent.Window)
local State = require(script.Parent.Parent.State)

local T = Kit.Theme
local MinigameUI = {}

local win = Window.new("MinigameUI", "Plaza games", Vector2.new(720, 560), T.lavender)
local body = win.body
local statusLabel = Kit.text({ Size = UDim2.new(1, 0, 0, 48), Text = "", TextSize = 16, FontFace = Kit.FontBody, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Parent = body })
local menu = Kit.new("Frame", { Position = UDim2.fromOffset(0, 52), Size = UDim2.new(1, 0, 1, -52), BackgroundTransparency = 1, Parent = body })
local play = Kit.new("Frame", { Position = UDim2.fromOffset(0, 52), Size = UDim2.new(1, 0, 1, -52), BackgroundTransparency = 1, Visible = false, Parent = body })
Kit.list(Enum.FillDirection.Vertical, 8).Parent = menu

local board: { any } = {}
local asksLeft = 5
local puzzle: { { number } }? = nil
local attempt: { { number } }? = nil
local friendCode = ""
local role = ""

local function clear(frame: Instance)
	for _, c in frame:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function showMenu()
	menu.Visible = true
	play.Visible = false
	clear(play)
end

local function clock(seconds: number): string
	local m = math.floor(seconds / 60)
	local s = seconds % 60
	return string.format("%d:%02d", m, s)
end

local function choicePrice(): string
	local prices = State.data.prices
	return (prices and prices.MinigameChoice) or "R$ 25"
end

local function ensureChoice(gameId: string): boolean
	local mini = State.data.minigame or {}
	if mini.id == gameId or State.data.minigameChoice == true then
		return true
	end
	local r = Net.call("PromptPremium", "MinigameChoice")
	if not r.ok then
		State.toast(r.err or ("Unlock every game for " .. choicePrice() .. "."), "warn")
	elseif r.studioTest then
		State.toast("Studio test: every plaza game is open for this visit.")
	end
	return false
end

function MinigameUI.refresh()
	local mini = State.data.minigame or {}
	local game = Rules.gameById(mini.id or "")
	local name = game and game.name or "a game"
	local choice = State.data.minigameChoice and " You can open any game." or ""
	statusLabel.Text = "This hour: " .. name .. "  ·  changes in " .. clock(mini.secondsLeft or 0) .. "." .. choice
end

local function button(parent: Instance, text: string, color: Color3, order: number, fn: () -> ())
	Kit.button({ Size = UDim2.new(1, -8, 0, 52), Text = text, TextSize = 18, BackgroundColor3 = color, LayoutOrder = order, Parent = parent }, fn)
end

local function renderGuess(hostPicking: boolean)
	clear(play)
	menu.Visible = false
	play.Visible = true
	Kit.list(Enum.FillDirection.Vertical, 6).Parent = play
	local title = hostPicking and "Hide a squishy. Your friend will guess." or ("Questions left: " .. tostring(asksLeft))
	Kit.text({ Size = UDim2.new(1, 0, 0, 28), Text = title .. (friendCode ~= "" and ("   code " .. friendCode) or ""), TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left, Parent = play })
	if not hostPicking then
		local row = 0
		for _, q in Rules.QUESTIONS do
			row += 1
			local id = q.id
			button(play, q.label, T.sky, row, function()
				local r = Net.call("MinigameAction", "ask", { question = id })
				if r.ok then
					asksLeft = r.asksLeft or asksLeft
					State.toast((r.answer and "Yes!" or "No.") .. "  " .. tostring(#(r.left or {})) .. " still possible")
					renderGuess(false)
				else
					State.toast(r.err or "Couldn't ask.", "warn")
				end
			end)
		end
	end
	local grid = Kit.new("Frame", { Size = UDim2.new(1, 0, 0, 220), BackgroundTransparency = 1, LayoutOrder = 20, Parent = play })
	local layout = Kit.list(Enum.FillDirection.Horizontal, 6)
	layout.Wraps = true
	layout.Parent = grid
	for index, suspect in board do
		local mold = Catalog.get("Molds", suspect.mold)
		local color = Catalog.get("Colors", suspect.color)
		local label = (mold and mold.name or suspect.mold) .. "\n" .. (color and color.name or "")
		local swatch = color and Color3.fromRGB(color.rgb[1], color.rgb[2], color.rgb[3]) or T.pink
		Kit.button({ Size = UDim2.fromOffset(150, 64), Text = label, TextSize = 14, BackgroundColor3 = swatch, Parent = grid }, function()
			if hostPicking then
				local r = Net.call("MinigameAction", "setSecret", { index = index })
				if r.ok then
					State.toast("Hidden. Hand your friend the questions.")
				else
					State.toast(r.err or "Couldn't hide it.", "warn")
				end
			else
				local r = Net.call("MinigameAction", "guess", { index = index })
				if r.ok then
					State.toast(r.won and ("Yes! +" .. Kit.formatCoins(r.prize or 0) .. " coins") or "Not that one.")
					showMenu()
				else
					State.toast(r.err or "Couldn't guess.", "warn")
				end
			end
		end)
	end
end

local function renderSudoku()
	clear(play)
	menu.Visible = false
	play.Visible = true
	Kit.text({ Size = UDim2.new(1, 0, 0, 24), Text = "Fill every row, column and 2×2 box with 1–4." .. (friendCode ~= "" and ("  code " .. friendCode) or ""), TextSize = 16, FontFace = Kit.FontBody, TextXAlignment = Enum.TextXAlignment.Left, Parent = play })
	if not puzzle or not attempt then
		return
	end
	for r = 1, 4 do
		for c = 1, 4 do
			local given = puzzle[r][c]
			local value = given ~= 0 and given or attempt[r][c]
			local text = value == 0 and "" or tostring(value)
			Kit.button({
				Position = UDim2.fromOffset((c - 1) * 78, 36 + (r - 1) * 64),
				Size = UDim2.fromOffset(70, 56),
				Text = text,
				TextSize = 28,
				BackgroundColor3 = given ~= 0 and T.pinkSoft or T.white,
				Parent = play,
			}, function()
				if given ~= 0 then
					return
				end
				local nextN = (attempt :: { { number } })[r][c] % 4 + 1
				local res = Net.call("MinigameAction", "setCell", { r = r, c = c, n = nextN })
				if res.ok then
					(attempt :: { { number } })[r][c] = nextN
					renderSudoku()
				end
			end)
		end
	end
	Kit.button({ Position = UDim2.fromOffset(340, 80), Size = UDim2.fromOffset(200, 48), Text = "Check", TextSize = 20, BackgroundColor3 = T.mint, Parent = play }, function()
		local r = Net.call("MinigameAction", "checkSudoku")
		State.toast(r.solved and "Solved ♡" or "Not yet — a row, column or box repeats.")
	end)
	Kit.button({ Position = UDim2.fromOffset(340, 140), Size = UDim2.fromOffset(200, 48), Text = "Back", TextSize = 20, BackgroundColor3 = T.lavender, Parent = play }, showMenu)
end

local function buildMenu()
	clear(menu)
	local order = 1
	for _, game in Rules.GAMES do
		local id = game.id
		local blurb = game.blurb
		local holder = Kit.new("Frame", { Size = UDim2.new(1, -8, 0, 88), BackgroundTransparency = 1, LayoutOrder = order, Parent = menu })
		order += 1
		Kit.text({ Size = UDim2.new(1, -180, 1, 0), Text = game.name .. "\n" .. blurb, TextSize = 15, FontFace = Kit.FontBody, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, Parent = holder })
		button(holder, "Play", T.pink, 1, function()
			if id == "obby" then
				if ensureChoice("obby") or (State.data.minigame and State.data.minigame.id == "obby") then
					State.toast(State.data.obbyClaimed and "You already took the 5 hearts from the sky." or "The climb wraps around the fountain. Touch the top.")
				end
				return
			end
			if not ensureChoice(id) and not (State.data.minigame and State.data.minigame.id == id) then
				return
			end
			if id == "guess" then
				local r = Net.call("MinigameAction", "startGuess", { stake = false })
				if r.ok then
					board = r.board or {}
					asksLeft = r.asksLeft or 5
					friendCode = ""
					role = "ai"
					renderGuess(false)
				else
					State.toast(r.err or "Couldn't start.", "warn")
				end
			else
				local r = Net.call("MinigameAction", "startSudoku")
				if r.ok then
					puzzle = r.puzzle
					attempt = r.attempt
					friendCode = ""
					renderSudoku()
				else
					State.toast(r.err or "Couldn't start.", "warn")
				end
			end
		end)
		holder:FindFirstChildWhichIsA("TextButton").Position = UDim2.new(1, -150, 0.5, -26)
		holder:FindFirstChildWhichIsA("TextButton").Size = UDim2.fromOffset(140, 52)
	end
	button(menu, "Guess Who for " .. tostring(Config.GUESS_STAKE) .. " coins (win " .. tostring(Config.GUESS_PRIZE) .. ")", T.lemon, 20, function()
		if not ensureChoice("guess") and not (State.data.minigame and State.data.minigame.id == "guess") then
			return
		end
		local r = Net.call("MinigameAction", "startGuess", { stake = true })
		if r.ok then
			board = r.board or {}
			asksLeft = 5
			friendCode = ""
			renderGuess(false)
		else
			State.toast(r.err or "Couldn't start.", "warn")
		end
	end)
	button(menu, "Play with a friend — make a code", T.lavender, 21, function()
		local kind = (State.data.minigame and State.data.minigame.id == "sudoku") and "sudoku" or "guess"
		if State.data.minigameChoice then
			kind = "guess"
		end
		local r = Net.call("MinigameAction", "createRoom", { kind = kind })
		if not r.ok then
			State.toast(r.err or "Couldn't open a table.", "warn")
			return
		end
		friendCode = r.code or ""
		role = "host"
		if r.kind == "sudoku" then
			puzzle = r.puzzle
			attempt = { { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 } }
			renderSudoku()
		else
			board = r.board or {}
			asksLeft = 5
			renderGuess(true)
		end
		State.toast("Code " .. friendCode .. " — your friend types it at the kiosk.")
	end)
	local codeBox = Kit.new("TextBox", {
		Size = UDim2.new(1, -8, 0, 44),
		BackgroundColor3 = T.white,
		PlaceholderText = "Friend's code",
		Text = "",
		TextSize = 20,
		FontFace = Kit.Font,
		TextColor3 = T.text,
		LayoutOrder = 22,
		ClearTextOnFocus = false,
		Parent = menu,
	})
	Kit.corner(12).Parent = codeBox
	button(menu, "Join that code", T.mint, 23, function()
		local r = Net.call("MinigameAction", "joinRoom", { code = codeBox.Text, stake = false })
		if not r.ok then
			State.toast(r.err or "Couldn't join.", "warn")
			return
		end
		friendCode = r.code or codeBox.Text
		role = "guest"
		if r.kind == "sudoku" then
			puzzle = r.puzzle
			attempt = r.attempt or { { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 } }
			renderSudoku()
		else
			board = r.board or {}
			asksLeft = 5
			renderGuess(false)
		end
	end)
	button(menu, "Unlock every game  " .. choicePrice(), T.lavenderDeep, 24, function()
		local r = Net.call("PromptPremium", "MinigameChoice")
		if not r.ok and r.err then
			State.toast(r.err, "warn")
		end
	end)
end

function MinigameUI.open()
	showMenu()
	buildMenu()
	MinigameUI.refresh()
	win.open()
end

Net.event("MinigamePush").OnClientEvent:Connect(function(payload)
	if type(payload) ~= "table" then
		return
	end
	if payload.type == "cell" and attempt and puzzle then
		attempt[payload.r][payload.c] = payload.n
		if play.Visible then
			renderSudoku()
		end
	elseif payload.type == "joined" then
		State.toast((payload.name or "A friend") .. " sat down at your table.")
	elseif payload.type == "secretSet" then
		State.toast("Your friend hid a squishy. Ask away.")
		if play.Visible then
			renderGuess(false)
		end
	elseif payload.type == "guessOver" then
		State.toast(payload.won and "They got it!" or "They missed.")
	elseif payload.type == "closed" then
		State.toast(payload.text or "The table closed.")
		showMenu()
	end
end)

State.Changed:Connect(function()
	if win.isOpen() then
		MinigameUI.refresh()
	end
end)

return MinigameUI
