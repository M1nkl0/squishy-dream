--!strict
--[[
	SettingsUI – volume sliders for Music / Sound effects / Ambience, a
	Graphics switch (Auto / Low / High) – all saved to the player's profile –
	save status, and a tutorial replay button.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))

local Client = script.Parent.Parent
local Kit = require(script.Parent.Kit)
local Window = require(script.Parent.Window)
local State = require(Client.State)
local Audio = require(Client.Audio)
local Graphics = require(Client.Graphics)

local T = Kit.Theme
local SettingsUI = {}

local win = Window.new("SettingsUI", "⚙ Settings", Vector2.new(560, 500), T.lavender)
win.gui.DisplayOrder = 60 -- above the welcome menu
local list = Kit.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = win.body })
Kit.list(Enum.FillDirection.Vertical, 12).Parent = list

local values: { [string]: number } = { music = 0.5, sfx = 0.8, ambience = 0.6, graphics = 0 }
local GROUP: { [string]: string } = { music = "Music", sfx = "SFX", ambience = "Ambience" }
local knobs: { [string]: Frame } = {}
local pctLabels: { [string]: TextLabel } = {}
local dirty = false
local tutorialCallback: (() -> ())? = nil

local function apply(key: string, v: number)
	values[key] = v
	Audio.setGroupVolume(GROUP[key], v)
	if knobs[key] then
		knobs[key].Position = UDim2.fromScale(v, 0.5)
	end
	if pctLabels[key] then
		pctLabels[key].Text = tostring(math.floor(v * 100 + 0.5)) .. "%"
	end
end

local function sliderRow(key: string, label: string, order: number)
	local row = Kit.new("Frame", { Size = UDim2.new(1, 0, 0, 56), BackgroundTransparency = 1, LayoutOrder = order, Parent = list })
	Kit.text({ Size = UDim2.new(0, 160, 1, 0), Text = label, TextSize = 21, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
	local track = Kit.new("TextButton", { Text = "", AutoButtonColor = false, Position = UDim2.new(0, 170, 0.5, -10), Size = UDim2.new(1, -260, 0, 20), BackgroundColor3 = T.pinkSoft, Parent = row }) :: TextButton
	Kit.corner(10).Parent = track
	Kit.stroke(T.pink, 2).Parent = track
	local knob = Kit.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(values[key], 0.5), Size = UDim2.fromOffset(30, 30), BackgroundColor3 = T.pinkHot, ZIndex = 2, Parent = track })
	Kit.corner(15).Parent = knob
	Kit.stroke(T.white, 3).Parent = knob
	knobs[key] = knob
	pctLabels[key] = Kit.text({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.new(0, 70, 1, 0), Text = "", TextSize = 19, Parent = row })
	local dragging = false
	local function update(x: number)
		local a = math.clamp((x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
		apply(key, a)
		dirty = true
	end
	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			update(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			update(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end

sliderRow("music", "🎵 Music", 1)
sliderRow("sfx", "✨ Sounds", 2)
sliderRow("ambience", "🌸 Ambience", 3)

-- Graphics: Auto / Low / High ------------------------------------------------
local gfxRow = Kit.new("Frame", { Size = UDim2.new(1, 0, 0, 52), BackgroundTransparency = 1, LayoutOrder = 4, Parent = list })
Kit.text({ Size = UDim2.new(0, 160, 1, 0), Text = "🖥 Graphics", TextSize = 21, TextXAlignment = Enum.TextXAlignment.Left, Parent = gfxRow })
local gfxButtons: { [string]: TextButton } = {}
local function refreshGfx()
	for m, b in gfxButtons do
		b.BackgroundColor3 = (Graphics.mode() == m) and T.pinkHot or T.lavender
	end
end
for i, m in { "auto", "low", "high" } do
	local label = m == "auto" and "Auto" or (m == "low" and "Low" or "High")
	gfxButtons[m] = Kit.button({ Position = UDim2.new(0, 170 + (i - 1) * 112, 0.5, -20), Size = UDim2.fromOffset(104, 40), Text = label, TextSize = 18, BackgroundColor3 = T.lavender, Parent = gfxRow }, function()
		Graphics.setMode(m :: Graphics.Mode)
		values.graphics = Graphics.toNumber(m :: Graphics.Mode)
		dirty = true
		refreshGfx()
	end)
end
refreshGfx()
local gfxNote = Kit.text({ Size = UDim2.new(1, 0, 0, 22), Text = "Low turns off shadows, glow and most sparkles for older phones and PCs.", TextSize = 13, FontFace = Kit.FontBody, TextColor3 = T.textSoft, LayoutOrder = 5, Parent = list })
local _ = gfxNote
local note = Kit.text({ Size = UDim2.new(1, 0, 0, 40), Text = "No music track is installed yet – music plays once one is added.", TextSize = 13, FontFace = Kit.FontBody, TextColor3 = T.textSoft, LayoutOrder = 6, Parent = list })
local saveStatus = Kit.text({ Size = UDim2.new(1, 0, 0, 26), Text = "", TextSize = 15, FontFace = Kit.FontBody, LayoutOrder = 7, Parent = list })
Kit.button({ Size = UDim2.fromOffset(240, 50), Text = "Replay tutorial", TextSize = 20, BackgroundColor3 = T.lemonDeep, LayoutOrder = 8, Parent = list }, function()
	win.close()
	if tutorialCallback then
		tutorialCallback()
	end
end)

function SettingsUI.setMusicAvailable(available: boolean)
	note.Visible = not available
end

function SettingsUI.onTutorial(cb: () -> ())
	tutorialCallback = cb
end

-- Apply saved settings once they arrive from the server.
local appliedFromServer = false
State.Changed:Connect(function(s)
	if s.ready and s.settings and not appliedFromServer then
		appliedFromServer = true
		for key in GROUP do
			local v = s.settings[key]
			if type(v) == "number" then
				apply(key, v)
			end
		end
		local g = s.settings.graphics
		values.graphics = type(g) == "number" and g or 0
		Graphics.setMode(Graphics.fromNumber(values.graphics))
		refreshGfx()
	end
	saveStatus.Text = s.canSave == false and "⚠ Saving is unavailable this session" or "✓ Progress & settings save automatically"
end)

for key in GROUP do
	apply(key, values[key])
end

win.onClose(function()
	if dirty then
		dirty = false
		task.spawn(Net.call, "SaveSettings", values)
	end
end)

function SettingsUI.open()
	win.open()
end

return SettingsUI
