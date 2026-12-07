--!strict
--[[
	Loads the free Creator Store squishies named in Catalog and puts them in
	ReplicatedStorage.MarketSquishies. The custom meshes stay hidden.
]]

local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Catalog"))

local folder = ReplicatedStorage:FindFirstChild("MarketSquishies")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "MarketSquishies"
	folder.Parent = ReplicatedStorage
end

local function prepare(model: Model, moldId: string)
	for _, d in model:GetDescendants() do
		if d:IsA("LuaSourceContainer") or d:IsA("Sound") then
			d:Destroy()
		end
	end
	local parts = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			table.insert(parts, d)
		end
	end
	table.sort(parts, function(a, b)
		return a.Size.Magnitude > b.Size.Magnitude
	end)
	for i, part in parts do
		part:SetAttribute("Role", i <= 2 and "Body" or "Detail")
	end
	model.Name = moldId
	model.Parent = folder
end

for _, mold in Catalog.shop("Molds") do
	local assetId = mold.market
	if type(assetId) == "number" and not folder:FindFirstChild(mold.id) then
		local moldId = mold.id
		task.spawn(function()
			local ok, container = pcall(function()
				return InsertService:LoadAsset(assetId)
			end)
			if not ok or not container then
				warn("[SquishyDream] marketplace squishy failed: " .. moldId)
				return
			end
			local model = container:FindFirstChildWhichIsA("Model")
			if not model and container:IsA("Model") then
				model = container
			end
			if model then
				prepare(model, moldId)
			end
			if container ~= model then
				container:Destroy()
			end
		end)
	end
end
