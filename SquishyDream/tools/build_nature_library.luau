--[[
	build_nature_library.luau  (lune run tools/build_nature_library.luau)

	Builds assets/NatureLibrary.rbxm with one template Model per Blender nature
	prop from models/sd_nature.py: sakura, bonsai, bamboo, bush, moss.

	Geometry mirrors the Blender silhouettes (flat low-poly Parts) with a bit
	more handcrafted clustering so plaza flora reads as intentional, not a
	single primitive. After a real Studio FBX import of models/SD_Nature.fbx,
	replace this file with MeshPart templates via models/process_import.lua
	(Nature folder) + clean_lib.py.
]]

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = roblox.Enum

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local brown = rgb(122, 78, 52)
local brownLt = rgb(148, 98, 64)
local pink = rgb(247, 168, 196)
local pinkLt = rgb(255, 208, 224)
local pinkDeep = rgb(236, 140, 176)
local green = rgb(124, 191, 74)
local greenDk = rgb(94, 154, 56)
local greenLt = rgb(150, 210, 98)
local grey = rgb(200, 194, 184)
local greyDk = rgb(168, 164, 156)

local function part(props)
	local p = Instance.new("Part")
	p.Name = props.name or "Part"
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.Size = props.size
	p.CFrame = props.cf
	p.Color = props.color
	p.Material = props.material or Enum.Material.SmoothPlastic
	p.CastShadow = if props.shadow == false then false else true
	if props.shape then
		p.Shape = Enum.PartType[props.shape]
	end
	p.Parent = props.parent
	return p
end

local function model(name, parent)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	m:SetAttribute("Source", "SquishyDream nature (models/sd_nature.py silhouette)")
	return m
end

-- Blender units ≈ studs; templates sit with feet at Y=0.
local function buildSakura(parent)
	local m = model("sakura", parent)
	-- Flared trunk: base flare + tapering segments (reads less like a pipe).
	part({
		name = "TrunkBase",
		size = Vector3.new(0.92, 0.42, 0.92),
		cf = CFrame.new(0, 0.2, 0),
		shape = "Cylinder",
		color = brown,
		material = Enum.Material.Wood,
		parent = m,
	})
	part({
		name = "Trunk",
		size = Vector3.new(0.52, 2.05, 0.52),
		cf = CFrame.new(0, 1.25, 0),
		shape = "Cylinder",
		color = brown,
		material = Enum.Material.Wood,
		parent = m,
	})
	part({
		name = "TrunkUpper",
		size = Vector3.new(0.4, 0.85, 0.4),
		cf = CFrame.new(0.08, 2.55, -0.05) * CFrame.Angles(0, 0, math.rad(8)),
		shape = "Cylinder",
		color = brownLt,
		material = Enum.Material.Wood,
		shadow = false,
		parent = m,
	})
	-- Side branch into the canopy for a hand-posed silhouette.
	part({
		name = "Branch",
		size = Vector3.new(0.22, 1.15, 0.22),
		cf = CFrame.new(-0.55, 2.35, 0.2) * CFrame.Angles(0, math.rad(20), math.rad(55)),
		shape = "Cylinder",
		color = brownLt,
		material = Enum.Material.Wood,
		shadow = false,
		parent = m,
	})
	local blobs = {
		{ 0.05, 3.55, 0.0, 2.85, 2.15, 2.55, pink },
		{ -1.05, 2.95, 0.25, 2.15, 1.75, 1.95, pinkDeep },
		{ 1.15, 2.9, -0.2, 2.25, 1.7, 2.0, pinkLt },
		{ 0.2, 3.05, 1.05, 1.95, 1.55, 1.75, pink },
		{ -0.25, 2.95, -1.05, 1.85, 1.45, 1.7, pinkLt },
		{ 0.75, 4.2, 0.35, 1.55, 1.2, 1.4, pink },
		{ -0.7, 4.05, -0.35, 1.35, 1.05, 1.25, pinkDeep },
		{ -1.35, 3.35, -0.55, 1.4, 1.15, 1.3, pink },
	}
	for i, b in blobs do
		part({
			name = "Blob" .. (i - 1),
			size = Vector3.new(b[4], b[5], b[6]),
			cf = CFrame.new(b[1], b[2], b[3]),
			shape = "Ball",
			color = b[7],
			shadow = i <= 2,
			parent = m,
		})
	end
	-- A few flat petal chips near the canopy edge (readable at plaza distance).
	local petals = {
		{ 1.6, 3.1, 0.8, 12 },
		{ -1.5, 2.85, 0.6, -25 },
		{ 0.9, 4.35, -0.7, 40 },
		{ -0.4, 3.7, 1.5, -10 },
	}
	for i, p in petals do
		part({
			name = "Petal" .. (i - 1),
			size = Vector3.new(0.28, 0.04, 0.18),
			cf = CFrame.new(p[1], p[2], p[3]) * CFrame.Angles(math.rad(p[4]), math.rad(i * 35), math.rad(15)),
			color = if i % 2 == 0 then pinkLt else pink,
			shadow = false,
			parent = m,
		})
	end
	return m
end

local function buildBonsai(parent)
	local m = model("bonsai", parent)
	local pts = {
		Vector3.new(0, 0.12, 0),
		Vector3.new(0.18, 0.75, 0.08),
		Vector3.new(0.55, 1.45, -0.02),
		Vector3.new(0.15, 2.25, -0.12),
		Vector3.new(-0.25, 2.95, 0.08),
	}
	local radii = { 0.48, 0.38, 0.28, 0.2 }
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local mid = (a + b) * 0.5
		local delta = b - a
		local len = delta.Magnitude
		local look = CFrame.lookAt(mid, mid + Vector3.new(delta.X, 0, delta.Z))
		if delta.X * delta.X + delta.Z * delta.Z < 1e-6 then
			look = CFrame.new(mid)
		end
		part({
			name = "Trunk" .. (i - 1),
			size = Vector3.new(radii[i], len, radii[i]),
			cf = look * CFrame.Angles(math.rad(90), 0, 0),
			color = if i == 1 then brown else brownLt,
			material = Enum.Material.Wood,
			parent = m,
		})
	end
	-- Flat canopy pads with a darker underside plate for depth.
	local pads = {
		{ 0.2, 1.65, 0.12, 1.95, 0.34, 1.65, green },
		{ 0.75, 2.1, -0.18, 1.55, 0.28, 1.35, greenLt },
		{ -0.2, 2.65, 0.22, 2.05, 0.32, 1.75, green },
		{ 0.4, 3.2, -0.08, 1.65, 0.26, 1.4, greenDk },
		{ -0.4, 3.45, -0.12, 1.35, 0.22, 1.15, greenLt },
	}
	for i, pad in pads do
		part({
			name = "Pad" .. (i - 1),
			size = Vector3.new(pad[4], pad[5], pad[6]),
			cf = CFrame.new(pad[1], pad[2], pad[3]),
			shape = "Ball",
			color = pad[7],
			shadow = false,
			parent = m,
		})
		part({
			name = "PadShade" .. (i - 1),
			size = Vector3.new(pad[4] * 0.72, pad[5] * 0.45, pad[6] * 0.72),
			cf = CFrame.new(pad[1], pad[2] - pad[5] * 0.35, pad[3]),
			shape = "Ball",
			color = greenDk,
			shadow = false,
			parent = m,
		})
	end
	return m
end

local function buildBamboo(parent)
	local m = model("bamboo", parent)
	local stalks = {
		{ -0.35, 0, 4.2 },
		{ 0.28, 0.18, 3.55 },
		{ 0.05, -0.32, 3.05 },
		{ -0.12, 0.3, 2.35 },
	}
	for i, s in stalks do
		local x, z, h = s[1], s[2], s[3]
		part({
			name = "Stalk" .. (i - 1),
			size = Vector3.new(0.3, h, 0.3),
			cf = CFrame.new(x, h / 2, z),
			shape = "Cylinder",
			color = green,
			parent = m,
		})
		for k = 1, 4 do
			local bandZ = h * k / 5
			part({
				name = ("Band%d_%d"):format(i - 1, k),
				size = Vector3.new(0.34, 0.07, 0.34),
				cf = CFrame.new(x, bandZ, z),
				shape = "Cylinder",
				color = greenDk,
				shadow = false,
				parent = m,
			})
		end
		for k = 0, 3 do
			local ang = (i + k) * 1.15
			local lift = h * (0.35 + k * 0.14)
			part({
				name = ("Leaf%d_%d"):format(i - 1, k),
				size = Vector3.new(0.05, 1.05, 0.22),
				cf = CFrame.new(x + math.cos(ang) * 0.5, lift, z + math.sin(ang) * 0.5)
					* CFrame.Angles(math.rad(10), ang, math.rad(68)),
				color = if k % 2 == 0 then greenLt else green,
				shadow = false,
				parent = m,
			})
		end
	end
	return m
end

local function buildBush(parent)
	local m = model("bush", parent)
	local clumps = {
		{ 0.0, 0.72, 0.0, 1.85, 1.45, 1.75, green },
		{ -0.7, 0.55, 0.35, 1.25, 1.05, 1.2, greenDk },
		{ 0.75, 0.58, -0.25, 1.3, 1.1, 1.25, greenLt },
		{ 0.15, 1.15, 0.45, 1.1, 0.95, 1.05, green },
		{ -0.25, 1.05, -0.55, 1.05, 0.9, 1.0, greenDk },
	}
	for i, c in clumps do
		part({
			name = "Clump" .. (i - 1),
			size = Vector3.new(c[4], c[5], c[6]),
			cf = CFrame.new(c[1], c[2], c[3]),
			shape = "Ball",
			color = c[7],
			shadow = i == 1,
			parent = m,
		})
	end
	return m
end

local function buildMoss(parent)
	local m = model("moss", parent)
	part({
		name = "Stone",
		size = Vector3.new(2.45, 1.05, 1.7),
		cf = CFrame.new(0, 0.38, 0) * CFrame.Angles(math.rad(6), math.rad(12), math.rad(8)),
		color = grey,
		material = Enum.Material.Slate,
		parent = m,
	})
	part({
		name = "StoneChunk",
		size = Vector3.new(1.35, 0.7, 1.1),
		cf = CFrame.new(-0.55, 0.55, 0.35) * CFrame.Angles(math.rad(-8), math.rad(30), math.rad(-12)),
		color = greyDk,
		material = Enum.Material.Slate,
		shadow = false,
		parent = m,
	})
	part({
		name = "Moss",
		size = Vector3.new(1.95, 0.55, 1.25),
		cf = CFrame.new(0.1, 0.78, 0.05),
		shape = "Ball",
		color = green,
		material = Enum.Material.Grass,
		shadow = false,
		parent = m,
	})
	part({
		name = "MossTuft",
		size = Vector3.new(0.95, 0.35, 0.8),
		cf = CFrame.new(-0.45, 0.95, 0.25),
		shape = "Ball",
		color = greenLt,
		material = Enum.Material.Grass,
		shadow = false,
		parent = m,
	})
	part({
		name = "StoneSmall",
		size = Vector3.new(1.05, 0.52, 0.78),
		cf = CFrame.new(1.2, 0.18, 0.4) * CFrame.Angles(0, math.rad(-20), math.rad(10)),
		color = greyDk,
		material = Enum.Material.Slate,
		shadow = false,
		parent = m,
	})
	part({
		name = "MossSmall",
		size = Vector3.new(0.75, 0.28, 0.55),
		cf = CFrame.new(1.2, 0.4, 0.4),
		shape = "Ball",
		color = green,
		material = Enum.Material.Grass,
		shadow = false,
		parent = m,
	})
	return m
end

local root = Instance.new("Folder")
root.Name = "NatureLibrary"
buildSakura(root)
buildBonsai(root)
buildBamboo(root)
buildBush(root)
buildMoss(root)

local out = roblox.serializeModel({ root })
fs.writeFile("assets/NatureLibrary.rbxm", out)
print(("NatureLibrary written: %d templates, %d bytes"):format(#root:GetChildren(), #out))
for _, child in root:GetChildren() do
	print(" -", child.Name, #child:GetChildren(), "parts")
end
