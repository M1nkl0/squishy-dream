--!strict
--[[
	Pointer – one input model for mouse and touch.
	position : latest pointer position in screen pixels (GetMouseLocation space)
	down     : left mouse / touch / Space is held (and didn't start on a GUI)
	Also exposes `holdOverride` so on-screen hold buttons count as "down".
]]

local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local Pointer = {}

Pointer.position = Vector2.zero
Pointer.down = false
Pointer.holdOverride = false
Pointer.lastInputWasTouch = false
-- Counts every press (mouse / tap / Space / hold button). Reading the counter
-- instead of polling `down` means quick taps that start and end within one
-- frame are never missed.
Pointer.presses = 0

local activeTouch: InputObject? = nil

local function inset(): Vector2
	local tl = GuiService:GetGuiInset()
	return tl
end

UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
	local t = input.UserInputType
	if t == Enum.UserInputType.Touch then
		Pointer.lastInputWasTouch = true
		if not processed then
			activeTouch = input
			Pointer.down = true
			Pointer.presses += 1
			Pointer.position = Vector2.new(input.Position.X, input.Position.Y) + inset()
		end
	elseif t == Enum.UserInputType.MouseButton1 then
		Pointer.lastInputWasTouch = false
		if not processed then
			Pointer.down = true
			Pointer.presses += 1
		end
	elseif t == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.Space and not processed then
		Pointer.down = true
		Pointer.presses += 1
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	local t = input.UserInputType
	if t == Enum.UserInputType.Touch then
		if input == activeTouch then
			activeTouch = nil
			Pointer.down = false
		end
	elseif t == Enum.UserInputType.MouseButton1 then
		Pointer.down = false
	elseif t == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.Space then
		Pointer.down = false
	end
end)

UserInputService.InputChanged:Connect(function(input: InputObject)
	local t = input.UserInputType
	if t == Enum.UserInputType.MouseMovement then
		Pointer.lastInputWasTouch = false
		Pointer.position = UserInputService:GetMouseLocation()
	elseif t == Enum.UserInputType.Touch then
		Pointer.lastInputWasTouch = true
		if input == activeTouch or activeTouch == nil then
			Pointer.position = Vector2.new(input.Position.X, input.Position.Y) + inset()
		end
	end
end)

-- Window lost focus etc: never leave a "stuck" hold.
UserInputService.WindowFocusReleased:Connect(function()
	Pointer.down = false
	Pointer.holdOverride = false
	activeTouch = nil
end)

-- on-screen hold button pressed
function Pointer.press()
	Pointer.holdOverride = true
	Pointer.presses += 1
end

function Pointer.isHolding(): boolean
	return Pointer.down or Pointer.holdOverride
end

function Pointer.isTouchDevice(): boolean
	return UserInputService.TouchEnabled and not UserInputService.MouseEnabled
end

function Pointer.reset()
	Pointer.down = false
	Pointer.holdOverride = false
	activeTouch = nil
end

return Pointer
