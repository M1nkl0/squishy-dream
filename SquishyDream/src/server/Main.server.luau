--!strict
--[[
	Squishy Dream – server entry point.
	Wires remotes to services and pushes state snapshots to clients.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Config = require(Shared.Config)

local DataService = require(script.Parent.DataService)
local MonetizationService = require(script.Parent.MonetizationService)
local OrderService = require(script.Parent.OrderService)
local ShopService = require(script.Parent.ShopService)
local RemoteGuard = require(script.Parent.RemoteGuard)
local CafeService = require(script.Parent.CafeService)
local PlotService = require(script.Parent.PlotService)
local ShelfService = require(script.Parent.ShelfService)
local MinigameService = require(script.Parent.MinigameService)

Net.init()

local function fullState(player: Player): { [string]: any }
	local profile = DataService.get(player)
	if not profile then
		return { ready = false }
	end
	local d = profile.data
	local orders = OrderService.publicState(player)
	return {
		ready = true,
		coins = d.coins,
		level = d.level,
		owned = MonetizationService.ownedSet(player),
		passes = MonetizationService.passes(player),
		stats = d.stats,
		settings = d.settings,
		tutorialDone = d.tutorialDone,
		hearts = d.hearts,
		perfectStreak = d.perfectStreak,
		shelfOwned = d.shelfOwned,
		shelf = d.shelf,
		carrying = d.carrying ~= nil,
		collection = d.collection,
		storeName = d.storeName,
		minigameChoice = MinigameService.hasChoice(player),
		obbyClaimed = d.obbyClaimed,
		minigame = MinigameService.publicState(),
		dailyReadyIn = math.max(0, d.lastDaily + Config.DAILY_GIFT_COOLDOWN - os.time()),
		canSave = profile.canSave,
		offers = orders.offers,
		session = orders.session,
		prices = MonetizationService.prices(),
		premiumAvailability = MonetizationService.availability(),
	}
end

local stateSync = Net.event("StateSync")
local pendingSync: { [Player]: boolean } = {}
local function sync(player: Player)
	-- coalesce bursts of changes into one snapshot per frame
	if pendingSync[player] then
		return
	end
	pendingSync[player] = true
	task.defer(function()
		pendingSync[player] = nil
		if player.Parent then
			stateSync:FireClient(player, fullState(player))
		end
	end)
end

OrderService.setSyncCallback(sync)
ShopService.setSyncCallback(sync)
MonetizationService.setChangedCallback(function(player)
	OrderService.fillOffers(player)
	sync(player)
end)
MonetizationService.setGrantedCallback(function(player, items)
	-- feature the first wishable item of a new pack in the next order
	for _, it in items do
		if it.id ~= "none" then
			OrderService.featureNew(player, it.cat, it.id)
			break
		end
	end
end)

-- Remotes ----------------------------------------------------------------------
RemoteGuard.bind(Net.fn("GetState"), function(player)
	return { ok = true, state = fullState(player) }
end)
RemoteGuard.bind(Net.fn("AcceptOrder"), OrderService.accept)
RemoteGuard.bind(Net.fn("CompleteStage"), OrderService.completeStage)
RemoteGuard.bind(Net.fn("CancelOrder"), OrderService.cancel)
RemoteGuard.bind(Net.fn("ShipOrder"), OrderService.ship)
RemoteGuard.bind(Net.fn("BuyItem"), ShopService.buyItem)
RemoteGuard.bind(Net.fn("BuyUpgrade"), ShopService.buyUpgrade)
RemoteGuard.bind(Net.fn("ClaimDaily"), ShopService.claimDaily)
RemoteGuard.bind(Net.fn("SaveSettings"), ShopService.saveSettings)
RemoteGuard.bind(Net.fn("PromptPremium"), MonetizationService.prompt)
RemoteGuard.bind(Net.fn("FinishTutorial"), ShopService.finishTutorial)
RemoteGuard.bind(Net.fn("QuoteShip"), OrderService.quote)
RemoteGuard.bind(Net.fn("CafeBite"), CafeService.bite)
RemoteGuard.bind(Net.fn("BuyShelf"), function(player)
	local result = ShelfService.buy(player)
	if result.ok then
		sync(player)
	end
	return result
end)
RemoteGuard.bind(Net.fn("TakeSquishy"), function(player, slot)
	local result = ShelfService.take(player, slot)
	if result.ok then
		sync(player)
	end
	return result
end)
RemoteGuard.bind(Net.fn("ReturnSquishy"), function(player)
	local result = ShelfService.putBack(player)
	if result.ok then
		sync(player)
	end
	return result
end)
RemoteGuard.bind(Net.fn("SqueezeCarry"), ShelfService.squeeze)
RemoteGuard.bind(Net.fn("SetStoreName"), function(player, name)
	local result = PlotService.setStoreName(player, name)
	if result.ok then
		sync(player)
	end
	return result
end)
RemoteGuard.bind(Net.fn("MinigameAction"), MinigameService.action)

-- Players ----------------------------------------------------------------------
local function onPlayerAdded(player: Player)
	MonetizationService.playerAdded(player)
	player.CharacterAdded:Connect(function(char)
		local hum = char:WaitForChild("Humanoid") :: Humanoid
		hum.Died:Connect(function()
			OrderService.characterReset(player)
		end)
	end)
	player.CharacterRemoving:Connect(function()
		OrderService.characterReset(player)
	end)
	DataService.load(player)
	if not player.Parent then
		return
	end
	PlotService.hookCharacter(player)
	PlotService.assign(player)
	ShelfService.refresh(player)
	OrderService.playerReady(player)
	sync(player)
end

PlotService.start()
Players.PlayerAdded:Connect(onPlayerAdded)
for _, p in Players:GetPlayers() do
	task.spawn(onPlayerAdded, p)
end

Players.PlayerRemoving:Connect(function(player)
	OrderService.playerRemoving(player)
	ShelfService.playerRemoving(player)
	MinigameService.playerRemoving(player)
	PlotService.release(player)
	MonetizationService.playerRemoving(player)
	RemoteGuard.clear(player)
	DataService.release(player)
end)

MonetizationService.setProductHandler("CafeDonation", CafeService.recordDonation)
MonetizationService.setProductHandler("MinigameChoice", MinigameService.grantChoice)
MinigameService.setSyncCallback(sync)
DataService.start()
MonetizationService.start()
CafeService.start()
MinigameService.start()

-- Two road lanes. Standing on one raises WalkSpeed and eases the character
-- along that lane: west lane toward -Z, east lane toward +Z.
do
	local RunService = game:GetService("RunService")
	local BASE = 16
	local BOOST = 30
	local riding: { [Player]: number } = {}
	local function characterOf(hit: Instance): (Player?, Humanoid?)
		local model = hit:FindFirstAncestorOfClass("Model")
		local humanoid = model and model:FindFirstChildOfClass("Humanoid")
		local player = humanoid and Players:GetPlayerFromCharacter(model)
		if player and humanoid then
			return player, humanoid
		end
		return nil, nil
	end
	local function hookPad(pad: BasePart)
		local dir = pad:GetAttribute("LaneZ")
		if type(dir) ~= "number" or dir == 0 then
			dir = 1
		end
		pad.Touched:Connect(function(hit)
			local player, humanoid = characterOf(hit)
			if not player or not humanoid then
				return
			end
			riding[player] = dir
			humanoid.WalkSpeed = BOOST
		end)
		pad.TouchEnded:Connect(function(hit)
			local player, humanoid = characterOf(hit)
			if not player or not humanoid then
				return
			end
			task.delay(0.15, function()
				if not player.Parent or not humanoid.Parent then
					riding[player] = nil
					return
				end
				local root = humanoid.Parent:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") then
					local localPos = pad.CFrame:PointToObjectSpace(root.Position)
					local half = pad.Size / 2
					if math.abs(localPos.X) <= half.X + 1 and math.abs(localPos.Z) <= half.Z + 1 and localPos.Y < 8 then
						return
					end
				end
				if riding[player] == dir then
					riding[player] = nil
					humanoid.WalkSpeed = BASE
				end
			end)
		end)
	end
	local pads = workspace:WaitForChild("Map"):WaitForChild("Boosts")
	for _, d in pads:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "BoostPad" then
			hookPad(d)
		end
	end
	RunService.Heartbeat:Connect(function()
		for player, dir in riding do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
				humanoid.WalkSpeed = BOOST
				humanoid:Move(Vector3.new(0, 0, dir > 0 and 1 or -1), false)
			else
				riding[player] = nil
			end
		end
	end)
end

print("[SquishyDream] server ready")
