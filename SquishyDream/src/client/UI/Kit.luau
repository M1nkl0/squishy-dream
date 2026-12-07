--!strict
--[[
	Kit – tiny UI toolkit: theme colours, element constructors, tweens,
	responsive scaling and toast notifications. Everything is built in code so
	the UI works without uploaded images.
]]

local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Kit = {}

Kit.Theme = {
	pink = Color3.fromRGB(247, 168, 196),
	pinkHot = Color3.fromRGB(240, 120, 165),
	pinkSoft = Color3.fromRGB(255, 226, 236),
	cream = Color3.fromRGB(255, 248, 240),
	creamDeep = Color3.fromRGB(255, 236, 222),
	lavender = Color3.fromRGB(201, 167, 240),
	lavenderDeep = Color3.fromRGB(150, 110, 210),
	mint = Color3.fromRGB(214, 240, 196),
	mintDeep = Color3.fromRGB(96, 130, 84),
	lemon = Color3.fromRGB(255, 236, 170),
	lemonDeep = Color3.fromRGB(232, 170, 70),
	sky = Color3.fromRGB(190, 225, 250),
	text = Color3.fromRGB(120, 72, 92),
	textSoft = Color3.fromRGB(168, 120, 140),
	white = Color3.new(1, 1, 1),
	shadow = Color3.fromRGB(200, 140, 165),
}

Kit.Font = Font.new("rbxasset://fonts/families/FredokaOne.json")
Kit.FontBody = Font.new("rbxasset://fonts/families/FredokaOne.json")
Kit.FontBold = Font.new("rbxasset://fonts/families/FredokaOne.json")

type Props = { [string]: any }

-- Generic constructor: Kit.new("Frame", {props}, {children})
function Kit.new(className: string, props: Props?, children: { Instance }?): any
	local inst = Instance.new(className)
	if props then
		for k, v in props do
			if k ~= "Parent" then
				(inst :: any)[k] = v
			end
		end
	end
	if children then
		for _, c in children do
			c.Parent = inst
		end
	end
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function Kit.corner(radius: number?): UICorner
	return Kit.new("UICorner", { CornerRadius = UDim.new(0, radius or 16) })
end

function Kit.stroke(color: Color3?, thickness: number?, transparency: number?): UIStroke
	return Kit.new("UIStroke", {
		Color = color or Kit.Theme.white,
		Thickness = thickness or 3,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function Kit.padding(px: number): UIPadding
	local u = UDim.new(0, px)
	return Kit.new("UIPadding", { PaddingTop = u, PaddingBottom = u, PaddingLeft = u, PaddingRight = u })
end

function Kit.list(dir: Enum.FillDirection?, pad: number?, hAlign: Enum.HorizontalAlignment?, vAlign: Enum.VerticalAlignment?): UIListLayout
	return Kit.new("UIListLayout", {
		FillDirection = dir or Enum.FillDirection.Vertical,
		Padding = UDim.new(0, pad or 8),
		HorizontalAlignment = hAlign or Enum.HorizontalAlignment.Center,
		VerticalAlignment = vAlign or Enum.VerticalAlignment.Top,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
end

function Kit.text(props: Props): TextLabel
	local defaults: Props = {
		BackgroundTransparency = 1,
		FontFace = Kit.Font,
		TextColor3 = Kit.Theme.text,
		TextScaled = false,
		TextSize = 24,
		TextWrapped = true,
		RichText = true,
	}
	for k, v in props do
		defaults[k] = v
	end
	if type(defaults.TextSize) == "number" and defaults.TextSize < 24 then
		defaults.TextSize = 24
	end
	local label = Kit.new("TextLabel", defaults)
	if defaults.TextScaled == true then
		local cap = Instance.new("UITextSizeConstraint")
		cap.MinTextSize = 24
		cap.MaxTextSize = 72
		cap.Parent = label
	end
	return label
end

-- Rounded "candy" panel
function Kit.panel(props: Props): Frame
	local defaults: Props = {
		BackgroundColor3 = Kit.Theme.cream,
		BorderSizePixel = 0,
	}
	for k, v in props do
		if k ~= "Radius" and k ~= "StrokeColor" and k ~= "StrokeThickness" then
			defaults[k] = v
		end
	end
	local f = Kit.new("Frame", defaults)
	Kit.corner(props.Radius or 22).Parent = f
	Kit.stroke(props.StrokeColor or Kit.Theme.pink, props.StrokeThickness or 4).Parent = f
	return f
end

local pressSound: (() -> ())? = nil
function Kit.setClickSound(fn: () -> ())
	pressSound = fn
end

-- Pill button with hover/press feedback. style = { bg, fg, stroke }
function Kit.button(props: Props, onClick: (() -> ())?): TextButton
	local bg = props.BackgroundColor3 or Kit.Theme.pink
	local defaults: Props = {
		BackgroundColor3 = bg,
		AutoButtonColor = false,
		FontFace = Kit.Font,
		TextColor3 = Kit.Theme.white,
		TextSize = 28,
		TextWrapped = true,
		Size = UDim2.fromOffset(180, 52),
		Text = "Button",
		RichText = true,
	}
	for k, v in props do
		if k ~= "StrokeColor" and k ~= "Radius" then
			defaults[k] = v
		end
	end
	if type(defaults.TextSize) == "number" and defaults.TextSize < 28 then
		defaults.TextSize = 28
	end
	if typeof(defaults.Size) == "UDim2" and defaults.Size.Y.Scale == 0 and defaults.Size.Y.Offset > 0 and defaults.Size.Y.Offset < 44 then
		defaults.Size = UDim2.new(defaults.Size.X.Scale, defaults.Size.X.Offset, 0, 44)
	end
	local b = Kit.new("TextButton", defaults) :: TextButton
	Kit.corner(props.Radius or 26).Parent = b
	Kit.stroke(props.StrokeColor or Kit.Theme.white, 3).Parent = b
	local scale = Kit.new("UIScale", { Scale = 1, Parent = b }) :: UIScale
	local info = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	b.MouseEnter:Connect(function()
		if b.Active then
			TweenService:Create(scale, info, { Scale = 1.05 }):Play()
		end
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(scale, info, { Scale = 1 }):Play()
	end)
	b.MouseButton1Down:Connect(function()
		if b.Active then
			TweenService:Create(scale, info, { Scale = 0.94 }):Play()
		end
	end)
	b.MouseButton1Up:Connect(function()
		TweenService:Create(scale, info, { Scale = 1 }):Play()
	end)
	if onClick then
		b.Activated:Connect(function()
			if not b.Active then
				return
			end
			if pressSound then
				pressSound()
			end
			onClick()
		end)
	end
	return b
end

function Kit.setEnabled(b: GuiButton, enabled: boolean)
	b.Active = enabled
	b.AutoButtonColor = false
	local base = b:GetAttribute("BaseTransparency") :: number?
	if base == nil then
		b:SetAttribute("BaseTransparency", b.BackgroundTransparency)
		base = b.BackgroundTransparency
	end
	b.BackgroundTransparency = enabled and (base :: number) or 0.55
	if b:IsA("TextButton") then
		b.TextTransparency = enabled and 0 or 0.4
	end
end

function Kit.tween(inst: Instance, time: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local t = TweenService:Create(inst, TweenInfo.new(time, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

-- Pop-in animation for panels
function Kit.popIn(gui: GuiObject)
	local s = gui:FindFirstChildOfClass("UIScale") or Kit.new("UIScale", { Parent = gui })
	s.Scale = 0.85
	gui.Visible = true
	Kit.tween(s, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
end

-- Responsive scale: designs are authored for ~1280x720.
function Kit.attachAutoScale(screenGui: ScreenGui): UIScale
	local scale = Kit.new("UIScale", { Parent = screenGui }) :: UIScale
	local function update()
		local cam = Workspace.CurrentCamera
		if not cam then
			return
		end
		local v = cam.ViewportSize
		local s = math.min(v.X / 1280, v.Y / 720)
		scale.Scale = math.clamp(s, 0.55, 1.4)
	end
	update()
	local cam = Workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	end
	return scale
end

function Kit.screen(name: string, order: number?): ScreenGui
	local player = Players.LocalPlayer
	local g = Kit.new("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = order or 1,
		Parent = player:WaitForChild("PlayerGui"),
	}) :: ScreenGui
	return g
end

function Kit.formatCoins(n: number): string
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return out
end

function Kit.formatTime(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	local h = math.floor(seconds / 3600)
	local m = math.floor((seconds % 3600) / 60)
	if h > 0 then
		return string.format("%dh %02dm", h, m)
	end
	local s = seconds % 60
	return string.format("%dm %02ds", m, s)
end

return Kit
