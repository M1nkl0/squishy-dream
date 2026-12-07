--!strict
--[[
	CraftUI – the on-screen layer for a crafting session:
	stage tracker, instruction + progress, order card (★ wishes), picker panel
	(free choice; ★ marks what the customer wished for; locked items can be
	previewed), action buttons, touch-only hold button, measuring gauge and
	leave confirmation.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Catalog)
local Kit = require(script.Parent.Parent.UI.Kit)
local Pointer = require(script.Parent.Parent.Pointer)

local T = Kit.Theme
local CraftUI = {}

local STAR = "⭐"
CraftUI.STAR = STAR

export type UI = {
	gui: ScreenGui,
	tracker: { [string]: Frame },
	instruction: TextLabel,
	sub: TextLabel,
	progressBar: Frame,
	progressFill: Frame,
	picker: Frame,
	pickerBody: ScrollingFrame,
	pickerTitle: TextLabel,
	pickerInfo: TextLabel,
	actionRow: Frame,
	holdButton: TextButton,
	orderCard: Frame,
	wishLabel: TextLabel,
	leave: TextButton,
	banner: TextLabel,
	gauge: Frame,
	gaugeFill: Frame,
	gaugeBand: Frame,
}

local STAGE_LABELS = {
	{ "Base", "Base" },
	{ "Mix", "Mix" },
	{ "Mold", "Mold" },
	{ "Trim", "Trim" },
	{ "Coat", "Coat" },
	{ "Decorate", "Decorate" },
	{ "Finished", "Pack & Ship" },
}

-- "Shape: ★ Bear" lines for every wish on the order.
local function wishLines(order: any, choices: any?): { string }
	local lines = {}
	for _, w in Catalog.WishFields do
		local id = order[w.field]
		if type(id) == "string" then
			local item = Catalog.get(w.cat, id)
			local mark = ""
			if choices then
				local chosen: any = choices[w.field]
				if w.field == "color" then
					local c = choices.color
					chosen = (type(c) == "table" and c.kind == "palette") and c.id or nil
				end
				if chosen ~= nil then
					mark = chosen == id and '  <font color="#60A050">✓</font>' or '  <font color="#C0607A">✗</font>'
				end
			end
			table.insert(lines, w.label .. ": " .. STAR .. " <b>" .. (item and item.name or id) .. "</b>" .. mark)
		end
	end
	if #lines == 0 then
		table.insert(lines, "<i>Anything you like ♡</i>")
	end
	return lines
end
CraftUI.wishLines = wishLines

function CraftUI.build(order: any, onLeave: () -> ()): UI
	local gui = Kit.screen("Crafting", 20)
	Kit.attachAutoScale(gui)

	-- stage tracker ----------------------------------------------------------
	local trackerFrame = Kit.new("Frame", {
		Name = "Tracker",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14),
		Size = UDim2.fromOffset(820, 38),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Kit.list(Enum.FillDirection.Horizontal, 5, Enum.HorizontalAlignment.Center).Parent = trackerFrame
	local tracker = {}
	for i, s in STAGE_LABELS do
		local pill = Kit.panel({
			Name = s[1],
			Size = UDim2.fromOffset(i == #STAGE_LABELS and 130 or (s[1] == "Decorate" and 108 or 92), 34),
			BackgroundColor3 = T.cream,
			StrokeThickness = 2,
			Radius = 17,
			LayoutOrder = i,
			Parent = trackerFrame,
		})
		Kit.text({ Size = UDim2.fromScale(1, 1), Text = s[2], TextSize = 16, TextColor3 = T.textSoft, Parent = pill })
		tracker[s[1]] = pill
	end

	-- instruction + progress -----------------------------------------------------
	local instr = Kit.panel({
		Name = "Instruction",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 58),
		Size = UDim2.fromOffset(560, 92),
		BackgroundColor3 = T.cream,
		BackgroundTransparency = 0.05,
		Parent = gui,
	})
	local instruction = Kit.text({ Name = "Main", Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -32, 0, 30), Text = "", TextSize = 23, TextColor3 = T.pinkHot, Parent = instr })
	local sub = Kit.text({ Name = "Sub", Position = UDim2.fromOffset(16, 38), Size = UDim2.new(1, -32, 0, 22), Text = "", TextSize = 15, FontFace = Kit.FontBody, TextColor3 = T.text, Parent = instr })
	local bar = Kit.new("Frame", { Name = "Progress", Position = UDim2.new(0, 16, 0, 66), Size = UDim2.new(1, -32, 0, 14), BackgroundColor3 = T.lemon, Parent = instr })
	Kit.corner(7).Parent = bar
	Kit.stroke(T.pink, 2).Parent = bar
	local fill = Kit.new("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = T.sky, Parent = bar })
	Kit.corner(7).Parent = fill

	-- order card (left) --------------------------------------------------------------
	local card = Kit.panel({
		Name = "OrderCard",
		Position = UDim2.new(0, 16, 0, 176),
		Size = UDim2.fromOffset(280, 400),
		BackgroundColor3 = T.cream,
		Parent = gui,
	})
	Kit.text({ Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 32), Text = "Order for " .. tostring(order.npc), TextSize = 24, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = T.pinkHot, Parent = card })
	Kit.text({ Position = UDim2.fromOffset(14, 44), Size = UDim2.new(1, -28, 0, 56), Text = "“" .. tostring(order.message) .. "”", TextSize = 24, FontFace = Kit.FontBody, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = T.textSoft, Parent = card })
	local wishScroll = Kit.new("ScrollingFrame", {
		Name = "Wishes",
		Position = UDim2.fromOffset(14, 108),
		Size = UDim2.new(1, -28, 1, -188),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = T.pink,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = card,
	})
	local wishLabel = Kit.text({ Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = table.concat(wishLines(order), "\n"), TextSize = 24, FontFace = Kit.FontBody, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = T.text, Parent = wishScroll })
	Kit.text({ AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 14, 1, -12), Size = UDim2.new(1, -28, 0, 56), Text = "Pays <b>" .. Kit.formatCoins(order.payment) .. " coins</b>\n<font size=\"24\">with every " .. STAR .. " wish followed</font>", TextSize = 24, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = T.lemonDeep, Parent = card })

	-- picker (right) ----------------------------------------------------------------------
	local picker = Kit.panel({
		Name = "Picker",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 160),
		Size = UDim2.fromOffset(340, 430),
		BackgroundColor3 = T.cream,
		Visible = false,
		Parent = gui,
	})
	local pickerTitle = Kit.text({ Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 30), Text = "", TextSize = 22, TextColor3 = T.pinkHot, Parent = picker })
	local body = Kit.new("ScrollingFrame", {
		Name = "Body",
		Position = UDim2.fromOffset(10, 42),
		Size = UDim2.new(1, -20, 1, -132),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = T.pink,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = picker,
	}) :: ScrollingFrame
	Kit.list(Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Center).Parent = body
	local info = Kit.text({ Name = "Info", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -8), Size = UDim2.new(1, -24, 0, 72), Text = "", TextSize = 24, FontFace = Kit.FontBody, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = T.textSoft, Parent = picker })

	-- action row (bottom centre) ------------------------------------------------------------
	local actionRow = Kit.new("Frame", {
		Name = "Actions",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -24),
		Size = UDim2.fromOffset(760, 64),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Kit.list(Enum.FillDirection.Horizontal, 14, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center).Parent = actionRow

	-- big hold button: only ever shown to touch players (mouse/keyboard hold LMB or Space)
	local hold = Kit.button({
		Name = "Hold",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -30, 1, -110),
		Size = UDim2.fromOffset(150, 150),
		Text = "HOLD",
		TextSize = 30,
		BackgroundColor3 = T.pink,
		Radius = 75,
		Visible = false,
		Parent = gui,
	})
	hold.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			Pointer.press()
		end
	end)
	hold.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			Pointer.holdOverride = false
		end
	end)
	hold.MouseLeave:Connect(function()
		if not UserInputService.TouchEnabled then
			Pointer.holdOverride = false
		end
	end)

	-- measuring gauge (vertical, left of centre) ------------------------------------------
	local gauge = Kit.panel({
		Name = "Gauge",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, -330, 0.56, 0),
		Size = UDim2.fromOffset(46, 260),
		BackgroundColor3 = T.white,
		StrokeThickness = 3,
		Radius = 20,
		Visible = false,
		Parent = gui,
	})
	local band = Kit.new("Frame", { Name = "Band", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 4, 0.7, 0), Size = UDim2.new(1, -8, 0.12, 0), BackgroundColor3 = T.mint, BackgroundTransparency = 0.1, ZIndex = 2, Parent = gauge })
	Kit.corner(8).Parent = band
	Kit.stroke(T.mintDeep, 2).Parent = band
	local gfill = Kit.new("Frame", { Name = "Fill", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 8, 1, -6), Size = UDim2.new(1, -16, 0, 0), BackgroundColor3 = T.sky, ZIndex = 3, Parent = gauge })
	Kit.corner(8).Parent = gfill
	Kit.text({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -4), Size = UDim2.fromOffset(120, 22), Text = "Fill line", TextSize = 15, TextColor3 = T.mintDeep, Parent = gauge })

	-- leave button + confirm ------------------------------------------------------------------
	local confirm = Kit.panel({
		Name = "Confirm",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(420, 190),
		Visible = false,
		ZIndex = 10,
		Parent = gui,
	})
	Kit.text({ Position = UDim2.fromOffset(20, 16), Size = UDim2.new(1, -40, 0, 70), Text = "Leave this order?\n<font size=\"16\">It goes back to your PC list – no penalty.</font>", TextSize = 24, ZIndex = 10, Parent = confirm })
	local row = Kit.new("Frame", { Position = UDim2.new(0, 0, 1, -76), Size = UDim2.new(1, 0, 0, 60), BackgroundTransparency = 1, ZIndex = 10, Parent = confirm })
	Kit.list(Enum.FillDirection.Horizontal, 14, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center).Parent = row
	Kit.button({ Text = "Keep crafting", Size = UDim2.fromOffset(170, 50), BackgroundColor3 = T.lavender, ZIndex = 10, Parent = row }, function()
		confirm.Visible = false
	end)
	Kit.button({ Text = "Leave", Size = UDim2.fromOffset(140, 50), BackgroundColor3 = T.pinkHot, ZIndex = 10, Parent = row }, function()
		confirm.Visible = false
		onLeave()
	end)
	local leave = Kit.button({
		Name = "Leave",
		Position = UDim2.fromOffset(16, 120),
		Size = UDim2.fromOffset(120, 44),
		Text = "X  Leave",
		TextSize = 19,
		BackgroundColor3 = T.lavender,
		Parent = gui,
	}, function()
		Kit.popIn(confirm)
	end)

	local banner = Kit.text({
		Name = "Banner",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.36),
		Size = UDim2.fromOffset(640, 80),
		Text = "",
		TextSize = 52,
		TextColor3 = T.white,
		Visible = false,
		Parent = gui,
	})
	Kit.new("UIStroke", { Color = T.pinkHot, Thickness = 4, Parent = banner })

	return {
		gui = gui,
		tracker = tracker,
		instruction = instruction,
		sub = sub,
		progressBar = bar,
		progressFill = fill,
		picker = picker,
		pickerBody = body,
		pickerTitle = pickerTitle,
		pickerInfo = info,
		actionRow = actionRow,
		holdButton = hold,
		orderCard = card,
		wishLabel = wishLabel,
		leave = leave,
		banner = banner,
		gauge = gauge,
		gaugeFill = gfill,
		gaugeBand = band,
	}
end

function CraftUI.setStage(ui: UI, stage: string)
	local reached = true
	for _, s in STAGE_LABELS do
		local pill = ui.tracker[s[1]]
		local label = pill:FindFirstChildOfClass("TextLabel") :: TextLabel
		local stroke = pill:FindFirstChildOfClass("UIStroke") :: UIStroke
		if s[1] == stage then
			pill.BackgroundColor3 = T.pink
			label.TextColor3 = T.white
			stroke.Color = T.pinkHot
			reached = false
		elseif reached then
			pill.BackgroundColor3 = T.mint
			label.TextColor3 = T.mintDeep
			stroke.Color = T.mintDeep
		else
			pill.BackgroundColor3 = T.cream
			label.TextColor3 = T.textSoft
			stroke.Color = T.pink
		end
	end
end

function CraftUI.updateWishes(ui: UI, order: any, choices: any)
	ui.wishLabel.Text = table.concat(wishLines(order, choices), "\n")
end

function CraftUI.setInstruction(ui: UI, main: string, sub: string?, progress: number?)
	ui.instruction.Text = main
	ui.sub.Text = sub or ""
	if progress then
		ui.progressBar.Visible = true
		ui.progressFill.Size = UDim2.fromScale(math.clamp(progress, 0, 1), 1)
	else
		ui.progressBar.Visible = false
	end
end

function CraftUI.setProgress(ui: UI, progress: number)
	ui.progressBar.Visible = true
	ui.progressFill.Size = UDim2.fromScale(math.clamp(progress, 0, 1), 1)
end

-- Measuring gauge: band = { lo, hi } (0..1), fill 0..1.
function CraftUI.showGauge(ui: UI, visible: boolean, lo: number?, hi: number?)
	ui.gauge.Visible = visible
	if lo and hi then
		ui.gaugeBand.Position = UDim2.new(0, 4, 1 - lo, -4)
		ui.gaugeBand.Size = UDim2.new(1, -8, hi - lo, 0)
	end
end

function CraftUI.setGauge(ui: UI, fill: number, inBand: boolean)
	ui.gaugeFill.Size = UDim2.new(1, -16, math.clamp(fill, 0, 1), -12 * math.clamp(fill, 0, 1))
	ui.gaugeFill.BackgroundColor3 = inBand and T.mint or (fill > 0 and T.sky or T.sky)
end

function CraftUI.clearActions(ui: UI)
	for _, c in ui.actionRow:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

function CraftUI.action(ui: UI, text: string, color: Color3?, onClick: () -> ()): TextButton
	return Kit.button({ Text = text, Size = UDim2.fromOffset(250, 58), TextSize = 23, BackgroundColor3 = color or T.pinkHot, Parent = ui.actionRow }, onClick)
end

function CraftUI.clearPicker(ui: UI)
	for _, c in ui.pickerBody:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	ui.pickerInfo.Text = ""
end

function CraftUI.section(ui: UI, title: string, order: number): Frame
	local sec = Kit.new("Frame", { Name = title, Size = UDim2.new(1, -4, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = order, Parent = ui.pickerBody })
	Kit.text({ Size = UDim2.new(1, 0, 0, 32), Text = title, TextSize = 24, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = T.text, LayoutOrder = 0, Parent = sec })
	Kit.list(Enum.FillDirection.Vertical, 4, Enum.HorizontalAlignment.Left).Parent = sec
	local grid = Kit.new("Frame", { Name = "Grid", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 1, Parent = sec })
	Kit.new("UIGridLayout", { CellSize = UDim2.fromOffset(150, 108), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	return grid
end

function CraftUI.note(ui: UI, text: string, order: number)
	Kit.text({ Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = text, TextSize = 24, FontFace = Kit.FontBody, TextColor3 = T.textSoft, LayoutOrder = order, Parent = ui.pickerBody })
end

export type CardState = string -- "selected" | "available" | "locked" | "lockedSelected"

--[[
	A selectable option card. `wished` adds a ★ after the name (the customer's
	wish). Locked cards stay clickable so the player can preview them; `tag`
	shows the price / premium note.
]]
function CraftUI.card(grid: Frame, label: string, swatch: Color3?, state: CardState, tag: string?, order: number, onClick: () -> (), wished: boolean?): TextButton
	local b = Kit.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = T.white,
		ClipsDescendants = true,
		LayoutOrder = order,
		Parent = grid,
	}) :: TextButton
	Kit.corner(12).Parent = b
	local stroke = Kit.stroke(T.pinkSoft, 2)
	stroke.Parent = b
	if swatch then
		local sw = Kit.new("Frame", { Position = UDim2.fromOffset(8, 6), Size = UDim2.fromOffset(20, 20), BackgroundColor3 = swatch, Parent = b })
		Kit.corner(10).Parent = sw
		Kit.stroke(T.white, 2).Parent = sw
	end
	Kit.text({ Position = UDim2.fromOffset(6, 28), Size = UDim2.new(1, -12, 0, 48), Text = label .. (wished and (" " .. STAR) or ""), TextSize = 24, TextYAlignment = Enum.TextYAlignment.Top, Parent = b })
	local tagLabel = Kit.text({ Position = UDim2.new(0, 6, 1, -32), Size = UDim2.new(1, -12, 0, 28), Text = tag or "", TextSize = 24, FontFace = Kit.FontBold, TextColor3 = T.textSoft, Parent = b })
	local locked = state == "locked" or state == "lockedSelected"
	if locked then
		b.BackgroundColor3 = Color3.fromRGB(242, 238, 240)
		tagLabel.TextColor3 = T.lavenderDeep
	end
	if state == "selected" or state == "lockedSelected" then
		stroke.Color = locked and T.lavenderDeep or T.pinkHot
		stroke.Thickness = 4
		b.BackgroundColor3 = locked and Color3.fromRGB(236, 226, 250) or T.pinkSoft
	end
	b.Activated:Connect(onClick)
	return b
end

function CraftUI.flashBanner(ui: UI, text: string, duration: number?)
	ui.banner.Text = text
	ui.banner.TextTransparency = 1
	ui.banner.Visible = true
	Kit.tween(ui.banner, 0.25, { TextTransparency = 0 })
	local stroke = ui.banner:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Transparency = 0
	end
	task.delay(duration or 1.4, function()
		if ui.banner.Parent then
			Kit.tween(ui.banner, 0.4, { TextTransparency = 1 })
			if stroke then
				Kit.tween(stroke, 0.4, { Transparency = 1 })
			end
		end
	end)
end

function CraftUI.destroy(ui: UI)
	ui.gui:Destroy()
end

return CraftUI
