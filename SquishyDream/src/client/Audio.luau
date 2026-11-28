--!strict
--[[
	Audio – SoundGroups (Music / SFX / Ambience) with player volume settings,
	one-shot and looped sounds built from Shared.Sounds. Everything is local.
	The game is fully playable with all volumes at 0.
]]

local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sounds"))

local Audio = {}

local groups: { [string]: SoundGroup } = {}
for _, name in { "Music", "SFX", "Ambience" } do
	local g = Instance.new("SoundGroup")
	g.Name = "SD_" .. name
	g.Volume = 0.6
	g.Parent = SoundService
	groups[name] = g
end

local templates: { [string]: Sound } = {}
local function template(name: string): Sound?
	if templates[name] then
		return templates[name]
	end
	local def = Sounds[name]
	if not def or def.id == "" then
		return nil
	end
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = def.id
	s.Volume = def.volume
	s.PlaybackSpeed = def.speed
	s.Looped = def.looped == true
	s.SoundGroup = groups[def.group]
	templates[name] = s
	return s
end

-- Fire-and-forget one-shot. `pitchJitter` adds natural variation.
function Audio.play(name: string, pitchJitter: number?, volumeMul: number?, maxLength: number?)
	local t = template(name)
	if not t then
		return
	end
	local s = t:Clone()
	if pitchJitter then
		s.PlaybackSpeed = t.PlaybackSpeed * (1 + (math.random() * 2 - 1) * pitchJitter)
	end
	if volumeMul then
		s.Volume = t.Volume * volumeMul
	end
	s.Looped = false
	s.Parent = SoundService
	s:Play()
	local life = maxLength or 4
	task.delay(life, function()
		if maxLength then
			s:Stop()
		end
		s:Destroy()
	end)
end

export type Loop = { sound: Sound?, setVolume: (number) -> (), stop: () -> () }

-- Looped sound whose volume can be driven every frame (e.g. by stir speed).
function Audio.loop(name: string): Loop
	local t = template(name)
	if not t then
		return { sound = nil, setVolume = function(_v: number) end, stop = function() end }
	end
	local s = t:Clone()
	s.Looped = true
	s.Volume = 0
	s.Parent = SoundService
	s:Play()
	local base = t.Volume
	return {
		sound = s,
		setVolume = function(v: number)
			s.Volume = base * math.clamp(v, 0, 1)
		end,
		stop = function()
			s:Stop()
			s:Destroy()
		end,
	}
end

function Audio.setGroupVolume(group: string, v: number)
	local g = groups[group]
	if g then
		g.Volume = math.clamp(v, 0, 1)
	end
end

function Audio.getGroupVolume(group: string): number
	local g = groups[group]
	return g and g.Volume or 0
end

-- Positional pond / fountain ambience + optional music track.
function Audio.startWorld()
	local map = Workspace:WaitForChild("Map", 30)
	if map then
		for _, d in map:GetDescendants() do
			if d:IsA("BasePart") and d.Name == "AmbienceSource" then
				local t = template("PondAmbience")
				if t then
					local s = t:Clone()
					s.RollOffMode = Enum.RollOffMode.InverseTapered
					s.RollOffMinDistance = 8
					s.RollOffMaxDistance = 45
					s.Volume = t.Volume * 4 -- positional sounds fall off with distance
					s.Parent = d
					s:Play()
				end
			end
		end
	end
	local music = template("Music")
	if music then
		local m = music:Clone()
		m.Parent = SoundService
		m:Play()
	end
end

return Audio
