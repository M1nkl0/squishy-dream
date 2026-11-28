--!strict
--[[
	Graphics – keeps the game smooth on the weakest supported devices
	(2 GB phones such as the iPhone 6s, Android 8 phones, old PCs).

	Modes (Settings → Graphics):
	  Auto  – phones/tablets start in Low; any device drops to Low if the frame
	          rate stays under ~40 FPS for a few seconds. Never switches back up
	          by itself (no flicker).
	  Low   – no global shadows, no bloom/sun rays, map lights off, fewer petals
	          and sparkles.
	  High  – everything on.
	All changes are local to this player (Lighting is changed on the client only).
]]

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Graphics = {}

export type Mode = "auto" | "low" | "high"

local mode: Mode = "auto"
local low = false
local saved: { [Instance]: { [string]: any } } = {}
local listeners: { (boolean) -> () } = {}

local function remember(inst: Instance, prop: string)
	local t = saved[inst]
	if not t then
		t = {}
		saved[inst] = t
	end
	if t[prop] == nil then
		t[prop] = (inst :: any)[prop]
	end
end

local function set(inst: Instance, prop: string, value: any)
	remember(inst, prop)
	pcall(function()
		(inst :: any)[prop] = value
	end)
end

local function restoreAll()
	for inst, props in saved do
		if inst.Parent then
			for prop, value in props do
				pcall(function()
					(inst :: any)[prop] = value
				end)
			end
		end
	end
	saved = {}
end

local function applyLow()
	set(Lighting, "GlobalShadows", false)
	set(Lighting, "EnvironmentSpecularScale", 0)
	for _, e in Lighting:GetChildren() do
		if e:IsA("BloomEffect") or e:IsA("SunRaysEffect") or e:IsA("DepthOfFieldEffect") or e:IsA("BlurEffect") then
			set(e, "Enabled", false)
		end
	end
	local map = Workspace:FindFirstChild("Map")
	if map then
		for _, d in map:GetDescendants() do
			if d:IsA("PointLight") or d:IsA("SpotLight") or d:IsA("SurfaceLight") then
				set(d, "Enabled", false)
			elseif d:IsA("ParticleEmitter") then
				set(d, "Rate", (d :: ParticleEmitter).Rate * 0.3)
			elseif d:IsA("BasePart") and d:GetAttribute("LowDetail") then
				set(d, "Transparency", 1) -- hidden parts are not drawn at all
			end
		end
	end
end

local function apply(newLow: boolean)
	if newLow == low then
		return
	end
	low = newLow
	restoreAll()
	if low then
		applyLow()
	end
	for _, cb in listeners do
		task.spawn(cb, low)
	end
end

local function isPhoneOrTablet(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

function Graphics.isLow(): boolean
	return low
end

function Graphics.mode(): Mode
	return mode
end

function Graphics.onChanged(cb: (boolean) -> ())
	table.insert(listeners, cb)
end

function Graphics.setMode(m: Mode)
	mode = m
	if m == "low" then
		apply(true)
	elseif m == "high" then
		apply(false)
	else
		apply(isPhoneOrTablet())
	end
end

-- settings number ↔ mode (0 auto, 1 low, 2 high)
function Graphics.fromNumber(n: number?): Mode
	if n == 1 then
		return "low"
	elseif n == 2 then
		return "high"
	end
	return "auto"
end

function Graphics.toNumber(m: Mode): number
	return if m == "low" then 1 elseif m == "high" then 2 else 0
end

-- Auto mode watchdog: average frame rate over 6-second windows.
function Graphics.start()
	Graphics.setMode(mode)
	task.spawn(function()
		task.wait(12) -- skip loading / first spawn
		while true do
			local frames, t0 = 0, os.clock()
			while os.clock() - t0 < 6 do
				RunService.RenderStepped:Wait()
				frames += 1
			end
			local fps = frames / (os.clock() - t0)
			if mode == "auto" and not low and fps < 40 then
				apply(true)
			end
		end
	end)
	-- re-apply to map parts that stream in or get rebuilt later
	local map = Workspace:WaitForChild("Map", 30)
	if map then
		map.DescendantAdded:Connect(function(d)
			if low and (d:IsA("PointLight") or d:IsA("SpotLight") or d:IsA("SurfaceLight")) then
				set(d, "Enabled", false)
			end
		end)
	end
end

return Graphics
