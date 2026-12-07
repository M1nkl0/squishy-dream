--!strict
--[[
	CameraController
	* Third person: Roblox's default (Custom) camera with comfortable zoom limits.
	* Focus views (workbench first-person, PC screen): smooth tween from the
	  current camera to a fixed CFrame, Scriptable while focused.
	* Return: tween to a third-person pose behind the character at the default
	  zoom distance, then hand back to the Custom camera – no snap.
	* Menu orbit: slow cinematic orbit around the plaza behind the welcome UI.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local CameraController = {}

local player = Players.LocalPlayer
local DEFAULT_FOV = 70
local mode = "Third" -- "Third" | "Focus" | "Orbit" | "Transition"
local activeTween: Tween? = nil
local hideCharacters = false
local orbitConn: RBXScriptConnection? = nil
local transitionId = 0

local function cam(): Camera
	return Workspace.CurrentCamera :: Camera
end

function CameraController.mode(): string
	return mode
end

local function cancelTween()
	if activeTween then
		activeTween:Cancel()
		activeTween = nil
	end
end

local function tweenTo(cf: CFrame, fov: number, duration: number): Tween
	cancelTween()
	local c = cam()
	local t = TweenService:Create(c, TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
		CFrame = cf,
		FieldOfView = fov,
	})
	activeTween = t
	t:Play()
	return t
end

-- Hide characters locally (first-person bench view keeps the work area clear).
RunService:BindToRenderStep("SD_HideCharacters", Enum.RenderPriority.Camera.Value + 2, function()
	if not hideCharacters then
		return
	end
	for _, p in Players:GetPlayers() do
		local char = p.Character
		if char then
			for _, d in char:GetDescendants() do
				if d:IsA("BasePart") or d:IsA("Decal") then
					d.LocalTransparencyModifier = 1
				end
			end
		end
	end
end)

local function restoreCharacters()
	for _, p in Players:GetPlayers() do
		local char = p.Character
		if char then
			for _, d in char:GetDescendants() do
				if d:IsA("BasePart") or d:IsA("Decal") then
					d.LocalTransparencyModifier = 0
				end
			end
		end
	end
end

-- Smoothly move into a fixed view (e.g. the workbench). Returns when done.
function CameraController.focus(target: CFrame, fov: number?, duration: number?, hideChars: boolean?)
	CameraController.stopOrbit()
	transitionId += 1
	local myId = transitionId
	local c = cam()
	c.CameraType = Enum.CameraType.Scriptable
	mode = "Transition"
	hideCharacters = hideChars == true
	local t = tweenTo(target, fov or DEFAULT_FOV, duration or 1.1)
	t.Completed:Wait()
	if myId == transitionId then
		mode = "Focus"
	end
end

-- Third-person pose behind the character, matching the default camera zoom.
local function thirdPersonPose(): CFrame?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local head = char and char:FindFirstChild("Head") :: BasePart?
	if not root then
		return nil
	end
	local focus = (head and head.Position or root.Position + Vector3.new(0, 1.5, 0)) + Vector3.new(0, 0.5, 0)
	local back = -root.CFrame.LookVector
	local pos = focus + back * 11 + Vector3.new(0, 4.2, 0)
	return CFrame.lookAt(pos, focus)
end

function CameraController.toThirdPerson(duration: number?)
	CameraController.stopOrbit()
	transitionId += 1
	local myId = transitionId
	local c = cam()
	local pose = thirdPersonPose()
	hideCharacters = false
	restoreCharacters()
	if pose and c.CameraType == Enum.CameraType.Scriptable then
		mode = "Transition"
		local total = math.max(duration or 1.0, 1.6)
		-- arc over the character's head instead of passing through it
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and (c.CFrame.Position - root.Position).Magnitude < 9 then
			local focus = root.Position + Vector3.new(0, 2, 0)
			local mid = CFrame.lookAt(focus + Vector3.new(0, 7, 0) - root.CFrame.LookVector * 3, focus)
			local t1 = tweenTo(mid, (c.FieldOfView + DEFAULT_FOV) / 2, total * 0.45)
			t1.Completed:Wait()
			if myId ~= transitionId then
				return
			end
		end
		local t = tweenTo(pose, DEFAULT_FOV, total * 0.6)
		t.Completed:Wait()
	end
	if myId ~= transitionId then
		return -- another transition started meanwhile
	end
	activeTween = nil
	c.FieldOfView = DEFAULT_FOV
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		c.CameraSubject = hum
	end
	c.CameraType = Enum.CameraType.Custom
	mode = "Third"
end

-- Instantly restore third person (used for error recovery / respawn).
function CameraController.reset()
	transitionId += 1
	cancelTween()
	CameraController.stopOrbit()
	hideCharacters = false
	restoreCharacters()
	local c = cam()
	c.FieldOfView = DEFAULT_FOV
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		c.CameraSubject = hum
	end
	c.CameraType = Enum.CameraType.Custom
	mode = "Third"
end

function CameraController.startOrbit(center: Vector3, radius: number, height: number)
	CameraController.stopOrbit()
	local c = cam()
	c.CameraType = Enum.CameraType.Scriptable
	c.FieldOfView = 60
	mode = "Orbit"
	local angle = math.rad(200)
	orbitConn = RunService.RenderStepped:Connect(function(dt: number)
		angle += dt * 0.05
		local pos = center + Vector3.new(math.cos(angle) * radius, height, math.sin(angle) * radius)
		c.CFrame = CFrame.lookAt(pos, center + Vector3.new(0, 4, 0))
	end)
end

function CameraController.stopOrbit()
	if orbitConn then
		orbitConn:Disconnect()
		orbitConn = nil
	end
end

player.CharacterAdded:Connect(function()
	if mode ~= "Orbit" then
		task.defer(CameraController.reset)
	end
end)

return CameraController
