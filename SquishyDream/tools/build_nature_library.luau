--[[
	build_nature_library.luau  (lune run tools/build_nature_library.luau)

	Builds assets/NatureLibrary.rbxm with one template Model per Blender nature
	prop from models/sd_nature.py: sakura, bonsai, bamboo, bush, moss.

	Geometry mirrors the Blender silhouettes (flat low-poly Parts). After a real
	Studio FBX import of models/SD_Nature.fbx, replace this file with MeshPart
	templates via models/process_import.lua (Nature folder) + clean_lib.py.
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

local brown = rgb(138, 90, 58)
local pink = rgb(247, 168, 196)
local pinkLt = rgb(255, 208, 224)
local green = rgb(124, 191, 74)
local greenDk = rgb(94, 154, 56)
local grey = rgb(200, 194, 184)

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
	part({
		name = "Trunk",
		size = Vector3.new(0.56, 2.4, 0.56),
		cf = CFrame.new(0, 1.3, 0),
		shape = "Cylinder",
		color = brown,
		material = Enum.Material.Wood,
		parent = m,
	})
	local blobs = {
		{ 0.0, 3.5, 0.0, 3.1, 2.5, 2.8, pink },
		{ -1.15, 2.7, 0.15, 2.3, 1.9, 2.1, pink },
		{ 1.2, 2.65, -0.1, 2.4, 1.8, 2.1, pinkLt },
		{ 0.15, 2.85, 0.9, 2.1, 1.7, 1.9, pink },
		{ -0.2, 2.75, -0.95, 2.0, 1.6, 1.8, pinkLt },
		{ 0.7, 4.15, 0.35, 1.7, 1.3, 1.5, pink },
	}
	for i, b in blobs do
		part({
			name = "Blob" .. (i - 1),
			size = Vector3.new(b[4], b[5], b[6]),
			cf = CFrame.new(b[1], b[2], b[3]),
			color = b[7],
			shadow = i == 1,
			parent = m,
		})
	end
	return m
end

local function buildBonsai(parent)
	local m = model("bonsai", parent)
	local pts = {
		Vector3.new(0, 0.15, 0),
		Vector3.new(0.15, 0.8, 0.05),
		Vector3.new(0.45, 1.6, 0),
		Vector3.new(0.2, 2.4, -0.1),
		Vector3.new(-0.15, 3.1, 0.05),
	}
	local radii = { 0.44, 0.36, 0.28, 0.2 }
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
			color = brown,
			material = Enum.Material.Wood,
			parent = m,
		})
	end
	local pads = {
		{ 0.15, 1.7, 0.1, 1.9, 0.44, 1.7 },
		{ 0.7, 2.15, -0.15, 1.6, 0.36, 1.4 },
		{ -0.15, 2.7, 0.2, 2.1, 0.4, 1.8 },
		{ 0.35, 3.25, -0.05, 1.7, 0.32, 1.5 },
		{ -0.35, 3.55, -0.1, 1.4, 0.28, 1.2 },
	}
	for i, pad in pads do
		part({
			name = "Pad" .. (i - 1),
			size = Vector3.new(pad[4], pad[5], pad[6]),
			cf = CFrame.new(pad[1], pad[2], pad[3]),
			color = green,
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
		{ 0.25, 0.15, 3.6 },
		{ 0.05, -0.3, 3.1 },
		{ -0.1, 0.28, 2.4 },
	}
	for i, s in stalks do
		local x, z, h = s[1], s[2], s[3]
		part({
			name = "Stalk" .. (i - 1),
			size = Vector3.new(0.32, h, 0.32),
			cf = CFrame.new(x, h / 2, z),
			shape = "Cylinder",
			color = green,
			parent = m,
		})
		for k = 1, 3 do
			local bandZ = h * k / 4
			part({
				name = ("Band%d_%d"):format(i - 1, k),
				size = Vector3.new(0.35, 0.06, 0.35),
				cf = CFrame.new(x, bandZ, z),
				shape = "Cylinder",
				color = greenDk,
				shadow = false,
				parent = m,
			})
		end
		for k = 0, 2 do
			local ang = (i + k) * 1.3
			part({
				name = ("Leaf%d_%d"):format(i - 1, k),
				size = Vector3.new(0.04, 0.9, 0.15),
				cf = CFrame.new(x + math.cos(ang) * 0.45, h * 0.45 + k * 0.45, z + math.sin(ang) * 0.45)
					* CFrame.Angles(0, ang, math.rad(70)),
				color = green,
				shadow = false,
				parent = m,
			})
		end
	end
	return m
end

local function buildBush(parent)
	local m = model("bush", parent)
	part({
		name = "Body",
		size = Vector3.new(2.2, 1.7, 2.1),
		cf = CFrame.new(0, 0.7, 0),
		color = green,
		parent = m,
	})
	return m
end

local function buildMoss(parent)
	local m = model("moss", parent)
	part({
		name = "Stone",
		size = Vector3.new(2.6, 1.1, 1.8),
		cf = CFrame.new(0, 0.4, 0) * CFrame.Angles(0, 0, math.rad(8)),
		color = grey,
		material = Enum.Material.Slate,
		parent = m,
	})
	part({
		name = "Moss",
		size = Vector3.new(2.1, 0.56, 1.4),
		cf = CFrame.new(0.05, 0.72, 0),
		color = green,
		material = Enum.Material.Grass,
		shadow = false,
		parent = m,
	})
	part({
		name = "StoneSmall",
		size = Vector3.new(1.1, 0.56, 0.8),
		cf = CFrame.new(1.15, 0.2, 0.35),
		color = rgb(168, 164, 156),
		material = Enum.Material.Slate,
		shadow = false,
		parent = m,
	})
	part({
		name = "MossSmall",
		size = Vector3.new(0.8, 0.24, 0.56),
		cf = CFrame.new(1.15, 0.38, 0.35),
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
	print(" -", child.Name)
end
