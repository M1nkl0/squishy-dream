--!strict
--[[
	PcUI – the order computer ("My Shop"). Shows NPC orders with a 3D preview
	of the requested squishy and the exact payment, before the player accepts.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Catalog)
local Net = require(Shared.Net)
local SquishyBuilder = require(Shared.SquishyBuilder)

local Client = script.Parent.Parent
local Kit = require(script.Parent.Kit)
local Window = require(script.Parent.Window)
local State = require(Client.State)
local CameraController = require(Client.CameraController)
local CraftingController = require(Client.Crafting.CraftingController)
local Fx = require(Client.Fx)
local Controls = require(Client.Controls)

local T = Kit.Theme
local PcUI = {}

local win = Window.new("PcUI", "♡ My Shop – Orders", Vector2.new(900, 540))
local selectedId: string? = nil
local busy = false
local transitioningToBench = false
local previewConn: RBXScriptConnection? = nil

-- layout
local list = Kit.new("ScrollingFrame", {
	Name = "List",
	Size = UDim2.new(0, 330, 1, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	ScrollBarImageColor3 = T.pink,
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	Parent = win.body,
}) :: ScrollingFrame
Kit.list(Enum.FillDirection.Vertical, 10, Enum.HorizontalAlignment.Center).Parent = list
Kit.padding(4).Parent = list

local detail = Kit.panel({ Name = "Detail", Position = UDim2.fromOffset(346, 0), Size = UDim2.new(1, -346, 1, 0), BackgroundColor3 = T.white, StrokeThickness = 3, Parent = win.body })
local viewport = Kit.new("ViewportFrame", {
	Name = "Preview",
	Position = UDim2.fromOffset(14, 14),
	Size = UDim2.fromOffset(220, 220),
	BackgroundColor3 = T.pinkSoft,
	Ambient = Color3.fromRGB(200, 190, 200),
	LightColor = Color3.fromRGB(255, 245, 245),
	LightDirection = Vector3.new(-1, -1, -1),
	Parent = detail,
}) :: ViewportFrame
Kit.corner(18).Parent = viewport
local vpCam = Instance.new("Camera")
vpCam.FieldOfView = 40
vpCam.Parent = viewport
viewport.CurrentCamera = vpCam
vpCam.CFrame = CFrame.lookAt(Vector3.new(0, 1.6, 5.2), Vector3.new(0, 0.95, 0))

local column = Kit.new("Frame", {
	Name = "Copy",
	Position = UDim2.fromOffset(248, 14),
	Size = UDim2.new(1, -262, 1, -96),
	BackgroundTransparency = 1,
	Parent = detail,
})
Kit.list(Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Left).Parent = column
local npcTitle = Kit.text({ Size = UDim2.new(1, 0, 0, 36), Text = "", TextSize = 26, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = T.pinkHot, LayoutOrder = 1, Parent = column })
local npcMsg = Kit.text({ Size = UDim2.new(1, 0, 0, 56), Text = "", TextSize = 24, FontFace = Kit.FontBody, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = T.textSoft, LayoutOrder = 2, Parent = column })
local wishScroll = Kit.new("ScrollingFrame", {
	Name = "Wishes",
	Size = UDim2.new(1, 0, 0, 120),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	ScrollBarImageColor3 = T.pink,
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	LayoutOrder = 3,
	Parent = column,
}) :: ScrollingFrame
local reqs = Kit.text({ Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = "", TextSize = 24, FontFace = Kit.FontBody, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Parent = wishScroll })
local payLabel = Kit.text({ Size = UDim2.new(1, 0, 0, 36), Text = "", TextSize = 28, TextColor3 = T.lemonDeep, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 4, Parent = column })
local hint = Kit.text({ Size = UDim2.new(1, 0, 0, 72), Text = "", TextSize = 24, FontFace = Kit.FontBody, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = T.textSoft, LayoutOrder = 5, Parent = column })
local acceptBtn = Kit.button({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.fromOffset(280, 60), Text = "Accept Order ♡", TextSize = 26, BackgroundColor3 = T.pinkHot, Parent = detail })
local emptyLabel = Kit.text({ Size = UDim2.fromScale(1, 1), Text = "No orders right now…", TextSize = 22, Visible = false, Parent = detail })

local function orderSummary(o: any): string
	local mold = o.mold and Catalog.get("Molds", o.mold)
	local col = o.color and Catalog.get("Colors", o.color)
	return (col and col.name or "Any colour") .. " " .. (mold and mold.name or "squishy")
end

local function featuredText(o: any): string?
	local f = o.featured
	if type(f) ~= "table" then
		return nil
	end
	local item = Catalog.get(f.cat, f.id)
	return item and ("✨ NEW: " .. item.name) or nil
end

local function setPreview(o: any?)
	if previewConn then
		previewConn:Disconnect()
		previewConn = nil
	end
	for _, c in viewport:GetChildren() do
		if c:IsA("Model") then
			c:Destroy()
		end
	end
	if not o then
		return
	end
	local model = SquishyBuilder.build({
		mold = o.mold or "mochi",
		color = o.color and SquishyBuilder.paletteColor(o.color) or Color3.fromRGB(255, 214, 230),
		texture = o.texture or "smooth",
		base = o.base,
		coating = o.coating,
		face = o.face,
		topper = o.topper,
	})
	model.Parent = viewport
	Fx.registerModel(model)
	previewConn = RunService.RenderStepped:Connect(function()
		local t = os.clock()
		SquishyBuilder.place(model, CFrame.Angles(0, math.pi + math.sin(t * 0.8) * 0.6, 0))
	end)
end

local function render()
	for _, c in list:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local s = State.data
	local offers = s.offers or {}
	-- active session banner
	if s.session then
		local o = s.session.order
		local card = Kit.panel({ Size = UDim2.new(1, -10, 0, 140), BackgroundColor3 = T.mint, StrokeColor = T.mintDeep, LayoutOrder = 0, Parent = list })
		card.ClipsDescendants = true
		Kit.text({ Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -24, 0, 64), Text = "In progress: " .. tostring(o.npc) .. "'s " .. orderSummary(o), TextSize = 24, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = T.mintDeep, Parent = card })
		Kit.button({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.fromOffset(230, 46), Text = "Continue crafting →", TextSize = 19, BackgroundColor3 = T.mintDeep, Parent = card }, function()
			transitioningToBench = true
			win.close()
			CraftingController.begin(State.data.session)
			transitioningToBench = false
		end)
	end
	if selectedId then
		local still = false
		for _, o in offers do
			if o.id == selectedId then
				still = true
			end
		end
		if not still then
			selectedId = nil
		end
	end
	if not selectedId and offers[1] then
		selectedId = offers[1].id
	end
	local selected: any = nil
	for i, o in offers do
		local isSel = o.id == selectedId
		if isSel then
			selected = o
		end
		local ft = featuredText(o)
		local card = Kit.new("TextButton", {
			Text = "",
			AutoButtonColor = false,
			Size = UDim2.new(1, -10, 0, ft and 156 or 120),
			BackgroundColor3 = isSel and T.pinkSoft or T.white,
			ClipsDescendants = true,
			LayoutOrder = i,
			Parent = list,
		}) :: TextButton
		Kit.corner(16).Parent = card
		Kit.stroke(isSel and T.pinkHot or T.pinkSoft, isSel and 4 or 2).Parent = card
		local avatar = Kit.new("Frame", { Position = UDim2.fromOffset(10, 16), Size = UDim2.fromOffset(60, 60), BackgroundColor3 = o.color and SquishyBuilder.paletteColor(o.color) or T.lavender, Parent = card })
		Kit.corner(30).Parent = avatar
		Kit.text({ Size = UDim2.fromScale(1, 1), Text = string.sub(o.npc, 1, 1), TextSize = 30, TextColor3 = T.white, Parent = avatar })
		Kit.text({ Position = UDim2.fromOffset(80, 8), Size = UDim2.new(1, -92, 0, 32), Text = o.npc, TextSize = 24, TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
		Kit.text({ Position = UDim2.fromOffset(80, 40), Size = UDim2.new(1, -92, 0, 40), Text = orderSummary(o), TextSize = 24, FontFace = Kit.FontBody, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = T.textSoft, Parent = card })
		Kit.text({ Position = UDim2.fromOffset(80, 82), Size = UDim2.new(1, -92, 0, 28), Text = Kit.formatCoins(o.payment) .. " coins", TextSize = 24, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = T.lemonDeep, Parent = card })
		if ft then
			local chip = Kit.panel({ Position = UDim2.fromOffset(80, 114), Size = UDim2.new(1, -92, 0, 32), BackgroundColor3 = T.lemon, StrokeColor = T.lemonDeep, StrokeThickness = 2, Radius = 11, Parent = card })
			chip.ClipsDescendants = true
			Kit.text({ Size = UDim2.fromScale(1, 1), Text = ft, TextSize = 24, FontFace = Kit.FontBold, TextColor3 = T.text, Parent = chip })
		end
		card.Activated:Connect(function()
			selectedId = o.id
			render()
		end)
	end
	-- detail
	local hasSel = selected ~= nil
	emptyLabel.Visible = not hasSel
	for _, c in detail:GetChildren() do
		if c:IsA("GuiObject") and c ~= emptyLabel then
			c.Visible = hasSel
		end
	end
	if selected then
		npcTitle.Text = selected.npc .. "'s order"
		npcMsg.Text = "“" .. selected.message .. "”"
		local CraftUI = require(Client.Crafting.CraftUI)
		local ft = featuredText(selected)
		reqs.Text = (ft and ("<b>" .. ft .. "</b>\n") or "") .. table.concat(CraftUI.wishLines(selected), "\n")
		payLabel.Text = "Payment: " .. Kit.formatCoins(selected.payment) .. " coins"
		hint.Text = s.session and "Finish your current order first ♡" or ("You choose everything yourself. Follow every " .. CraftUI.STAR .. " wish for the full amount (each skipped wish −15%) – the exact pay is shown before you ship.")
		Kit.setEnabled(acceptBtn, s.session == nil and not busy)
		setPreview(selected)
	else
		setPreview(nil)
	end
end

acceptBtn.Activated:Connect(function()
	if busy or not selectedId or State.data.session then
		return
	end
	busy = true
	Kit.setEnabled(acceptBtn, false)
	local r = Net.call("AcceptOrder", selectedId)
	busy = false
	if r.ok and r.session then
		transitioningToBench = true
		win.close()
		State.toast("Order accepted – let's make it! ♡")
		CraftingController.begin(r.session)
		transitioningToBench = false
	else
		State.toast(r.err or "Couldn't accept that order.", "warn")
		render()
	end
end)

win.onClose(function()
	setPreview(nil)
	Controls.unlock("pc")
	if not transitioningToBench and not CraftingController.isActive() then
		CameraController.toThirdPerson(0.9)
	end
end)

State.Changed:Connect(function()
	if win.isOpen() then
		render()
	end
end)

function PcUI.open()
	if CraftingController.isActive() or win.isOpen() then
		return
	end
	if not State.data.ready then
		State.toast("Your shop is still loading…")
		return
	end
	render()
	win.open()
	Controls.lock("pc")
	local plot = require(script.Parent.Parent.Plot).model()
	local cp = plot and plot:FindFirstChild("PCDesk") and plot.PCDesk:FindFirstChild("CameraPoint") :: BasePart?
	if cp then
		task.spawn(CameraController.focus, cp.CFrame, 60, 1.0, true)
	end
end

function PcUI.close()
	win.close()
end

return PcUI
