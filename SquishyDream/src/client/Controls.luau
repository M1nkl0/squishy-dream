--!strict
--[[
	Controls – temporarily disables the default movement controls (keyboard,
	gamepad and the mobile thumbstick) while a menu or the workbench view is
	open, without touching Humanoid properties (the server owns those).
]]

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local Controls = {}

local locks: { [string]: boolean } = {}
local controls: any = nil

local function getControls(): any
	if controls then
		return controls
	end
	local ok, result = pcall(function()
		local ps = Players.LocalPlayer:WaitForChild("PlayerScripts")
		local pm = require(ps:WaitForChild("PlayerModule") :: ModuleScript) :: any
		return pm:GetControls()
	end)
	if ok then
		controls = result
	end
	return controls
end

local function apply()
	local c = getControls()
	if not c then
		return
	end
	if next(locks) ~= nil then
		c:Disable()
	else
		c:Enable()
	end
end

-- hide the tool hotbar (café snacks) while crafting
local function setBackpack(enabled: boolean)
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, enabled)
	end)
	if not enabled then
		local char = Players.LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum:UnequipTools()
		end
	end
end

function Controls.lock(reason: string)
	locks[reason] = true
	apply()
	if reason == "crafting" then
		setBackpack(false)
	end
end

function Controls.unlock(reason: string)
	locks[reason] = nil
	apply()
	if reason == "crafting" then
		setBackpack(true)
	end
end

return Controls
