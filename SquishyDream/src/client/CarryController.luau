--!strict
-- Squeeze a squishy you picked up from your shelf.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))

local CarryController = {}

local hooked: { [Tool]: boolean } = {}

local function hook(tool: Instance)
	if not tool:IsA("Tool") or tool.Name ~= "PocketSquishy" or hooked[tool] then
		return
	end
	hooked[tool] = true
	tool.Activated:Connect(function()
		Net.call("SqueezeCarry")
	end)
	tool.Destroying:Connect(function()
		hooked[tool] = nil
	end)
end

local function watch(container: Instance?)
	if not container then
		return
	end
	for _, child in container:GetChildren() do
		hook(child)
	end
	container.ChildAdded:Connect(hook)
end

function CarryController.start()
	local player = Players.LocalPlayer
	watch(player:WaitForChild("Backpack"))
	player.CharacterAdded:Connect(function(character)
		watch(character)
	end)
	if player.Character then
		watch(player.Character)
	end
end

return CarryController
