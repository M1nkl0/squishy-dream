--!strict
-- Collection book and the heart shelf. A new mold pays 5 coins the first time it ships.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local Catalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Catalog"))
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Kit = require(script.Parent.Kit)
local Window = require(script.Parent.Window)
local State = require(script.Parent.Parent.State)

local T = Kit.Theme
local CollectionUI = {}

local win = Window.new("CollectionUI", "♡ Collection", Vector2.new(640, 520), T.pink)
local scroll = Kit.new("ScrollingFrame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	Parent = win.body,
})
Kit.list(Enum.FillDirection.Vertical, 8).Parent = scroll
local header = Kit.text({ Size = UDim2.new(1, -8, 0, 72), Text = "", TextSize = 16, FontFace = Kit.FontBody, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = 0, Parent = scroll })
local buy = Kit.button({ Size = UDim2.new(1, -8, 0, 48), Text = "Buy a shelf", TextSize = 20, BackgroundColor3 = T.pinkHot, LayoutOrder = 1, Visible = false, Parent = scroll }, function()
	local r = Net.call("BuyShelf")
	if r.ok then
		State.toast("Your shelf is up! Keep a squishy when you ship, then pick it up and squeeze it ♡")
	else
		State.toast(r.err or "Not yet.", "warn")
	end
	CollectionUI.refresh()
end)

local function row(order: number, title: string, owned: boolean)
	local color = owned and T.mint or T.white
	local line = Kit.panel({ Size = UDim2.new(1, -8, 0, 36), BackgroundColor3 = color, StrokeThickness = 2, Radius = 12, LayoutOrder = order, Parent = scroll })
	Kit.text({ Size = UDim2.fromScale(1, 1), Text = (owned and "✓  " or "·  ") .. title, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left, Parent = line })
	local pad = Kit.padding(10)
	pad.Parent = line
end

function CollectionUI.refresh()
	local s = State.data
	local hearts = s.hearts or 0
	local streak = s.perfectStreak or 0
	local collected = 0
	local book = s.collection or {}
	local molds = Catalog.shop("Molds")
	for _, mold in molds do
		if book[mold.id] then
			collected += 1
		end
	end
	header.Text = string.format(
		"Hearts %d    ·    perfect streak %d / %d\nCollected %d / %d molds. Each new shape pays %d coins.\nA shelf costs %d hearts and holds %d squishies you can carry.",
		hearts,
		streak % Config.PERFECTS_PER_HEART,
		Config.PERFECTS_PER_HEART,
		collected,
		#molds,
		Config.COLLECTION_COINS,
		Config.SHELF_HEART_COST,
		Config.SHELF_SLOTS
	)
	buy.Visible = s.shelfOwned ~= true
	buy.Text = "Buy a shelf  (" .. tostring(Config.SHELF_HEART_COST) .. " hearts)"
	for _, child in scroll:GetChildren() do
		if child:IsA("GuiObject") and child ~= header and child ~= buy then
			child:Destroy()
		end
	end
	for i, mold in molds do
		row(10 + i, mold.name, book[mold.id] == true)
	end
end

function CollectionUI.open()
	CollectionUI.refresh()
	win.open()
end

State.Changed:Connect(function()
	if win.isOpen() then
		CollectionUI.refresh()
	end
end)

return CollectionUI
