--!strict
-- Name the shop after the tutorial. The server filters the text.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local Kit = require(script.Parent.Kit)
local State = require(script.Parent.Parent.State)

local T = Kit.Theme
local NameShopUI = {}

local gui = Kit.screen("NameShop", 80)
gui.Enabled = false
Kit.attachAutoScale(gui)
Kit.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(80, 40, 60), BackgroundTransparency = 0.45, Parent = gui })
local panel = Kit.panel({
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(480, 280),
	BackgroundColor3 = T.cream,
	Parent = gui,
})
Kit.text({ Position = UDim2.fromOffset(24, 18), Size = UDim2.new(1, -48, 0, 40), Text = "Name your shop", TextSize = 30, TextColor3 = T.pinkHot, Parent = panel })
Kit.text({
	Position = UDim2.fromOffset(24, 64),
	Size = UDim2.new(1, -48, 0, 48),
	Text = "It goes on the sign outside your Squishy Dream shop.",
	TextSize = 16,
	FontFace = Kit.FontBody,
	TextWrapped = true,
	Parent = panel,
})
local box = Kit.new("TextBox", {
	Position = UDim2.fromOffset(24, 124),
	Size = UDim2.new(1, -48, 0, 48),
	BackgroundColor3 = T.white,
	Text = "",
	PlaceholderText = "Hana's Squishies",
	TextSize = 22,
	FontFace = Kit.Font,
	TextColor3 = T.text,
	ClearTextOnFocus = false,
	Parent = panel,
})
Kit.corner(14).Parent = box
local errLabel = Kit.text({ Position = UDim2.fromOffset(24, 178), Size = UDim2.new(1, -48, 0, 24), Text = "", TextSize = 14, TextColor3 = T.pinkHot, FontFace = Kit.FontBody, Parent = panel })

Kit.button({ Position = UDim2.fromOffset(24, 214), Size = UDim2.new(1, -48, 0, 46), Text = "Hang the sign ♡", TextSize = 22, BackgroundColor3 = T.pinkHot, Parent = panel }, function()
	local r = Net.call("SetStoreName", box.Text)
	if r.ok then
		gui.Enabled = false
		State.toast("Your shop is called " .. tostring(r.storeName) .. " ♡")
	else
		errLabel.Text = r.err or "Try another name."
	end
end)

function NameShopUI.open()
	errLabel.Text = ""
	local existing = State.data.storeName
	if type(existing) == "string" then
		box.Text = existing
	end
	gui.Enabled = true
end

return NameShopUI
