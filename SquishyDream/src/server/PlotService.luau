--!strict
--[[
	PlotService
	Ten Squishy Dream shops stand along the road. Each player who joins gets
	a free one until they leave. Crafting, the shelf and the store sign all
	live on that plot, so two players never share a workbench.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)

local DataService = require(script.Parent.DataService)

local PlotService = {}

local plotOf: { [Player]: Model } = {}
local ownerOf: { [Model]: Player } = {}

local function plotsFolder(): Folder?
	local map = Workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	if plots and plots:IsA("Folder") then
		return plots
	end
	if plots and plots:IsA("Model") then
		return plots
	end
	return nil
end

local function notify(player: Player, text: string)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local ev = remotes and remotes:FindFirstChild("Notify")
	if ev and ev:IsA("RemoteEvent") and player.Parent then
		ev:FireClient(player, text, "info")
	end
end

function PlotService.plotFor(player: Player): Model?
	return plotOf[player]
end

function PlotService.owner(plot: Model): Player?
	return ownerOf[plot]
end

function PlotService.find(plot: Model, ...: string): Instance?
	local node: Instance? = plot
	for _, name in { ... } do
		node = node and node:FindFirstChild(name)
	end
	return node
end

function PlotService.part(player: Player, ...: string): BasePart?
	local plot = plotOf[player]
	local node = plot and PlotService.find(plot, ...)
	if node and node:IsA("BasePart") then
		return node
	end
	return nil
end

local function signLabel(plot: Model): TextLabel?
	local board = plot:FindFirstChild("SignBoard", true)
	if not board then
		return nil
	end
	local named = board:FindFirstChild("StoreName", true)
	if named and named:IsA("TextLabel") then
		return named
	end
	local any = board:FindFirstChildWhichIsA("TextLabel", true)
	if any then
		any.Name = "StoreName"
	end
	return any
end

local function setPrompt(plot: Model, promptName: string, enabled: boolean)
	for _, d in plot:GetDescendants() do
		if d:IsA("ProximityPrompt") and d.Name == promptName then
			d.Enabled = enabled
		end
	end
end

function PlotService.applySign(player: Player)
	local plot = plotOf[player]
	local profile = DataService.get(player)
	if not plot or not profile then
		return
	end
	local label = signLabel(plot)
	local name = profile.data.storeName
	if label then
		label.Text = (name ~= "" and name or "Squishy Dream")
	end
	setPrompt(plot, "NamePrompt", name == "")
end

function PlotService.applyLevel(player: Player)
	local plot = plotOf[player]
	local profile = DataService.get(player)
	if not plot or not profile then
		return
	end
	plot:SetAttribute("OwnerLevel", profile.data.level)
	plot:SetAttribute("OwnerUserId", player.UserId)
end

local function rememberTransparency(part: BasePart)
	if part:GetAttribute("SD_BaseTransparency") == nil then
		part:SetAttribute("SD_BaseTransparency", part.Transparency)
		part:SetAttribute("SD_BaseCollide", part.CanCollide)
	end
end

function PlotService.applyShelf(player: Player)
	local plot = plotOf[player]
	local profile = DataService.get(player)
	if not plot or not profile then
		return
	end
	local owned = profile.data.shelfOwned == true
	plot:SetAttribute("ShelfOwned", owned)
	local shelf = plot:FindFirstChild("PlayerShelf")
	if not shelf then
		return
	end
	for _, d in shelf:GetDescendants() do
		if d:IsA("BasePart") then
			rememberTransparency(d)
			local baseT = d:GetAttribute("SD_BaseTransparency") :: number
			local marker = d.Name == "Prompt" or string.sub(d.Name, 1, 4) == "Slot"
			if owned and not marker then
				d.Transparency = baseT
				d.CanCollide = d:GetAttribute("SD_BaseCollide") == true
			elseif not owned and not marker then
				d.Transparency = 1
				d.CanCollide = false
			end
		elseif d:IsA("ProximityPrompt") and d.Name == "ShelfPrompt" then
			d.Enabled = owned
		end
	end
end

local function teleport(player: Player)
	local plot = plotOf[player]
	local spawn = plot and plot:FindFirstChild("SpawnPoint", true)
	local char = player.Character
	if spawn and spawn:IsA("BasePart") and char then
		char:PivotTo(spawn.CFrame + Vector3.new(0, 3, 0))
	end
end

local function claim(player: Player, plot: Model)
	plotOf[player] = plot
	ownerOf[plot] = player
	player:SetAttribute("SD_Plot", plot.Name)
	plot:SetAttribute("OwnerUserId", player.UserId)
	PlotService.applySign(player)
	PlotService.applyLevel(player)
	PlotService.applyShelf(player)
	task.defer(teleport, player)
end

function PlotService.start()
	local folder = plotsFolder()
	if not folder then
		return
	end
	for _, plot in folder:GetChildren() do
		if plot:IsA("Model") then
			setPrompt(plot, "NamePrompt", false)
			setPrompt(plot, "ShelfPrompt", false)
			local label = signLabel(plot)
			if label then
				label.Text = "Empty shop"
			end
		end
	end
end

function PlotService.assign(player: Player)
	if plotOf[player] then
		PlotService.applySign(player)
		PlotService.applyLevel(player)
		PlotService.applyShelf(player)
		return
	end
	local folder = plotsFolder()
	if not folder then
		notify(player, "The shops are still being built.")
		return
	end
	for i = 1, Config.PLOT_COUNT do
		local plot = folder:FindFirstChild("Plot" .. i)
		if plot and plot:IsA("Model") and ownerOf[plot] == nil then
			claim(player, plot)
			return
		end
	end
	notify(player, "All 10 shops are taken in this server. You can still visit the café and the plaza.")
end

function PlotService.release(player: Player)
	local plot = plotOf[player]
	if not plot then
		return
	end
	plotOf[player] = nil
	ownerOf[plot] = nil
	player:SetAttribute("SD_Plot", nil)
	plot:SetAttribute("OwnerUserId", 0)
	plot:SetAttribute("OwnerLevel", 1)
	plot:SetAttribute("ShelfOwned", false)
	local label = signLabel(plot)
	if label then
		label.Text = "Empty shop"
	end
	setPrompt(plot, "NamePrompt", false)
	setPrompt(plot, "ShelfPrompt", false)
	local customer = plot:FindFirstChild("Customer")
	if customer then
		customer:Destroy()
	end
	local shelf = plot:FindFirstChild("PlayerShelf")
	if shelf then
		for _, child in shelf:GetChildren() do
			if child.Name == "Display" or child:GetAttribute("ShelfDisplay") == true then
				child:Destroy()
			end
		end
		for _, d in shelf:GetDescendants() do
			if d:IsA("BasePart") then
				rememberTransparency(d)
				local marker = d.Name == "Prompt" or string.sub(d.Name, 1, 4) == "Slot"
				if not marker then
					d.Transparency = 1
					d.CanCollide = false
				end
			end
		end
	end
end

function PlotService.hookCharacter(player: Player)
	player.CharacterAdded:Connect(function()
		task.wait(0.2)
		if player.Parent and plotOf[player] then
			teleport(player)
		end
	end)
end

-- Used by the client camera and by servers that need a world point.
function PlotService.spawnName(player: Player): string?
	local plot = plotOf[player]
	return plot and plot.Name or nil
end

local function filteredName(player: Player, raw: string): string?
	local TextService = game:GetService("TextService")
	local ok, result = pcall(function()
		return TextService:FilterStringAsync(raw, player.UserId)
	end)
	if not ok or not result then
		-- Studio without the filter API: keep letters, numbers and spaces.
		if game:GetService("RunService"):IsStudio() then
			local clean = string.gsub(raw, "[^%w%s%'%-%!%?]", "")
			clean = string.gsub(clean, "^%s+", "")
			clean = string.gsub(clean, "%s+$", "")
			if #clean >= 2 then
				return string.sub(clean, 1, 24)
			end
		end
		return nil
	end
	local ok2, text = pcall(function()
		return result:GetNonChatStringForBroadcastAsync()
	end)
	if not ok2 or type(text) ~= "string" then
		return nil
	end
	text = string.gsub(text, "^%s+", "")
	text = string.gsub(text, "%s+$", "")
	if #text < 2 or string.find(text, "#", 1, true) then
		return nil
	end
	return string.sub(text, 1, 24)
end

function PlotService.setStoreName(player: Player, raw: any): { [string]: any }
	local profile = DataService.get(player)
	if not profile or not plotOf[player] then
		return { ok = false, err = "Claim a shop first." }
	end
	if type(raw) ~= "string" then
		return { ok = false, err = "Type a name for your shop." }
	end
	raw = string.sub(raw, 1, 24)
	if #raw < 2 then
		return { ok = false, err = "Use at least 2 characters." }
	end
	local name = filteredName(player, raw)
	if not name then
		return { ok = false, err = "That name can't be used. Try another one." }
	end
	profile.data.storeName = name
	DataService.markDirty(player)
	PlotService.applySign(player)
	return { ok = true, storeName = name }
end

return PlotService
