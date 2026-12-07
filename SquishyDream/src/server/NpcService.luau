--!strict
--[[
	NpcService
	A simple pastel customer who stands at the player's desk while an order
	is being made, then says thank you and leaves. Built from parts so the
	island never depends on a catalog avatar.
]]

local Workspace = game:GetService("Workspace")

local NpcService = {}

local LINES_PERFECT = {
	"It's perfect! Thank you~",
	"This is exactly what I wished for ♡",
	"I love it. I'll hug it on the way home.",
}
local LINES_OK = {
	"Thank you, I'll treasure it.",
	"Oh, it's still very sweet. Thank you.",
	"Thanks for making it for me.",
}

local function part(name: string, size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	if shape then
		p.Shape = shape
	end
	return p
end

local function sayOn(model: Model, text: string)
	local head = model:FindFirstChild("Head")
	local gui = head and head:FindFirstChild("Dialogue")
	local label = gui and gui:FindFirstChild("Line")
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

function NpcService.clearCustomer(plot: Model)
	local existing = plot:FindFirstChild("Customer")
	if existing then
		existing:Destroy()
	end
end

function NpcService.spawnCustomer(plot: Model, npcName: string, line: string)
	NpcService.clearCustomer(plot)
	local point = plot:FindFirstChild("CustomerPoint", true)
	if not point or not point:IsA("BasePart") then
		return
	end
	local model = Instance.new("Model")
	model.Name = "Customer"
	local base = point.CFrame
	local body = part("Body", Vector3.new(1.6, 1.5, 1.2), base * CFrame.new(0, 1.7, 0), Color3.fromRGB(255, 214, 226), Enum.PartType.Ball)
	local head = part("Head", Vector3.new(1.35, 1.25, 1.2), base * CFrame.new(0, 3.15, 0), Color3.fromRGB(255, 232, 220), Enum.PartType.Ball)
	body.Parent = model
	head.Parent = model
	for _, side in { -1, 1 } do
		part("Ear", Vector3.new(0.45, 0.45, 0.35), head.CFrame * CFrame.new(side * 0.48, 0.55, 0), Color3.fromRGB(255, 232, 220), Enum.PartType.Ball).Parent = model
		part("Eye", Vector3.new(0.16, 0.18, 0.1), head.CFrame * CFrame.new(side * 0.22, 0.08, -0.55), Color3.fromRGB(78, 52, 58), Enum.PartType.Ball).Parent = model
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "Dialogue"
	gui.Size = UDim2.fromOffset(280, 110)
	gui.StudsOffset = Vector3.new(0, 2.4, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 40
	gui.Parent = head
	local nameLabel = Instance.new("TextLabel")
	nameLabel.BackgroundTransparency = 1
	nameLabel.Size = UDim2.new(1, 0, 0.35, 0)
	nameLabel.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	nameLabel.TextScaled = true
	nameLabel.TextColor3 = Color3.fromRGB(240, 120, 165)
	nameLabel.Text = npcName
	nameLabel.Parent = gui
	local lineLabel = Instance.new("TextLabel")
	lineLabel.Name = "Line"
	lineLabel.BackgroundTransparency = 0.15
	lineLabel.BackgroundColor3 = Color3.fromRGB(255, 248, 240)
	lineLabel.Position = UDim2.new(0, 0, 0.38, 0)
	lineLabel.Size = UDim2.new(1, 0, 0.62, 0)
	lineLabel.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	lineLabel.TextScaled = true
	lineLabel.TextWrapped = true
	lineLabel.TextColor3 = Color3.fromRGB(120, 72, 92)
	lineLabel.Text = line
	lineLabel.Parent = gui
	model.Parent = plot
	model.PrimaryPart = body
end

function NpcService.thank(plot: Model, perfect: boolean)
	local model = plot:FindFirstChild("Customer")
	if not model or not model:IsA("Model") then
		return
	end
	local list = perfect and LINES_PERFECT or LINES_OK
	sayOn(model, list[math.random(1, #list)])
	task.delay(2.4, function()
		if model.Parent == plot then
			model:Destroy()
		end
	end)
end

-- Café seller speech. The seller is built with the map.
function NpcService.cafeSay(text: string)
	local map = Workspace:FindFirstChild("Map")
	local cafe = map and map:FindFirstChild("Cafe")
	local seller = cafe and cafe:FindFirstChild("Seller", true)
	local head = seller and seller:FindFirstChild("Head")
	local label = head and head:FindFirstChild("Line", true)
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

return NpcService
