--!strict
--[[
	Fx – small shared visual helpers: rainbow / pearl coating colour cycling,
	twinkling glints and sparkle bursts. Only registered parts are animated, and
	each part is checked at most every other frame to stay cheap on mobile.
]]

local RunService = game:GetService("RunService")

local Graphics = require(script.Parent.Graphics)

local Fx = {}

local rainbowParts: { [BasePart]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local pearlParts: { [BasePart]: number } = setmetatable({}, { __mode = "k" }) :: any
local glints: { [BasePart]: number } = setmetatable({}, { __mode = "k" }) :: any

function Fx.registerModel(model: Instance)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			if d:GetAttribute("Rainbow") then
				rainbowParts[d] = true
			end
			local pearl = d:GetAttribute("Pearl")
			if type(pearl) == "number" then
				pearlParts[d] = pearl
			end
			if d:GetAttribute("Role") == "Glint" then
				glints[d] = math.random() * 10
			end
		end
	end
end

local frame = 0
RunService.RenderStepped:Connect(function()
	frame += 1
	if frame % 2 == 1 then
		return
	end
	local t = os.clock()
	for part in rainbowParts do
		if part.Parent then
			local h = (t * 0.15 + part.Position.Y * 0.08) % 1
			part.Color = Color3.fromHSV(h, 0.35, 1)
		else
			rainbowParts[part] = nil
		end
	end
	for part, sat in pearlParts do
		if part.Parent then
			local h = (t * 0.08 + part.Position.X * 0.15 + part.Position.Y * 0.1) % 1
			part.Color = Color3.fromHSV(h, sat, 1)
		else
			pearlParts[part] = nil
		end
	end
	-- glints twinkle softly once revealed (Transparency < 1)
	for part, phase in glints do
		if part.Parent then
			if part.Transparency < 0.98 then
				local base = part:GetAttribute("BaseT")
				if type(base) ~= "number" then
					base = part.Transparency
					part:SetAttribute("BaseT", base)
				end
				local w = 0.5 + 0.5 * math.sin(t * 2.2 + phase)
				part.Transparency = math.clamp((base :: number) + 0.25 * w, 0, 0.97)
			end
		else
			glints[part] = nil
		end
	end
end)

-- Clear cached twinkle base after setShine changes the glint strength.
function Fx.resetGlints(model: Instance)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("Role") == "Glint" then
			d:SetAttribute("BaseT", nil)
			glints[d] = glints[d] or math.random() * 10
		end
	end
end

-- One-off sparkle burst at a world position.
function Fx.burst(position: Vector3, color: Color3?, count: number?)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Position = position
	local att = Instance.new("Attachment")
	att.Parent = p
	local pe = Instance.new("ParticleEmitter")
	pe.Rate = 0
	pe.Lifetime = NumberRange.new(0.5, 0.9)
	pe.Speed = NumberRange.new(2, 4)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Acceleration = Vector3.new(0, -4, 0)
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
	pe.LightEmission = 0.7
	pe.Color = ColorSequence.new(color or Color3.fromRGB(255, 220, 240))
	pe.Parent = att
	p.Parent = workspace
	local n = count or 18
	pe:Emit(if Graphics.isLow() then math.max(4, math.floor(n * 0.4)) else n)
	task.delay(1.5, function()
		p:Destroy()
	end)
end

-- Soft scent wisps rising from a point for a few seconds.
function Fx.wisps(position: Vector3, color: Color3, duration: number?)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Position = position
	local att = Instance.new("Attachment")
	att.Parent = p
	local pe = Instance.new("ParticleEmitter")
	pe.Rate = 10
	pe.Lifetime = NumberRange.new(1.0, 1.6)
	pe.Speed = NumberRange.new(0.5, 1.0)
	pe.SpreadAngle = Vector2.new(25, 25)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(0.4, 0.22), NumberSequenceKeypoint.new(1, 0) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
	pe.LightEmission = 0.5
	pe.Color = ColorSequence.new(color)
	pe.RotSpeed = NumberRange.new(-90, 90)
	pe.Parent = att
	p.Parent = workspace
	task.delay(duration or 2.2, function()
		pe.Enabled = false
		task.wait(1.7)
		p:Destroy()
	end)
end

return Fx
