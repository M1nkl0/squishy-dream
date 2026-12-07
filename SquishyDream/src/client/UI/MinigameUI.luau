--!strict
--[[
	MinigameUI
	The plaza kiosk. One game is free each hour. Paying for MinigameChoice
	(once) opens any of them with no time limit.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local Catalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Catalog"))
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MinigameRules"))
local Kit = require(script.Parent.Kit)
local Window = require(script.Parent.Window)
local State = require(script.Parent.Parent.State)

local T = Kit.Theme
local MinigameUI = {}

local win = Window.new("MinigameUI", "Plaza games", Vector2.new(860, 700), T.lavender)
local body = win.body
local statusLabel = Kit.text({ Size = UDim2.new(1, 0, 0, 48), Text = "", TextSize = 16, FontFace = Kit.FontBody, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Parent = body })
local menu = Kit.new("Frame", { Position = UDim2.fromOffset(0, 52), Size = UDim2.new(1, 0, 1, -52), BackgroundTransparency = 1, Parent = body })
local play = Kit.new("Frame", { Position = UDim2.fromOffset(0, 52), Size = UDim2.new(1, 0, 1, -52), BackgroundTransparency = 1, Visible = false, Parent = body })
Kit.list(Enum.FillDirection.Vertical, 8).Parent = menu

local board: { any } = {}
local faceUp: { [number]: boolean } = {}
local asksLeft = 3
local puzzle: { { number } }? = nil
local attempt: { { number } }? = nil
local friendCode = ""
local role = ""
local selectedR, selectedC = 1, 1
local undoStack: { { number } } = {}
local keyConn: RBXScriptConnection? = nil

local function cardCount(): number
	local cam = Workspace.CurrentCamera
	local width = cam and cam.ViewportSize.X or 1280
	return width < 800 and 16 or 24
end

local function resetFaces()
	faceUp = {}
	for i = 1, #board do
		faceUp[i] = true
	end
end

local function blankSix(): { { number } }
	return {
		{ 0, 0, 0, 0, 0, 0 },
		{ 0, 0, 0, 0, 0, 0 },
		{ 0, 0, 0, 0, 0, 0 },
		{ 0, 0, 0, 0, 0, 0 },
		{ 0, 0, 0, 0, 0, 0 },
		{ 0, 0, 0, 0, 0, 0 },
	}
end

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
	if keyConn then
		keyConn:Disconnect()
		keyConn = nil
	end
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
	if next(faceUp) == nil then
		resetFaces()
	end
	local title = hostPicking and "Pick the card your friend has to find." or ("Questions left: " .. tostring(asksLeft))
	Kit.text({
		Size = UDim2.new(1, -150, 0, 36),
		Text = title .. (friendCode ~= "" and ("   code " .. friendCode) or ""),
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = play,
	})
	local secret = Kit.panel({ Position = UDim2.new(1, -140, 0, 0), Size = UDim2.fromOffset(132, 72), Radius = 16, Parent = play })
	Kit.text({ Size = UDim2.fromScale(1, 1), Text = hostPicking and "You hide one" or "Secret", TextSize = 24, Parent = secret })
	local cols = #board > 16 and 6 or 4
	local grid = Kit.new("Frame", { Position = UDim2.fromOffset(0, 84), Size = UDim2.new(1, 0, 0, cols == 6 and 300 or 320), BackgroundTransparency = 1, Parent = play })
	local layout = Kit.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(cols == 6 and 120 or 150, 68),
		CellPadding = UDim2.fromOffset(8, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})
	local _ = layout
	for index, suspect in board do
		local up = hostPicking or faceUp[index] ~= false
		local mold = Catalog.get("Molds", suspect.mold)
		local color = Catalog.get("Colors", suspect.color)
		local label = up and ((mold and mold.name or suspect.mold) .. "\n" .. (color and color.name or "")) or ""
		local swatch = color and Color3.fromRGB(color.rgb[1], color.rgb[2], color.rgb[3]) or T.pink
		Kit.button({
			Size = UDim2.fromOffset(120, 64),
			Text = label,
			TextSize = 24,
			BackgroundColor3 = up and swatch or Color3.fromRGB(214, 186, 196),
			LayoutOrder = index,
			Parent = grid,
		}, function()
			if not up then
				return
			end
			if hostPicking then
				local r = Net.call("MinigameAction", "setSecret", { index = index })
				State.toast(r.ok and "Hidden. Hand your friend the questions." or (r.err or "Couldn't hide it."), r.ok and "good" or "warn")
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
	if not hostPicking then
		local questions = Kit.new("Frame", { Position = UDim2.new(0, 0, 1, -64), Size = UDim2.new(1, 0, 0, 56), BackgroundTransparency = 1, Parent = play })
		Kit.list(Enum.FillDirection.Horizontal, 8).Parent = questions
		for _, q in Rules.QUESTIONS do
			local id = q.id
			Kit.button({ Size = UDim2.fromOffset(230, 52), Text = q.label, TextSize = 24, BackgroundColor3 = T.sky, Parent = questions }, function()
				local r = Net.call("MinigameAction", "ask", { question = id })
				if r.ok then
					asksLeft = r.asksLeft or asksLeft
					local still = {}
					for _, idx in r.left or {} do
						still[idx] = true
					end
					for i = 1, #board do
						if not still[i] then
							faceUp[i] = false
						end
					end
					State.toast((r.answer and "Yes — those stay up." or "No — those flip down."))
					renderGuess(false)
				else
					State.toast(r.err or "Couldn't ask.", "warn")
				end
			end)
		end
	end
end

local function sameBox(r1: number, c1: number, r2: number, c2: number): boolean
	return math.floor((r1 - 1) / 2) == math.floor((r2 - 1) / 2) and math.floor((c1 - 1) / 3) == math.floor((c2 - 1) / 3)
end

local function renderSudoku()
	clear(play)
	menu.Visible = false
	play.Visible = true
	if keyConn then
		keyConn:Disconnect()
		keyConn = nil
	end
	Kit.text({
		Size = UDim2.new(1, 0, 0, 32),
		Text = "Each row, column and 2×3 box uses 1–6 once." .. (friendCode ~= "" and ("  code " .. friendCode) or ""),
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = play,
	})
	if not puzzle or not attempt then
		return
	end
	local grid = Kit.new("Frame", { Position = UDim2.fromOffset(8, 40), Size = UDim2.fromOffset(360, 360), BackgroundColor3 = T.creamDeep, Parent = play })
	Kit.corner(12).Parent = grid
	local function put(r: number, c: number, n: number)
		local given = puzzle[r][c]
		if given ~= 0 then
			return
		end
		local prev = attempt[r][c]
		table.insert(undoStack, { r, c, prev })
		local res = Net.call("MinigameAction", "setCell", { r = r, c = c, n = n })
		if res.ok then
			attempt[r][c] = n
			renderSudoku()
		end
	end
	for r = 1, 6 do
		for c = 1, 6 do
			local given = puzzle[r][c]
			local value = given ~= 0 and given or attempt[r][c]
			local merged = {}
			for rr = 1, 6 do
				merged[rr] = {}
				for cc = 1, 6 do
					merged[rr][cc] = puzzle[rr][cc] ~= 0 and puzzle[rr][cc] or attempt[rr][cc]
				end
			end
			local bad = value ~= 0 and Rules.sudokuConflict(merged, r, c)
			local lit = r == selectedR or c == selectedC or sameBox(r, c, selectedR, selectedC)
			local bg = T.white
			if given ~= 0 then
				bg = T.pinkSoft
			elseif bad then
				bg = Color3.fromRGB(240, 140, 150)
			elseif r == selectedR and c == selectedC then
				bg = T.lemon
			elseif lit then
				bg = Color3.fromRGB(255, 236, 214)
			end
			Kit.button({
				Position = UDim2.fromOffset((c - 1) * 58 + 6, (r - 1) * 58 + 6),
				Size = UDim2.fromOffset(52, 52),
				Text = value == 0 and "" or tostring(value),
				TextSize = 28,
				TextColor3 = given ~= 0 and T.text or Color3.fromRGB(70, 110, 170),
				BackgroundColor3 = bg,
				StrokeColor = Color3.fromRGB(90, 60, 70),
				Radius = 8,
				Parent = grid,
			}, function()
				selectedR, selectedC = r, c
				renderSudoku()
			end)
		end
	end
	local keys = Kit.new("Frame", { Position = UDim2.fromOffset(384, 40), Size = UDim2.fromOffset(420, 280), BackgroundTransparency = 1, Parent = play })
	Kit.new("UIGridLayout", { CellSize = UDim2.fromOffset(120, 52), CellPadding = UDim2.fromOffset(10, 10), Parent = keys })
	for n = 1, 6 do
		local digit = n
		Kit.button({ Text = tostring(digit), TextSize = 32, BackgroundColor3 = T.pink, Parent = keys }, function()
			put(selectedR, selectedC, digit)
		end)
	end
	Kit.button({ Text = "Erase", TextSize = 28, BackgroundColor3 = T.lavender, Parent = keys }, function()
		put(selectedR, selectedC, 0)
	end)
	Kit.button({ Text = "Undo", TextSize = 28, BackgroundColor3 = T.sky, Parent = keys }, function()
		local last = undoStack[#undoStack]
		if not last then
			return
		end
		table.remove(undoStack)
		local res = Net.call("MinigameAction", "setCell", { r = last[1], c = last[2], n = last[3] })
		if res.ok and attempt then
			attempt[last[1]][last[2]] = last[3]
			renderSudoku()
		end
	end)
	Kit.button({ Text = "Check", TextSize = 28, BackgroundColor3 = T.mint, Parent = keys }, function()
		local r = Net.call("MinigameAction", "checkSudoku")
		State.toast(r.solved and "Solved ♡" or "Not yet — a row, column or box repeats.")
	end)
	keyConn = UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not play.Visible then
			return
		end
		local key = input.KeyCode
		local digit = nil
		if key.Value >= Enum.KeyCode.One.Value and key.Value <= Enum.KeyCode.Six.Value then
			digit = key.Value - Enum.KeyCode.One.Value + 1
		elseif key.Value >= Enum.KeyCode.KeypadOne.Value and key.Value <= Enum.KeyCode.KeypadSix.Value then
			digit = key.Value - Enum.KeyCode.KeypadOne.Value + 1
		elseif key == Enum.KeyCode.Backspace or key == Enum.KeyCode.Delete or key == Enum.KeyCode.Zero then
			digit = 0
		end
		if digit ~= nil then
			put(selectedR, selectedC, digit)
		end
	end)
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
					State.toast(State.data.obbyClaimed and "You already took the 5 hearts from the sky." or "The sky climb is beside the road. Jump the pink pads and touch the top.")
				end
				return
			end
			if not ensureChoice(id) and not (State.data.minigame and State.data.minigame.id == id) then
				return
			end
			if id == "guess" then
				local r = Net.call("MinigameAction", "startGuess", { stake = false, count = cardCount() })
				if r.ok then
					board = r.board or {}
					asksLeft = r.asksLeft or 3
					friendCode = ""
					role = "ai"
					resetFaces()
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
		local r = Net.call("MinigameAction", "startGuess", { stake = true, count = cardCount() })
		if r.ok then
			board = r.board or {}
			asksLeft = 3
			friendCode = ""
			resetFaces()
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
			attempt = r.attempt or blankSix()
			renderSudoku()
		else
			board = r.board or {}
			asksLeft = 3
			resetFaces()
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
			attempt = r.attempt or blankSix()
			renderSudoku()
		else
			board = r.board or {}
			asksLeft = 3
			resetFaces()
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
