--!strict
--[[
	Squishy Dream – client entry point.
	Waits for the welcome menu (ReplicatedFirst/LoadingScreen) to close, then
	shows the HUD, hands the camera back to third person and wires the
	world's proximity prompts to the right screens.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sounds"))
local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))

local Client = script.Parent
local Kit = require(Client.UI.Kit)
local State = require(Client.State)
local Audio = require(Client.Audio)
local CameraController = require(Client.CameraController)
local CraftingController = require(Client.Crafting.CraftingController)
local Hud = require(Client.UI.Hud)
local PcUI = require(Client.UI.PcUI)
local ShopUI = require(Client.UI.ShopUI)
local RewardsUI = require(Client.UI.RewardsUI)
local SettingsUI = require(Client.UI.SettingsUI)
local Window = require(Client.UI.Window)
local CafeController = require(Client.CafeController)
local CarryController = require(Client.CarryController)
local Plot = require(Client.Plot)
local CollectionUI = require(Client.UI.CollectionUI)
local MinigameUI = require(Client.UI.MinigameUI)
local NameShopUI = require(Client.UI.NameShopUI)

local player = Players.LocalPlayer

Kit.setClickSound(function()
	Audio.play("UiClick", 0.05)
end)
State.init()
task.spawn(Audio.startWorld)
task.spawn(Hud.createWorldLabels)
SettingsUI.setMusicAvailable(Sounds.Music.id ~= "")
-- Tutorial replay from settings is disabled for now. Hud.showTutorial stays in place.
-- SettingsUI.onTutorial(Hud.showTutorial)

task.spawn(CafeController.start)
task.spawn(CarryController.start)
task.spawn(require(Client.Graphics).start)
-- Warm up the squishy/tool meshes in the background (after the first few
-- seconds, so it never competes with the loading screen) – previews on the
-- PC and at the bench then appear instantly instead of popping in.
task.delay(4, function()
	local lib = game:GetService("ReplicatedStorage"):FindFirstChild("AssetLibrary")
	if lib then
		pcall(function()
			game:GetService("ContentProvider"):PreloadAsync({ lib })
		end)
	end
end)
ShopUI.onShowDecor(function(level: number, owned: boolean?)
	task.spawn(Hud.showDecor, level, owned)
end)

Hud.onButton("Shop", function()
	ShopUI.open()
end)
Hud.onButton("Book", function()
	CollectionUI.open()
end)
Hud.onButton("Games", function()
	MinigameUI.open()
end)
Hud.onButton("Rewards", function()
	RewardsUI.open()
end)
Hud.onButton("Settings", function()
	SettingsUI.open()
end)
Hud.onTutorialDone = function()
	NameShopUI.open()
end

player:GetAttributeChangedSignal("SD_Plot"):Connect(function()
	Hud.createWorldLabels()
	if State.data.ready then
		Hud.applyDecor(State.data.level or 1)
	end
end)

-- Proximity prompts -> screens
ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, who: Player)
	if who ~= player or CraftingController.isActive() then
		return
	end
	local mine = prompt.Name == "PCPrompt" or prompt.Name == "ShopPrompt" or prompt.Name == "BenchPrompt" or prompt.Name == "NamePrompt" or prompt.Name == "ShelfPrompt" or prompt.Name == "TakePrompt"
	if mine and not Plot.contains(prompt) then
		return
	end
	if prompt.Name == "PCPrompt" then
		PcUI.open()
	elseif prompt.Name == "ShopPrompt" then
		ShopUI.open()
	elseif prompt.Name == "NamePrompt" then
		NameShopUI.open()
	elseif prompt.Name == "TakePrompt" then
		local r = Net.call("TakeSquishy", prompt:GetAttribute("Slot"))
		if not r.ok and r.err then
			Hud.toast(r.err)
		end
	elseif prompt.Name == "ShelfPrompt" then
		if State.data.carrying then
			local r = Net.call("ReturnSquishy")
			Hud.toast(r.ok and "Back on the shelf ♡" or (r.err or "Couldn't put it back."))
		else
			CollectionUI.open()
		end
	elseif prompt.Name == "DonatePrompt" then
		local r = Net.call("PromptPremium", "CafeDonation")
		if not r.ok and r.err then
			Hud.toast(r.err)
		end
	elseif prompt.Name == "MinigamePrompt" then
		MinigameUI.open()
	elseif prompt.Name == "GiftPrompt" or prompt.Name == "PremiumPrompt" then
		RewardsUI.open()
	elseif prompt.Name == "BenchPrompt" then
		local s = State.data
		if s.session then
			Window.closeAll()
			CraftingController.begin(s.session)
		else
			Hud.toast("Accept an order at the PC desk first ♡")
		end
	end
end)

CraftingController.onFinished(function(shipped: boolean, paid: number?)
	Hud.setCrafting(false)
	if shipped and paid then
		Hud.toast("Shipped! You earned " .. Kit.formatCoins(paid) .. " coins ♡")
	end
end)

-- hide the HUD while crafting
task.spawn(function()
	local was = false
	while true do
		task.wait(0.2)
		local now = CraftingController.isActive()
		if now ~= was then
			was = now
			if player:GetAttribute("SD_MenuClosed") then
				Hud.setCrafting(now)
			end
		end
	end
end)

-- Welcome menu hooks (set by ReplicatedFirst/LoadingScreen)
player:GetAttributeChangedSignal("SD_OpenSettings"):Connect(function()
	SettingsUI.open()
end)

local function enterGame()
	Hud.setVisible(true)
	CameraController.toThirdPerson(1.4)
	local s = State.data
	-- Tutorial overlay is disabled for now. Hud.showTutorial and FinishTutorial stay in place.
	-- if player:GetAttribute("SD_ShowTutorial") or (s.ready and s.tutorialDone == false) then
	-- 	task.wait(0.6)
	-- 	Hud.showTutorial()
	-- elseif s.ready and (s.storeName == nil or s.storeName == "") then
	if s.ready and (s.storeName == nil or s.storeName == "") then
		NameShopUI.open()
	end
end

if UserInputService.TouchEnabled then
	local jumpGui = Instance.new("ScreenGui")
	jumpGui.Name = "TouchJump"
	jumpGui.ResetOnSpawn = false
	jumpGui.DisplayOrder = 20
	jumpGui.Parent = player:WaitForChild("PlayerGui")
	local jump = Instance.new("TextButton")
	jump.Name = "Jump"
	jump.AnchorPoint = Vector2.new(1, 1)
	jump.Position = UDim2.new(1, -24, 1, -28)
	jump.Size = UDim2.fromOffset(88, 88)
	jump.BackgroundColor3 = Color3.fromRGB(255, 214, 120)
	jump.Text = "Jump"
	jump.TextSize = 22
	jump.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	jump.TextColor3 = Color3.fromRGB(120, 72, 92)
	jump.AutoButtonColor = true
	jump.Parent = jumpGui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = jump
	jump.Activated:Connect(function()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Jump = true
		end
	end)
end

if player:GetAttribute("SD_MenuClosed") then
	task.spawn(enterGame)
else
	player:GetAttributeChangedSignal("SD_MenuClosed"):Connect(function()
		if player:GetAttribute("SD_MenuClosed") then
			enterGame()
		end
	end)
end
