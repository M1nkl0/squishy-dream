--!strict
--[[
	RewardsUI – free daily gift (coins only, range shown up front) and the
	optional premium cosmetic packs. Premium items are purely cosmetic and
	everything else in the game can be earned for free.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Catalog = require(Shared.Catalog)
local Net = require(Shared.Net)

local Client = script.Parent.Parent
local Kit = require(script.Parent.Kit)
local Window = require(script.Parent.Window)
local State = require(Client.State)
local Audio = require(Client.Audio)

local T = Kit.Theme
local RewardsUI = {}

local win = Window.new("RewardsUI", "🎁 Rewards", Vector2.new(900, 540), T.pinkHot)
local busy = false

local gift = Kit.panel({ Size = UDim2.new(0, 300, 1, 0), BackgroundColor3 = T.pinkSoft, Parent = win.body })
Kit.text({ Position = UDim2.fromOffset(14, 12), Size = UDim2.new(1, -28, 0, 32), Text = "Daily Gift", TextSize = 28, TextColor3 = T.pinkHot, Parent = gift })
local capsule = Kit.new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 60), Size = UDim2.fromOffset(150, 150), BackgroundColor3 = T.lavender, Parent = gift })
Kit.corner(75).Parent = capsule
Kit.stroke(T.white, 5).Parent = capsule
Kit.new("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, T.pink), ColorSequenceKeypoint.new(0.5, T.pink), ColorSequenceKeypoint.new(0.501, T.white), ColorSequenceKeypoint.new(1, T.white) }), Rotation = 90, Parent = capsule })
local capsuleText = Kit.text({ Size = UDim2.fromScale(1, 1), Text = "🎁", TextSize = 60, Parent = capsule })
local giftInfo = Kit.text({ Position = UDim2.fromOffset(14, 222), Size = UDim2.new(1, -28, 0, 60), Text = "", TextSize = 15, FontFace = Kit.FontBody, Parent = gift })
local claimBtn = Kit.button({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18), Size = UDim2.fromOffset(240, 58), Text = "Claim!", TextSize = 26, BackgroundColor3 = T.pinkHot, Parent = gift })

local premium = Kit.panel({ Position = UDim2.fromOffset(316, 0), Size = UDim2.new(1, -316, 1, 0), BackgroundColor3 = T.white, StrokeColor = T.lavender, Parent = win.body })
Kit.text({ Position = UDim2.fromOffset(16, 10), Size = UDim2.new(1, -32, 0, 32), Text = "💎 Premium Packs (optional)", TextSize = 24, TextColor3 = T.lavenderDeep, TextXAlignment = Enum.TextXAlignment.Left, Parent = premium })
Kit.text({ Position = UDim2.fromOffset(16, 42), Size = UDim2.new(1, -32, 0, 36), Text = "Cosmetic only – every order can be completed and every coin item earned for free. Prices are shown before you buy and charged in Robux by Roblox.", TextSize = 13, FontFace = Kit.FontBody, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = T.textSoft, Parent = premium })
local packList = Kit.new("Frame", { Position = UDim2.fromOffset(12, 84), Size = UDim2.new(1, -24, 1, -96), BackgroundTransparency = 1, Parent = premium })
Kit.list(Enum.FillDirection.Vertical, 10).Parent = packList

local PACKS = Config.PREMIUM_PACKS

local function contents(key: string): string
	local names = {}
	for _, cat in Catalog.Categories do
		for _, it in (Catalog :: any)[cat] do
			if it.premium == key then
				table.insert(names, it.name)
			end
		end
	end
	return table.concat(names, " + ")
end

local function ownsPack(key: string): boolean
	for _, cat in Catalog.Categories do
		for _, it in (Catalog :: any)[cat] do
			if it.premium == key and not State.owns(cat, it.id) then
				return false
			end
		end
	end
	return true
end

local function renderGift()
	local s = State.data
	local readyIn = (s.dailyReadyIn or 0) - (os.clock() - (State.receivedAt or os.clock()))
	local lo, hi = math.huge, 0
	for _, v in Config.DAILY_GIFT_COINS do
		lo = math.min(lo, v)
		hi = math.max(hi, v)
	end
	if readyIn > 0 then
		giftInfo.Text = string.format("Free gift of %d–%d coins every 20 hours.\nNext gift in <b>%s</b>", lo, hi, Kit.formatTime(readyIn))
		Kit.setEnabled(claimBtn, false)
		claimBtn.Text = "Come back soon ♡"
	else
		giftInfo.Text = string.format("Free gift of %d–%d coins every 20 hours.\nIt's ready – open it! ♡", lo, hi)
		Kit.setEnabled(claimBtn, not busy)
		claimBtn.Text = "Claim!"
	end
end

local function render()
	renderGift()
	local s = State.data
	for _, c in packList:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	for i, p in PACKS do
		local avail = (s.premiumAvailability and s.premiumAvailability[p.key]) or "off"
		local has = ownsPack(p.key)
		local row = Kit.panel({ Size = UDim2.new(1, 0, 0, 92), BackgroundColor3 = has and T.mint or T.cream, StrokeColor = has and T.mintDeep or T.lavender, StrokeThickness = 3, Radius = 18, LayoutOrder = i, Parent = packList })
		Kit.text({ Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -230, 0, 28), Text = p.name, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
		Kit.text({ Position = UDim2.fromOffset(14, 38), Size = UDim2.new(1, -230, 0, 50), Text = p.kind .. ": " .. contents(p.key), TextSize = 14, FontFace = Kit.FontBody, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = T.textSoft, Parent = row })
		local price = (s.prices and s.prices[p.key]) or "R$ —"
		if has then
			Kit.text({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(190, 46), Text = "✓ Owned", TextSize = 20, TextColor3 = T.mintDeep, Parent = row })
		elseif avail == "off" then
			local b = Kit.button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(190, 46), Text = "Coming soon", TextSize = 17, BackgroundColor3 = T.textSoft, Parent = row })
			Kit.setEnabled(b, false)
		else
			Kit.button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(190, 46), Text = avail == "studio" and "Test (Studio)" or ("Buy  " .. price), TextSize = 17, BackgroundColor3 = T.lavenderDeep, Parent = row }, function()
				local r = Net.call("PromptPremium", p.key)
				if not r.ok then
					State.toast(r.err or "Not available right now.", "warn")
				elseif r.studioTest then
					State.toast(r.msg or "[Studio test] Unlocked for this session.")
				end
			end)
		end
	end
end

claimBtn.Activated:Connect(function()
	if busy or not claimBtn.Active then
		return
	end
	busy = true
	Kit.setEnabled(claimBtn, false)
	-- capsule wiggle while waiting
	local wiggle = true
	task.spawn(function()
		local t0 = os.clock()
		while wiggle do
			capsule.Rotation = math.sin((os.clock() - t0) * 25) * 8
			task.wait()
		end
		capsule.Rotation = 0
	end)
	local r = Net.call("ClaimDaily")
	task.wait(0.6)
	wiggle = false
	busy = false
	if r.ok then
		capsuleText.Text = "+" .. tostring(r.amount)
		Audio.play("Coins", 0.05)
		State.toast("Daily gift: +" .. tostring(r.amount) .. " coins! ♡")
		task.delay(2.5, function()
			capsuleText.Text = "🎁"
		end)
	else
		State.toast(r.err or "Couldn't open the gift.", "warn")
	end
	render()
end)

State.Changed:Connect(function()
	if win.isOpen() then
		render()
	end
end)

task.spawn(function()
	while true do
		task.wait(1)
		if win.isOpen() and not busy then
			renderGift()
		end
	end
end)

function RewardsUI.open()
	render()
	win.open()
end

return RewardsUI
