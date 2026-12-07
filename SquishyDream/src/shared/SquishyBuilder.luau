--!strict
--[[
	SquishyBuilder
	Builds squishy models, applies coatings, decorations and squash/stretch.

	Shapes come from free Creator Store models stored in
	ReplicatedStorage.AssetLibrary.Squishies (see README credits). Each library
	part carries a Role attribute: "Body" parts take the player's colour and
	texture, "Detail" parts (eyes, leaves, stems…) keep their original look.
	If a library model is missing, a procedural shape made of primitives is
	used instead, so the game always works.

	Model space: the pivot ("Root") sits at the bottom centre, +Y is up and the
	FACE points toward -Z (the model's LookVector).
]]

local Catalog = require(script.Parent.Catalog)
local SquishyMaps = require(script.Parent.SquishyMaps)

local SquishyBuilder = {}

export type Spec = {
	mold: string,
	color: Color3,
	texture: string?,
	base: string?,
	coating: string?,
	face: string?,
	topper: string?,
	scale: number?,
}

type PartDef = {
	shape: string, -- "Ball" | "Block" | "Cylinder"
	size: { number },
	pos: { number },
	rot: { number }?,
	slot: string, -- colour slot
	role: string, -- "Body" (gets coated / textured) | "Detail"
}

type Rec = { offset: CFrame, size: Vector3, meshScale: Vector3? }

local FIXED = {
	dark = Color3.fromRGB(78, 52, 58),
	blush = Color3.fromRGB(255, 150, 175),
	cream = Color3.fromRGB(255, 244, 232),
	leaf = Color3.fromRGB(120, 196, 120),
	lemon = Color3.fromRGB(255, 226, 120),
	mint = Color3.fromRGB(176, 228, 190),
	wood = Color3.fromRGB(196, 150, 104),
	white = Color3.fromRGB(255, 255, 255),
}

--------------------------------------------------------------------------------
-- procedural fallback shapes
--------------------------------------------------------------------------------
local function _front(cx: number, cy: number, cz: number, sx: number, sy: number, sz: number, x: number, y: number, inset: number?): { number }
	local nx = (x - cx) / (sx / 2)
	local ny = (y - cy) / (sy / 2)
	local k = math.max(0, 1 - nx * nx - ny * ny)
	return { x, y, cz - (sz / 2) * math.sqrt(k) + (inset or 0.02) }
end

-- Every mold is faceless now (the face is chosen in the Decorate step), so the
-- procedural fallback shapes no longer draw a face of their own.
local function face(_defs: { PartDef }, _cx: number, _cy: number, _cz: number, _sx: number, _sy: number, _sz: number, _eyeY: number, _eyeDX: number, _opts: { [string]: any }?) end

local SHAPES: { [string]: () -> { PartDef } } = {}

SHAPES.bear = function()
	local d: { PartDef } = {
		{ shape = "Ball", size = { 1.7, 1.5, 1.3 }, pos = { 0, 0.75, 0 }, slot = "body", role = "Body" },
		{ shape = "Ball", size = { 0.62, 0.62, 0.45 }, pos = { -0.58, 1.42, 0.05 }, slot = "body", role = "Body" },
		{ shape = "Ball", size = { 0.62, 0.62, 0.45 }, pos = { 0.58, 1.42, 0.05 }, slot = "body", role = "Body" },
	}
	face(d, 0, 0.75, 0, 1.7, 1.5, 1.3, 0.9, 0.36)
	return d
end

SHAPES.heart = function()
	local d: { PartDef } = {
		{ shape = "Ball", size = { 1.05, 1.05, 0.85 }, pos = { -0.36, 1.02, 0 }, slot = "body", role = "Body" },
		{ shape = "Ball", size = { 1.05, 1.05, 0.85 }, pos = { 0.36, 1.02, 0 }, slot = "body", role = "Body" },
		{ shape = "Block", size = { 0.95, 0.95, 0.78 }, pos = { 0, 0.66, 0 }, rot = { 0, 0, 45 }, slot = "body", role = "Body" },
	}
	face(d, 0, 0.9, 0, 1.8, 1.4, 0.85, 0.92, 0.3)
	return d
end

SHAPES.mochi = function()
	return { { shape = "Ball", size = { 1.8, 0.95, 1.6 }, pos = { 0, 0.48, 0 }, slot = "body", role = "Body" } }
end

SHAPES.bean = function()
	local d: { PartDef } = { { shape = "Ball", size = { 1.9, 1.0, 1.0 }, pos = { 0, 0.5, 0 }, slot = "body", role = "Body" } }
	face(d, 0, 0.5, 0, 1.9, 1.0, 1.0, 0.58, 0.32, { eyeSize = 0.14 })
	return d
end

SHAPES.star = function()
	local d: { PartDef } = { { shape = "Ball", size = { 1.0, 1.0, 0.6 }, pos = { 0, 0.9, 0 }, slot = "body", role = "Body" } }
	for k = 0, 4 do
		local a = math.rad(90 + 72 * k)
		table.insert(d, { shape = "Ball", size = { 0.52, 1.05, 0.5 }, pos = { math.cos(a) * 0.62, 0.9 + math.sin(a) * 0.62, 0 }, rot = { 0, 0, 72 * k }, slot = "body", role = "Body" })
	end
	face(d, 0, 0.9, 0, 1.0, 1.0, 0.6, 0.95, 0.2, { eyeSize = 0.12, blush = false })
	return d
end

SHAPES.strawberry = function()
	local d: { PartDef } = {
		{ shape = "Ball", size = { 1.35, 1.55, 1.25 }, pos = { 0, 0.78, 0 }, slot = "body", role = "Body" },
		{ shape = "Cylinder", size = { 0.3, 0.1, 0.1 }, pos = { 0, 1.68, 0 }, rot = { 0, 0, 90 }, slot = "leaf", role = "Detail" },
	}
	for k = 0, 4 do
		local a = 72 * k
		local r = math.rad(a)
		table.insert(d, { shape = "Ball", size = { 0.55, 0.12, 0.26 }, pos = { math.cos(r) * 0.22, 1.52, math.sin(r) * 0.22 }, rot = { 0, -a, 0 }, slot = "leaf", role = "Detail" })
	end
	return d
end

SHAPES.cloud = function()
	local d: { PartDef } = {
		{ shape = "Ball", size = { 2.0, 0.85, 1.2 }, pos = { 0, 0.45, 0 }, slot = "body", role = "Body" },
		{ shape = "Ball", size = { 1.0, 1.0, 1.0 }, pos = { -0.5, 0.85, 0.05 }, slot = "body", role = "Body" },
		{ shape = "Ball", size = { 1.2, 1.2, 1.1 }, pos = { 0.15, 1.0, 0.05 }, slot = "body", role = "Body" },
		{ shape = "Ball", size = { 0.8, 0.8, 0.8 }, pos = { 0.68, 0.75, 0.05 }, slot = "body", role = "Body" },
	}
	face(d, 0, 0.45, 0, 2.0, 0.85, 1.2, 0.55, 0.32, { eyeSize = 0.13 })
	return d
end

SHAPES.bunny = function()
	local d: { PartDef } = {
		{ shape = "Ball", size = { 1.5, 1.3, 1.2 }, pos = { 0, 0.65, 0 }, slot = "body", role = "Body" },
		{ shape = "Ball", size = { 0.4, 1.15, 0.32 }, pos = { -0.32, 1.65, 0.05 }, rot = { 0, 0, 8 }, slot = "body", role = "Body" },
		{ shape = "Ball", size = { 0.4, 1.15, 0.32 }, pos = { 0.32, 1.65, 0.05 }, rot = { 0, 0, -8 }, slot = "body", role = "Body" },
	}
	face(d, 0, 0.65, 0, 1.5, 1.3, 1.2, 0.78, 0.3)
	return d
end

SHAPES.paw = function()
	local d: { PartDef } = {
		{ shape = "Ball", size = { 1.5, 0.75, 1.3 }, pos = { 0, 0.38, 0.15 }, slot = "body", role = "Body" },
		{ shape = "Ball", size = { 0.62, 0.12, 0.5 }, pos = { 0, 0.76, 0.2 }, slot = "blush", role = "Detail" },
	}
	for _, p in { { -0.64, -0.5 }, { -0.23, -0.74 }, { 0.23, -0.74 }, { 0.64, -0.5 } } do
		table.insert(d, { shape = "Ball", size = { 0.52, 0.48, 0.52 }, pos = { p[1], 0.34, p[2] }, slot = "body", role = "Body" })
		table.insert(d, { shape = "Ball", size = { 0.26, 0.08, 0.26 }, pos = { p[1], 0.6, p[2] }, slot = "blush", role = "Detail" })
	end
	return d
end

SHAPES.sakura = function()
	local d: { PartDef } = { { shape = "Ball", size = { 0.5, 0.4, 0.5 }, pos = { 0, 0.42, 0 }, slot = "lemon", role = "Detail" } }
	for k = 0, 4 do
		local a = 72 * k + 90
		local r = math.rad(a)
		table.insert(d, { shape = "Ball", size = { 0.95, 0.38, 0.68 }, pos = { math.cos(r) * 0.52, 0.3, -math.sin(r) * 0.52 }, rot = { 0, a, 0 }, slot = "body", role = "Body" })
	end
	return d
end

SHAPES.dango = function()
	return {
		{ shape = "Cylinder", size = { 2.7, 0.12, 0.12 }, pos = { 0, 1.2, 0 }, rot = { 0, 0, 90 }, slot = "wood", role = "Detail" },
		{ shape = "Ball", size = { 0.82, 0.78, 0.82 }, pos = { 0, 0.45, 0 }, slot = "body", role = "Body" },
		{ shape = "Ball", size = { 0.82, 0.78, 0.82 }, pos = { 0, 1.18, 0 }, slot = "body", role = "Body" },
		{ shape = "Ball", size = { 0.82, 0.78, 0.82 }, pos = { 0, 1.91, 0 }, slot = "body", role = "Body" },
	}
end

SHAPES.donut = function()
	local d: { PartDef } = {}
	for k = 0, 9 do
		local a = math.rad(36 * k)
		table.insert(d, { shape = "Ball", size = { 0.75, 0.75, 0.75 }, pos = { math.cos(a) * 0.62, 0.95 + math.sin(a) * 0.62, 0 }, slot = "body", role = "Body" })
	end
	return d
end

-- other library-only molds fall back to a bear/mochi silhouette
SHAPES.birdie = SHAPES.mochi
SHAPES.cat = SHAPES.bear
SHAPES.chick = SHAPES.bunny
SHAPES.seal = SHAPES.bean
SHAPES.pudding = SHAPES.mochi
SHAPES.teddy = SHAPES.bear
SHAPES.butter = SHAPES.bean
SHAPES.gooball = SHAPES.mochi
SHAPES.banana = SHAPES.bean
SHAPES.chocolate = SHAPES.bean
SHAPES.toast = SHAPES.mochi
SHAPES.peach = SHAPES.mochi
SHAPES.avocado = SHAPES.mochi

local SHAPE_ENUM = {
	Ball = Enum.PartType.Ball,
	Block = Enum.PartType.Block,
	Cylinder = Enum.PartType.Cylinder,
}

local originals: { [Model]: { [BasePart]: Rec } } = setmetatable({}, { __mode = "k" }) :: any

local function fileMesh(p: Instance): SpecialMesh?
	local m = p:FindFirstChildOfClass("SpecialMesh")
	if m and m.MeshType == Enum.MeshType.FileMesh then
		return m
	end
	return nil
end

local function record(model: Model, p: BasePart, offset: CFrame)
	local rec = originals[model]
	if not rec then
		rec = {}
		originals[model] = rec
	end
	local fm = fileMesh(p)
	rec[p] = { offset = offset, size = p.Size, meshScale = fm and fm.Scale or nil }
end

local function materialFor(spec: Spec): (Enum.Material, number, number)
	local tex = Catalog.get("Textures", spec.texture or "smooth")
	local material = (Enum.Material :: any)[tex and tex.material or "SmoothPlastic"] :: Enum.Material
	local transparency, reflectance = 0, 0.04
	if spec.base == "jelly" then
		-- the only see-through option, chosen on purpose by the player
		material = Enum.Material.Glass
		transparency = 0.3
		reflectance = 0.12
	elseif spec.base == "foam" or spec.base == "cloudfoam" then
		reflectance = 0
	end
	return material, transparency, reflectance
end

local function quiet(p: BasePart)
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
end

local function library(): Instance?
	local ok, lib = pcall(function()
		local rs = game:GetService("ReplicatedStorage")
		local l = rs:FindFirstChild("AssetLibrary")
		return l and l:FindFirstChild("Squishies")
	end)
	return ok and lib or nil
end

-- Apply colour / material / transparency to one Body part (library or procedural).
local function paintBody(p: BasePart, color: Color3, material: Enum.Material, transparency: number, reflectance: number)
	local fm = fileMesh(p)
	if fm and p:GetAttribute("Tint") == "Vertex" then
		fm.VertexColor = Vector3.new(color.R, color.G, color.B)
	else
		p.Color = color
	end
	local sa = p:FindFirstChildOfClass("SurfaceAppearance")
	if sa then
		local ok = pcall(function()
			(sa :: any).Color = color
		end)
		if not ok then
			sa:Destroy()
		end
	end
	p.Material = material
	p.Transparency = transparency
	p.Reflectance = reflectance
	p.CastShadow = true
end

local function worldBox(parts: { BasePart }): (Vector3, Vector3)
	local mn = Vector3.new(math.huge, math.huge, math.huge)
	local mx = Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, part in parts do
		local cf = part.CFrame
		local h = part.Size / 2
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local p = cf:PointToWorldSpace(Vector3.new(h.X * sx, h.Y * sy, h.Z * sz))
					mn = mn:Min(p)
					mx = mx:Max(p)
				end
			end
		end
	end
	return mn, mx
end

-- Opaque parts define the squishy. A part much larger than the median, other
-- than the largest part itself, is a stray hitbox and is left out of the fit.
local function partsToFit(parts: { BasePart }): { BasePart }
	local opaque = {}
	for _, part in parts do
		if part.Transparency < 0.95 then
			table.insert(opaque, part)
		end
	end
	if #opaque == 0 then
		return parts
	end
	local mags = {}
	for _, part in opaque do
		table.insert(mags, part.Size.Magnitude)
	end
	table.sort(mags)
	local median = mags[math.ceil(#mags / 2)]
	local biggest = mags[#mags]
	local kept = {}
	for _, part in opaque do
		local mag = part.Size.Magnitude
		local stray = mag > median * 4 and mag < biggest - 1e-3
		if not stray then
			table.insert(kept, part)
		end
	end
	return if #kept > 0 then kept else opaque
end

-- Library and marketplace meshes arrive at arbitrary coordinates. Scale them
-- to about the procedural bear and put the bottom centre on Root.
local function seatOnPivot(parts: { BasePart }, fit: { BasePart }, target: number)
	if #fit == 0 then
		fit = parts
	end
	fit = partsToFit(fit)
	local mn, mx = worldBox(fit)
	local size = mx - mn
	local largest = math.max(size.X, size.Y, size.Z)
	local factor = if largest > 1e-4 then target / largest else 1
	for _, part in parts do
		part.Size *= factor
		part.CFrame = CFrame.new(part.CFrame.Position * factor) * part.CFrame.Rotation
		local fm = fileMesh(part)
		if fm then
			fm.Scale *= factor
		end
	end
	mn, mx = worldBox(fit)
	local mid = (mn + mx) * 0.5
	local shift = Vector3.new(-mid.X, -mn.Y, -mid.Z)
	for _, part in parts do
		part.CFrame = part.CFrame + shift
	end
end

local function buildFromLibrary(model: Model, src: Instance, spec: Spec, scale: number)
	local material, transparency, reflectance = materialFor(spec)
	local clone = src:Clone()
	local parts = {}
	local fit = {}
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then
			quiet(d)
			local startedClear = d.Transparency >= 0.95
			local role = d:GetAttribute("Role") or "Detail"
			if role == "Body" then
				paintBody(d, spec.color, material, transparency, reflectance)
			else
				d.CastShadow = false
				local base = d:GetAttribute("BaseColor")
				if typeof(base) == "Color3" then
					d.Color = base
				end
				-- user request: nothing see-through unless the player chose jelly
				if d.Transparency < 0.95 and spec.base ~= "jelly" then
					d.Transparency = 0
				end
			end
			d.Name = tostring(role)
			d.Parent = model
			table.insert(parts, d)
			if not startedClear then
				table.insert(fit, d)
			end
		end
	end
	clone:Destroy()
	if #parts > 0 then
		seatOnPivot(parts, fit, 1.8 * scale)
		for _, d in parts do
			record(model, d, d.CFrame)
		end
	end
end

local function buildProcedural(model: Model, spec: Spec, scale: number)
	local shapeFn = SHAPES[spec.mold] or SHAPES.bear
	local material, transparency, reflectance = materialFor(spec)
	for _, def in shapeFn() do
		local p = Instance.new("Part")
		p.Size = Vector3.new(def.size[1], def.size[2], def.size[3]) * scale
		if def.shape == "Ball" then
			p.Shape = Enum.PartType.Block
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		else
			p.Shape = SHAPE_ENUM[def.shape]
		end
		local rot = def.rot or { 0, 0, 0 }
		p.CFrame = CFrame.new(def.pos[1] * scale, def.pos[2] * scale, def.pos[3] * scale) * CFrame.Angles(math.rad(rot[1]), math.rad(rot[2]), math.rad(rot[3]))
		quiet(p)
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Color = def.slot == "body" and spec.color or (FIXED[def.slot] or spec.color)
		if def.role == "Body" then
			paintBody(p, spec.color, material, transparency, reflectance)
		else
			p.Material = Enum.Material.SmoothPlastic
			p.CastShadow = false
		end
		p:SetAttribute("Role", def.role)
		p.Name = def.role
		p.Parent = model
		record(model, p, p.CFrame)
	end
end

-- Build a squishy Model. All parts anchored & non-colliding (purely visual).
function SquishyBuilder.build(spec: Spec): Model
	local model = Instance.new("Model")
	model.Name = "Squishy"
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.Transparency = 1
	quiet(root)
	root.CFrame = CFrame.new()
	root.Parent = model
	model.PrimaryPart = root
	originals[model] = {}

	local scale = spec.scale or 1
	local moldItem = Catalog.get("Molds", spec.mold)
	local src = nil
	local marketOnly = moldItem and (moldItem.market ~= nil or moldItem.hidden == true)
	if marketOnly then
		local ok, folder = pcall(function()
			return game:GetService("ReplicatedStorage"):FindFirstChild("MarketSquishies")
		end)
		src = (ok and folder and moldItem) and folder:FindFirstChild(moldItem.id) or nil
	else
		local lib = library()
		src = (lib and moldItem and type(moldItem.lib) == "string") and lib:FindFirstChild(moldItem.lib :: string) or nil
	end
	if src then
		buildFromLibrary(model, src, spec, scale)
		model:SetAttribute("Source", "marketplace")
	elseif marketOnly then
		local body = Instance.new("Part")
		body.Name = "Body"
		body.Shape = Enum.PartType.Ball
		body.Size = Vector3.new(1.7, 1.6, 1.7) * scale
		body:SetAttribute("Role", "Body")
		quiet(body)
		body.Parent = model
		record(model, body, body.CFrame)
		local material, transparency, reflectance = materialFor(spec)
		paintBody(body, spec.color, material, transparency, reflectance)
		model:SetAttribute("Source", "waiting")
	else
		buildProcedural(model, spec, scale)
		model:SetAttribute("Source", "procedural")
	end
	model:SetAttribute("Mold", spec.mold)
	if spec.coating then
		SquishyBuilder.applyCoating(model, spec.coating, 1)
		SquishyBuilder.setShine(model, 1)
	end
	if spec.face or spec.topper then
		SquishyBuilder.applyDecor(model, spec.face, spec.topper)
	end
	return model
end

-- Body parts (the ones that get coloured, coated and squashed most visibly).
function SquishyBuilder.bodyParts(model: Model): { BasePart }
	local list = {}
	for _, d in model:GetChildren() do
		if d:IsA("BasePart") and d:GetAttribute("Role") == "Body" then
			table.insert(list, d)
		end
	end
	return list
end

--------------------------------------------------------------------------------
-- surface sampling (model space, ellipsoid approximation of each body part)
--------------------------------------------------------------------------------
local function rayEllipsoid(o: Vector3, d: Vector3, cf: CFrame, size: Vector3): (number?, number?)
	local lo = cf:PointToObjectSpace(o)
	local ld = cf:VectorToObjectSpace(d)
	local h = size / 2
	local so = Vector3.new(lo.X / h.X, lo.Y / h.Y, lo.Z / h.Z)
	local sd = Vector3.new(ld.X / h.X, ld.Y / h.Y, ld.Z / h.Z)
	local a = sd:Dot(sd)
	if a < 1e-9 then
		return nil, nil
	end
	local b = 2 * so:Dot(sd)
	local c = so:Dot(so) - 1
	local disc = b * b - 4 * a * c
	if disc < 0 then
		return nil, nil
	end
	local sq = math.sqrt(disc)
	return (-b - sq) / (2 * a), (-b + sq) / (2 * a)
end

local function ellipsoidNormal(p: Vector3, cf: CFrame, size: Vector3): Vector3
	local lp = cf:PointToObjectSpace(p)
	local h = size / 2
	local n = Vector3.new(lp.X / (h.X * h.X), lp.Y / (h.Y * h.Y), lp.Z / (h.Z * h.Z))
	local w = cf:VectorToWorldSpace(n)
	return w.Magnitude > 1e-6 and w.Unit or Vector3.yAxis
end

local function bodyRecs(model: Model): { { cf: CFrame, size: Vector3 } }
	local out = {}
	local rec = originals[model]
	if not rec then
		return out
	end
	for p, r in rec do
		if p.Parent == model and p:GetAttribute("Role") == "Body" then
			table.insert(out, { cf = r.offset, size = r.size })
		end
	end
	return out
end

-- Bounding box of the body parts in model space: (min, max)
function SquishyBuilder.bounds(model: Model): (Vector3, Vector3)
	local mn, mx = Vector3.new(1e9, 1e9, 1e9), Vector3.new(-1e9, -1e9, -1e9)
	for _, b in bodyRecs(model) do
		local h = b.size / 2
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local p = b.cf:PointToWorldSpace(Vector3.new(h.X * sx, h.Y * sy, h.Z * sz))
					mn = mn:Min(p)
					mx = mx:Max(p)
				end
			end
		end
	end
	if mn.X > mx.X then
		return Vector3.new(-0.8, 0, -0.8), Vector3.new(0.8, 1.6, 0.8)
	end
	return mn, mx
end

--[[
	First surface hit of a ray (model space) travelling from `origin` along
	`dir` against the body ellipsoids. Returns point + outward normal.
]]
--------------------------------------------------------------------------------
-- exact surface maps (generated in Blender for every library squishy)
--------------------------------------------------------------------------------
local function mapFor(model: Model): any?
	if model:GetAttribute("Source") ~= "library" then
		return nil
	end
	local id = model:GetAttribute("Mold")
	return type(id) == "string" and SquishyMaps.maps[id] or nil
end

-- bilinear sample of an n×n grid sampled at 0.02 + 0.96·i/(n-1); -1 = no surface
local function sampleGrid(data: { number }, n: number, u: number, v: number): number?
	local fu = (u - 0.02) / 0.96 * (n - 1)
	local fv = (v - 0.02) / 0.96 * (n - 1)
	if fu < -0.6 or fv < -0.6 or fu > n - 0.4 or fv > n - 0.4 then
		return nil
	end
	fu = math.clamp(fu, 0, n - 1)
	fv = math.clamp(fv, 0, n - 1)
	local i0, j0 = math.floor(fu), math.floor(fv)
	local i1, j1 = math.min(i0 + 1, n - 1), math.min(j0 + 1, n - 1)
	local tu, tv = fu - i0, fv - j0
	local sum, wsum = 0, 0
	local corners = {
		{ data[j0 * n + i0 + 1], (1 - tu) * (1 - tv) },
		{ data[j0 * n + i1 + 1], tu * (1 - tv) },
		{ data[j1 * n + i0 + 1], (1 - tu) * tv },
		{ data[j1 * n + i1 + 1], tu * tv },
	}
	for _, c in corners do
		if c[1] and c[1] >= 0 then
			sum += c[1] * c[2]
			wsum += c[2]
		end
	end
	if wsum < 0.3 then
		return nil
	end
	return sum / wsum
end

-- front surface (seen from -Z) at model-space (x, y)
local function frontMap(model: Model, m: any, x: number, y: number): (Vector3?, Vector3?)
	local mn, mx = SquishyBuilder.bounds(model)
	local W, H, D = mx.X - mn.X, mx.Y - mn.Y, mx.Z - mn.Z
	local n = SquishyMaps.FRONT
	local u, v = (mx.X - x) / W, (y - mn.Y) / H
	local d = sampleGrid(m.front, n, u, v)
	if not d then
		return nil, nil
	end
	local e = 0.05
	local du1 = sampleGrid(m.front, n, u + e, v) or d
	local du0 = sampleGrid(m.front, n, u - e, v) or d
	local dv1 = sampleGrid(m.front, n, u, v + e) or d
	local dv0 = sampleGrid(m.front, n, u, v - e) or d
	local dzdx = -(du1 - du0) * D / (2 * e * W)
	local dzdy = (dv1 - dv0) * D / (2 * e * H)
	return Vector3.new(x, y, mn.Z + d * D), Vector3.new(dzdx, dzdy, -1).Unit
end

-- top surface (seen from above) at model-space (x, z)
local function topMap(model: Model, m: any, x: number, z: number): (Vector3?, Vector3?)
	local mn, mx = SquishyBuilder.bounds(model)
	local W, H, D = mx.X - mn.X, mx.Y - mn.Y, mx.Z - mn.Z
	local n = SquishyMaps.TOP
	local u, w = (mx.X - x) / W, (z - mn.Z) / D
	local h = sampleGrid(m.top, n, u, w)
	if not h then
		return nil, nil
	end
	local e = 0.06
	local hu1 = sampleGrid(m.top, n, u + e, w) or h
	local hu0 = sampleGrid(m.top, n, u - e, w) or h
	local hw1 = sampleGrid(m.top, n, u, w + e) or h
	local hw0 = sampleGrid(m.top, n, u, w - e) or h
	local gx = -(hu1 - hu0) * H / (2 * e * W)
	local gz = (hw1 - hw0) * H / (2 * e * D)
	return Vector3.new(x, mn.Y + h * H, z), Vector3.new(-gx, 1, -gz).Unit
end

--[[
	First surface hit of a ray (model space) travelling from `origin` along
	`dir`. Library squishies use their exact Blender surface maps for rays from
	the front or from above; everything else uses the ellipsoid approximation.
]]
function SquishyBuilder.surface(model: Model, origin: Vector3, dir: Vector3): (Vector3?, Vector3?)
	local d = dir.Unit
	local m = mapFor(model)
	if m then
		if d.Z > 0.7 then
			local p, n = frontMap(model, m, origin.X, origin.Y)
			if p then
				return p, n
			end
		elseif d.Y < -0.9 then
			local p, n = topMap(model, m, origin.X, origin.Z)
			if p then
				return p, n
			end
		end
	end
	local best: number? = nil
	local bestB: { cf: CFrame, size: Vector3 }? = nil
	for _, b in bodyRecs(model) do
		local t1 = rayEllipsoid(origin, d, b.cf, b.size)
		if t1 and t1 > 0 and (not best or t1 < best) then
			best = t1
			bestB = b
		end
	end
	if not best or not bestB then
		return nil, nil
	end
	local p = origin + d * best
	return p, ellipsoidNormal(p, bestB.cf, bestB.size)
end

-- Face layout hints for a mold: eye line (÷ height), face width (÷ width), noMouth.
function SquishyBuilder.faceHints(model: Model): (number, number, boolean)
	local m = mapFor(model)
	if m and m.face then
		return m.face.y, m.face.w, m.face.noMouth == true
	end
	return 0.56, 0.85, false
end

--[[
	Silhouette of the squishy at height y: for n angles around the body centre
	returns { angle, radius, point, normal } (model space). Used to attach the
	excess silicone "flash" exactly onto the squishy's edge.
]]
function SquishyBuilder.footprint(model: Model, y: number, n: number): { { angle: number, radius: number, point: Vector3, normal: Vector3 } }
	local mn, mx = SquishyBuilder.bounds(model)
	local cx, cz = (mn.X + mx.X) / 2, (mn.Z + mx.Z) / 2
	local out = {}
	local m = mapFor(model)
	if m and m.base then
		local base: { number } = m.base
		local nb = #base
		local W = mx.X - mn.X
		local function radiusAt(a: number): number?
			local f = (a / (2 * math.pi)) % 1 * nb
			local i0 = math.floor(f) % nb
			local i1 = (i0 + 1) % nb
			local r0, r1 = base[i0 + 1], base[i1 + 1]
			if r0 < 0 and r1 < 0 then
				return nil
			end
			if r0 < 0 then
				r0 = r1
			elseif r1 < 0 then
				r1 = r0
			end
			return (r0 + (r1 - r0) * (f - math.floor(f))) * W
		end
		for i = 0, n - 1 do
			local a = (i + 0.5) / n * math.pi * 2
			local r = radiusAt(a) or (W * 0.35)
			local dirv = Vector3.new(math.cos(a), 0, math.sin(a))
			-- outward normal from the outline's slope
			local da = 0.08
			local rp, rm = radiusAt(a + da) or r, radiusAt(a - da) or r
			local tangent = (Vector3.new(math.cos(a + da), 0, math.sin(a + da)) * rp - Vector3.new(math.cos(a - da), 0, math.sin(a - da)) * rm)
			local nrm = tangent.Magnitude > 1e-4 and tangent.Unit:Cross(Vector3.yAxis) or dirv
			if nrm:Dot(dirv) < 0 then
				nrm = -nrm
			end
			table.insert(out, { angle = a, radius = r, point = Vector3.new(cx + dirv.X * r, y, cz + dirv.Z * r), normal = nrm })
		end
		return out
	end
	local recs = bodyRecs(model)
	for i = 0, n - 1 do
		local a = (i + 0.5) / n * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local o = Vector3.new(cx, y, cz)
		local far = 0
		local farB: { cf: CFrame, size: Vector3 }? = nil
		for _, b in recs do
			local _, t2 = rayEllipsoid(o, dir, b.cf, b.size)
			if t2 and t2 > far then
				far = t2
				farB = b
			end
		end
		if far <= 0 then
			-- ray missed (narrow bottom): use the widest part at any height
			far = math.max(0.3, math.min(mx.X - mn.X, mx.Z - mn.Z) * 0.4)
		end
		local p = o + dir * far
		local nrm = farB and ellipsoidNormal(p, farB.cf, farB.size) or dir
		nrm = Vector3.new(nrm.X, 0, nrm.Z)
		nrm = nrm.Magnitude > 1e-4 and nrm.Unit or dir
		table.insert(out, { angle = a, radius = far, point = p, normal = nrm })
	end
	return out
end

--------------------------------------------------------------------------------
-- extra parts (decor, coating fx) live in model space like the body
--------------------------------------------------------------------------------
local function extraPart(model: Model, role: string, props: { [string]: any }, offset: CFrame): Part
	local p = Instance.new("Part")
	quiet(p)
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	p.CastShadow = false
	for k, v in props do
		if k ~= "Ellipsoid" then
			(p :: any)[k] = v
		end
	end
	if props.Ellipsoid then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	p:SetAttribute("Role", role)
	p.Name = role
	local root = model.PrimaryPart
	p.CFrame = (root and root.CFrame or CFrame.new()) * offset
	p.Parent = model
	record(model, p, offset)
	return p
end

local function removeRole(model: Model, role: string)
	local rec = originals[model]
	for _, d in model:GetChildren() do
		if d:GetAttribute("Role") == role then
			if rec then
				rec[d :: BasePart] = nil
			end
			d:Destroy()
		end
	end
end

-- Frame whose +Y is the surface normal (for things sitting on top).
local function upFrame(p: Vector3, n: Vector3): CFrame
	local right = Vector3.xAxis - n * Vector3.xAxis:Dot(n)
	if right.Magnitude < 1e-3 then
		right = Vector3.zAxis - n * Vector3.zAxis:Dot(n)
	end
	return CFrame.fromMatrix(p, right.Unit, n)
end

-- Orientation on a surface: local Z along the normal.
local function onSurface(p: Vector3, n: Vector3, spin: number?): CFrame
	local up = math.abs(n.Y) > 0.95 and Vector3.zAxis or Vector3.yAxis
	return CFrame.lookAt(p, p + n, up) * CFrame.Angles(0, 0, spin or 0)
end

--------------------------------------------------------------------------------
-- decorations (Decorate stage)
--------------------------------------------------------------------------------
local DARK = Color3.fromRGB(78, 52, 58)
-- extra outward offset so faces/toppers sit on top of a coating shell
local decorLift = 0
local BLUSH = Color3.fromRGB(255, 140, 170)

local function facePoint(model: Model, x: number, y: number): (Vector3?, Vector3?)
	local mn = SquishyBuilder.bounds(model)
	return SquishyBuilder.surface(model, Vector3.new(x, y, mn.Z - 2), Vector3.zAxis)
end

local function dot(model: Model, x: number, y: number, size: Vector3, color: Color3, lift: number?, spin: number?, material: Enum.Material?)
	local p, n = facePoint(model, x, y)
	if not p or not n then
		return
	end
	extraPart(model, "Decor", { Size = size, Color = color, Ellipsoid = true, Material = material or Enum.Material.SmoothPlastic }, onSurface(p + n * ((lift or 0.01) + decorLift), n, spin))
end

local function buildFace(model: Model, faceId: string)
	local mn, mx = SquishyBuilder.bounds(model)
	local w, h = mx.X - mn.X, mx.Y - mn.Y
	local cx = (mn.X + mx.X) / 2
	local fy, fw, noMouth = SquishyBuilder.faceHints(model)
	local ey = mn.Y + h * fy
	local faceW = w * fw
	local dx = math.clamp(faceW * 0.2, 0.13, 0.36)
	local es = math.clamp(faceW * 0.095, 0.085, 0.18)
	local function eye(sx: number)
		dot(model, cx + sx * dx, ey, Vector3.new(es, es * 1.2, 0.06), DARK)
		dot(model, cx + sx * dx + es * 0.2, ey + es * 0.25, Vector3.new(es * 0.38, es * 0.38, 0.04), Color3.new(1, 1, 1), 0.03)
	end
	local function closed(sx: number)
		dot(model, cx + sx * dx, ey, Vector3.new(es * 1.3, es * 0.32, 0.05), DARK, 0.01, sx * 0.25)
	end
	local function blush(scale: number)
		for _, sx in { -1, 1 } do
			dot(model, cx + sx * (dx + es * 1.4), ey - es * 1.3, Vector3.new(es * 1.9 * scale, es * 0.95 * scale, 0.05), BLUSH)
		end
	end
	local function smile()
		if noMouth then
			return
		end
		dot(model, cx - es * 0.32, ey - es * 1.25, Vector3.new(es * 0.75, es * 0.3, 0.05), DARK, 0.01, -0.45)
		dot(model, cx + es * 0.32, ey - es * 1.25, Vector3.new(es * 0.75, es * 0.3, 0.05), DARK, 0.01, 0.45)
	end
	if faceId == "happy" then
		eye(-1)
		eye(1)
		blush(1)
		smile()
	elseif faceId == "sleepy" then
		closed(-1)
		closed(1)
		blush(1)
		if not noMouth then
			dot(model, cx, ey - es * 1.3, Vector3.new(es * 0.45, es * 0.45, 0.05), DARK)
		end
	elseif faceId == "blushy" then
		eye(-1)
		eye(1)
		blush(1.45)
		if not noMouth then
			dot(model, cx, ey - es * 1.1, Vector3.new(es * 0.5, es * 0.32, 0.05), DARK)
		end
	elseif faceId == "wink" then
		eye(-1)
		closed(1)
		blush(1)
		smile()
	elseif faceId == "kitty" then
		eye(-1)
		eye(1)
		blush(1)
		-- ω mouth
		local mouthSides: { number } = if noMouth then {} else { -1, 1 }
		for _, sx in mouthSides do
			dot(model, cx + sx * es * 0.36, ey - es * 1.25, Vector3.new(es * 0.7, es * 0.42, 0.05), DARK, 0.01, sx * 0.35)
		end
		-- whiskers
		for _, sx in { -1, 1 } do
			for k = -1, 1, 2 do
				dot(model, cx + sx * (dx + es * 2.4), ey - es * (0.9 + k * 0.25), Vector3.new(es * 1.6, es * 0.12, 0.04), DARK, 0.01, sx * k * 0.12)
			end
		end
	elseif faceId == "hearteyes" then
		for _, sx in { -1, 1 } do
			local hx = cx + sx * dx
			dot(model, hx - es * 0.28, ey + es * 0.18, Vector3.new(es * 0.7, es * 0.7, 0.06), Color3.fromRGB(240, 70, 120))
			dot(model, hx + es * 0.28, ey + es * 0.18, Vector3.new(es * 0.7, es * 0.7, 0.06), Color3.fromRGB(240, 70, 120))
			dot(model, hx, ey - es * 0.2, Vector3.new(es * 0.75, es * 0.75, 0.06), Color3.fromRGB(240, 70, 120), 0.012, math.rad(45))
		end
		blush(1)
		smile()
	elseif faceId == "starry" then
		for _, sx in { -1, 1 } do
			local hx = cx + sx * dx
			for k = 0, 4 do
				local a = math.rad(90 + 72 * k)
				dot(model, hx + math.cos(a) * es * 0.42, ey + math.sin(a) * es * 0.42, Vector3.new(es * 0.32, es * 0.8, 0.05), Color3.fromRGB(255, 214, 90), 0.012, a - math.pi / 2, Enum.Material.Neon)
			end
			dot(model, hx, ey, Vector3.new(es * 0.55, es * 0.55, 0.05), Color3.fromRGB(255, 236, 150), 0.014, 0, Enum.Material.Neon)
		end
		blush(1)
		smile()
	end
end

local function topPoint(model: Model, x: number, z: number): (Vector3?, Vector3?)
	local _, mx = SquishyBuilder.bounds(model)
	local p, n = SquishyBuilder.surface(model, Vector3.new(x, mx.Y + 3, z), -Vector3.yAxis)
	if p and n then
		return p + n * decorLift, n
	end
	return p, n
end

local function buildTopper(model: Model, topperId: string)
	local mn, mx = SquishyBuilder.bounds(model)
	local cx, cz = (mn.X + mx.X) / 2, (mn.Z + mx.Z) / 2
	local w = math.min(mx.X - mn.X, mx.Z - mn.Z)
	local s = math.clamp(w * 0.32, 0.28, 0.55)
	local p, n = topPoint(model, cx, cz)
	if not p or not n then
		p, n = Vector3.new(cx, mx.Y, cz), Vector3.yAxis
	end
	local base = upFrame(p :: Vector3, n :: Vector3)
	local function put(props: { [string]: any }, local_: CFrame)
		extraPart(model, "Decor", props, base * local_)
	end
	if topperId == "bow" then
		local pink = Color3.fromRGB(245, 110, 160)
		put({ Size = Vector3.new(s * 0.9, s * 0.6, s * 0.3), Color = pink, Ellipsoid = true }, CFrame.new(-s * 0.42, s * 0.3, 0) * CFrame.Angles(0, 0, math.rad(15)))
		put({ Size = Vector3.new(s * 0.9, s * 0.6, s * 0.3), Color = pink, Ellipsoid = true }, CFrame.new(s * 0.42, s * 0.3, 0) * CFrame.Angles(0, 0, math.rad(-15)))
		put({ Size = Vector3.new(s * 0.32, s * 0.32, s * 0.32), Color = Color3.fromRGB(230, 80, 140), Ellipsoid = true }, CFrame.new(0, s * 0.3, 0))
	elseif topperId == "sprout" then
		local green = Color3.fromRGB(120, 200, 110)
		put({ Size = Vector3.new(s * 0.1, s * 0.6, s * 0.1), Color = green }, CFrame.new(0, s * 0.28, 0))
		put({ Size = Vector3.new(s * 0.55, s * 0.12, s * 0.3), Color = green, Ellipsoid = true }, CFrame.new(-s * 0.24, s * 0.58, 0) * CFrame.Angles(0, 0, math.rad(25)))
		put({ Size = Vector3.new(s * 0.55, s * 0.12, s * 0.3), Color = green, Ellipsoid = true }, CFrame.new(s * 0.24, s * 0.58, 0) * CFrame.Angles(0, 0, math.rad(-25)))
	elseif topperId == "flower" then
		for k = 0, 5 do
			local a = math.rad(60 * k)
			put({ Size = Vector3.new(s * 0.55, s * 0.1, s * 0.26), Color = Color3.new(1, 1, 1), Ellipsoid = true }, CFrame.new(math.cos(a) * s * 0.3, s * 0.08, math.sin(a) * s * 0.3) * CFrame.Angles(0, -a, 0))
		end
		put({ Size = Vector3.new(s * 0.3, s * 0.16, s * 0.3), Color = Color3.fromRGB(255, 214, 90), Ellipsoid = true }, CFrame.new(0, s * 0.12, 0))
	elseif topperId == "sprinkles" then
		local cols = { Color3.fromRGB(255, 120, 160), Color3.fromRGB(120, 200, 255), Color3.fromRGB(255, 220, 90), Color3.fromRGB(140, 220, 150), Color3.fromRGB(200, 150, 250), Color3.new(1, 1, 1) }
		local rng = Random.new(7)
		for k = 1, 18 do
			local ang = rng:NextNumber() * math.pi * 2
			local r = math.sqrt(rng:NextNumber()) * w * 0.32
			local sp, sn = topPoint(model, cx + math.cos(ang) * r, cz + math.sin(ang) * r)
			if sp and sn then
				extraPart(model, "Decor", { Size = Vector3.new(0.05, 0.05, 0.16), Color = cols[1 + (k % #cols)] }, onSurface(sp + sn * 0.02, sn) * CFrame.Angles(math.rad(90), rng:NextNumber() * 6, 0))
			end
		end
	elseif topperId == "cherry" then
		put({ Size = Vector3.new(s * 0.5, s * 0.5, s * 0.5), Color = Color3.fromRGB(225, 40, 70), Material = Enum.Material.SmoothPlastic, Reflectance = 0.15, Ellipsoid = true }, CFrame.new(0, s * 0.22, 0))
		put({ Size = Vector3.new(s * 0.06, s * 0.55, s * 0.06), Color = Color3.fromRGB(110, 150, 70) }, CFrame.new(s * 0.06, s * 0.6, 0) * CFrame.Angles(0, 0, math.rad(-12)))
		put({ Size = Vector3.new(s * 0.32, s * 0.08, s * 0.18), Color = Color3.fromRGB(120, 200, 110), Ellipsoid = true }, CFrame.new(s * 0.2, s * 0.82, 0) * CFrame.Angles(0, 0, math.rad(-20)))
	elseif topperId == "starclip" then
		local gold = Color3.fromRGB(255, 214, 90)
		local sp, sn = topPoint(model, cx - w * 0.22, cz)
		local sb = (sp and sn) and upFrame(sp :: Vector3, sn :: Vector3) or base
		for k = 0, 4 do
			local a = math.rad(90 + 72 * k)
			extraPart(model, "Decor", { Size = Vector3.new(s * 0.22, s * 0.5, s * 0.12), Color = gold, Ellipsoid = true }, sb * CFrame.new(math.cos(a) * s * 0.2, s * 0.25 + math.sin(a) * s * 0.2, 0) * CFrame.Angles(0, 0, a - math.pi / 2))
		end
		extraPart(model, "Decor", { Size = Vector3.new(s * 0.28, s * 0.28, s * 0.16), Color = Color3.fromRGB(255, 236, 150), Ellipsoid = true }, sb * CFrame.new(0, s * 0.25, 0))
	elseif topperId == "crown" then
		local gold = Color3.fromRGB(255, 205, 80)
		put({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(s * 0.22, s * 0.8, s * 0.8), Color = gold, Material = Enum.Material.Metal, Reflectance = 0.3 }, CFrame.new(0, s * 0.12, 0) * CFrame.Angles(0, 0, math.rad(90)))
		for k = 0, 4 do
			local a = math.rad(72 * k)
			put({ Size = Vector3.new(s * 0.16, s * 0.34, s * 0.16), Color = gold, Material = Enum.Material.Metal, Reflectance = 0.3 }, CFrame.new(math.cos(a) * s * 0.36, s * 0.36, math.sin(a) * s * 0.36))
			put({ Size = Vector3.new(s * 0.14, s * 0.14, s * 0.14), Color = Color3.fromRGB(255, 120, 170), Ellipsoid = true, Material = Enum.Material.Neon }, CFrame.new(math.cos(a) * s * 0.36, s * 0.56, math.sin(a) * s * 0.36))
		end
	elseif topperId == "halo" then
		for k = 0, 13 do
			local a = math.rad(360 / 14 * k)
			put({ Size = Vector3.new(s * 0.2, s * 0.2, s * 0.2), Color = Color3.fromRGB(255, 236, 160), Material = Enum.Material.Neon, Ellipsoid = true }, CFrame.new(math.cos(a) * s * 0.55, s * 0.75, math.sin(a) * s * 0.55))
		end
	end
end

function SquishyBuilder.applyDecor(model: Model, faceId: string?, topperId: string?)
	removeRole(model, "Decor")
	-- shells are ~5% larger than the body: lift decor above them
	local mn, mx = SquishyBuilder.bounds(model)
	local hasShell = false
	for _, d in model:GetChildren() do
		if d:GetAttribute("Role") == "Shell" then
			hasShell = true
			break
		end
	end
	decorLift = hasShell and (math.max(mx.X - mn.X, mx.Y - mn.Y) * 0.03 + 0.03) or 0
	local mold = Catalog.get("Molds", model:GetAttribute("Mold"))
	if faceId and faceId ~= "none" and mold and mold.faceless then
		buildFace(model, faceId)
	end
	if topperId and topperId ~= "none" then
		buildTopper(model, topperId)
	end
	decorLift = 0
end

--------------------------------------------------------------------------------
-- coatings
--------------------------------------------------------------------------------
--[[
	Adds a coating shell around each body part plus coating effects (drips,
	flecks, glitter, glints). `amount` 0..1 controls how much of the coating is
	visible (used to animate the pour). Glints are revealed by setShine().
]]
function SquishyBuilder.applyCoating(model: Model, coatingId: string, amount: number): { BasePart }
	local coating = Catalog.get("Coatings", coatingId)
	removeRole(model, "Shell")
	removeRole(model, "CoatFx")
	removeRole(model, "Glint")
	local root = model.PrimaryPart :: BasePart
	local oldFx = root:FindFirstChild("CoatingFX")
	if oldFx then
		oldFx:Destroy()
	end
	if not coating then
		return {}
	end
	local rec = originals[model]
	local shellDef = coating.shell
	local shellColor = Color3.fromRGB(shellDef.rgb[1], shellDef.rgb[2], shellDef.rgb[3])
	local shells = {}
	for _, body in SquishyBuilder.bodyParts(model) do
		local s = body:Clone()
		for _, c in s:GetChildren() do
			if c:IsA("Decal") or c:IsA("Texture") or c:IsA("SurfaceAppearance") then
				c:Destroy()
			end
		end
		s:SetAttribute("Role", "Shell")
		s:SetAttribute("Tint", nil)
		s.Name = "Shell"
		local base = rec and rec[body]
		local grow = 1.05
		s.Size = (base and base.size or body.Size) * grow + Vector3.new(0.03, 0.03, 0.03)
		local fm = fileMesh(s)
		if fm then
			fm.TextureId = ""
			fm.VertexColor = Vector3.new(1, 1, 1)
			fm.Scale = ((base and base.meshScale) or fm.Scale) * (grow + 0.02)
		end
		if s:IsA("MeshPart") then
			pcall(function()
				(s :: any).TextureID = ""
			end)
		end
		s.Color = shellColor
		s.Material = (Enum.Material :: any)[shellDef.material] or Enum.Material.SmoothPlastic
		s.Reflectance = shellDef.reflectance
		s:SetAttribute("TargetTransparency", shellDef.transparency)
		s.Transparency = 1 - (1 - shellDef.transparency) * math.clamp(amount, 0, 1)
		s.CastShadow = false
		quiet(s)
		if coating.fx == "rainbow" then
			s:SetAttribute("Rainbow", true)
		elseif coating.fx == "holo" or coating.fx == "pearl" then
			s:SetAttribute("Pearl", coating.fx == "holo" and 0.45 or 0.18)
		end
		s.Parent = model
		if base then
			local entry: Rec = { offset = base.offset, size = s.Size, meshScale = fm and fm.Scale or nil }
			if rec then
				rec[s] = entry
			end
		end
		table.insert(shells, s)
	end

	-- coating effects --------------------------------------------------------
	local mn, mx = SquishyBuilder.bounds(model)
	local cx, cz = (mn.X + mx.X) / 2, (mn.Z + mx.Z) / 2
	local hgt = mx.Y - mn.Y
	local rng = Random.new(#coatingId * 31 + 7)
	local function sample(minY: number, maxY: number): (Vector3?, Vector3?)
		-- random direction toward the body centre from outside
		local a = rng:NextNumber() * math.pi * 2
		local y = mn.Y + hgt * (minY + (maxY - minY) * rng:NextNumber())
		local o = Vector3.new(cx + math.cos(a) * 6, y, cz + math.sin(a) * 6)
		return SquishyBuilder.surface(model, o, Vector3.new(cx, y, cz) - o)
	end
	local fx = coating.fx
	if fx == "flecks" or fx == "glitter" or fx == "stars" or fx == "petal" then
		local count = fx == "flecks" and 26 or 34
		for _ = 1, count do
			local p, n = sample(0.15, 1)
			if p and n then
				local col, size, mat = Color3.new(1, 1, 1), Vector3.new(0.06, 0.06, 0.03), Enum.Material.SmoothPlastic
				if fx == "glitter" then
					local pal = { Color3.fromRGB(255, 220, 240), Color3.fromRGB(255, 240, 180), Color3.fromRGB(210, 230, 255) }
					col = pal[rng:NextInteger(1, 3)]
					mat = Enum.Material.Neon
					size = Vector3.new(0.05, 0.05, 0.02)
				elseif fx == "stars" then
					col = Color3.fromRGB(255, 255, 230)
					mat = Enum.Material.Neon
					size = Vector3.new(0.045, 0.045, 0.02)
				elseif fx == "petal" then
					col = Color3.fromRGB(255, 175, 205)
					size = Vector3.new(0.14, 0.09, 0.02)
				end
				local f = extraPart(model, "CoatFx", { Size = size, Color = col, Material = mat, Ellipsoid = true }, onSurface((p :: Vector3) + (n :: Vector3) * 0.035, n :: Vector3, rng:NextNumber() * 6))
				f.Transparency = amount >= 0.95 and 0 or 1
			end
		end
	elseif fx == "drips" or fx == "dip" then
		-- glossy drips hanging from the upper half
		for k = 0, 7 do
			local a = (k + rng:NextNumber() * 0.5) / 8 * math.pi * 2
			local y = mn.Y + hgt * (fx == "dip" and 0.52 or 0.68)
			local o = Vector3.new(cx + math.cos(a) * 6, y, cz + math.sin(a) * 6)
			local p, n = SquishyBuilder.surface(model, o, Vector3.new(cx, y, cz) - o)
			if p and n then
				local len = 0.18 + rng:NextNumber() * 0.25
				local f = extraPart(model, "CoatFx", {
					Size = Vector3.new(0.13, len, 0.08),
					Color = shellColor,
					Material = Enum.Material.SmoothPlastic,
					Reflectance = shellDef.reflectance,
					Ellipsoid = true,
				}, onSurface((p :: Vector3) - Vector3.new(0, len * 0.3, 0) + (n :: Vector3) * 0.05, n :: Vector3))
				f.Transparency = amount >= 0.95 and 0 or 1
				f:SetAttribute("Drip", true)
			end
		end
	end
	-- glints: soft specular highlights on the upper-front surface (shiny finishes)
	local gloss = coating.gloss or 0
	if gloss > 0 then
		local spots = { { -0.22, 0.78, 1.0 }, { -0.08, 0.7, 0.45 }, { 0.26, 0.6, 0.3 } }
		for i, g in spots do
			local x = cx + g[1] * (mx.X - mn.X)
			local y = mn.Y + g[2] * hgt
			local p, n = SquishyBuilder.surface(model, Vector3.new(x, y, mn.Z - 3), Vector3.zAxis)
			if p and n then
				local sz = (i == 1) and Vector3.new(0.22, 0.12, 0.02) or Vector3.new(0.09, 0.09, 0.02)
				local f = extraPart(model, "Glint", { Size = sz * g[3] * 1.6, Color = Color3.new(1, 1, 1), Material = Enum.Material.Neon, Ellipsoid = true }, onSurface((p :: Vector3) + (n :: Vector3) * 0.06, n :: Vector3, -0.5))
				f:SetAttribute("Strength", gloss)
				f.Transparency = 1
			end
		end
	end
	if fx == "glitter" or fx == "petal" or fx == "stars" then
		local att = Instance.new("Attachment")
		att.Name = "CoatingFX"
		att.Position = Vector3.new(0, hgt * 0.5, 0)
		att.Parent = root
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "Sparkle"
		pe.Rate = fx == "stars" and 6 or 4
		pe.Lifetime = NumberRange.new(0.6, 1.2)
		pe.Speed = NumberRange.new(0.2, 0.6)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.2), NumberSequenceKeypoint.new(1, 0) })
		pe.LightEmission = 0.8
		pe.Transparency = NumberSequence.new(0.1)
		if fx == "petal" then
			pe.Color = ColorSequence.new(Color3.fromRGB(255, 170, 205))
		elseif fx == "stars" then
			pe.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(200, 190, 255))
		else
			pe.Color = ColorSequence.new(Color3.fromRGB(255, 240, 200), Color3.fromRGB(255, 190, 230))
		end
		pe.Enabled = amount >= 1
		pe.Parent = att
	end
	return shells
end

-- Set how visible the current coating is (0..1) – used during the pour.
function SquishyBuilder.setCoatingAmount(model: Model, amount: number)
	for _, d in model:GetChildren() do
		if d:IsA("BasePart") then
			local role = d:GetAttribute("Role")
			if role == "Shell" then
				local target = (d:GetAttribute("TargetTransparency") :: number?) or 0.7
				d.Transparency = 1 - (1 - target) * math.clamp(amount, 0, 1)
			elseif role == "CoatFx" then
				d.Transparency = amount >= 0.85 and 0 or 1
			end
		end
	end
	local root = model.PrimaryPart
	local fx = root and root:FindFirstChild("CoatingFX")
	local pe = fx and fx:FindFirstChild("Sparkle")
	if pe and pe:IsA("ParticleEmitter") then
		pe.Enabled = amount >= 0.95
	end
end

-- Reveal the glossy highlights (0 = none, 1 = full shine).
function SquishyBuilder.setShine(model: Model, shine: number)
	for _, d in model:GetChildren() do
		if d:IsA("BasePart") and d:GetAttribute("Role") == "Glint" then
			local strength = (d:GetAttribute("Strength") :: number?) or 1
			d.Transparency = 1 - math.clamp(shine, 0, 1) * (0.25 + 0.6 * strength)
		end
	end
end

--[[
	Non-uniform squash relative to the model's pivot (bottom centre).
	s = Vector3 scale, e.g. (1.15, 0.75, 1.15) for a squeeze.
]]
function SquishyBuilder.applySquash(model: Model, s: Vector3)
	local rec = originals[model]
	local root = model.PrimaryPart
	if not rec or not root then
		return
	end
	local rootCF = root.CFrame
	for part, o in rec do
		if part.Parent == model then
			local off = o.offset
			local pos = off.Position * s
			local rx, ry, rz = off.XVector, off.YVector, off.ZVector
			local function axisScale(v: Vector3): number
				return math.sqrt((v.X * s.X) ^ 2 + (v.Y * s.Y) ^ 2 + (v.Z * s.Z) ^ 2)
			end
			local k = Vector3.new(axisScale(rx), axisScale(ry), axisScale(rz))
			part.Size = o.size * k
			if o.meshScale then
				local fm = fileMesh(part)
				if fm then
					fm.Scale = o.meshScale * k
				end
			end
			part.CFrame = rootCF * (CFrame.new(pos) * off.Rotation)
		end
	end
end

-- Move the whole squishy (keeps squash state consistent).
function SquishyBuilder.place(model: Model, cf: CFrame)
	model:PivotTo(cf)
end

function SquishyBuilder.colorFromChoice(choice: any): Color3
	if type(choice) == "table" then
		if choice.kind == "palette" then
			local c = Catalog.get("Colors", choice.id)
			if c then
				return Color3.fromRGB(c.rgb[1], c.rgb[2], c.rgb[3])
			end
		elseif choice.kind == "custom" and type(choice.r) == "number" then
			return Color3.new(choice.r, choice.g, choice.b)
		end
	end
	return Color3.fromRGB(247, 168, 196)
end

function SquishyBuilder.paletteColor(id: string?): Color3
	local c = id and Catalog.get("Colors", id)
	if c then
		return Color3.fromRGB(c.rgb[1], c.rgb[2], c.rgb[3])
	end
	return Color3.fromRGB(247, 168, 196)
end

function SquishyBuilder.rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

return SquishyBuilder
