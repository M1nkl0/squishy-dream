--!strict
--[[
	ShelfService
	The heart shelf in a player's shop. Specs live in the profile. This module
	builds the models on the shelf and the carry tool (squeeze, walk, put back).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Progress = require(Shared.Progress)
local SquishyBuilder = require(Shared.SquishyBuilder)

local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)

local ShelfService = {}

local function colorOf(spec: any): Color3
	return SquishyBuilder.colorFromChoice(spec.color)
end

local function buildModel(spec: any, scale: number): Model
	local model = SquishyBuilder.build({
		mold = spec.mold,
		color = colorOf(spec),
		texture = spec.texture,
		base = spec.base,
		coating = spec.coating,
		face = spec.face,
		topper = spec.topper,
		scale = scale,
	})
	model:SetAttribute("ShelfDisplay", true)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		end
	end
	return model
end

function ShelfService.refresh(player: Player)
	local plot = PlotService.plotFor(player)
	local profile = DataService.get(player)
	if not plot or not profile then
		return
	end
	PlotService.applyShelf(player)
	local shelf = plot:FindFirstChild("PlayerShelf")
	if not shelf then
		return
	end
	for _, child in shelf:GetChildren() do
		if child:GetAttribute("ShelfDisplay") == true or child.Name == "Display" then
			child:Destroy()
		end
	end
	if not profile.data.shelfOwned then
		return
	end
	for i, spec in profile.data.shelf do
		local slot = shelf:FindFirstChild("Slot" .. tostring(i), true)
		if slot and slot:IsA("BasePart") then
			local model = buildModel(spec, 0.45)
			model.Name = "Display"
			SquishyBuilder.place(model, slot.CFrame)
			model.Parent = shelf
			local promptPart = slot
			local prompt = promptPart:FindFirstChild("TakePrompt")
			if not prompt then
				prompt = Instance.new("ProximityPrompt")
				prompt.Name = "TakePrompt"
				prompt.ActionText = "Pick up"
				prompt.ObjectText = "Squishy"
				prompt.MaxActivationDistance = 8
				prompt.RequiresLineOfSight = false
				prompt.Parent = promptPart
			end
			prompt:SetAttribute("Slot", i)
		end
	end
	-- hide prompts for empty slots
	for i = #profile.data.shelf + 1, Config.SHELF_SLOTS do
		local slot = shelf:FindFirstChild("Slot" .. tostring(i), true)
		local prompt = slot and slot:FindFirstChild("TakePrompt")
		if prompt then
			prompt:Destroy()
		end
	end
end

local function clearTools(player: Player)
	local function scan(container: Instance?)
		if not container then
			return
		end
		for _, child in container:GetChildren() do
			if child:IsA("Tool") and child.Name == "PocketSquishy" then
				child:Destroy()
			end
		end
	end
	scan(player:FindFirstChildOfClass("Backpack"))
	scan(player.Character)
end

local function giveTool(player: Player, spec: any)
	clearTools(player)
	local tool = Instance.new("Tool")
	tool.Name = "PocketSquishy"
	tool.ToolTip = "Click to squeeze. Put it back on your shelf whenever you like."
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.4, 0.4, 0.4)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanTouch = false
	handle.CanQuery = false
	handle.Massless = true
	handle.Parent = tool
	local visual = buildModel(spec, 0.4)
	visual.Name = "Visual"
	visual:PivotTo(handle.CFrame * CFrame.new(0, -0.2, -0.4))
	for _, d in visual:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.Massless = true
			local w = Instance.new("WeldConstraint")
			w.Part0 = handle
			w.Part1 = d
			w.Parent = d
		end
	end
	visual.Parent = tool
	local backpack = player:FindFirstChildOfClass("Backpack")
	tool.Parent = backpack or player.Character
end

function ShelfService.buy(player: Player): { [string]: any }
	local profile = DataService.get(player)
	if not profile then
		return { ok = false, err = "Still loading…" }
	end
	if not PlotService.plotFor(player) then
		return { ok = false, err = "You need your own shop for a shelf." }
	end
	local ok, err = Progress.canBuyShelf(profile.data.hearts, profile.data.shelfOwned)
	if not ok then
		return { ok = false, err = err }
	end
	profile.data.hearts -= Config.SHELF_HEART_COST
	profile.data.shelfOwned = true
	DataService.markDirty(player)
	ShelfService.refresh(player)
	return { ok = true, hearts = profile.data.hearts }
end

function ShelfService.tryKeep(player: Player, choices: { [string]: any }): boolean
	local profile = DataService.get(player)
	if not profile or not profile.data.shelfOwned or profile.data.carrying ~= nil then
		return false
	end
	if #profile.data.shelf >= Config.SHELF_SLOTS then
		return false
	end
	local spec = Progress.specFromChoices(choices)
	if not spec then
		return false
	end
	table.insert(profile.data.shelf, spec)
	ShelfService.refresh(player)
	return true
end

function ShelfService.take(player: Player, slot: any): { [string]: any }
	local profile = DataService.get(player)
	local plot = PlotService.plotFor(player)
	if not profile or not plot or not profile.data.shelfOwned then
		return { ok = false, err = "Buy a shelf with 10 hearts first." }
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local shelf = plot:FindFirstChild("PlayerShelf")
	local anchor = shelf and shelf:FindFirstChild("Prompt", true)
	if not root or not anchor or not root:IsA("BasePart") or not anchor:IsA("BasePart") then
		return { ok = false, err = "Walk up to your shelf." }
	end
	if (root.Position - anchor.Position).Magnitude > 16 then
		return { ok = false, err = "Walk up to your shelf." }
	end
	if profile.data.carrying ~= nil then
		return { ok = false, err = "You're already carrying a squishy." }
	end
	if type(slot) ~= "number" then
		return { ok = false, err = "That spot is empty." }
	end
	local index = math.floor(slot)
	local spec = profile.data.shelf[index]
	if not spec then
		return { ok = false, err = "That spot is empty." }
	end
	table.remove(profile.data.shelf, index)
	profile.data.carrying = spec
	DataService.markDirty(player)
	ShelfService.refresh(player)
	giveTool(player, spec)
	return { ok = true }
end

function ShelfService.putBack(player: Player): { [string]: any }
	local profile = DataService.get(player)
	if not profile or profile.data.carrying == nil then
		return { ok = false, err = "You're not holding a shelf squishy." }
	end
	if #profile.data.shelf >= Config.SHELF_SLOTS then
		return { ok = false, err = "The shelf is full." }
	end
	local spec = Progress.sanitizeSpec(profile.data.carrying)
	if not spec then
		profile.data.carrying = nil
		clearTools(player)
		return { ok = false, err = "That squishy couldn't be put back." }
	end
	table.insert(profile.data.shelf, spec)
	profile.data.carrying = nil
	DataService.markDirty(player)
	clearTools(player)
	ShelfService.refresh(player)
	return { ok = true }
end

function ShelfService.squeeze(player: Player): { [string]: any }
	local character = player.Character
	local tool = character and character:FindFirstChild("PocketSquishy")
	if not tool or not tool:IsA("Tool") then
		local pack = player:FindFirstChildOfClass("Backpack")
		tool = pack and pack:FindFirstChild("PocketSquishy")
	end
	if not tool or not tool:IsA("Tool") then
		return { ok = false, err = "Hold your squishy to squeeze it." }
	end
	local visual = tool:FindFirstChild("Visual")
	if visual and visual:IsA("Model") then
		SquishyBuilder.applySquash(visual, Vector3.new(1.18, 0.72, 1.18))
		task.delay(0.35, function()
			if visual.Parent then
				SquishyBuilder.applySquash(visual, Vector3.new(1, 1, 1))
			end
		end)
	end
	return { ok = true }
end

function ShelfService.playerRemoving(player: Player)
	-- carrying is saved inside the profile; DataService puts it back on the
	-- shelf the next time they join. Drop the tool so it doesn't linger.
	local profile = DataService.get(player)
	if profile and profile.data.carrying ~= nil then
		DataService.markDirty(player)
	end
	clearTools(player)
end

return ShelfService
