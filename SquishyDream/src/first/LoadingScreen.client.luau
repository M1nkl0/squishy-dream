--[[
	LoadingScreen (ReplicatedFirst)
	Replaces Roblox's default loading screen with the Squishy Dream loading
	scene (SquishyDream_Loading_scene.jpg), then shows the welcome menu
	(squishydream_welcome_scene.png) over a slow orbit of the plaza.

	Pixel-exact layout: every element is placed on a "design canvas" with the
	mockup's own pixel coordinates (2000 × 1415 for the loading scene, the
	819 × 1415 left panel for the welcome menu), so positions and sizes match
	the reference images at any resolution. The art itself comes from the
	uploaded images listed in Shared/Assets; until those IDs are filled in, a
	close recreation is drawn in the same rectangles.

	Performance: only the few UI images are preloaded (not the whole map), so
	the first seconds stay light on phones.
]]

local ReplicatedFirst = game:GetService("ReplicatedFirst")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

ReplicatedFirst:RemoveDefaultLoadingScreen()

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local FREDOKA = Font.new("rbxasset://fonts/families/FredokaOne.json")
local C = {
	pink = Color3.fromRGB(247, 168, 196),
	pinkDeep = Color3.fromRGB(232, 110, 160),
	lavender = Color3.fromRGB(196, 160, 244),
	lavenderDeep = Color3.fromRGB(140, 96, 210),
	barBorder = Color3.fromRGB(253, 196, 214),
	barBlue = Color3.fromRGB(191, 226, 245),
	barYellow = Color3.fromRGB(255, 235, 156),
	pawBlue = Color3.fromRGB(150, 200, 240),
	pct = Color3.fromRGB(162, 92, 84),
	pctOutline = Color3.fromRGB(145, 89, 74),
	cream = Color3.fromRGB(255, 246, 236),
	bear = Color3.fromRGB(255, 244, 232),
	brown = Color3.fromRGB(150, 96, 84),
	dark = Color3.fromRGB(96, 60, 60),
	white = Color3.new(1, 1, 1),
	star = Color3.fromRGB(255, 220, 110),
}

local function new(class: string, props: { [string]: any }, children: { Instance }?)
	local i = Instance.new(class)
	for k, v in props do
		if k ~= "Parent" then
			(i :: any)[k] = v
		end
	end
	if children then
		for _, c in children do
			c.Parent = i
		end
	end
	if props.Parent then
		i.Parent = props.Parent
	end
	return i
end
local function round(r: number?)
	return new("UICorner", { CornerRadius = r and UDim.new(0, r) or UDim.new(1, 0) })
end
local function stroke(color: Color3, t: number)
	return new("UIStroke", { Color = color, Thickness = t, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end
local function textStroke(color: Color3, t: number)
	return new("UIStroke", { Color = color, Thickness = t, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, LineJoinMode = Enum.LineJoinMode.Round })
end

-- Asset IDs ---------------------------------------------------------------------------
local Assets: { [string]: string } = {}
do
	-- don't keep the screen blank for long: fall back to the recreation after ~2 s
	local shared = ReplicatedStorage:WaitForChild("Shared", 2)
	local mod = shared and shared:WaitForChild("Assets", 1)
	if mod then
		local ok, result = pcall(require, mod)
		if ok and type(result) == "table" then
			Assets = result
		end
	end
end
local function asset(name: string): string
	local id = Assets[name]
	return type(id) == "string" and id or ""
end

-- Design canvas: a frame with the mockup's aspect ratio, centred and fitted
-- inside the screen. `px(x, y, w, h)` converts mockup pixels to canvas scale.
local function canvas(parent: Instance, w: number, h: number, anchorLeft: boolean?): (Frame, (number, number, number, number) -> (UDim2, UDim2))
	local f = new("Frame", {
		Name = "Canvas",
		BackgroundTransparency = 1,
		AnchorPoint = anchorLeft and Vector2.new(0, 0) or Vector2.new(0.5, 0.5),
		Position = anchorLeft and UDim2.fromScale(0, 0) or UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = parent,
	})
	new("UIAspectRatioConstraint", {
		AspectRatio = w / h,
		AspectType = anchorLeft and Enum.AspectType.ScaleWithParentSize or Enum.AspectType.FitWithinMaxSize,
		DominantAxis = anchorLeft and Enum.DominantAxis.Height or Enum.DominantAxis.Width,
		Parent = f,
	})
	local function px(x: number, y: number, ww: number, hh: number): (UDim2, UDim2)
		return UDim2.fromScale(x / w, y / h), UDim2.fromScale(ww / w, hh / h)
	end
	return f, px
end

--------------------------------------------------------------------------------
-- Recreated logo (fallback when the logo image isn't uploaded yet)
--------------------------------------------------------------------------------
local function buildLogoFallback(parent: Instance, pos: UDim2, size: UDim2)
	local logo = new("Frame", { Name = "Logo", BackgroundTransparency = 1, Position = pos, Size = size, Parent = parent })
	new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.64), Size = UDim2.fromScale(0.92, 0.5), Parent = logo }, { round(), new("UIStroke", { Color = Color3.fromRGB(170, 210, 245), Thickness = 9 }) })
	local head = new("Frame", { BackgroundColor3 = C.bear, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.0), Size = UDim2.fromScale(0.27, 0.36), ZIndex = 3, Parent = logo }, { round(), stroke(C.brown, 3) })
	for _, sx in { -1, 1 } do
		local ear = new("Frame", { BackgroundColor3 = C.bear, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5 + sx * 0.36, 0.1), Size = UDim2.fromScale(0.36, 0.32), ZIndex = 2, Parent = head }, { round(), stroke(C.brown, 3) })
		new("Frame", { BackgroundColor3 = C.pink, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.5, 0.5), ZIndex = 2, Parent = ear }, { round() })
		new("Frame", { BackgroundColor3 = C.dark, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5 + sx * 0.17, 0.55), Size = UDim2.fromScale(0.09, 0.12), ZIndex = 4, Parent = head }, { round() })
		new("Frame", { BackgroundColor3 = Color3.fromRGB(255, 170, 190), BackgroundTransparency = 0.25, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5 + sx * 0.3, 0.7), Size = UDim2.fromScale(0.2, 0.1), ZIndex = 4, Parent = head }, { round() })
		new("Frame", { BackgroundColor3 = C.bear, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5 + sx * 0.075, 0.37), Size = UDim2.fromScale(0.07, 0.07), ZIndex = 6, Parent = logo }, { round(), stroke(C.brown, 2) })
	end
	local function word(text: string, y: number, h: number, fill: Color3, inner: Color3)
		new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, y), Size = UDim2.fromScale(0.95, h), Text = text, TextScaled = true, FontFace = FREDOKA, TextColor3 = C.white, ZIndex = 4, Parent = logo }, { textStroke(C.white, 10) })
		new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, y), Size = UDim2.fromScale(0.95, h), Text = text, TextScaled = true, FontFace = FREDOKA, TextColor3 = fill, ZIndex = 5, Parent = logo }, { textStroke(inner, 3) })
	end
	word("Squishy", 0.5, 0.3, C.pink, C.pinkDeep)
	word("Dream", 0.77, 0.27, C.lavender, C.lavenderDeep)
	return logo
end

local function logo(parent: Instance, pos: UDim2, size: UDim2)
	if asset("Logo") ~= "" then
		return new("ImageLabel", { Name = "Logo", Image = asset("Logo"), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Stretch, Position = pos, Size = size, Parent = parent })
	end
	return buildLogoFallback(parent, pos, size)
end

--------------------------------------------------------------------------------
-- LOADING
--------------------------------------------------------------------------------
local loadingGui = new("ScreenGui", { Name = "SD_Loading", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 100, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = playerGui })
local root = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(252, 214, 220), Parent = loadingGui })
if asset("LoadingBackground") ~= "" then
	new("ImageLabel", { Name = "Bg", Image = asset("LoadingBackground"), ScaleType = Enum.ScaleType.Crop, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = root })
else
	local bg = new("Frame", { Name = "Bg", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.white, Parent = root })
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(246, 182, 208)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(252, 222, 214)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 244, 216)),
		}),
		Parent = bg,
	})
end
local lc, lpx = canvas(root, 2000, 1415)
do
	local p, s = lpx(462, 217, 1075, 722)
	logo(lc, p, s)
end
-- paw progress bar, measured from the mockup (outer 577..1299 × 1006..1150)
local barPos, barSize = lpx(577, 1006, 723, 145)
local barOuter = new("Frame", { Name = "Bar", BackgroundColor3 = C.barBorder, Position = barPos, Size = barSize, Parent = lc }, { round() })
new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(254, 171, 197), Color3.fromRGB(255, 221, 230)), Rotation = 0, Parent = barOuter })
local track = new("Frame", { Name = "Track", BackgroundColor3 = C.barYellow, Position = UDim2.fromScale(14 / 723, 14 / 145), Size = UDim2.fromScale(693 / 723, 118 / 145), Parent = barOuter }, { round() })
local fill = new("Frame", { Name = "Fill", BackgroundColor3 = C.barBlue, Size = UDim2.fromScale(0.08, 1), Parent = track }, { round() })
-- paw icon (white pad + 4 blue toes) sitting on the fill edge
local paw = new("Frame", { Name = "Paw", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.08, 0.5), Size = UDim2.fromScale(1.25, 1.25), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = 3, Parent = track })
new("Frame", { BackgroundColor3 = C.white, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.62), Size = UDim2.fromScale(0.62, 0.5), ZIndex = 3, Parent = paw }, { round(), stroke(C.pawBlue, 3) })
new("Frame", { BackgroundColor3 = C.pawBlue, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.64), Size = UDim2.fromScale(0.34, 0.27), ZIndex = 4, Parent = paw }, { round() })
for i, t in { { 0.2, 0.36 }, { 0.38, 0.18 }, { 0.62, 0.18 }, { 0.8, 0.36 } } do
	local toe = new("Frame", { BackgroundColor3 = C.white, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(t[1], t[2]), Size = UDim2.fromScale(0.24, 0.24), ZIndex = 3, Parent = paw }, { round(), stroke(C.pawBlue, 2) })
	new("Frame", { BackgroundColor3 = C.pawBlue, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.55, 0.55), ZIndex = 4, Parent = toe }, { round() })
	local _ = i
end
local pctPos, pctSize = lpx(1319, 1050, 160, 55)
local pct = new("TextLabel", { Name = "Percent", BackgroundTransparency = 1, Position = pctPos, Size = pctSize, Text = "0%", TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, FontFace = FREDOKA, TextColor3 = C.pct, Parent = lc }, { textStroke(C.pctOutline, 1.5) })

local target = 0.08
local shown = 0
local barConn = RunService.RenderStepped:Connect(function(dt)
	shown += (target - shown) * math.min(1, dt * 4)
	local v = math.max(0.08, shown)
	fill.Size = UDim2.fromScale(v, 1)
	paw.Position = UDim2.fromScale(v, 0.5)
	pct.Text = tostring(math.floor(shown * 100 + 0.5)) .. "%"
end)

-- preload just the UI art (light on phones)
task.spawn(function()
	local list: { any } = {}
	for _, d in loadingGui:GetDescendants() do
		if d:IsA("ImageLabel") then
			table.insert(list, d)
		end
	end
	for _, key in { "WelcomePanel", "BtnPlay", "BtnSetting", "BtnTutorial" } do
		if asset(key) ~= "" then
			table.insert(list, asset(key))
		end
	end
	if #list > 0 then
		pcall(function()
			ContentProvider:PreloadAsync(list)
		end)
	end
end)

local startTime = os.clock()
if not game:IsLoaded() then
	game.Loaded:Wait()
end
target = 0.45
local map = Workspace:WaitForChild("Map", 30)
target = 0.7
local remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
local getState = remotes and remotes:WaitForChild("GetState", 10)
if getState then
	for _ = 1, 20 do
		local ok, r = pcall(function()
			return (getState :: RemoteFunction):InvokeServer()
		end)
		if ok and type(r) == "table" and r.ok and r.state and r.state.ready then
			break
		end
		task.wait(0.75)
	end
end
target = 1
while os.clock() - startTime < 1.6 or shown < 0.985 do
	task.wait()
end
task.wait(0.2)

--------------------------------------------------------------------------------
-- WELCOME
--------------------------------------------------------------------------------
local welcomeGui = new("ScreenGui", { Name = "SD_Welcome", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 50, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = playerGui })
local holder = new("Frame", { Name = "Holder", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = welcomeGui })
local panel, wpx = canvas(holder, 819, 1415, true)
panel.Name = "Panel"
panel.ClipsDescendants = true
if asset("WelcomePanel") ~= "" then
	new("ImageLabel", { Name = "Bg", Image = asset("WelcomePanel"), ScaleType = Enum.ScaleType.Stretch, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = panel })
else
	new("Frame", { Name = "Bg", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 245, 232), Parent = panel })
	for row = 0, 9 do
		for col = 0, 3 do
			new("TextLabel", { BackgroundTransparency = 1, Text = "★", TextScaled = true, TextColor3 = C.white, TextTransparency = 0.35, FontFace = FREDOKA, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale((col + (row % 2) * 0.5) / 3.4 + 0.05, 0.1 + row * 0.1), Size = UDim2.fromScale(0.15, 0.08), Parent = panel })
		end
	end
	local function scallops(yCenter: number, a: Color3, b: Color3)
		for i = 0, 4 do
			local sc = new("Frame", { BackgroundColor3 = C.white, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(-0.0 + i * 0.25, yCenter), Size = UDim2.fromScale(0.255, 0.255), SizeConstraint = Enum.SizeConstraint.RelativeXX, ZIndex = 2, Parent = panel }, { round() })
			local keys = {}
			for k = 0, 5 do
				local c = (k % 2 == 0) and a or b
				table.insert(keys, ColorSequenceKeypoint.new(k / 6, c))
				table.insert(keys, ColorSequenceKeypoint.new(k == 5 and 1 or ((k + 1) / 6 - 0.001), c))
			end
			new("UIGradient", { Color = ColorSequence.new(keys), Parent = sc })
		end
	end
	scallops(-0.005, Color3.fromRGB(246, 180, 210), Color3.fromRGB(250, 214, 228))
	scallops(1.005, Color3.fromRGB(255, 236, 170), Color3.fromRGB(255, 246, 210))
end
do
	local p, s = wpx(54, 171, 728, 487)
	logo(panel, p, s)
end

-- buttons, exactly where the mockup has them
local function menuButton(key: string, rect: { number }, text: string, bg: Color3, border: Color3, fg: Color3, onClick: () -> ())
	local p, s = wpx(rect[1], rect[2], rect[3], rect[4])
	local b: GuiButton
	if asset(key) ~= "" then
		b = new("ImageButton", { Name = text, Image = asset(key), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Stretch, AutoButtonColor = false, Position = p, Size = s, ZIndex = 3, Parent = panel })
	else
		b = new("TextButton", {
			Name = text,
			Text = text,
			AutoButtonColor = false,
			FontFace = FREDOKA,
			TextScaled = true,
			TextColor3 = fg,
			BackgroundColor3 = bg,
			Position = p,
			Size = s,
			ZIndex = 3,
			Parent = panel,
		}, { round(), stroke(border, 4), new("UIPadding", { PaddingTop = UDim.new(0.18, 0), PaddingBottom = UDim.new(0.14, 0) }), textStroke(C.white, 2) })
	end
	local scale = new("UIScale", { Parent = b })
	b.MouseEnter:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1.05 }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1 }):Play()
	end)
	b.MouseButton1Down:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.08), { Scale = 0.95 }):Play()
	end)
	b.Activated:Connect(onClick)
	return b
end

-- slow orbit of the plaza on the right side of the screen
local camera = Workspace.CurrentCamera
local orbitConn: RBXScriptConnection? = nil
local focusPart = map and map:FindFirstChild("Plaza") and map.Plaza:FindFirstChild("MenuCameraTarget")
local center = focusPart and focusPart.Position or Vector3.new(0, 8, 0)
camera.CameraType = Enum.CameraType.Scriptable
camera.FieldOfView = 60
local angle = math.rad(110)
orbitConn = RunService.RenderStepped:Connect(function(dt)
	angle += dt * 0.045
	local pos = center + Vector3.new(math.cos(angle) * 78, 34, math.sin(angle) * 78)
	camera.CFrame = CFrame.lookAt(pos, center) * CFrame.Angles(0, math.rad(15), 0)
end)

-- fade the loading screen away to reveal the welcome menu
barConn:Disconnect()
for _, d in loadingGui:GetDescendants() do
	if d:IsA("GuiObject") then
		local props: { [string]: any } = { BackgroundTransparency = 1 }
		if d:IsA("TextLabel") then
			props.TextTransparency = 1
		elseif d:IsA("ImageLabel") then
			props.ImageTransparency = 1
		end
		TweenService:Create(d, TweenInfo.new(0.6), props):Play()
	elseif d:IsA("UIStroke") then
		TweenService:Create(d, TweenInfo.new(0.6), { Transparency = 1 }):Play()
	end
end
task.delay(0.7, function()
	loadingGui:Destroy()
end)

local closing = false
local function play(_showTutorial: boolean)
	if closing then
		return
	end
	closing = true
	-- Tutorial overlay is disabled for now. The welcome button still closes the menu.
	-- if _showTutorial then
	-- 	player:SetAttribute("SD_ShowTutorial", true)
	-- end
	if orbitConn then
		orbitConn:Disconnect()
		orbitConn = nil
	end
	TweenService:Create(panel, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromScale(-0.6, 0) }):Play()
	player:SetAttribute("SD_MenuClosed", true)
	task.delay(0.6, function()
		welcomeGui:Destroy()
	end)
end

-- rectangles = the cut-out button images (mockup pixels, incl. 2-3 px margin)
menuButton("BtnPlay", { 155, 727, 522, 133 }, "Play", Color3.fromRGB(214, 240, 196), Color3.fromRGB(84, 104, 80), Color3.fromRGB(104, 128, 92), function()
	play(false)
end)
menuButton("BtnSetting", { 157, 892, 517, 131 }, "Setting", Color3.fromRGB(201, 167, 240), Color3.fromRGB(120, 88, 176), Color3.fromRGB(150, 110, 210), function()
	player:SetAttribute("SD_OpenSettings", (player:GetAttribute("SD_OpenSettings") or 0) + 1)
end)
menuButton("BtnTutorial", { 158, 1064, 516, 130 }, "Tutorial", Color3.fromRGB(255, 236, 170), Color3.fromRGB(232, 170, 70), Color3.fromRGB(240, 186, 80), function()
	-- play(true)
	play(false)
end)
