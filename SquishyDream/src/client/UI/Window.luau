--!strict
--[[
	Window – a reusable modal window (title bar, close button, body) used by
	the PC, Shop, Rewards and Settings screens. Only one is open at a time.
]]

local Kit = require(script.Parent.Kit)
local T = Kit.Theme

local Window = {}

export type Win = {
	gui: ScreenGui,
	frame: Frame,
	body: Frame,
	title: TextLabel,
	open: () -> (),
	close: () -> (),
	isOpen: () -> boolean,
	onClose: ((() -> ()) -> ()),
}

local openWindow: Win? = nil

function Window.closeAll()
	if openWindow then
		openWindow.close()
	end
end

function Window.anyOpen(): boolean
	return openWindow ~= nil
end

function Window.new(name: string, titleText: string, size: Vector2, titleColor: Color3?): Win
	local gui = Kit.screen(name, 30)
	gui.Enabled = false
	Kit.attachAutoScale(gui)
	local dim = Kit.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(80, 40, 60), BackgroundTransparency = 0.65, Parent = gui })
	local _ = dim
	local frame = Kit.panel({
		Name = "Window",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundColor3 = T.cream,
		StrokeThickness = 5,
		Radius = 26,
		Parent = gui,
	})
	local bar = Kit.new("Frame", { Name = "TitleBar", Size = UDim2.new(1, 0, 0, 58), BackgroundColor3 = titleColor or T.pink, Parent = frame })
	Kit.corner(24).Parent = bar
	Kit.new("Frame", { Position = UDim2.new(0, 0, 1, -20), Size = UDim2.new(1, 0, 0, 20), BackgroundColor3 = titleColor or T.pink, BorderSizePixel = 0, Parent = bar })
	local title = Kit.text({ Position = UDim2.fromOffset(24, 0), Size = UDim2.new(1, -100, 1, 0), Text = titleText, TextSize = 28, TextColor3 = T.white, TextXAlignment = Enum.TextXAlignment.Left, Parent = bar })
	local body = Kit.new("Frame", { Name = "Body", Position = UDim2.fromOffset(18, 70), Size = UDim2.new(1, -36, 1, -86), BackgroundTransparency = 1, Parent = frame })

	local closeCallbacks: { () -> () } = {}
	local win: Win
	local function close()
		if not gui.Enabled then
			return
		end
		gui.Enabled = false
		if openWindow == win then
			openWindow = nil
		end
		for _, cb in closeCallbacks do
			task.spawn(cb)
		end
	end
	Kit.button({
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(44, 44),
		Text = "X",
		TextSize = 24,
		BackgroundColor3 = T.pinkHot,
		Radius = 22,
		Parent = bar,
	}, close)

	win = {
		gui = gui,
		frame = frame,
		body = body,
		title = title,
		open = function()
			if openWindow and openWindow ~= win then
				openWindow.close()
			end
			openWindow = win
			gui.Enabled = true
			Kit.popIn(frame)
		end,
		close = close,
		isOpen = function()
			return gui.Enabled
		end,
		onClose = function(cb: () -> ())
			table.insert(closeCallbacks, cb)
		end,
	}
	return win
end

return Window
