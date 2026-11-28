--!strict
--[[
	Hud – coins, workshop level, quick buttons, the "what's next" objective
	line, toast notifications, world labels above key stations, and the
	tutorial overlay.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local Client = script.Parent.Parent
local Kit = require(script.Parent.Kit)
local State = require(Client.State)
local Audio = require(Client.Audio)

local T = Kit.Theme
local Hud = {}

Hud.onTutorialDone = nil :: (() -> ())?

local gui = Kit.screen("Hud", 10)
gui.Enabled = false
Kit.attachAutoScale(gui)

-- coins + level -------------------------------------------------------------------
local topLeft = Kit.new("Frame", { Position = UDim2.fromOffset(16, 64), Size = UDim2.fromOffset(260, 110), BackgroundTransparency = 1, Parent = gui })
Kit.list(Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Left).Parent = topLeft
local coinPill = Kit.panel({ Size = UDim2.fromOffset(200, 50), BackgroundColor3 = T.cream, StrokeColor = T.lemonDeep, Radius = 25, LayoutOrder = 1, Parent = topLeft })
local coinIcon = Kit.new("Frame", { Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(34, 34), BackgroundColor3 = Color3.fromRGB(255, 214, 90), Parent = coinPill })
Kit.corner(17).Parent = coinIcon
Kit.stroke(T.lemonDeep, 3).Parent = coinIcon
Kit.text({ Size = UDim2.fromScale(1, 1), Text = "✿", TextSize = 20, TextColor3 = T.white, Parent = coinIcon })
local coinLabel = Kit.text({ Position = UDim2.fromOffset(50, 0), Size = UDim2.new(1, -58, 1, 0), Text = "0", TextSize = 26, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = T.lemonDeep, Parent = coinPill })
local levelPill = Kit.panel({ Size = UDim2.fromOffset(200, 38), BackgroundColor3 = T.cream, StrokeColor = T.lavender, Radius = 19, LayoutOrder = 2, Parent = topLeft })
local levelLabel = Kit.text({ Size = UDim2.fromScale(1, 1), Text = "Workshop Lv 1", TextSize = 18, TextColor3 = T.lavenderDeep, Parent = levelPill })
local saveWarn = Kit.text({ Size = UDim2.fromOffset(260, 22), Text = "⚠ progress not saving this visit", TextSize = 13, FontFace = Kit.FontBold, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = T.pinkHot, Visible = false, LayoutOrder = 3, Parent = topLeft })

-- side buttons ----------------------------------------------------------------------
local side = Kit.new("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(110, 460), BackgroundTransparency = 1, Parent = gui })
Kit.list(Enum.FillDirection.Vertical, 12, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = side
local callbacks: { [string]: () -> () } = {}
local function sideButton(name: string, text: string, color: Color3, order: number)
	Kit.button({ Name = name, Size = UDim2.fromOffset(104, 64), Text = text, TextSize = 17, BackgroundColor3 = color, Radius = 22, LayoutOrder = order, Parent = side }, function()
		local cb = callbacks[name]
		if cb then
			cb()
		end
	end)
end
sideButton("Shop", "🛠\nShop", T.lavender, 1)
sideButton("Book", "♡\nBook", T.pinkSoft, 2)
sideButton("Games", "🎲\nGames", T.sky, 3)
sideButton("Rewards", "🎁\nRewards", T.pink, 4)
sideButton("Settings", "⚙\nSettings", Color3.fromRGB(190, 200, 225), 5)

function Hud.onButton(name: string, cb: () -> ())
	callbacks[name] = cb
end

-- objective -----------------------------------------------------------------------------
local objective = Kit.panel({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18), Size = UDim2.fromOffset(560, 48), BackgroundColor3 = T.cream, BackgroundTransparency = 0.05, Radius = 24, Parent = gui })
local objectiveLabel = Kit.text({ Size = UDim2.fromScale(1, 1), Text = "", TextSize = 19, Parent = objective })

-- lift the objective above the Roblox hotbar while the player carries snacks
do
	local lp = Players.LocalPlayer
	local function hasTools(): boolean
		for _, holder in { lp:FindFirstChildOfClass("Backpack"), lp.Character } do
			if holder and holder:FindFirstChildOfClass("Tool") then
				return true
			end
		end
		return false
	end
	local function update()
		objective.Position = UDim2.new(0.5, 0, 1, hasTools() and -96 or -18)
	end
	local function watch(holder: Instance?)
		if holder then
			holder.ChildAdded:Connect(function()
				task.defer(update)
			end)
			holder.ChildRemoved:Connect(function()
				task.defer(update)
			end)
		end
	end
	task.spawn(function()
		watch(lp:WaitForChild("Backpack", 10))
		if lp.Character then
			watch(lp.Character)
		end
		update()
	end)
	lp.CharacterAdded:Connect(function(char)
		watch(char)
		task.defer(function()
			watch(lp:WaitForChild("Backpack", 10))
			update()
		end)
	end)
end

-- toasts (separate always-on layer) ---------------------------------------------------------
local toastGui = Kit.screen("Toasts", 90)
Kit.attachAutoScale(toastGui)
local toastHolder = Kit.new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 160), Size = UDim2.fromOffset(600, 300), BackgroundTransparency = 1, Parent = toastGui })
Kit.list(Enum.FillDirection.Vertical, 6).Parent = toastHolder

local toastCount = 0
local function toast(text: string, kind: string?)
	toastCount += 1
	local bg = kind == "warn" and T.pinkSoft or T.cream
	local stroke = kind == "warn" and T.pinkHot or T.pink
	local f = Kit.panel({ Size = UDim2.fromOffset(520, 46), BackgroundColor3 = bg, StrokeColor = stroke, StrokeThickness = 3, Radius = 23, LayoutOrder = toastCount, Parent = toastHolder })
	local label = Kit.text({ Size = UDim2.fromScale(1, 1), Text = text, TextSize = 18, Parent = f })
	Kit.popIn(f)
	task.delay(3.2, function()
		Kit.tween(f, 0.35, { BackgroundTransparency = 1 })
		Kit.tween(label, 0.35, { TextTransparency = 1 })
		local s = f:FindFirstChildOfClass("UIStroke")
		if s then
			Kit.tween(s, 0.35, { Transparency = 1 })
		end
		task.wait(0.4)
		f:Destroy()
	end)
	-- keep the stack short
	local children = {}
	for _, c in toastHolder:GetChildren() do
		if c:IsA("Frame") then
			table.insert(children, c)
		end
	end
	if #children > 4 then
		table.sort(children, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		children[1]:Destroy()
	end
end
State.Notified:Connect(toast)

-- coin change animation ------------------------------------------------------------------
local shownCoins: number? = nil
local function setCoins(n: number)
	if shownCoins == nil then
		shownCoins = n
		coinLabel.Text = Kit.formatCoins(n)
		return
	end
	local from = shownCoins :: number
	shownCoins = n
	if n > from then
		local plus = Kit.text({ AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(1, 8, 0.5, 0), Size = UDim2.fromOffset(120, 30), Text = "+" .. Kit.formatCoins(n - from), TextSize = 24, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = T.lemonDeep, Parent = coinPill })
		Kit.tween(plus, 1.2, { Position = UDim2.new(1, 8, 0.5, -30), TextTransparency = 1 })
		task.delay(1.3, function()
			plus:Destroy()
		end)
		Audio.play("Coins", 0.05)
	end
	-- count up/down smoothly
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < 0.6 and shownCoins == n do
			local a = (os.clock() - t0) / 0.6
			coinLabel.Text = Kit.formatCoins(from + (n - from) * a)
			task.wait()
		end
		if shownCoins == n then
			coinLabel.Text = Kit.formatCoins(n)
		end
	end)
	local s = coinPill:FindFirstChildOfClass("UIScale") or Kit.new("UIScale", { Parent = coinPill })
	s.Scale = 1.12
	Kit.tween(s, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
end

local function updateObjective()
	local s = State.data
	if not s.ready then
		objectiveLabel.Text = "Opening your shop…"
	elseif s.session then
		objectiveLabel.Text = "🧸 Finish " .. tostring(s.session.order.npc) .. "'s squishy at the Workbench"
	elseif (s.stats and s.stats.orders or 0) == 0 then
		objectiveLabel.Text = "📋 Walk to the PC desk in your shop and take Hana's first order"
	else
		local hearts = s.hearts or 0
		local streak = (s.perfectStreak or 0) % 5
		objectiveLabel.Text = "📋 Orders are on your PC  ·  ♡ " .. tostring(hearts) .. " hearts  ·  streak " .. tostring(streak) .. "/5"
	end
end

State.Changed:Connect(function(s)
	if s.ready then
		setCoins(s.coins or 0)
		levelLabel.Text = "Shop Lv " .. tostring(s.level or 1) .. "   ♡ " .. tostring(s.hearts or 0)
		saveWarn.Visible = s.canSave == false
	end
	updateObjective()
end)

function Hud.setVisible(v: boolean)
	gui.Enabled = v
end

local worldLabels: { BillboardGui } = {}
function Hud.setCrafting(v: boolean)
	gui.Enabled = not v
	for _, bb in worldLabels do
		bb.Enabled = not v
	end
end

Hud.toast = toast

-- world labels above stations ----------------------------------------------------------------
local function billboard(part: Instance?, text: string, color: Color3)
	if not part or not part:IsA("BasePart") then
		return
	end
	local bb = Kit.new("BillboardGui", { Name = "SD_Label", Size = UDim2.fromOffset(170, 44), StudsOffset = Vector3.new(0, 4.5, 0), AlwaysOnTop = true, MaxDistance = 70, LightInfluence = 0, Adornee = part, Parent = gui.Parent })
	local f = Kit.panel({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = T.cream, StrokeColor = color, StrokeThickness = 3, Radius = 22, Parent = bb })
	Kit.text({ Size = UDim2.fromScale(1, 1), Text = text, TextSize = 19, TextColor3 = T.text, Parent = f })
	table.insert(worldLabels, bb)
	return bb
end

function Hud.createWorldLabels()
	for _, bb in worldLabels do
		bb:Destroy()
	end
	table.clear(worldLabels)
	local map = Workspace:WaitForChild("Map", 30)
	if not map then
		return
	end
	local function find(path: { string }): Instance?
		local node: Instance? = map
		for _, n in path do
			node = node and node:FindFirstChild(n)
		end
		return node
	end
	local plotName = Players.LocalPlayer:GetAttribute("SD_Plot")
	local plots = map:FindFirstChild("Plots")
	local plot = plots and type(plotName) == "string" and plots:FindFirstChild(plotName)
	if plot then
		billboard(plot:FindFirstChild("InteractPoint", true), "📋 Orders", T.pinkHot)
		billboard(plot:FindFirstChild("PromptPoint", true), "🧸 Workbench", T.pink)
	end
	billboard(find({ "Gacha", "GiftMachine", "Prompt" }), "🎁 Daily Gift", T.pinkHot)
	billboard(find({ "Gacha", "PremiumKiosk", "Prompt" }), "💎 Premium Packs", T.lavender)
	billboard(find({ "Cafe", "SnackCounter", "PromptPoint" }), "🍡 Mochi & Tea", T.pink)
	local games = map:FindFirstChild("MinigameKiosk", true)
	billboard(games and games:FindFirstChild("Prompt", true), "🎲 Games", T.lavender)
end

-- tutorial -------------------------------------------------------------------------------------
local tutorialGui = Kit.screen("Tutorial", 70)
tutorialGui.Enabled = false
Kit.attachAutoScale(tutorialGui)
local tutPanel = Kit.panel({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(560, 300), Parent = tutorialGui })
local tutTitle = Kit.text({ Position = UDim2.fromOffset(20, 16), Size = UDim2.new(1, -40, 0, 40), Text = "", TextSize = 30, TextColor3 = T.pinkHot, Parent = tutPanel })
local tutBody = Kit.text({ Position = UDim2.fromOffset(28, 66), Size = UDim2.new(1, -56, 0, 140), Text = "", TextSize = 18, FontFace = Kit.FontBody, Parent = tutPanel })
local tutStep = Kit.text({ Position = UDim2.new(0, 20, 1, -40), Size = UDim2.fromOffset(100, 24), Text = "", TextSize = 16, TextColor3 = T.textSoft, TextXAlignment = Enum.TextXAlignment.Left, Parent = tutPanel })
local STEPS = {
	{ "Welcome to Squishy Dream ♡", "Customers order squishies on your shop's computer. Make them at the workbench, ship them, and earn coins to grow your cosy workshop." },
	{ "1 · Take an order", "Walk into <b>your shop</b> and press <b>E</b> (or tap) at the <b>PC desk</b>. You'll see what each customer wants and exactly what they'll pay." },
	{ "2 · Craft it", "At the workbench you choose everything: base, colour & scent → measure and stir → mold, press & demold → trim → coat & polish → decorate → wrap and <b>Ship</b>! ⭐ marks what the customer wished for." },
	{ "3 · Grow your shop", "Spend coins in the <b>Shop</b> on molds, materials and upgrades. New unlocks show up in your next order. The <b>café</b> and <b>rewards</b> are in the middle of the island, for everyone." },
	{ "Your progress is saved", "Coins, unlocks, hearts and your collection book are saved. If you leave before you ship, that order is let go." },
	{ "Your own shop", "You'll name your Squishy Dream shop next. Ten shops line the road. Five perfect orders in a row earn a heart, and ten hearts buy a shelf for the squishies you want to keep." },
}
local stepIndex = 1
local function showStep()
	local s = STEPS[stepIndex]
	tutTitle.Text = s[1]
	tutBody.Text = s[2]
	tutStep.Text = stepIndex .. " / " .. #STEPS
end
local nextBtn = Kit.button({ AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -20, 1, -16), Size = UDim2.fromOffset(170, 50), Text = "Next →", TextSize = 22, BackgroundColor3 = T.pinkHot, Parent = tutPanel })
nextBtn.Activated:Connect(function()
	if stepIndex < #STEPS then
		stepIndex += 1
		showStep()
		nextBtn.Text = stepIndex == #STEPS and "Let's go! ♡" or "Next →"
	else
		tutorialGui.Enabled = false
		task.spawn(Net.call, "FinishTutorial")
		if Hud.onTutorialDone then
			Hud.onTutorialDone()
		end
	end
end)

function Hud.showTutorial()
	stepIndex = 1
	showStep()
	nextBtn.Text = "Next →"
	tutorialGui.Enabled = true
	Kit.popIn(tutPanel)
end

-- upgrade decor in the main shop (local per player) -----------------------------------------
local ReplicatedStorageSvc = game:GetService("ReplicatedStorage")
local CameraController = require(Client.CameraController)
local Controls = require(Client.Controls)
local Fx = require(Client.Fx)

local decorHolders: { [number]: Instance } = {}
local decorParent: Instance? = nil
local shownLevel = 1
local previewing = false

-- Fill "PlushSpot" placeholders with free Creator Store squishy models.
local function populatePlushies(holder: Instance)
	local lib = ReplicatedStorageSvc:FindFirstChild("AssetLibrary")
	local sq = lib and lib:FindFirstChild("Squishies")
	if not sq then
		return
	end
	for _, spot in holder:GetDescendants() do
		if spot:IsA("BasePart") and spot.Name == "PlushSpot" and not spot:GetAttribute("Filled") then
			local name = spot:GetAttribute("Model")
			local src = type(name) == "string" and sq:FindFirstChild(name)
			if src then
				spot:SetAttribute("Filled", true)
				local m = src:Clone()
				local tint = spot.Color
				for _, d in m:GetDescendants() do
					if d:IsA("BasePart") then
						d.Anchored = true
						d.CanCollide = false
						d.CanQuery = false
						d.CanTouch = false
						d.CastShadow = false
						if d.Transparency < 0.95 then
							d.Transparency = 0
						end
						if d:GetAttribute("Role") == "Body" then
							local fm = d:FindFirstChildOfClass("SpecialMesh")
							if fm and d:GetAttribute("Tint") == "Vertex" then
								fm.VertexColor = Vector3.new(tint.R, tint.G, tint.B)
							else
								d.Color = tint
							end
						end
					end
				end
				local s = spot:GetAttribute("Scale")
				if type(s) == "number" then
					m:ScaleTo(m:GetScale() * s)
				end
				m:PivotTo(spot.CFrame)
				m.Parent = holder
			end
		end
	end
end

type DecorPack = { parent: Instance, levels: { [number]: Instance } }
local decorPacks: { [Instance]: DecorPack } = {}

local function capturePlots(): boolean
	local map = Workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	if not plots then
		return false
	end
	local mine = Players.LocalPlayer:GetAttribute("SD_Plot")
	for _, plot in plots:GetChildren() do
		if not decorPacks[plot] then
			local deco = plot:FindFirstChild("UpgradeDecor")
			if deco then
				local levels: { [number]: Instance } = {}
				for lvl = 2, 5 do
					local m = deco:FindFirstChild("Level" .. lvl)
					if m then
						levels[lvl] = m
						if plot.Name == mine then
							decorHolders[lvl] = m
							populatePlushies(m)
						end
					end
				end
				decorPacks[plot] = { parent = deco, levels = levels }
				if plot.Name == mine then
					decorParent = deco
				end
			end
		elseif plot.Name == mine then
			decorParent = decorPacks[plot].parent
			for lvl, m in decorPacks[plot].levels do
				decorHolders[lvl] = m
			end
		end
	end
	return decorParent ~= nil
end

local function showLevels(level: number)
	if not capturePlots() then
		return
	end
	local mine = Players.LocalPlayer:GetAttribute("SD_Plot")
	for plot, pack in decorPacks do
		local ownerLevel = plot:GetAttribute("OwnerLevel")
		local show = type(ownerLevel) == "number" and ownerLevel or 1
		if plot.Name == mine then
			show = level
		end
		for lvl, m in pack.levels do
			m.Parent = (lvl <= show) and pack.parent or nil
		end
	end
end

function Hud.applyDecor(level: number)
	shownLevel = level
	if not previewing then
		showLevels(level)
	end
end

local revealGui = Kit.screen("DecorReveal", 60)
revealGui.Enabled = false
Kit.attachAutoScale(revealGui)
local revealPanel = Kit.panel({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -40), Size = UDim2.fromOffset(560, 104), BackgroundColor3 = T.cream, Parent = revealGui })
local revealTitle = Kit.text({ Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -32, 0, 36), Text = "", TextSize = 28, TextColor3 = T.pinkHot, Parent = revealPanel })
local revealBody = Kit.text({ Position = UDim2.fromOffset(16, 46), Size = UDim2.new(1, -32, 0, 50), Text = "", TextSize = 16, FontFace = Kit.FontBody, Parent = revealPanel })

-- Fly the camera to the decor of `level`, show it for a moment, then return.
function Hud.showDecor(level: number, owned: boolean?)
	if previewing or not capturePlots() then
		return
	end
	local holder = decorHolders[level]
	local view = holder and holder:FindFirstChild("ViewPoint", true)
	if not holder or not view or not view:IsA("BasePart") then
		return
	end
	previewing = true
	local Catalog = require(ReplicatedStorageSvc:WaitForChild("Shared"):WaitForChild("Catalog"))
	local up = Catalog.getUpgrade(level)
	if owned then
		shownLevel = math.max(shownLevel, level)
	end
	local isPreview = level > shownLevel
	showLevels(math.max(level, shownLevel))
	Controls.lock("decor")
	gui.Enabled = false
	-- clean view: hide world labels and interaction prompts during the reveal
	local PPS = game:GetService("ProximityPromptService")
	local promptsWere = PPS.Enabled
	PPS.Enabled = false
	for _, bb in worldLabels do
		bb.Enabled = false
	end
	revealTitle.Text = (isPreview and "Preview: " or "✨ New: ") .. up.name
	revealBody.Text = up.decor .. (isPreview and ("\nUnlock it for " .. Kit.formatCoins(up.price) .. " coins in your shop.") or "")
	CameraController.focus(view.CFrame, 60, 1.3, false)
	revealGui.Enabled = true
	Kit.popIn(revealPanel)
	local focus = holder:FindFirstChild("Focus", true)
	if focus and focus:IsA("BasePart") then
		Fx.burst(focus.Position, Color3.fromRGB(255, 230, 245), 30)
	end
	Audio.play("Sparkle", 0.05)
	task.wait(3.2)
	revealGui.Enabled = false
	previewing = false
	showLevels(shownLevel)
	Controls.unlock("decor")
	gui.Enabled = true
	for _, bb in worldLabels do
		bb.Enabled = true
	end
	PPS.Enabled = promptsWere
	CameraController.toThirdPerson(1.2)
end

State.Changed:Connect(function(s)
	if s.ready then
		Hud.applyDecor(s.level or 1)
	end
end)

task.spawn(function()
	local map = Workspace:WaitForChild("Map", 30)
	local plots = map and map:WaitForChild("Plots", 30)
	if not plots then
		return
	end
	for _, plot in plots:GetChildren() do
		plot:GetAttributeChangedSignal("OwnerLevel"):Connect(function()
			if not previewing then
				showLevels(shownLevel)
			end
		end)
	end
end)

local _ = Players
return Hud
