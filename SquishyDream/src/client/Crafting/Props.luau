--!strict
--[[
	Props – local-only 3D props used while crafting.
	Tools and containers use the custom low-poly models in
	ReplicatedStorage.AssetLibrary.Tools (made in Blender, models/sd_models.py)
	with procedural fallbacks. Model parts carry a "Key" attribute (Band, Bulb,
	Plate, WallL …) so the game can colour and animate them.

	Everything is OPAQUE (per design): liquids and containers are only
	see-through when the player picked the clear Jelly base.

	All positions are in "bench space": origin on the bench top at the work
	spot, +X = player's right, -Z = away from the player, +Y = up.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Props = {}

local function part(parent: Instance, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	p.CastShadow = true
	for k, v in props do
		(p :: any)[k] = v
	end
	-- non-uniform balls -> ellipsoid mesh (Roblox draws Ball parts as spheres)
	if p.Shape == Enum.PartType.Ball and (math.abs(p.Size.X - p.Size.Y) > 1e-3 or math.abs(p.Size.Y - p.Size.Z) > 1e-3) then
		p.Shape = Enum.PartType.Block
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	p.Parent = parent
	return p
end
Props.part = part

-- Vertical cylinder CFrame (Roblox cylinders run along X).
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))
Props.UPRIGHT = UPRIGHT

export type Rig = {
	model: Model,
	parts: { [string]: BasePart },
	offsets: { [string]: CFrame }, -- each part relative to the rig pivot
	pivot: CFrame, -- in bench space
	info: { [string]: any },
}

local function newRig(name: string, parent: Instance): Rig
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return { model = m, parts = {}, offsets = {}, pivot = CFrame.new(), info = {} }
end

local function add(rig: Rig, key: string, offset: CFrame, props: { [string]: any }): BasePart
	local p = part(rig.model, props)
	p.Name = key
	rig.parts[key] = p
	rig.offsets[key] = offset
	return p
end

-- Position a rig: world = base * pivot * offset
function Props.place(rig: Rig, base: CFrame, pivot: CFrame)
	rig.pivot = pivot
	local world = base * pivot
	for key, p in rig.parts do
		p.CFrame = world * rig.offsets[key]
	end
end

function Props.setTransparency(rig: Rig, t: number, keys: { string }?)
	local list: { BasePart } = {}
	if keys then
		for _, k in keys do
			if rig.parts[k] then
				table.insert(list, rig.parts[k])
			end
		end
	else
		for _, p in rig.parts do
			table.insert(list, p)
		end
	end
	for _, p in list do
		p.Transparency = math.max(t, p:GetAttribute("BaseT") :: number? or 0)
	end
end

local function baseT(p: BasePart, t: number)
	p.Transparency = t
	p:SetAttribute("BaseT", t)
end

-- Library model → rig. Parts keyed L1..Ln, offsets relative to the model pivot.
local function libRig(name: string, parent: Instance, scale: number?): Rig?
	local lib = ReplicatedStorage:FindFirstChild("AssetLibrary")
	local folder = lib and lib:FindFirstChild("Tools")
	local src = folder and folder:FindFirstChild(name)
	if not src then
		return nil
	end
	local r = newRig(name, parent)
	local clone = src:Clone()
	local i = 0
	local s = scale or 1
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then
			i += 1
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.CastShadow = true
			if d.Transparency < 0.95 then
				d.Transparency = 0 -- opaque props
			end
			local cf = d.CFrame
			if s ~= 1 then
				d.Size *= s
				cf = CFrame.new(cf.Position * s) * cf.Rotation
				local fm = d:FindFirstChildOfClass("SpecialMesh")
				if fm and fm.MeshType == Enum.MeshType.FileMesh then
					fm.Scale *= s
				end
			end
			local k = d:GetAttribute("Key")
			local key = if type(k) == "string" and not r.parts[k] then k else "L" .. i
			d.Name = key
			d.Parent = r.model
			r.parts[key] = d
			r.offsets[key] = cf
		end
	end
	clone:Destroy()
	r.info.library = true
	return r
end
Props.libRig = libRig

-- Liquid inside a container -------------------------------------------------------
-- info.liquid = { radius, bottom, height } (container-local, upright)
local function addLiquid(r: Rig, radius: number, bottom: number, height: number)
	r.info.liquid = { radius = radius, bottom = bottom, height = height }
	add(r, "Liquid", CFrame.new(0, bottom, 0) * UPRIGHT, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, radius * 2, radius * 2), Color = Color3.fromRGB(255, 248, 240), CastShadow = false })
	add(r, "Swirl", CFrame.new(0, bottom + 0.02, 0) * UPRIGHT, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.02, radius, radius), Color = Color3.fromRGB(255, 255, 255), CastShadow = false })
	baseT(r.parts.Liquid, 1)
	baseT(r.parts.Swirl, 1)
end

-- Set the liquid fill (0..1 of container height) and colour.
function Props.setLiquid(r: Rig, base: CFrame, fill: number, color: Color3, clear: boolean?)
	local L = r.info.liquid
	if not L then
		return
	end
	local h = math.max(0.04, L.height * fill)
	local liquid = r.parts.Liquid
	-- slightly narrower near the bottom of tapered bowls
	local radius = L.radius * (L.taper and (0.7 + 0.3 * fill) or 1)
	liquid.Size = Vector3.new(h, radius * 2, radius * 2)
	liquid.Color = color
	liquid.Material = clear and Enum.Material.Glass or Enum.Material.SmoothPlastic
	liquid.Reflectance = 0.08
	liquid.Transparency = fill <= 0.01 and 1 or (clear and 0.3 or 0)
	r.offsets.Liquid = CFrame.new(0, L.bottom + h / 2, 0) * UPRIGHT
	r.offsets.Swirl = CFrame.new(0, L.bottom + h + 0.01, 0) * UPRIGHT
	r.parts.Swirl.Size = Vector3.new(0.02, radius * 1.1, radius * 1.1)
	liquid.CFrame = base * r.pivot * r.offsets.Liquid
	r.parts.Swirl.CFrame = base * r.pivot * r.offsets.Swirl
end

-- Measuring beaker (library) – the base is measured into it.
function Props.beaker(parent: Instance): Rig
	local lr = libRig("beaker", parent, 1.0)
	if lr then
		-- beaker: 1.26 wide, 1.44 tall, inner radius 0.56, inner floor at 0.1
		addLiquid(lr, 0.5, 0.1, 1.2)
		return lr
	else
		local r = newRig("Beaker", parent)
		add(r, "Glass", CFrame.new(0, 0.7, 0) * UPRIGHT, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.4, 1.2, 1.2), Color = Color3.fromRGB(250, 250, 252) })
		add(r, "Rim", CFrame.new(0, 1.42, 0) * UPRIGHT, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.06, 1.24, 1.24), Color = Color3.fromRGB(255, 214, 230) })
		addLiquid(r, 0.52, 0.1, 1.25)
		-- the procedural beaker is a solid cylinder: liquid shows on top only
		r.info.liquid.topOnly = true
		return r
	end
end

-- Mixing bowl (library).
function Props.bowl(parent: Instance): Rig
	local lr = libRig("bowl", parent, 1.0)
	if lr then
		addLiquid(lr, 0.9, 0.25, 0.85)
		lr.info.liquid.taper = true
		return lr
	end
	local r = newRig("Bowl", parent)
	add(r, "Body", CFrame.new(0, 0.5, 0), { Shape = Enum.PartType.Ball, Size = Vector3.new(2.3, 1.2, 2.3), Color = Color3.fromRGB(196, 130, 80), Material = Enum.Material.Wood })
	addLiquid(r, 0.95, 0.6, 0.45)
	return r
end

-- Spoon / whisk (library, vertical, working end down) ------------------------------------
function Props.spoon(parent: Instance, kind: string): Rig
	local lr = libRig(kind == "whisk" and "whisk" or "spoon", parent, 1.0)
	if lr then
		return lr
	end
	local r = newRig("Stirrer", parent)
	if kind == "whisk" then
		add(r, "Handle", CFrame.new(0, 1.7, 0) * UPRIGHT, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.6, 0.26, 0.26), Color = Color3.fromRGB(214, 190, 120), Material = Enum.Material.Wood })
		for i = 0, 7 do
			local a = i / 8 * math.pi * 2
			add(r, "Tine" .. i, CFrame.new(math.cos(a) * 0.16, 0.55, math.sin(a) * 0.16) * CFrame.Angles(math.sin(a) * 0.25, 0, -math.cos(a) * 0.25), { Size = Vector3.new(0.05, 1.0, 0.05), Color = Color3.fromRGB(220, 222, 230), Material = Enum.Material.Metal })
		end
	else
		add(r, "Handle", CFrame.new(0, 1.55, 0) * UPRIGHT, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.0, 0.18, 0.18), Color = Color3.fromRGB(205, 160, 110), Material = Enum.Material.Wood })
		add(r, "Bowl", CFrame.new(0, 0.4, 0), { Shape = Enum.PartType.Ball, Size = Vector3.new(0.5, 0.35, 0.36), Color = Color3.fromRGB(205, 160, 110), Material = Enum.Material.Wood })
	end
	return r
end

-- Material bottle (base liquid or pigment) – opaque with a colour label --------------------
function Props.bottle(parent: Instance, color: Color3, small: boolean?): Rig
	local s = small and 0.6 or 1
	local lr = libRig("squeezebottle", parent, s)
	if lr and lr.parts.Band then
		lr.parts.Band.Color = color
		return lr
	elseif lr then
		lr.model:Destroy()
	end
	local r = newRig("Bottle", parent)
	add(r, "Body", CFrame.new(0, 0.7 * s, 0) * UPRIGHT, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.4 * s, 0.75 * s, 0.75 * s), Color = Color3.fromRGB(252, 250, 248) })
	add(r, "Band", CFrame.new(0, 0.62 * s, 0) * UPRIGHT, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6 * s, 0.77 * s, 0.77 * s), Color = color })
	add(r, "Shoulder", CFrame.new(0, 1.45 * s, 0), { Shape = Enum.PartType.Ball, Size = Vector3.new(0.75 * s, 0.4 * s, 0.75 * s), Color = Color3.fromRGB(252, 250, 248) })
	add(r, "Neck", CFrame.new(0, 1.65 * s, 0) * UPRIGHT, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3 * s, 0.3 * s, 0.3 * s), Color = Color3.fromRGB(255, 190, 210) })
	return r
end

-- Tiny perfume-style scent bottle.
function Props.scentBottle(parent: Instance, color: Color3): Rig
	local lr = libRig("scentbottle", parent, 1.0)
	if lr and lr.parts.Body and lr.parts.Bulb then
		lr.parts.Body.Color = color
		lr.parts.Body.Reflectance = 0.15
		return lr
	elseif lr then
		lr.model:Destroy()
	end
	local r = newRig("ScentBottle", parent)
	add(r, "Body", CFrame.new(0, 0.32, 0), { Shape = Enum.PartType.Ball, Size = Vector3.new(0.62, 0.62, 0.62), Color = color, Reflectance = 0.15 })
	add(r, "Neck", CFrame.new(0, 0.68, 0) * UPRIGHT, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.18, 0.2, 0.2), Color = Color3.fromRGB(255, 214, 120), Material = Enum.Material.Metal })
	add(r, "Bulb", CFrame.new(0, 0.86, 0), { Shape = Enum.PartType.Ball, Size = Vector3.new(0.28, 0.28, 0.28), Color = Color3.fromRGB(255, 160, 190) })
	return r
end

-- Thin falling stream between two bench-space points (opaque unless clear).
function Props.stream(parent: Instance, base: CFrame, from: Vector3, to: Vector3, color: Color3, width: number?, clear: boolean?): Part
	local len = (to - from).Magnitude
	local mid = (from + to) / 2
	local p = part(parent, {
		Name = "Stream",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(len, width or 0.12, width or 0.12),
		Color = color,
		Material = clear and Enum.Material.Glass or Enum.Material.SmoothPlastic,
		Transparency = clear and 0.3 or 0,
		Reflectance = 0.1,
		CastShadow = false,
	})
	p.CFrame = base * CFrame.lookAt(mid, to) * CFrame.Angles(0, math.rad(90), 0)
	return p
end

-- Mold tray + press -----------------------------------------------------------------
function Props.mold(parent: Instance, color: Color3): Rig
	local lr = libRig("mold", parent, 1.0)
	if lr and lr.parts.WallL and lr.parts.WallR and lr.parts.WallB and lr.parts.WallF then
		for _, k in { "WallL", "WallR", "WallB", "WallF" } do
			lr.parts[k].Color = color
		end
		add(lr, "Fill", CFrame.new(0, 0.3, 0), { Size = Vector3.new(2.25, 0.1, 2.25), Color = color })
		baseT(lr.parts.Fill, 1)
		lr.info.wallH = 1.0
		return lr
	elseif lr then
		lr.model:Destroy()
	end
	local r = newRig("Mold", parent)
	add(r, "Tray", CFrame.new(0, 0.12, 0), { Size = Vector3.new(3.2, 0.24, 3.2), Color = Color3.fromRGB(255, 220, 232) })
	-- four low silicone walls (opaque) – the camera looks in from above
	local wallH = 1.0
	add(r, "WallL", CFrame.new(-1.3, 0.24 + wallH / 2, 0), { Size = Vector3.new(0.3, wallH, 2.9), Color = color })
	add(r, "WallR", CFrame.new(1.3, 0.24 + wallH / 2, 0), { Size = Vector3.new(0.3, wallH, 2.9), Color = color })
	add(r, "WallB", CFrame.new(0, 0.24 + wallH / 2, -1.3), { Size = Vector3.new(2.3, wallH, 0.3), Color = color })
	add(r, "WallF", CFrame.new(0, 0.24 + wallH / 2, 1.3), { Size = Vector3.new(2.3, wallH, 0.3), Color = color })
	add(r, "Fill", CFrame.new(0, 0.3, 0), { Size = Vector3.new(2.25, 0.1, 2.25), Color = color })
	baseT(r.parts.Fill, 1)
	r.info.wallH = wallH
	return r
end

-- Peel the mold walls open (0 = closed, 1 = fully open & lifted).
function Props.setMoldOpen(r: Rig, base: CFrame, open: number)
	local h = r.info.wallH or 1
	local a = math.rad(100) * open
	local lift = 0.8 * math.max(0, open - 0.6) / 0.4
	r.offsets.WallL = CFrame.new(-1.15, 0.24 + lift, 0) * CFrame.Angles(0, 0, a) * CFrame.new(-0.15, h / 2, 0)
	r.offsets.WallR = CFrame.new(1.15, 0.24 + lift, 0) * CFrame.Angles(0, 0, -a) * CFrame.new(0.15, h / 2, 0)
	r.offsets.WallB = CFrame.new(0, 0.24 + lift, -1.15) * CFrame.Angles(-a, 0, 0) * CFrame.new(0, h / 2, -0.15)
	r.offsets.WallF = CFrame.new(0, 0.24 + lift, 1.15) * CFrame.Angles(a, 0, 0) * CFrame.new(0, h / 2, 0.15)
	Props.place(r, base, r.pivot)
end

local function rememberPress(r: Rig)
	local base = {}
	for k, off in r.offsets do
		base[k] = off
	end
	r.info.pressBase = base
end

function Props.press(parent: Instance, kind: string): Rig
	local lr = libRig(kind == "springpress" and "springpress" or "handpress", parent, 1.0)
	if lr and lr.parts.Plate and lr.parts.Handle and lr.parts.Knob then
		rememberPress(lr)
		return lr
	elseif lr then
		lr.model:Destroy()
	end
	local r = newRig("Press", parent)
	local frame = kind == "springpress" and Color3.fromRGB(247, 168, 196) or Color3.fromRGB(205, 160, 110)
	local mat = kind == "springpress" and Enum.Material.SmoothPlastic or Enum.Material.Wood
	for _, x in { -1.9, 1.9 } do
		add(r, "Post" .. x, CFrame.new(x, 2.0, -0.2), { Size = Vector3.new(0.3, 4.0, 0.3), Color = frame, Material = mat })
	end
	add(r, "TopBar", CFrame.new(0, 4.05, -0.2), { Size = Vector3.new(4.2, 0.3, 0.5), Color = frame, Material = mat })
	add(r, "Plate", CFrame.new(0, 3.0, 0), { Size = Vector3.new(2.5, 0.3, 2.5), Color = Color3.fromRGB(255, 244, 236) })
	add(r, "Handle", CFrame.new(0, 3.6, 0) * UPRIGHT, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.9, 0.35, 0.35), Color = frame, Material = mat })
	add(r, "Knob", CFrame.new(0, 4.15, 0), { Shape = Enum.PartType.Ball, Size = Vector3.new(0.6, 0.6, 0.6), Color = Color3.fromRGB(255, 150, 185) })
	if kind == "springpress" then
		for i = 0, 3 do
			add(r, "Coil" .. i, CFrame.new(0, 3.3 + i * 0.12, 0) * UPRIGHT, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, 0.75, 0.75), Color = Color3.fromRGB(230, 230, 240), Material = Enum.Material.Metal })
		end
	end
	rememberPress(r)
	return r
end

-- Move the press plate: depth 0 = up, 1 = fully pressed onto the mold.
-- Works for both the custom model and the fallback: every moving part keeps
-- its own shape and is shifted down from where it was built.
function Props.setPress(r: Rig, base: CFrame, depth: number)
	local orig: { [string]: CFrame } = r.info.pressBase or {}
	local dy = -1.55 * depth
	for _, key in { "Plate", "Handle", "Knob" } do
		if orig[key] then
			r.offsets[key] = CFrame.new(0, dy, 0) * orig[key]
		end
	end
	for i = 0, 3 do
		local key = "Coil" .. i
		if orig[key] then
			local top = 3.95
			local bottom = 3.0 + dy + 0.25
			local yy = bottom + (top - bottom) * (i + 0.5) / 4
			r.offsets[key] = CFrame.new(0, yy - orig[key].Position.Y, 0) * orig[key]
		end
	end
	Props.place(r, base, r.pivot)
end

-- Knife / scissors (library; blade points along +Z, lying flat) ------------------------------
function Props.cutter(parent: Instance, kind: string): Rig
	local lr = libRig(kind == "scissors" and "scissors" or "knife", parent, 1.0)
	if lr then
		return lr
	end
	local r = newRig("Cutter", parent)
	if kind == "scissors" then
		add(r, "BladeA", CFrame.new(0, 0, 0.45) * CFrame.Angles(0, math.rad(12), 0), { Size = Vector3.new(0.08, 0.06, 1.2), Color = Color3.fromRGB(225, 228, 240), Material = Enum.Material.Metal })
		add(r, "BladeB", CFrame.new(0, 0, 0.45) * CFrame.Angles(0, math.rad(-12), 0), { Size = Vector3.new(0.08, 0.06, 1.2), Color = Color3.fromRGB(225, 228, 240), Material = Enum.Material.Metal })
		add(r, "RingA", CFrame.new(-0.25, 0, -0.4) * UPRIGHT, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.08, 0.45, 0.45), Color = Color3.fromRGB(247, 140, 180) })
		add(r, "RingB", CFrame.new(0.25, 0, -0.4) * UPRIGHT, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.08, 0.45, 0.45), Color = Color3.fromRGB(247, 140, 180) })
	else
		add(r, "Blade", CFrame.new(0, 0, 0.55), { Size = Vector3.new(0.05, 0.22, 1.0), Color = Color3.fromRGB(230, 232, 244), Material = Enum.Material.Metal })
		add(r, "Grip", CFrame.new(0, 0, -0.35), { Size = Vector3.new(0.16, 0.2, 0.9), Color = Color3.fromRGB(201, 167, 240) })
	end
	return r
end

-- Coating squeeze bottle (library glue bottle) with a coloured band ---------------------
function Props.coatBottle(parent: Instance, color: Color3): Rig
	-- custom glue bottle: pivot mid-body, nozzle tip 1.25 above it
	local lr = libRig("coatbottle", parent, 1.0)
	if lr and lr.parts.Band then
		lr.parts.Band.Color = color
		lr.info.nozzle = Vector3.new(0, 1.25, 0)
		return lr
	elseif lr then
		lr.model:Destroy()
	end
	local r = newRig("CoatBottle", parent)
	add(r, "Body", CFrame.new(0, 0, 0) * UPRIGHT, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.3, 0.8, 0.8), Color = Color3.fromRGB(252, 250, 248) })
	add(r, "Band", CFrame.new(0, -0.1, 0) * UPRIGHT, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.45, 0.82, 0.82), Color = color })
	add(r, "Cap", CFrame.new(0, 0.75, 0) * UPRIGHT, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 0.6, 0.6), Color = Color3.fromRGB(240, 120, 165) })
	add(r, "Nozzle", CFrame.new(0, 1.05, 0) * UPRIGHT, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.45, 0.14, 0.14), Color = Color3.fromRGB(240, 120, 165) })
	r.info.nozzle = Vector3.new(0, 1.25, 0)
	return r
end

-- Soft polishing cloth / silk buffer.
function Props.cloth(parent: Instance, kind: string): Rig
	local lr = libRig(kind == "silkbuffer" and "silkbuffer" or "cloth", parent, 1.0)
	if lr then
		return lr
	end
	local r = newRig("Cloth", parent)
	if kind == "silkbuffer" then
		add(r, "Pad", CFrame.new(0, 0, 0), { Shape = Enum.PartType.Ball, Size = Vector3.new(0.9, 0.35, 0.6), Color = Color3.fromRGB(230, 210, 255), Material = Enum.Material.SmoothPlastic })
		add(r, "Grip", CFrame.new(0, 0.3, 0), { Shape = Enum.PartType.Ball, Size = Vector3.new(0.5, 0.35, 0.35), Color = Color3.fromRGB(255, 214, 120), Material = Enum.Material.SmoothPlastic })
	else
		add(r, "Pad", CFrame.new(0, 0, 0), { Shape = Enum.PartType.Ball, Size = Vector3.new(0.9, 0.22, 0.75), Color = Color3.fromRGB(255, 200, 220), Material = Enum.Material.SmoothPlastic })
		add(r, "Fold", CFrame.new(0.12, 0.12, 0.05), { Shape = Enum.PartType.Ball, Size = Vector3.new(0.62, 0.18, 0.5), Color = Color3.fromRGB(255, 220, 232), Material = Enum.Material.SmoothPlastic })
		add(r, "Tuck", CFrame.new(-0.14, 0.06, -0.04), { Shape = Enum.PartType.Ball, Size = Vector3.new(0.42, 0.14, 0.36), Color = Color3.fromRGB(255, 182, 208), Material = Enum.Material.SmoothPlastic })
	end
	return r
end

-- Shipping box: bottom + 4 walls + 2 lid flaps, coloured by the chosen wrap ------
function Props.box(parent: Instance, wrapColor: Color3?, pattern: string?, ribbon: Color3?): Rig
	local r = newRig("ShipBox", parent)
	local kraft = wrapColor or Color3.fromRGB(222, 184, 140)
	local mat = (pattern == nil or pattern == "none") and Enum.Material.Cardboard or Enum.Material.SmoothPlastic
	add(r, "Bottom", CFrame.new(0, 0.047, 0), { Size = Vector3.new(2.184, 0.094, 2.184), Color = kraft, Material = mat })
	add(r, "WallL", CFrame.new(-1.092, 0.858, 0), { Size = Vector3.new(0.078, 1.716, 2.184), Color = kraft, Material = mat })
	add(r, "WallR", CFrame.new(1.092, 0.858, 0), { Size = Vector3.new(0.078, 1.716, 2.184), Color = kraft, Material = mat })
	add(r, "WallB", CFrame.new(0, 0.858, -1.092), { Size = Vector3.new(2.184, 1.716, 0.078), Color = kraft, Material = mat })
	add(r, "WallF", CFrame.new(0, 0.858, 1.092), { Size = Vector3.new(2.184, 1.716, 0.078), Color = kraft, Material = mat })
	add(r, "FlapL", CFrame.new(-0.546, 1.716, 0), { Size = Vector3.new(1.092, 0.062, 2.184), Color = kraft, Material = mat })
	add(r, "FlapR", CFrame.new(0.546, 1.716, 0), { Size = Vector3.new(1.092, 0.062, 2.184), Color = kraft, Material = mat })
	local rib = ribbon or Color3.fromRGB(247, 168, 196)
	add(r, "RibbonX", CFrame.new(0, 1.77, 0), { Size = Vector3.new(2.25, 0.035, 0.3), Color = rib })
	add(r, "RibbonZ", CFrame.new(0, 1.77, 0), { Size = Vector3.new(0.3, 0.035, 2.25), Color = rib })
	add(r, "BowL", CFrame.new(-0.26, 1.9, 0), { Shape = Enum.PartType.Ball, Size = Vector3.new(0.5, 0.3, 0.22), Color = rib })
	add(r, "BowR", CFrame.new(0.26, 1.9, 0), { Shape = Enum.PartType.Ball, Size = Vector3.new(0.5, 0.3, 0.22), Color = rib })
	add(r, "Knot", CFrame.new(0, 1.88, 0), { Shape = Enum.PartType.Ball, Size = Vector3.new(0.2, 0.2, 0.2), Color = rib })
	-- side ribbons
	add(r, "SideF", CFrame.new(0, 0.858, 1.135), { Size = Vector3.new(0.3, 1.716, 0.02), Color = rib })
	add(r, "SideB", CFrame.new(0, 0.858, -1.135), { Size = Vector3.new(0.3, 1.716, 0.02), Color = rib })
	add(r, "SideL", CFrame.new(-1.135, 0.858, 0), { Size = Vector3.new(0.02, 1.716, 0.3), Color = rib })
	add(r, "SideR", CFrame.new(1.135, 0.858, 0), { Size = Vector3.new(0.02, 1.716, 0.3), Color = rib })
	-- pattern on the four walls
	if pattern and pattern ~= "none" then
		local rng = Random.new(5)
		local dotCol = pattern == "dots" and Color3.fromRGB(255, 160, 195)
			or pattern == "petals" and Color3.fromRGB(255, 175, 205)
			or pattern == "stars" and Color3.fromRGB(255, 236, 150)
			or Color3.fromRGB(255, 245, 215)
		local n = 0
		for _, side in { { 0, 1.14, 0 }, { 0, -1.14, math.pi }, { 1.14, 0, math.pi / 2 }, { -1.14, 0, -math.pi / 2 } } do
			for k = 1, (pattern == "stripes" and 4 or 5) do
				n += 1
				local u = (k - 0.5) / (pattern == "stripes" and 4 or 5) * 1.8 - 0.9
				if math.abs(u) > 0.2 then
					local v = 0.4 + rng:NextNumber() * 1.0
					local cf = CFrame.new(side[1], 0, side[2]) * CFrame.Angles(0, side[3], 0)
					if pattern == "stripes" then
						add(r, "Pat" .. n, cf * CFrame.new(u, 0.858, 0.012), { Size = Vector3.new(0.14, 1.7, 0.02), Color = dotCol })
					else
						local sz = pattern == "petals" and Vector3.new(0.26, 0.17, 0.02) or Vector3.new(0.2, 0.2, 0.02)
						add(r, "Pat" .. n, cf * CFrame.new(u, v, 0.012) * CFrame.Angles(0, 0, rng:NextNumber() * 3), { Shape = Enum.PartType.Ball, Size = sz, Color = dotCol, Material = pattern == "stars" and Enum.Material.Neon or Enum.Material.SmoothPlastic })
					end
				end
			end
		end
	end
	return r
end

local RIBBON_KEYS = { "RibbonX", "RibbonZ", "BowL", "BowR", "Knot" }

-- Open the box lid flaps: open = 1 fully open, 0 closed (top ribbon hidden while open).
function Props.setFlaps(r: Rig, base: CFrame, open: number)
	local a = math.rad(110) * open
	r.offsets.FlapL = CFrame.new(-1.092, 1.716, 0) * CFrame.Angles(0, 0, a) * CFrame.new(0.546, 0, 0)
	r.offsets.FlapR = CFrame.new(1.092, 1.716, 0) * CFrame.Angles(0, 0, -a) * CFrame.new(-0.546, 0, 0)
	for _, k in RIBBON_KEYS do
		local p = r.parts[k]
		if p then
			p.Transparency = open > 0.02 and 1 or 0
		end
	end
	Props.place(r, base, r.pivot)
end

--[[
	Excess silicone "flash" hugging the squishy's silhouette at its base.
	`footprint` = SquishyBuilder.footprint() result (model space).
	Returns pieces with their model-space CFrames so they can follow the
	turntable: { part, offset, angle }.
]]
function Props.flash(parent: Instance, footprint: { any }, color: Color3, _material: Enum.Material, y: number): { { part: BasePart, offset: CFrame, angle: number } }
	-- A thin skirt of excess silicone that squeezed out of the mold: it drapes
	-- down the outside of the seam instead of sticking out as a row of blocks.
	local list: { { part: BasePart, offset: CFrame, angle: number } } = {}
	local n = #footprint
	local rng = Random.new(11)
	local flashColor = color:Lerp(Color3.fromRGB(255, 250, 252), 0.35)
	for i, f in footprint do
		local nxt = footprint[(i % n) + 1]
		local prev = footprint[((i - 2) % n) + 1]
		local tangent = (nxt.point - prev.point)
		tangent = Vector3.new(tangent.X, 0, tangent.Z)
		tangent = tangent.Magnitude > 1e-4 and tangent.Unit or Vector3.new(-math.sin(f.angle), 0, math.cos(f.angle))
		local arc = ((nxt.point - f.point).Magnitude + (f.point - prev.point).Magnitude) / 2
		local outward = Vector3.new(f.normal.X, 0, f.normal.Z)
		outward = outward.Magnitude > 1e-4 and outward.Unit or Vector3.new(math.cos(f.angle), 0, math.sin(f.angle))
		local drop = 0.16 + rng:NextNumber() * 0.07
		local drape = (Vector3.yAxis * 0.72 - outward * 0.7).Unit
		local center = f.point + outward * 0.035 - Vector3.yAxis * (drop * 0.42)
		center = Vector3.new(center.X, y - drop * 0.15, center.Z)
		local right = tangent
		local back = right:Cross(drape)
		if back.Magnitude < 1e-4 then
			back = outward
		end
		back = back.Unit
		local offset = CFrame.fromMatrix(center, right, drape, back)
		local p = part(parent, {
			Name = "Flash",
			Size = Vector3.new(math.max(0.12, arc * 0.9), drop, 0.028),
			Color = flashColor,
			Material = Enum.Material.SmoothPlastic,
			Transparency = 0.12,
			CastShadow = false,
		})
		table.insert(list, { part = p :: BasePart, offset = offset, angle = f.angle :: number })
	end
	return list
end

return Props
