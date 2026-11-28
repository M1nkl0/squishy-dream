--!strict
--[[
	CafeService
	Café Mochi: take a free mochi + matcha tea at the counter and enjoy them.

	* The snacks are Tools built from free Creator Store models in
	  ReplicatedStorage.AssetLibrary (mochi squishy shape and teacup), with a
	  simple fallback if the library is missing.
	* Each click is one slow bite / sip. The client plays the smooth arm motion;
	  the server validates the bite (holding the tool, rate limited), shrinks
	  the snack so everyone sees it, and removes it when finished.
	* The counter also gets a decorative café set and teacups (library models).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local DataService = require(script.Parent.DataService)
local OrderService = require(script.Parent.OrderService)
local NpcService = require(script.Parent.NpcService)

local CafeService = {}

local SNACKS = {
	Mochi = { bites = 4, label = "Strawberry Mochi" },
	["Matcha Tea"] = { bites = 5, label = "Matcha Tea" },
}
local BITE_COOLDOWN = 1.6 -- the client animation takes ~2.6 s per bite

local lastBite: { [Player]: number } = {}

local function library(folder: string, name: string): Model?
	local lib = ReplicatedStorage:FindFirstChild("AssetLibrary")
	local f = lib and lib:FindFirstChild(folder)
	local m = f and f:FindFirstChild(name)
	if m and m:IsA("Model") then
		return m
	end
	return nil
end

local function prepVisual(model: Model, handle: BasePart, offset: CFrame)
	model:PivotTo(handle.CFrame * offset)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.Massless = true
			d.CastShadow = false
			if d.Transparency < 0.95 then
				d.Transparency = 0 -- snacks are never see-through
			end
			local w = Instance.new("WeldConstraint")
			w.Part0 = handle
			w.Part1 = d
			w.Parent = d
		end
	end
	model.Parent = handle
end

local function makeHandle(): Part
	local h = Instance.new("Part")
	h.Name = "Handle"
	h.Size = Vector3.new(0.4, 0.4, 0.4)
	h.Transparency = 1
	h.CanCollide = false
	h.CanTouch = false
	h.CanQuery = false
	h.Massless = true
	return h
end

local function makeMochi(): Tool
	local tool = Instance.new("Tool")
	tool.Name = "Mochi"
	tool.ToolTip = "Click to take a slow, happy bite ♡"
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	local handle = makeHandle()
	handle.Parent = tool
	local src = library("Squishies", "mochi")
	local visual: Model
	if src then
		visual = src:Clone()
		for _, d in visual:GetDescendants() do
			if d:IsA("BasePart") and d:GetAttribute("Role") == "Body" then
				d.Color = Color3.fromRGB(255, 214, 226)
				d.Material = Enum.Material.SmoothPlastic
			end
		end
		visual:ScaleTo(visual:GetScale() * 0.42)
	else
		visual = Instance.new("Model")
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.new(0.8, 0.8, 0.8)
		p.Color = Color3.fromRGB(255, 214, 226)
		p.Parent = visual
	end
	-- a strawberry on top (it's a strawberry daifuku)
	local berry = Instance.new("Part")
	berry.Name = "Berry"
	berry.Shape = Enum.PartType.Ball
	berry.Size = Vector3.new(0.22, 0.22, 0.22)
	berry.Color = Color3.fromRGB(235, 70, 90)
	berry.Material = Enum.Material.SmoothPlastic
	local _, size = visual:GetBoundingBox()
	berry.CFrame = visual:GetPivot() * CFrame.new(0, size.Y * 0.95, 0)
	berry.Parent = visual
	visual.Name = "Visual"
	prepVisual(visual, handle, CFrame.new(0, -0.25, -0.15))
	tool:SetAttribute("Snack", "Mochi")
	tool:SetAttribute("Bites", SNACKS.Mochi.bites)
	tool:SetAttribute("BitesMax", SNACKS.Mochi.bites)
	return tool
end

local function makeTea(): Tool
	local tool = Instance.new("Tool")
	tool.Name = "Matcha Tea"
	tool.ToolTip = "Click to take a warm, slow sip ♡"
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	local handle = makeHandle()
	handle.Parent = tool
	local src = library("Tools", "teacup")
	local visual: Model
	if src then
		visual = src:Clone()
		for _, d in visual:GetDescendants() do
			if d:IsA("BasePart") then
				local n = d.Name:lower()
				if n:find("tea") and not n:find("cup") and not n:find("bag") then
					d.Color = Color3.fromRGB(150, 190, 90) -- matcha
				end
				if n:find("leaves") or n:find("teabag") or n:find("bag") then
					d:Destroy()
				end
			end
		end
		visual:ScaleTo(visual:GetScale() * 0.9)
	else
		visual = Instance.new("Model")
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(0.6, 0.6, 0.6)
		p.Color = Color3.new(1, 1, 1)
		p.Parent = visual
	end
	visual.Name = "Visual"
	prepVisual(visual, handle, CFrame.new(0, -0.3, -0.1))
	tool:SetAttribute("Snack", "Matcha Tea")
	tool:SetAttribute("Bites", SNACKS["Matcha Tea"].bites)
	tool:SetAttribute("BitesMax", SNACKS["Matcha Tea"].bites)
	return tool
end

local function hasSnack(player: Player, name: string): boolean
	local containers: { Instance? } = { player:FindFirstChildOfClass("Backpack"), player.Character }
	for _, container in containers do
		if container and container:FindFirstChild(name) then
			return true
		end
	end
	return false
end

local function notify(player: Player, text: string)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local ev = remotes and remotes:FindFirstChild("Notify")
	if ev and ev:IsA("RemoteEvent") then
		ev:FireClient(player, text, "info")
	end
end

local function giveSnacks(player: Player)
	if not DataService.get(player) or OrderService.isCrafting(player) then
		return
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not backpack or not hum or hum.Health <= 0 then
		return
	end
	local gaveMochi = false
	if not hasSnack(player, "Mochi") then
		makeMochi().Parent = backpack
		gaveMochi = true
	end
	if not hasSnack(player, "Matcha Tea") then
		makeTea().Parent = backpack
	end
	if gaveMochi then
		local m = backpack:FindFirstChild("Mochi")
		if m and m:IsA("Tool") then
			hum:EquipTool(m)
		end
	end
	local lines = {
		"Enjoy a great snack ♡",
		"Stay as long as you want.",
		"The tea is warm. Take your time.",
	}
	local line = lines[math.random(1, #lines)]
	NpcService.cafeSay(line)
	notify(player, line)
end

local DONOR_THANKS = {
	"You are so kind. Thank you.",
	"This helps our little store so much ♡",
	"Thank you, truly. Please stay a while.",
}

local sessionDonated: { [number]: number } = {}
local sessionNames: { [number]: string } = {}

local function donorBoardLabel(): TextLabel?
	local map = Workspace:FindFirstChild("Map")
	local board = map and map:FindFirstChild("DonorBoard", true)
	local label = board and board:FindFirstChild("DonorList", true)
	if label and label:IsA("TextLabel") then
		return label
	end
	return nil
end

local function writeBoard(lines: { string })
	local label = donorBoardLabel()
	if label then
		label.Text = table.concat(lines, "\n")
	end
end

function CafeService.refreshDonors()
	local DataStoreService = game:GetService("DataStoreService")
	local listed = {}
	local ok, store = pcall(function()
		return DataStoreService:GetOrderedDataStore(Config.DONATION_STORE)
	end)
	if ok and store then
		local pagesOk, pages = pcall(function()
			return store:GetSortedAsync(false, 8)
		end)
		if pagesOk and pages then
			local pageOk, page = pcall(function()
				return pages:GetCurrentPage()
			end)
			if pageOk and type(page) == "table" then
				for _, entry in page do
					local userId = tonumber(entry.key)
					local amount = tonumber(entry.value) or 0
					if userId and amount > 0 then
						local name = sessionNames[userId]
						if not name then
							local nameOk, fetched = pcall(function()
								return game:GetService("Players"):GetNameFromUserIdAsync(userId)
							end)
							name = nameOk and fetched or ("Player " .. tostring(userId))
							sessionNames[userId] = name
						end
						table.insert(listed, { name = name, amount = amount })
					end
				end
			end
		end
	end
	if #listed == 0 then
		for userId, amount in sessionDonated do
			table.insert(listed, { name = sessionNames[userId] or "Friend", amount = amount })
		end
		table.sort(listed, function(a, b)
			return a.amount > b.amount
		end)
	end
	local lines = { "Top donators" }
	if #listed == 0 then
		table.insert(lines, "Be the first to help ♡")
	else
		for i = 1, math.min(6, #listed) do
			table.insert(lines, tostring(i) .. ". " .. listed[i].name .. "  R$" .. tostring(listed[i].amount))
		end
	end
	writeBoard(lines)
end

function CafeService.recordDonation(player: Player, studio: boolean?)
	local amount = Config.DONATION_ROBUX
	sessionNames[player.UserId] = player.DisplayName
	if studio then
		sessionDonated[player.UserId] = (sessionDonated[player.UserId] or 0) + amount
		task.spawn(CafeService.refreshDonors)
	else
		-- Profile coins were saved with the receipt. Publish the public board after that.
		task.spawn(function()
			local DataStoreService = game:GetService("DataStoreService")
			pcall(function()
				local store = DataStoreService:GetOrderedDataStore(Config.DONATION_STORE)
				store:IncrementAsync(tostring(player.UserId), amount)
			end)
			CafeService.refreshDonors()
		end)
	end
	local line = DONOR_THANKS[math.random(1, #DONOR_THANKS)]
	NpcService.cafeSay(line)
	notify(player, line)
end

-- Remote: one bite / sip of the equipped snack.
function CafeService.bite(player: Player, toolName: any): { [string]: any }
	if type(toolName) ~= "string" or not SNACKS[toolName] then
		return { ok = false }
	end
	local char = player.Character
	local tool = char and char:FindFirstChild(toolName)
	if not tool or not tool:IsA("Tool") then
		return { ok = false }
	end
	local now = os.clock()
	if lastBite[player] and now - lastBite[player] < BITE_COOLDOWN then
		return { ok = false, err = "Savour it slowly ♡" }
	end
	lastBite[player] = now
	local left = math.max(0, ((tool:GetAttribute("Bites") :: number?) or 1) - 1)
	local max = (tool:GetAttribute("BitesMax") :: number?) or 1
	tool:SetAttribute("Bites", left)
	-- shrink the snack a little (visible to everyone)
	local handle = tool:FindFirstChild("Handle")
	local visual = handle and handle:FindFirstChild("Visual")
	if visual and visual:IsA("Model") and left > 0 then
		local target = 0.55 + 0.45 * (left / max)
		local cur = visual:GetScale()
		local base = (visual:GetAttribute("BaseScale") :: number?) or cur
		visual:SetAttribute("BaseScale", base)
		pcall(function()
			visual:ScaleTo(base * target)
		end)
	end
	if left <= 0 then
		task.delay(0.9, function()
			if tool.Parent then
				tool:Destroy()
			end
		end)
	end
	return { ok = true, left = left }
end

local function decorateCounter()
	local map = Workspace:WaitForChild("Map", 30)
	local cafe = map and map:FindFirstChild("Cafe")
	local counter = cafe and cafe:FindFirstChild("SnackCounter")
	if not counter then
		return
	end
	local spots = counter:FindFirstChild("DisplaySpots")
	if spots then
		for _, spot in spots:GetChildren() do
			if spot:IsA("BasePart") then
				local name = spot:GetAttribute("Model")
				local folder = spot:GetAttribute("Folder") or "Tools"
				local src: Model? = nil
				if type(name) == "string" then
					src = library(folder, name)
				end
				if src then
					local m = src:Clone()
					local s = spot:GetAttribute("Scale")
					if type(s) == "number" then
						m:ScaleTo(m:GetScale() * s)
					end
					m:PivotTo(spot.CFrame)
					for _, d in m:GetDescendants() do
						if d:IsA("BasePart") then
							d.Anchored = true
							d.CanCollide = false
							d.CanQuery = false
							d.CastShadow = false
							if d.Transparency < 0.95 then
								d.Transparency = 0
							end
							local base = d:GetAttribute("BaseColor")
							if typeof(base) == "Color3" and d:GetAttribute("Role") == "Body" then
								d.Color = Color3.fromRGB(255, 214, 226)
							end
						end
					end
					m.Parent = counter
				end
			end
		end
	end
	local promptPart = counter:FindFirstChild("PromptPoint")
	local prompt = promptPart and promptPart:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Triggered:Connect(function(player: Player)
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and promptPart:IsA("BasePart") and (root.Position - promptPart.Position).Magnitude <= Config.CAFE_INTERACT_DISTANCE then
				giveSnacks(player)
			end
		end)
	end
end

function CafeService.start()
	task.spawn(decorateCounter)
	task.delay(2, CafeService.refreshDonors)
	Players.PlayerRemoving:Connect(function(p)
		lastBite[p] = nil
	end)
end

return CafeService
