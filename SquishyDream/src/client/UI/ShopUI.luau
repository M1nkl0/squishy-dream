--!strict
--[[
	ShopUI – your supplies. Spend coins on upgrades, tools,
	molds, materials, coatings and decorations; browse optional premium packs
	(Robux). Prices and effects are always shown before buying.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local SquishyBuilder = require(Shared.SquishyBuilder)

local Client = script.Parent.Parent
local Kit = require(script.Parent.Kit)
local Window = require(script.Parent.Window)
local State = require(Client.State)
local Audio = require(Client.Audio)

local T = Kit.Theme
local ShopUI = {}

local win = Window.new("ShopUI", "🛠 Your Shop", Vector2.new(960, 580), T.lavender)
local tab = "Upgrades"
local busy = false
local showDecorCb: ((number, boolean?) -> ())? = nil

local tabs = Kit.new("Frame", { Size = UDim2.new(1, -210, 0, 46), BackgroundTransparency = 1, Parent = win.body })
Kit.list(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center).Parent = tabs
local coinsLabel = Kit.text({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(200, 46), Text = "", TextSize = 22, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = T.lemonDeep, Parent = win.body })
local content = Kit.new("ScrollingFrame", {
	Position = UDim2.fromOffset(0, 56),
	Size = UDim2.new(1, 0, 1, -56),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	ScrollBarImageColor3 = T.lavender,
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	Parent = win.body,
}) :: ScrollingFrame

local TAB_LIST: { { any } } = {
	{ "Upgrades", "Upgrades", 110 },
	{ "Tools", "Tools", 84 },
	{ "Molds", "Molds", 84 },
	{ "Materials", "Materials", 110 },
	{ "Coatings", "Coatings", 104 },
	{ "Decor", "Decor & Wraps", 140 },
	{ "Premium", "💎 Premium", 110 },
}

local DESCRIPTIONS: { [string]: string } = {
	whisk = "Mix 45% faster • airy whisking sound",
	springpress = "Press 50% faster • springy pink press",
	scissors = "Trim with fewer swipes • crisp snips",
	spoon = "The classic • gentle stirring",
	handpress = "Sturdy wooden press",
	knife = "Precise craft knife",
	cloth = "Soft cloth for polishing",
	silkbuffer = "Polish 50% faster • silky shine",
}

local CATEGORY_HINT: { [string]: string } = {
	Molds = "New squishy shape",
	Coatings = "New finish for your squishies",
	Scents = "New scent drop",
	Faces = "New face (for faceless molds)",
	Toppers = "New topper decoration",
	Wraps = "New gift wrapping",
	Textures = "New surface texture",
}

local render: () -> ()

local function packName(key: string): string
	for _, p in Config.PREMIUM_PACKS do
		if p.key == key then
			return p.name
		end
	end
	return "Premium pack"
end

local function buy(category: string, id: string)
	if busy then
		return
	end
	busy = true
	local r = Net.call("BuyItem", category, id)
	busy = false
	if r.ok then
		Audio.play("Coins", 0.05)
		local item = Catalog.get(category, id)
		if r.featured then
			State.toast("Unlocked " .. (item and item.name or id) .. "! A new order on your PC wishes for it ✨")
		else
			State.toast("Unlocked " .. (item and item.name or id) .. "! ♡")
		end
	else
		State.toast(r.err or "Couldn't buy that.", "warn")
	end
	render()
end

local function swatchFor(category: string, item: any): Color3?
	if category == "Coatings" and item.shell then
		return SquishyBuilder.rgb(item.shell.rgb)
	elseif (category == "Scents" or category == "Wraps") and item.rgb then
		return SquishyBuilder.rgb(item.rgb)
	end
	return nil
end

local function itemCard(parent: Instance, category: string, item: any, order: number)
	local ownedIt = State.owns(category, item.id)
	local card = Kit.panel({ Size = UDim2.fromOffset(200, 150), BackgroundColor3 = ownedIt and T.mint or T.white, StrokeColor = ownedIt and T.mintDeep or (item.premium and T.lavender or T.pinkSoft), StrokeThickness = 3, Radius = 18, LayoutOrder = order, Parent = parent })
	local swatchColor = swatchFor(category, item)
	if swatchColor then
		local sw = Kit.new("Frame", { Position = UDim2.fromOffset(12, 12), Size = UDim2.fromOffset(22, 22), BackgroundColor3 = swatchColor, Parent = card })
		Kit.corner(11).Parent = sw
	end
	Kit.text({ Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -24, 0, 30), Text = item.name, TextSize = 19, Parent = card })
	local desc = DESCRIPTIONS[item.id] or item.desc or CATEGORY_HINT[category] or ""
	if item.premium then
		desc = "Part of " .. packName(item.premium) .. " (Premium tab)"
	end
	Kit.text({ Position = UDim2.fromOffset(10, 40), Size = UDim2.new(1, -20, 0, 44), Text = desc, TextSize = 13, FontFace = Kit.FontBody, TextColor3 = T.textSoft, Parent = card })
	if ownedIt then
		Kit.text({ Position = UDim2.new(0, 0, 1, -48), Size = UDim2.new(1, 0, 0, 40), Text = "✓ Owned", TextSize = 20, TextColor3 = T.mintDeep, Parent = card })
	elseif item.premium then
		Kit.button({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.fromOffset(170, 42), Text = "💎 View pack", TextSize = 18, BackgroundColor3 = T.lavenderDeep, Parent = card }, function()
			tab = "Premium"
			render()
		end)
	else
		local affordable = (State.data.coins or 0) >= item.price
		local b = Kit.button({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.fromOffset(170, 42), Text = "Buy  " .. Kit.formatCoins(item.price) .. " coins", TextSize = 18, BackgroundColor3 = affordable and T.pinkHot or T.textSoft, Parent = card }, function()
			buy(category, item.id)
		end)
		if not affordable then
			b.Text = Kit.formatCoins(item.price) .. " coins needed"
		end
	end
end

local function header(text: string, order: number)
	Kit.text({ Size = UDim2.new(1, -16, 0, 30), Text = text, TextSize = 21, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = T.lavenderDeep, LayoutOrder = order, Parent = content })
end

local function grid(order: number): Frame
	local g = Kit.new("Frame", { Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = order, Parent = content })
	Kit.new("UIGridLayout", { CellSize = UDim2.fromOffset(200, 150), CellPadding = UDim2.fromOffset(12, 12), SortOrder = Enum.SortOrder.LayoutOrder, Parent = g })
	Kit.padding(4).Parent = g
	return g
end

local function categoryBlock(title: string, category: string, order: number)
	header(title, order)
	local g = grid(order + 1)
	for i, it in (Catalog :: any)[category] do
		if it.id ~= "none" then
			itemCard(g, category, it, i)
		end
	end
end

local function premiumBlock()
	local s = State.data
	Kit.text({ Size = UDim2.new(1, -16, 0, 44), Text = "Optional cosmetic packs bought with Robux. Everything you need to play – and every order – works without them. Prices are shown before buying and charged by Roblox.", TextSize = 14, FontFace = Kit.FontBody, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = T.textSoft, LayoutOrder = 1, Parent = content })
	for i, p in Config.PREMIUM_PACKS do
		local names = {}
		local allOwned = true
		for _, cat in Catalog.Categories do
			for _, it in (Catalog :: any)[cat] do
				if it.premium == p.key then
					table.insert(names, it.name)
					if not State.owns(cat, it.id) then
						allOwned = false
					end
				end
			end
		end
		local row = Kit.panel({ Size = UDim2.new(1, -16, 0, 104), BackgroundColor3 = allOwned and T.mint or T.cream, StrokeColor = allOwned and T.mintDeep or T.lavender, StrokeThickness = 3, Radius = 18, LayoutOrder = 10 + i, Parent = content })
		Kit.text({ Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -260, 0, 28), Text = "💎 " .. p.name, TextSize = 21, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = T.lavenderDeep, Parent = row })
		Kit.text({ Position = UDim2.fromOffset(16, 38), Size = UDim2.new(1, -260, 0, 58), Text = p.kind .. " • " .. table.concat(names, " + "), TextSize = 14, FontFace = Kit.FontBody, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = T.textSoft, Parent = row })
		local avail = (s.premiumAvailability and s.premiumAvailability[p.key]) or "off"
		local price = (s.prices and s.prices[p.key]) or "R$ —"
		if allOwned then
			Kit.text({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(220, 46), Text = "✓ Owned", TextSize = 20, TextColor3 = T.mintDeep, Parent = row })
		elseif avail == "off" then
			local b = Kit.button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(220, 48), Text = "Coming soon", TextSize = 17, BackgroundColor3 = T.textSoft, Parent = row })
			Kit.setEnabled(b, false)
		else
			local label = avail == "studio" and "Test in Studio (free)" or ("Buy  " .. price)
			Kit.button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(220, 48), Text = label, TextSize = 17, BackgroundColor3 = T.lavenderDeep, Parent = row }, function()
				if busy then
					return
				end
				busy = true
				local r = Net.call("PromptPremium", p.key)
				busy = false
				if not r.ok then
					State.toast(r.err or "Not available right now.", "warn")
				elseif r.studioTest then
					State.toast(r.msg or "[Studio test] Unlocked for this session.")
				end
			end)
		end
	end
end

local renderedTab: string? = nil
render = function()
	coinsLabel.Text = Kit.formatCoins(State.data.coins or 0) .. " coins"
	-- new tab → start at the top; same tab (e.g. after buying) → keep scroll
	local keep = (renderedTab == tab) and content.CanvasPosition or Vector2.zero
	renderedTab = tab
	for _, c in tabs:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	for i, tb in TAB_LIST do
		local sel = tb[1] == tab
		Kit.button({ Text = tb[2], Size = UDim2.fromOffset(tb[3], 40), TextSize = 16, BackgroundColor3 = sel and T.lavenderDeep or T.lavender, LayoutOrder = i, Parent = tabs }, function()
			tab = tb[1]
			render()
		end)
	end
	for _, c in content:GetChildren() do
		if c:IsA("GuiObject") or c:IsA("UIGridLayout") or c:IsA("UIListLayout") then
			c:Destroy()
		end
	end
	Kit.list(Enum.FillDirection.Vertical, 10, Enum.HorizontalAlignment.Center).Parent = content
	if tab == "Upgrades" then
		Kit.text({ Size = UDim2.new(1, -16, 0, 26), Text = "Upgrades decorate <b>your shop</b> and raise order pay.", TextSize = 15, FontFace = Kit.FontBody, TextColor3 = T.textSoft, LayoutOrder = 0, Parent = content })
		local level = State.data.level or 1
		for _, up in Catalog.Upgrades do
			local reached = up.level <= level
			local isNext = up.level == level + 1
			local row = Kit.panel({ Size = UDim2.new(1, -16, 0, 84), BackgroundColor3 = reached and T.mint or T.white, StrokeColor = reached and T.mintDeep or (isNext and T.pinkHot or T.pinkSoft), StrokeThickness = isNext and 4 or 2, Radius = 18, LayoutOrder = up.level, Parent = content })
			Kit.text({ Position = UDim2.fromOffset(16, 6), Size = UDim2.new(1, -380, 0, 28), Text = "Lv " .. up.level .. " • " .. up.name, TextSize = 21, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
			Kit.text({ Position = UDim2.fromOffset(16, 34), Size = UDim2.new(1, -380, 0, 44), Text = up.decor .. string.format("\nOrder pay ×%.2f • %d order offers", up.payMult, up.offers), TextSize = 13, FontFace = Kit.FontBody, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = T.textSoft, Parent = row })
			if up.level > 1 then
				Kit.button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -230, 0.5, 0), Size = UDim2.fromOffset(130, 44), Text = reached and "👀 Show me" or "👀 Preview", TextSize = 16, BackgroundColor3 = T.sky, Parent = row }, function()
					if showDecorCb then
						win.close()
						showDecorCb(up.level)
					end
				end)
			end
			if reached then
				Kit.text({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -20, 0.5, 0), Size = UDim2.fromOffset(190, 40), Text = "✓ Done", TextSize = 20, TextColor3 = T.mintDeep, Parent = row })
			elseif isNext then
				local affordable = (State.data.coins or 0) >= up.price
				Kit.button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(200, 48), Text = "Upgrade  " .. Kit.formatCoins(up.price) .. " coins", TextSize = 18, BackgroundColor3 = affordable and T.pinkHot or T.textSoft, Parent = row }, function()
					if busy then
						return
					end
					busy = true
					local r = Net.call("BuyUpgrade")
					busy = false
					if r.ok then
						Audio.play("Coins", 0.05)
						State.toast("Workshop upgraded to Lv " .. tostring(r.level) .. "! ✨")
						if showDecorCb then
							win.close()
							showDecorCb(r.level, true)
						end
					else
						State.toast(r.err or "Couldn't upgrade.", "warn")
						render()
					end
				end)
			else
				Kit.text({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -20, 0.5, 0), Size = UDim2.fromOffset(190, 40), Text = Kit.formatCoins(up.price) .. " coins", TextSize = 18, TextColor3 = T.textSoft, Parent = row })
			end
		end
	elseif tab == "Tools" then
		categoryBlock("Tools", "Tools", 1)
	elseif tab == "Molds" then
		categoryBlock("Molds", "Molds", 1)
	elseif tab == "Materials" then
		categoryBlock("Bases", "Bases", 1)
		categoryBlock("Textures", "Textures", 3)
		categoryBlock("Scents", "Scents", 5)
	elseif tab == "Coatings" then
		categoryBlock("Coatings", "Coatings", 1)
	elseif tab == "Decor" then
		categoryBlock("Faces", "Faces", 1)
		categoryBlock("Toppers", "Toppers", 3)
		categoryBlock("Gift wrapping", "Wraps", 5)
	elseif tab == "Premium" then
		premiumBlock()
	end
	content.CanvasPosition = keep
	if keep.Y > 0 then
		task.defer(function()
			content.CanvasPosition = keep
		end)
	end
end

State.Changed:Connect(function()
	if win.isOpen() then
		render()
	end
end)

function ShopUI.onShowDecor(cb: (number, boolean?) -> ())
	showDecorCb = cb
end

function ShopUI.open(startTab: string?)
	if startTab then
		tab = startTab
	end
	renderedTab = nil
	render()
	win.open()
end

function ShopUI.close()
	win.close()
end

return ShopUI
