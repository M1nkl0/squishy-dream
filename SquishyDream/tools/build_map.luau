--[[
	build_map.luau  (run with Lune:  lune run tools/build_map.luau)
	Generates assets/Map.rbxm – the Squishy Dream island, laid out after
	map.jpg (top-view blueprint):

	A long road runs north–south through the plaza. Café and rewards sit
	beside that square. Ten player shops (Map.Plots.Plot1..Plot10) line
	the sides. The ground is one grass part so paths never overlap.

	Gameplay scripts rely on these names (keep them if you edit the map):
	  Map.Plots.PlotN.Workbench.{StandPoint, WorkArea, CameraPoint, PromptPoint}
	  Map.Plots.PlotN.PCDesk.{InteractPoint(ProximityPrompt "PCPrompt"), CameraPoint}
	  Map.Plots.PlotN.PlayerShelf, CustomerPoint, SpawnPoint, SignBoard.StoreName
	  Map.Gacha.GiftMachine.Prompt (ProximityPrompt "GiftPrompt")
	  Map.Gacha.PremiumKiosk.Prompt (ProximityPrompt "PremiumPrompt")
	  Map.Cafe.Seller, Map.Cafe.DonationJar, Map.Cafe.DonorBoard
	  Map.Plaza.MenuCameraTarget, Map.Plaza.MinigameKiosk
	Map.Obby.ObbyTop

	The file this script writes is only a grass pad plus Plot1 (SpawnPoint at
	the origin). Roads, the other shops, café, rewards, minigames, plants and
	the shop interior decorations are saved under assets/map_library/.
]]

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = roblox.Enum
local NumberRange = roblox.NumberRange
local NumberSequence = roblox.NumberSequence
local ColorSequence = roblox.ColorSequence
local UDim2 = roblox.UDim2
local Vector2 = roblox.Vector2
local Font = roblox.Font
local FREDOKA = Font.new("rbxasset://fonts/families/FredokaOne.json")


-- NOTE: Lune's CFrame.lookAt is mirrored for Y/Z directions, so we build the
-- rotation ourselves (same convention as Roblox: LookVector = -ZVector).
local function lookAt(pos, target)
	local look = (target - pos).Unit
	local right = look:Cross(Vector3.new(0, 1, 0))
	if right.Magnitude < 1e-6 then
		right = Vector3.new(1, 0, 0)
	else
		right = right.Unit
	end
	local up = right:Cross(look)
	return CFrame.new(pos.X, pos.Y, pos.Z, right.X, up.X, -look.X, right.Y, up.Y, -look.Y, right.Z, up.Z, -look.Z)
end

local rng = { seed = 1337 }
local function rand(): number
	-- deterministic LCG so the map is reproducible
	rng.seed = (rng.seed * 1103515245 + 12345) % 2147483648
	return rng.seed / 2147483648
end
local function rr(a: number, b: number): number
	return a + (b - a) * rand()
end

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local C = {
	woodDark = rgb(112, 74, 60),
	woodMid = rgb(166, 118, 86),
	woodLight = rgb(218, 176, 134),
	floor = rgb(232, 198, 160),
	roof = rgb(84, 86, 110),
	roofEdge = rgb(64, 64, 84),
	wallPink = rgb(248, 208, 216),
	wallCream = rgb(255, 242, 234),
	shoji = rgb(255, 248, 242),
	stone = rgb(228, 216, 210),
	stoneDark = rgb(176, 164, 162),
	path = rgb(240, 224, 214),
	pathEdge = rgb(214, 196, 188),
	grass = rgb(156, 202, 124),
	grassDark = rgb(126, 180, 104),
	water = rgb(150, 206, 236),
	torii = rgb(226, 98, 104),
	pinkHot = rgb(244, 140, 176),
	pink = rgb(247, 168, 196),
	pinkSoft = rgb(252, 214, 226),
	cream = rgb(255, 246, 236),
	lavender = rgb(201, 167, 240),
	sky = rgb(169, 212, 245),
	mint = rgb(181, 232, 200),
	lemon = rgb(251, 231, 161),
	peach = rgb(248, 180, 160),
	white = rgb(255, 255, 255),
	dark = rgb(78, 52, 58),
	rock = rgb(170, 140, 140),
	rockDark = rgb(140, 112, 118),
	leaf = rgb(120, 180, 110),
	lanternGlow = rgb(255, 214, 160),
}
------------------------------------------------------------------------------
-- helpers
------------------------------------------------------------------------------
local function folder(name: string, parent)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

type PartOpts = {
	name: string?,
	size: any,
	cf: any,
	color: any?,
	material: any?,
	shape: string?, -- Block | Ball | Cylinder | Wedge | CornerWedge
	transparency: number?,
	reflectance: number?,
	collide: boolean?,
	shadow: boolean?,
	parent: any,
}

local partCount = 0
local function P(o: PartOpts)
	local p
	if o.shape == "Wedge" then
		p = Instance.new("WedgePart")
	elseif o.shape == "CornerWedge" then
		p = Instance.new("CornerWedgePart")
	else
		p = Instance.new("Part")
		local sz = o.size
		local uniform = math.abs(sz.X - sz.Y) < 1e-3 and math.abs(sz.Y - sz.Z) < 1e-3
		if o.shape == "Ball" and not uniform then
			-- true ellipsoid (Ball parts always render as spheres)
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		elseif o.shape == "Ball" then
			p.Shape = Enum.PartType.Ball
		elseif o.shape == "Cylinder" then
			p.Shape = Enum.PartType.Cylinder
		end
	end
	p.Name = o.name or "Part"
	p.Size = o.size
	p.CFrame = o.cf
	p.Anchored = true
	p.Color = o.color or C.stone
	p.Material = o.material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if o.transparency then
		p.Transparency = o.transparency
	end
	if o.reflectance then
		p.Reflectance = o.reflectance
	end
	if o.collide == false then
		p.CanCollide = false
		p.CanTouch = false
	end
	if o.shadow == false then
		p.CastShadow = false
	elseif o.shadow ~= true then
		-- performance: small decorative parts don't need to cast shadows
		local sz = o.size
		if math.max(sz.X, sz.Y, sz.Z) < 2.2 then
			p.CastShadow = false
		end
	end
	p.Parent = o.parent
	partCount += 1
	return p
end

local function at(x, y, z)
	return CFrame.new(x, y, z)
end
local function deg(a)
	return math.rad(a)
end
-- vertical cylinder (Roblox cylinders run along X)
local function vcyl(x, y, z, diameter, height)
	return CFrame.new(x, y, z) * CFrame.Angles(0, 0, deg(90)), Vector3.new(height, diameter, diameter)
end

local function light(parent, color, range, brightness, kind)
	local l = Instance.new(kind or "PointLight")
	l.Color = color or C.lanternGlow
	l.Range = range or 14
	l.Brightness = brightness or 1.2
	l.Shadows = false
	l.Parent = parent
	return l
end

local function sign(parent, part, face, text, textColor, bg, font, maxSize)
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 80
	g.LightInfluence = 0.3
	g.Parent = part
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = bg and 0 or 1
	if bg then
		t.BackgroundColor3 = bg
	end
	t.Text = text
	t.TextScaled = true
	t.FontFace = font or FREDOKA
	t.TextColor3 = textColor or C.pinkHot
	t.TextStrokeTransparency = 0.4
	t.TextStrokeColor3 = C.cream
	t.Parent = g
	local cap = Instance.new("UITextSizeConstraint")
	cap.MinTextSize = 24
	cap.MaxTextSize = maxSize or 96
	cap.Parent = t
	return g
end

local function prompt(parent, name, action, object, dist)
	local pp = Instance.new("ProximityPrompt")
	pp.Name = name
	pp.ActionText = action
	pp.ObjectText = object
	pp.HoldDuration = 0
	pp.MaxActivationDistance = dist or 10
	pp.RequiresLineOfSight = false
	pp.KeyboardKeyCode = Enum.KeyCode.E
	pp.Style = Enum.ProximityPromptStyle.Default
	pp.Parent = parent
	return pp
end

local function marker(parent, name, cf)
	return P({ name = name, size = Vector3.new(1, 1, 1), cf = cf, transparency = 1, collide = false, shadow = false, parent = parent })
end

------------------------------------------------------------------------------
-- reusable props
------------------------------------------------------------------------------
local function flatDisc(parent, name, x, y, z, diameter, thickness, color, material)
	local cf, size = vcyl(x, y, z, diameter, thickness)
	return P({ name = name, size = size, cf = cf, shape = "Cylinder", color = color, material = material or Enum.Material.SmoothPlastic, collide = false, parent = parent })
end

-- Nature props: clones of assets/NatureLibrary.rbxm (Blender sd_nature.py /
-- Studio FBX MeshParts). Instance names are sakura_1, moss_2, …
local natureTemplates: { [string]: any } = {}
local natureCounts: { [string]: number } = {}
do
	assert(fs.isFile("assets/NatureLibrary.rbxm"), "missing assets/NatureLibrary.rbxm – run tools/build_nature_library.luau first")
	local roots = roblox.deserializeModel(fs.readFile("assets/NatureLibrary.rbxm"))
	local lib = roots[1]
	local function collect(node)
		for _, child in node:GetChildren() do
			if child:IsA("Model") and (child.Name == "sakura" or child.Name == "bonsai" or child.Name == "bamboo" or child.Name == "bush" or child.Name == "moss") then
				natureTemplates[child.Name] = child
			elseif child:IsA("Folder") or child:IsA("Model") then
				collect(child)
			end
		end
	end
	collect(lib)
	for _, kind in { "sakura", "bonsai", "bamboo", "bush", "moss" } do
		assert(natureTemplates[kind], "NatureLibrary missing template " .. kind)
		natureCounts[kind] = 0
	end
end

local function placeNature(parent, kind: string, x: number, y: number, z: number, scale: number?, yawDeg: number?)
	local tmpl = natureTemplates[kind]
	natureCounts[kind] += 1
	local clone = tmpl:Clone()
	clone.Name = kind .. "_" .. natureCounts[kind]
	local s = scale or 1
	local yaw = deg(yawDeg or rr(0, 360))
	local origin = CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0)
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then
			local rel = d.CFrame
			local lp = rel.Position
			d.Size = Vector3.new(d.Size.X * s, d.Size.Y * s, d.Size.Z * s)
			d.CFrame = origin * CFrame.new(lp.X * s, lp.Y * s, lp.Z * s) * (rel - lp)
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		end
	end
	clone.Parent = parent
	return clone
end

local function stoneLantern(parent, x, y, z)
	local m = folder("StoneLantern", parent)
	P({ name = "Base", size = Vector3.new(1.8, 0.6, 1.8), cf = at(x, y + 0.3, z), color = C.stoneDark, material = Enum.Material.Slate, parent = m })
	local cf, size = vcyl(x, y + 1.8, z, 0.8, 2.4)
	P({ name = "Post", size = size, cf = cf, shape = "Cylinder", color = C.stone, material = Enum.Material.Slate, parent = m })
	P({ name = "Shelf", size = Vector3.new(1.8, 0.35, 1.8), cf = at(x, y + 3.15, z), color = C.stoneDark, material = Enum.Material.Slate, parent = m })
	P({ name = "Light", size = Vector3.new(1.2, 1.2, 1.2), cf = at(x, y + 3.9, z), color = C.lanternGlow, material = Enum.Material.Neon, parent = m })
	P({ name = "Cap", size = Vector3.new(2.2, 0.4, 2.2), cf = at(x, y + 4.7, z), color = C.stoneDark, material = Enum.Material.Slate, parent = m })
	P({ name = "Top", size = Vector3.new(0.6, 0.6, 0.6), cf = at(x, y + 5.1, z), shape = "Ball", color = C.stoneDark, material = Enum.Material.Slate, parent = m })
end

local function lampPost(parent, x, y, z)
	local m = folder("LampPost", parent)
	local cf, size = vcyl(x, y + 4, z, 0.45, 8)
	P({ name = "Pole", size = size, cf = cf, shape = "Cylinder", color = C.woodDark, material = Enum.Material.Wood, parent = m })
	P({ name = "Hood", size = Vector3.new(1.6, 0.35, 1.6), cf = at(x, y + 8.6, z), color = C.woodDark, material = Enum.Material.Wood, parent = m })
	P({ name = "Lantern", size = Vector3.new(1.1, 1.4, 1.1), cf = at(x, y + 7.8, z), color = rgb(255, 228, 190), material = Enum.Material.Neon, parent = m })
end

local function fenceRun(parent, x1, z1, x2, z2, y, solid)
	local m = folder("Fence", parent)
	local dx, dz = x2 - x1, z2 - z1
	local len = math.sqrt(dx * dx + dz * dz)
	local n = math.max(1, math.floor(len / 5))
	local yaw = math.atan2(-dz, dx)
	local mid = CFrame.new(x1 + dx / 2, 0, z1 + dz / 2) * CFrame.Angles(0, yaw, 0)
	for i = 0, n do
		local t = i / n
		P({ name = "Post", size = Vector3.new(0.6, 3, 0.6), cf = at(x1 + dx * t, y + 1.5, z1 + dz * t), color = C.woodMid, material = Enum.Material.Wood, parent = m })
	end
	for _, h in { 1.2, 2.4 } do
		P({ name = "Rail", size = Vector3.new(len, 0.3, 0.3), cf = mid * CFrame.new(0, y + h, 0), color = C.woodLight, material = Enum.Material.Wood, parent = m })
	end
	if solid ~= false then
		local blocker = P({ name = "FenceSolid", size = Vector3.new(len, 6, 1.6), cf = mid * CFrame.new(0, y + 3, 0), color = C.woodLight, material = Enum.Material.Wood, transparency = 1, shadow = false, parent = m })
		blocker.CanCollide = true
		blocker.CanQuery = false
	end
end

local function pathStrip(parent, x1, z1, x2, z2, width, y)
	local road = folder("Road", parent)
	local dx, dz = x2 - x1, z2 - z1
	local len = math.sqrt(dx * dx + dz * dz)
	local yaw = math.atan2(-dz, dx)
	local base = CFrame.new(x1 + dx / 2, (y or 0) + 0.06, z1 + dz / 2) * CFrame.Angles(0, yaw, 0)
	P({ name = "PathEdge", size = Vector3.new(len, 0.1, width + 1.2), cf = base, color = C.pathEdge, material = Enum.Material.Slate, collide = false, parent = road })
	P({ name = "Path", size = Vector3.new(len, 0.12, width), cf = base * CFrame.new(0, 0.02, 0), color = C.path, material = Enum.Material.Pavement, collide = false, parent = road })
	-- stepping-stone accents
	local n = math.floor(len / 4)
	for i = 1, n - 1 do
		local t = i / n - 0.5
		P({ name = "Tile", size = Vector3.new(1.6, 0.14, width * 0.55), cf = base * CFrame.new(len * t, 0.04, 0), color = rgb(246, 232, 224), material = Enum.Material.Pavement, collide = false, shadow = false, parent = road })
	end
	if width >= 20 then
		local dashes = math.floor(len / 10)
		for i = 1, dashes do
			local t = i / dashes - 0.5
			P({ name = "LaneDash", size = Vector3.new(3.4, 0.06, 0.8), cf = base * CFrame.new(len * t, 0.08, 0), color = C.white, collide = false, shadow = false, parent = road })
		end
	end
end

local function pond(parent, cx, cz, blobs)
	local m = folder("Pond", parent)
	for _, b in blobs do
		local cf, size = vcyl(cx + b[1], 0.05, cz + b[2], b[3] + 3, 0.3)
		P({ name = "Rim", size = size, cf = cf, shape = "Cylinder", color = C.stone, material = Enum.Material.Slate, collide = false, parent = m })
	end
	local waterParts = {}
	for _, b in blobs do
		local cf, size = vcyl(cx + b[1], 0.22, cz + b[2], b[3], 0.3)
		local w = P({ name = "Water", size = size, cf = cf, shape = "Cylinder", color = C.water, material = Enum.Material.Glass, transparency = 0.25, reflectance = 0.15, collide = false, parent = m })
		table.insert(waterParts, w)
	end
	-- lily pads and lotus
	for i = 1, #blobs * 3 do
		local b = blobs[1 + (i % #blobs)]
		local a, r = rr(0, 6.28), rr(0, b[3] * 0.35)
		local x, z = cx + b[1] + math.cos(a) * r, cz + b[2] + math.sin(a) * r
		local cf, size = vcyl(x, 0.4, z, rr(1.6, 2.4), 0.08)
		P({ name = "LilyPad", size = size, cf = cf, shape = "Cylinder", color = C.leaf, collide = false, shadow = false, parent = m })
		if rand() < 0.5 then
			P({ name = "Lotus", size = Vector3.new(0.8, 0.6, 0.8), cf = at(x, 0.7, z), shape = "Ball", color = C.pink, collide = false, shadow = false, parent = m })
		end
	end
	-- koi
	for i = 1, 2 do
		local b = blobs[1 + (i % #blobs)]
		P({ name = "Koi", size = Vector3.new(1.2, 0.25, 0.45), cf = at(cx + b[1] + rr(-2, 2), 0.28, cz + b[2] + rr(-2, 2)) * CFrame.Angles(0, rr(0, 6), 0), shape = "Ball", color = (i == 1) and rgb(255, 150, 90) or C.white, collide = false, shadow = false, parent = m })
	end
	-- soft ambience emitter (client attaches the sound to parts named AmbienceSource)
	waterParts[1].Name = "AmbienceSource"
	return m
end

local function bridge(parent, cx, cz, length, yawDeg)
	local m = folder("Bridge", parent)
	local base = CFrame.new(cx, 0, cz) * CFrame.Angles(0, deg(yawDeg), 0)
	local segs = 8
	for i = 0, segs - 1 do
		local t = (i + 0.5) / segs
		local xLocal = (t - 0.5) * length
		local yLocal = 0.6 + math.sin(t * math.pi) * 2.2
		local slope = math.cos(t * math.pi) * 2.2 * math.pi / length
		P({ name = "Deck", size = Vector3.new(length / segs + 0.15, 0.4, 6), cf = base * CFrame.new(xLocal, yLocal, 0) * CFrame.Angles(0, 0, math.atan(slope)), color = C.woodMid, material = Enum.Material.WoodPlanks, parent = m })
		for _, side in { -3, 3 } do
			P({ name = "Rail", size = Vector3.new(length / segs + 0.1, 0.3, 0.3), cf = base * CFrame.new(xLocal, yLocal + 2.2, side) * CFrame.Angles(0, 0, math.atan(slope)), color = C.torii, material = Enum.Material.Wood, collide = false, parent = m })
			if i % 2 == 0 then
				P({ name = "Baluster", size = Vector3.new(0.3, 2.2, 0.3), cf = base * CFrame.new(xLocal, yLocal + 1.1, side), color = C.torii, material = Enum.Material.Wood, collide = false, parent = m })
			end
		end
	end
end

local function torii(parent, x, y, z, scale)
	local s = scale or 1
	local m = folder("Torii", parent)
	for _, sx in { -5.5, 5.5 } do
		local cf, size = vcyl(x + sx * s, y + 6 * s, z, 1.2 * s, 12 * s)
		P({ name = "Pillar", size = size, cf = cf, shape = "Cylinder", color = C.torii, material = Enum.Material.Wood, parent = m })
		P({ name = "Foot", size = Vector3.new(1.8 * s, 0.8 * s, 1.8 * s), cf = at(x + sx * s, y + 0.4 * s, z), color = C.dark, parent = m })
	end
	P({ name = "Nuki", size = Vector3.new(14 * s, 0.9 * s, 0.8 * s), cf = at(x, y + 9.2 * s, z), color = C.torii, material = Enum.Material.Wood, parent = m })
	P({ name = "Kasagi", size = Vector3.new(17 * s, 1.0 * s, 1.6 * s), cf = at(x, y + 11.8 * s, z), color = C.torii, material = Enum.Material.Wood, parent = m })
	P({ name = "KasagiTop", size = Vector3.new(18 * s, 0.6 * s, 1.9 * s), cf = at(x, y + 12.55 * s, z), color = C.dark, parent = m })
	P({ name = "Gakuzuka", size = Vector3.new(1.2 * s, 2 * s, 0.6 * s), cf = at(x, y + 10.4 * s, z), color = C.torii, parent = m })
end

------------------------------------------------------------------------------
-- building shell (Japanese style: posts + shoji panels + layered roof)
------------------------------------------------------------------------------
type BuildingCfg = {
	name: string,
	cx: number,
	cz: number,
	floorY: number, -- top of floor
	w: number, -- size along X
	d: number, -- size along Z
	h: number, -- wall height
	door: string, -- "S" | "N" | "E" | "W"
	doorWidth: number?,
	wallColor: any?,
	signText: string,
	interiorLight: boolean?,
	windows: boolean?,
	hole: { side: string, a: number, b: number, y0: number, y1: number }?, -- window opening
}

local function building(parent, cfg: BuildingCfg)
	local m = folder(cfg.name, parent)
	local shell = folder("Shell", m)
	local cx, cz, fy, w, d, h = cfg.cx, cfg.cz, cfg.floorY, cfg.w, cfg.d, cfg.h
	local wall = cfg.wallColor or C.wallPink
	-- foundation & floor
	P({ name = "Foundation", size = Vector3.new(w + 2, fy + 0.9, d + 2), cf = at(cx, -1 + (fy + 0.9) / 2, cz), color = C.stoneDark, material = Enum.Material.Slate, parent = shell })
	P({ name = "Floor", size = Vector3.new(w, 1, d), cf = at(cx, fy - 0.5, cz), color = C.floor, material = Enum.Material.WoodPlanks, parent = shell })
	P({ name = "Ceiling", size = Vector3.new(w, 0.6, d), cf = at(cx, fy + h + 0.3, cz), color = C.wallCream, parent = shell })
	local doorW = cfg.doorWidth or 8
	local T = 0.8 -- wall thickness

	-- one wall side: list of segments along its length, leaving a door gap
	local function wallSide(side: string)
		local horizontal = (side == "N" or side == "S")
		local len = horizontal and w or d
		local sx = (side == "E") and 1 or ((side == "W") and -1 or 0)
		local sz = (side == "S") and 1 or ((side == "N") and -1 or 0)
		local wx = cx + sx * (w / 2 - T / 2)
		local wz = cz + sz * (d / 2 - T / 2)
		local function seg(a: number, b: number, y0: number, y1: number, color, mat, transp, name)
			if b - a <= 0.05 or y1 - y0 <= 0.05 then
				return
			end
			local mid = (a + b) / 2
			local size, cf
			if horizontal then
				size = Vector3.new(b - a, y1 - y0, T)
				cf = at(cx + mid, fy + (y0 + y1) / 2, wz)
			else
				size = Vector3.new(T, y1 - y0, b - a)
				cf = at(wx, fy + (y0 + y1) / 2, cz + mid)
			end
			return P({ name = name or "Wall", size = size, cf = cf, color = color, material = mat or Enum.Material.SmoothPlastic, transparency = transp, parent = shell })
		end
		local half = len / 2
		local hasDoor = cfg.door == side
		local doorA, doorB = -doorW / 2, doorW / 2
		-- lower wainscot (wood) and upper wall; windows on long sides
		local cursor = -half
		local stops = {}
		if hasDoor then
			stops = { { -half, doorA }, { doorB, half } }
		else
			stops = { { -half, half } }
		end
		-- split runs around an optional window hole
		local hole = cfg.hole
		if hole and hole.side == side then
			local split = {}
			for _, run in stops do
				if hole.b <= run[1] or hole.a >= run[2] then
					table.insert(split, run)
				else
					if hole.a > run[1] then
						table.insert(split, { run[1], hole.a })
					end
					if hole.b < run[2] then
						table.insert(split, { hole.b, run[2] })
					end
				end
			end
			stops = split
			seg(hole.a, hole.b, 0, 2.2, C.woodMid, Enum.Material.Wood, nil, "Wainscot")
			seg(hole.a, hole.b, 2.2, hole.y0, wall)
			seg(hole.a, hole.b, hole.y1, h, wall)
		end
		for _, run in stops do
			local a, b = run[1], run[2]
			seg(a, b, 0, 2.2, C.woodMid, Enum.Material.Wood, nil, "Wainscot")
			if cfg.windows ~= false and (b - a) > 10 and not (hole and hole.side == side) then
				-- window band between 4 and 9 studs high, framed shoji glass
				seg(a, b, 2.2, 4.2, wall, nil, nil, "Wall")
				local winA, winB = a + 2.5, b - 2.5
				seg(a, winA, 4.2, 9.5, wall)
				seg(winB, b, 4.2, 9.5, wall)
				local glass = seg(winA, winB, 4.2, 9.5, rgb(255, 236, 214), Enum.Material.Glass, 0.45, "Window")
				-- lattice
				local n = math.floor((winB - winA) / 2.2)
				for i = 1, n - 1 do
					local t = winA + (winB - winA) * i / n
					seg(t - 0.12, t + 0.12, 4.2, 9.5, C.woodDark, Enum.Material.Wood, nil, "Lattice")
				end
				seg(winA, winB, 6.75, 6.95, C.woodDark, Enum.Material.Wood, nil, "Lattice")
				seg(a, b, 9.5, h, wall)
			else
				seg(a, b, 2.2, h, wall)
			end
		end
		if hasDoor then
			seg(doorA, doorB, 8.5, h, wall, nil, nil, "Lintel")
			-- noren curtain (soft cloth strips)
			for i = 0, 3 do
				local a = doorA + 0.3 + i * (doorW - 0.6) / 4
				local b = a + (doorW - 0.6) / 4 - 0.15
				local strip = seg(a, b, 6.4, 8.5, C.pink, Enum.Material.SmoothPlastic, nil, "Noren")
				if strip then
					strip.CanCollide = false
					local o = horizontal and Vector3.new(0, 0, sz * 0.5) or Vector3.new(sx * 0.5, 0, 0)
					strip.CFrame = strip.CFrame + o
				end
			end
		end
		-- posts
		local nPosts = math.max(2, math.floor(len / 8))
		for i = 0, nPosts do
			local t = -half + len * i / nPosts
			if not (hasDoor and t > doorA - 0.5 and t < doorB + 0.5) then
				local cfp
				if horizontal then
					cfp = at(cx + t, fy + h / 2, wz + sz * 0.15)
				else
					cfp = at(wx + sx * 0.15, fy + h / 2, cz + t)
				end
				P({ name = "Post", size = Vector3.new(1.1, h, 1.1), cf = cfp, color = C.woodDark, material = Enum.Material.Wood, parent = shell })
			end
		end
	end
	for _, s in { "N", "S", "E", "W" } do
		wallSide(s)
	end
	-- beam around top
	for _, s in { 1, -1 } do
		P({ name = "Beam", size = Vector3.new(w + 1.2, 1, 1.2), cf = at(cx, fy + h - 0.5, cz + s * (d / 2)), color = C.woodDark, material = Enum.Material.Wood, parent = shell })
		P({ name = "Beam", size = Vector3.new(1.2, 1, d + 1.2), cf = at(cx + s * (w / 2), fy + h - 0.5, cz), color = C.woodDark, material = Enum.Material.Wood, parent = shell })
	end

	-- roof: skirt (pent) roof all round + main gable roof along the longer axis
	local roof = folder("Roof", m)
	local top = fy + h
	local skirt, sAng = 6, deg(24)
	local function slab(cf, size)
		P({ name = "RoofTiles", size = size, cf = cf, color = C.roof, material = Enum.Material.Slate, parent = roof })
	end
	-- skirt roof
	slab(CFrame.new(cx, top + 0.6, cz - d / 2) * CFrame.Angles(sAng, 0, 0) * CFrame.new(0, 0, -skirt / 2 + 1), Vector3.new(w + 2 * skirt, 0.7, skirt + 2))
	slab(CFrame.new(cx, top + 0.6, cz + d / 2) * CFrame.Angles(-sAng, 0, 0) * CFrame.new(0, 0, skirt / 2 - 1), Vector3.new(w + 2 * skirt, 0.7, skirt + 2))
	slab(CFrame.new(cx - w / 2, top + 0.6, cz) * CFrame.Angles(0, 0, -sAng) * CFrame.new(-skirt / 2 + 1, 0, 0), Vector3.new(skirt + 2, 0.7, d + 2 * skirt))
	slab(CFrame.new(cx + w / 2, top + 0.6, cz) * CFrame.Angles(0, 0, sAng) * CFrame.new(skirt / 2 - 1, 0, 0), Vector3.new(skirt + 2, 0.7, d + 2 * skirt))
	-- upper box
	local ub = 3.5
	P({ name = "UpperWall", size = Vector3.new(w - 6, ub, d - 6), cf = at(cx, top + ub / 2 + 0.5, cz), color = C.wallCream, parent = roof })
	-- main gable roof (ridge along X if wide, else along Z)
	local alongX = w >= d
	local span = alongX and (d - 2) or (w - 2)
	local runLen = (alongX and w or d) + 4
	local rAng = deg(30)
	local halfSlant = (span / 2 + 3) / math.cos(rAng)
	local baseY = top + ub + 0.5
	local ridgeY = baseY + (span / 2 + 3) * math.tan(rAng) - 0.4
	for _, sgn in { -1, 1 } do
		local cf
		if alongX then
			cf = CFrame.new(cx, ridgeY, cz) * CFrame.Angles(sgn * rAng, 0, 0) * CFrame.new(0, 0, sgn * halfSlant / 2)
			slab(cf, Vector3.new(runLen, 0.8, halfSlant))
			-- tile ridges (rows)
			for i = -math.floor(runLen / 4), math.floor(runLen / 4) do
				P({ name = "TileRow", size = Vector3.new(0.35, 0.35, halfSlant), cf = cf * CFrame.new(i * 2, 0.5, 0), color = C.roofEdge, material = Enum.Material.Slate, collide = false, shadow = false, parent = roof })
			end
		else
			cf = CFrame.new(cx, ridgeY, cz) * CFrame.Angles(0, 0, -sgn * rAng) * CFrame.new(sgn * halfSlant / 2, 0, 0)
			slab(cf, Vector3.new(halfSlant, 0.8, runLen))
			for i = -math.floor(runLen / 4), math.floor(runLen / 4) do
				P({ name = "TileRow", size = Vector3.new(halfSlant, 0.35, 0.35), cf = cf * CFrame.new(0, 0.5, i * 2), color = C.roofEdge, material = Enum.Material.Slate, collide = false, shadow = false, parent = roof })
			end
		end
	end
	-- gable end triangles (wedges)
	local gh = ridgeY - baseY
	for _, sgn in { -1, 1 } do
		for _, side in { -1, 1 } do
			local cf, size
			if alongX then
				-- triangle in YZ plane at x = cx ± (w/2 - 3)
				size = Vector3.new(0.6, gh, span / 2)
				cf = CFrame.new(cx + sgn * (w / 2 - 3), baseY + gh / 2, cz + side * span / 4) * CFrame.Angles(0, side > 0 and math.pi or 0, 0)
				cf = cf * CFrame.Angles(0, 0, 0)
			else
				size = Vector3.new(0.6, gh, span / 2)
				cf = CFrame.new(cx + side * span / 4, baseY + gh / 2, cz + sgn * (d / 2 - 3)) * CFrame.Angles(0, side > 0 and deg(-90) or deg(90), 0)
			end
			P({ name = "Gable", size = size, cf = cf, shape = "Wedge", color = C.wallCream, parent = roof })
		end
	end
	-- ridge with upturned ends
	if alongX then
		P({ name = "Ridge", size = Vector3.new(runLen + 1, 1.1, 1.4), cf = at(cx, ridgeY + 0.6, cz), color = C.roofEdge, material = Enum.Material.Slate, parent = roof })
		for _, sgn in { -1, 1 } do
			P({ name = "Shachi", size = Vector3.new(1.2, 2.2, 1.4), cf = at(cx + sgn * (runLen / 2 + 0.4), ridgeY + 1.4, cz) * CFrame.Angles(0, 0, sgn * deg(-20)), color = C.roofEdge, material = Enum.Material.Slate, parent = roof })
		end
	else
		P({ name = "Ridge", size = Vector3.new(1.4, 1.1, runLen + 1), cf = at(cx, ridgeY + 0.6, cz), color = C.roofEdge, material = Enum.Material.Slate, parent = roof })
		for _, sgn in { -1, 1 } do
			P({ name = "Shachi", size = Vector3.new(1.4, 2.2, 1.2), cf = at(cx, ridgeY + 1.4, cz + sgn * (runLen / 2 + 0.4)) * CFrame.Angles(sgn * deg(20), 0, 0), color = C.roofEdge, material = Enum.Material.Slate, parent = roof })
		end
	end

	-- entrance steps + sign board with a bear face
	local dirs = { S = Vector3.new(0, 0, 1), N = Vector3.new(0, 0, -1), E = Vector3.new(1, 0, 0), W = Vector3.new(-1, 0, 0) }
	local dir = dirs[cfg.door]
	local doorPos = Vector3.new(cx, 0, cz) + dir * Vector3.new(w / 2, 0, d / 2)
	local stepsN = math.max(1, math.floor(fy / 1))
	for i = 1, stepsN do
		local p = doorPos + dir * (i * 1.6 + 0.2)
		local hgt = fy - (i - 1) * (fy / stepsN)
		local size = (cfg.door == "N" or cfg.door == "S") and Vector3.new(doorW + 4, hgt, 1.6) or Vector3.new(1.6, hgt, doorW + 4)
		P({ name = "Step", size = size, cf = at(p.X, hgt / 2, p.Z), color = C.stone, material = Enum.Material.Slate, parent = shell })
	end
	local face = dir
	local signPos = doorPos + face * 0.75 + Vector3.new(0, fy + math.max(10.6, h - 3.5), 0)
	local signCf = lookAt(signPos, signPos + face)
	local signW = math.min(w * 0.72, 30)
	local board = P({ name = "SignBoard", size = Vector3.new(signW, 7.2, 0.5), cf = signCf, color = C.pinkSoft, parent = m })
	P({ name = "SignFrame", size = Vector3.new(signW + 0.8, 8.0, 0.4), cf = signCf * CFrame.new(0, 0, 0.3), color = C.woodDark, material = Enum.Material.Wood, parent = m })
	sign(m, board, Enum.NormalId.Front, cfg.signText, C.pinkHot, nil, nil, 160)
	-- bear head on the sign
	local bearCf = signCf * CFrame.new(-math.min(w * 0.55, 22) / 2 - 1.6, 0.6, -0.2)
	P({ name = "SignBear", size = Vector3.new(3.4, 3, 1.4), cf = bearCf, shape = "Ball", color = rgb(255, 232, 214), parent = m })
	for _, ex in { -1, 1 } do
		P({ name = "SignBearEar", size = Vector3.new(1.2, 1.2, 0.8), cf = bearCf * CFrame.new(ex * 1.25, 1.35, 0.1), shape = "Ball", color = rgb(255, 232, 214), parent = m })
		P({ name = "SignBearEye", size = Vector3.new(0.35, 0.4, 0.2), cf = bearCf * CFrame.new(ex * 0.6, 0.25, -0.62), shape = "Ball", color = C.dark, parent = m })
		P({ name = "SignBearBlush", size = Vector3.new(0.5, 0.25, 0.1), cf = bearCf * CFrame.new(ex * 1.0, -0.2, -0.55), shape = "Ball", color = C.pink, parent = m })
	end
	-- interior ceiling lights
	if cfg.interiorLight ~= false then
		for ix = -1, 1, 2 do
			for iz = -1, 1, 2 do
				local lx, lz = cx + ix * w / 4, cz + iz * d / 4
				local cord = P({ name = "Cord", size = Vector3.new(0.12, 2.2, 0.12), cf = at(lx, fy + h - 1.1, lz), color = C.dark, collide = false, parent = m })
				local lampP = P({ name = "PaperLamp", size = Vector3.new(1.8, 2, 1.8), cf = at(lx, fy + h - 2.8, lz), shape = "Ball", color = rgb(255, 236, 214), material = Enum.Material.Neon, collide = false, parent = m })
				if ix == iz then
					light(lampP, rgb(255, 220, 190), 26, 1.0)
				end
				local _ = cord
			end
		end
	end
	-- porch lanterns
	for _, side in { -1, 1 } do
		local perp = Vector3.new(dir.Z, 0, -dir.X)
		local p = doorPos + dir * 0.9 + perp * side * (doorW / 2 + 1.5) + Vector3.new(0, fy + 7.2, 0)
		P({ name = "PorchLantern", size = Vector3.new(1.2, 1.8, 1.2), cf = at(p.X, p.Y, p.Z), color = rgb(255, 120, 130), material = Enum.Material.Neon, collide = false, parent = m })
	end
	return m
end

------------------------------------------------------------------------------
-- WORLD
------------------------------------------------------------------------------
local Map = Instance.new("Model")
Map.Name = "Map"

-- Island ----------------------------------------------------------------------
local island = folder("Island", Map)
-- One collider for the whole island. Paths and the plaza sit on top with
-- collision off, so the old crossed grass tiles can't trip anyone.
P({ name = "Ground", size = Vector3.new(520, 8, 700), cf = at(0, -4, 0), color = C.grass, material = Enum.Material.Grass, parent = island })
-- cliff layers beneath (floating island)
local layers = { { 500, 10, 680, -11 }, { 440, 12, 600, -22 }, { 360, 14, 480, -35 }, { 260, 16, 340, -50 }, { 150, 18, 180, -66 }, { 50, 16, 60, -82 } }
for i, L in layers do
	P({ name = "Cliff", size = Vector3.new(L[1], L[2], L[3]), cf = at(rr(-3, 3), L[4], rr(-3, 3)) * CFrame.Angles(0, deg(i * 7), 0), color = (i % 2 == 0) and C.rock or C.rockDark, material = Enum.Material.Rock, parent = island })
end
for i = 1, 14 do
	local a = i / 14 * math.pi * 2
	local r = rr(200, 250)
	P({ name = "RockChunk", size = Vector3.new(rr(14, 26), rr(18, 30), rr(14, 26)), cf = at(math.cos(a) * r, -18 - rr(0, 10), math.sin(a) * r) * CFrame.Angles(rr(-0.3, 0.3), rr(0, 6), rr(-0.3, 0.3)), color = C.rock, material = Enum.Material.Rock, parent = island })
end
-- hanging grass lip
for i = 1, 40 do
	local a = i / 40 * math.pi * 2
	local r = 255
	P({ name = "Moss", size = Vector3.new(14, 3, 14), cf = at(math.cos(a) * r, -5.5, math.sin(a) * r) * CFrame.Angles(0, -a, 0), color = C.grassDark, material = Enum.Material.Grass, collide = false, parent = island })
end

-- Paths -------------------------------------------------------------------------
-- Shared layout. Shops sit well off the road; the games court is beside
-- the plaza, not on the road the players walk.
local ROAD_W = 32
local SHOP_X = 48
local SHOP_Z = { -220, -110, 0, 110, 220 }
local GAMES_X, GAMES_Z = 40, 165
local CAFE_X, CAFE_Z = -72, -55
local REWARD_X, REWARD_Z = 72, 55

local paths = folder("Paths", Map)
local curb = ROAD_W / 2
pathStrip(paths, 0, -250, 0, 250, ROAD_W) -- the long two-lane road through the square
pathStrip(paths, -curb, CAFE_Z, CAFE_X + 16, CAFE_Z, 9) -- road → café door
pathStrip(paths, curb, REWARD_Z, REWARD_X - 14, REWARD_Z, 9) -- road → rewards door
pathStrip(paths, curb, GAMES_Z, GAMES_X - 16, GAMES_Z, 8) -- road → games court
for _, z in SHOP_Z do
	-- west doors face the road (+X); east doors face the road (-X)
	pathStrip(paths, -curb, z, -(SHOP_X - 22), z, 8)
	pathStrip(paths, curb, z, SHOP_X - 22, z, 8)
end
-- Two full-length lanes. West lane arrows and the invisible pad run north
-- (-Z). East lane runs south (+Z). The pads do not collide.
local boosts = folder("Boosts", Map)
local roadLen = 500
local laneW = ROAD_W / 2 - 1.4
for _, lane in { { x = -ROAD_W / 4, dir = -1 }, { x = ROAD_W / 4, dir = 1 } } do
	local laneModel = folder("Lane", boosts)
	local pad = P({
		name = "BoostPad",
		size = Vector3.new(laneW, 0.5, roadLen),
		cf = at(lane.x, 0.25, 0),
		color = C.white,
		transparency = 1,
		collide = false,
		shadow = false,
		parent = laneModel,
	})
	pad:SetAttribute("LaneZ", lane.dir)
	local count = 34
	for i = 1, count do
		local z = -roadLen / 2 + (i - 0.5) * (roadLen / count)
		if math.abs(z) > 38 then
			local point = CFrame.new(lane.x, 0.22, z) * CFrame.Angles(0, lane.dir < 0 and 0 or math.pi, 0)
			P({ name = "Arrow", size = Vector3.new(0.38, 0.08, 1.7), cf = point * CFrame.new(0.42, 0, 0.15) * CFrame.Angles(0, math.rad(32), 0), color = C.white, collide = false, shadow = false, parent = laneModel })
			P({ name = "Arrow", size = Vector3.new(0.38, 0.08, 1.7), cf = point * CFrame.new(-0.42, 0, 0.15) * CFrame.Angles(0, math.rad(-32), 0), color = C.white, collide = false, shadow = false, parent = laneModel })
		end
	end
end

-- Plaza -----------------------------------------------------------------------
local plaza = folder("Plaza", Map)
do
	local cf, size = vcyl(0, 0.08, 0, 74, 0.16)
	P({ name = "PlazaEdge", size = size, cf = cf, shape = "Cylinder", color = C.pathEdge, material = Enum.Material.Slate, collide = false, parent = plaza })
	cf, size = vcyl(0, 0.12, 0, 70, 0.2)
	P({ name = "PlazaFloor", size = size, cf = cf, shape = "Cylinder", color = C.path, material = Enum.Material.Pavement, collide = false, parent = plaza })
	-- radial pattern rings
	for _, ring in { { 52, rgb(244, 214, 214) }, { 48, C.path }, { 30, rgb(247, 200, 210) }, { 26, C.path } } do
		cf, size = vcyl(0, 0.14 + ring[1] / 1000, 0, ring[1], 0.2)
		P({ name = "PlazaRing", size = size, cf = cf, shape = "Cylinder", color = ring[2], material = Enum.Material.Pavement, collide = false, parent = plaza })
	end
	-- central planter with the big sakura
	cf, size = vcyl(0, 0.9, 0, 20, 1.6)
	P({ name = "PlanterWall", size = size, cf = cf, shape = "Cylinder", color = C.stone, material = Enum.Material.Slate, parent = plaza })
	cf, size = vcyl(0, 1.1, 0, 18, 1.6)
	P({ name = "PlanterSoil", size = size, cf = cf, shape = "Cylinder", color = C.grass, material = Enum.Material.Grass, parent = plaza })
	placeNature(plaza, "sakura", 0, 1.8, 0, 1.6, 0)
	for i = 1, 10 do
		local a = i / 10 * math.pi * 2
		placeNature(plaza, "bush", math.cos(a) * 7, 1.8, math.sin(a) * 7, 0.6, a * 180 / math.pi)
	end
	-- bear fountain (south side of the planter)
	cf, size = vcyl(0, 0.9, 15, 9, 1.4)
	P({ name = "FountainBasin", size = size, cf = cf, shape = "Cylinder", color = C.stone, material = Enum.Material.Slate, parent = plaza })
	cf, size = vcyl(0, 1.25, 15, 7.8, 1.2)
	P({ name = "AmbienceSource", size = size, cf = cf, shape = "Cylinder", color = C.water, material = Enum.Material.Glass, transparency = 0.2, reflectance = 0.2, parent = plaza })
	P({ name = "BearStatueBody", size = Vector3.new(3.2, 3, 3), cf = at(0, 3.2, 15), shape = "Ball", color = rgb(255, 236, 222), parent = plaza })
	P({ name = "BearStatueHead", size = Vector3.new(3, 2.7, 2.6), cf = at(0, 5.4, 15), shape = "Ball", color = rgb(255, 236, 222), parent = plaza })
	for _, ex in { -1, 1 } do
		P({ name = "BearStatueEar", size = Vector3.new(1, 1, 0.8), cf = at(ex * 1.1, 6.6, 15), shape = "Ball", color = rgb(255, 236, 222), parent = plaza })
		P({ name = "BearStatueEye", size = Vector3.new(0.3, 0.35, 0.2), cf = at(ex * 0.55, 5.6, 16.25), shape = "Ball", color = C.dark, parent = plaza })
		P({ name = "BearStatueBlush", size = Vector3.new(0.5, 0.25, 0.15), cf = at(ex * 0.95, 5.1, 16.15), shape = "Ball", color = C.pink, parent = plaza })
	end
	local spout = P({ name = "FountainSpray", size = Vector3.new(0.5, 0.5, 0.5), cf = at(0, 7, 15), transparency = 1, collide = false, parent = plaza })
	local att = Instance.new("Attachment")
	att.Parent = spout
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "Bubbles"
	pe.Rate = 6
	pe.Lifetime = NumberRange.new(1.5, 2.5)
	pe.Speed = NumberRange.new(2, 3)
	pe.SpreadAngle = Vector2.new(25, 25)
	pe.Acceleration = Vector3.new(0, -3, 0)
	pe.Size = NumberSequence.new(0.3)
	pe.Color = ColorSequence.new(rgb(200, 235, 255))
	pe.Transparency = NumberSequence.new(0.3)
	pe.Parent = att
	-- lamp posts ring + benches
	for i = 0, 7 do
		local a = (i + 0.5) / 8 * math.pi * 2
		lampPost(plaza, math.cos(a) * 33, 0.2, math.sin(a) * 33)
	end
	for i = 0, 3 do
		local a = i / 4 * math.pi * 2 + math.pi / 4
		local bx, bz = math.cos(a) * 22, math.sin(a) * 22
		local bcf = lookAt(Vector3.new(bx, 1.2, bz), Vector3.new(0, 1.2, 0))
		local seat = Instance.new("Seat")
		seat.Name = "BenchSeat"
		seat.Size = Vector3.new(6, 0.6, 2)
		seat.CFrame = bcf
		seat.Anchored = true
		seat.Color = C.woodLight
		seat.Material = Enum.Material.Wood
		seat.Parent = plaza
		P({ name = "BenchBack", size = Vector3.new(6, 2, 0.4), cf = bcf * CFrame.new(0, 1.2, 1), color = C.woodLight, material = Enum.Material.Wood, parent = plaza })
		for _, lx in { -2.5, 2.5 } do
			P({ name = "BenchLeg", size = Vector3.new(0.4, 1.2, 1.8), cf = bcf * CFrame.new(lx, -0.6, 0), color = C.woodDark, material = Enum.Material.Wood, parent = plaza })
		end
	end
	marker(plaza, "MenuCameraTarget", at(0, 8, 0))
end

-- Games court, east of the plaza and off the road. The climb rises here
-- instead of wrapping the fountain, so the square stays walkable.
local obby = folder("Obby", Map)
local gx, gz = GAMES_X, GAMES_Z
P({ name = "Court", size = Vector3.new(36, 0.15, 36), cf = at(gx, 0.08, gz), color = C.path, material = Enum.Material.Pavement, collide = false, parent = obby })
P({ name = "ObbyStart", size = Vector3.new(7, 0.4, 7), cf = at(gx - 10, 0.35, gz + 8), color = C.pink, parent = obby })
local startSign = P({ name = "StartSign", size = Vector3.new(6, 2, 0.3), cf = at(gx - 10, 3.2, gz + 8), color = C.cream, parent = obby })
sign(obby, startSign, Enum.NormalId.Back, "Sky climb", C.pinkHot)
for i = 1, 10 do
	local a = i * 0.85
	local radius = 8 + (i % 3)
	local y = 1.4 + i * 2.35
	local x = gx + math.cos(a) * radius
	local z = gz + math.sin(a) * radius
	local tint = (i % 2 == 0) and C.pinkSoft or C.white
	P({ name = "ObbyStep", size = Vector3.new(6, 0.8, 6), cf = at(x, y, z), color = tint, parent = obby })
end
local topY = 1.4 + 10 * 2.35 + 2.6
P({ name = "ObbyTop", size = Vector3.new(9, 0.8, 9), cf = at(gx, topY, gz), color = C.lemon, parent = obby })
local topSign = P({ name = "TopSign", size = Vector3.new(7, 1.8, 0.3), cf = at(gx, topY + 2.4, gz), color = C.cream, parent = obby })
sign(obby, topSign, Enum.NormalId.Front, "♡ +5 hearts, once", C.pinkHot)
local kiosk = folder("MinigameKiosk", obby)
P({ name = "KioskBase", size = Vector3.new(7, 3.2, 2.6), cf = at(gx, 1.7, gz + 22), color = C.lavender, parent = kiosk })
local board = P({ name = "KioskBoard", size = Vector3.new(6, 2.6, 0.25), cf = at(gx, 4.2, gz + 23.4), color = C.cream, parent = kiosk })
sign(kiosk, board, Enum.NormalId.Back, "Plaza games", rgb(120, 80, 170))
local mp = marker(kiosk, "Prompt", at(gx, 2.4, gz + 20))
prompt(mp, "MinigamePrompt", "Play", "Plaza games", 12)

-- Torii & south stairs + spawn ---------------------------------------------------
local entrance = folder("Entrance", Map)
torii(entrance, 0, 0.2, 92, 1.1)
-- raised viewpoint platform overlooking the clouds
P({ name = "ViewStep", size = Vector3.new(8, 0.4, 6), cf = at(36, 0.25, 112), color = C.stone, material = Enum.Material.Slate, parent = entrance })
P({ name = "ViewPlatform", size = Vector3.new(16, 0.5, 16), cf = at(40, 0.4, 124), color = C.stone, material = Enum.Material.Slate, parent = entrance })
for i = 0, 4 do
	P({ name = "Paver", size = Vector3.new(16, 0.1, 3.4), cf = at(0, 1.25, 101 + i * 4.2), color = rgb(240, 228, 222), material = Enum.Material.Pavement, collide = false, parent = entrance })
end
for _, sx in { -1, 1 } do
	stoneLantern(entrance, sx * 8, 1.2, 104)
	stoneLantern(entrance, sx * 8, 1.2, 116)
end
fenceRun(entrance, -10, 120, 10, 120, 1.2, false)
-- welcome banner on the torii
local banner = P({ name = "Banner", size = Vector3.new(6, 1.6, 0.3), cf = at(0, 10.4 * 1.1 + 0.2, 92.5) * CFrame.Angles(0, math.pi, 0), color = C.cream, parent = entrance })
sign(entrance, banner, Enum.NormalId.Front, "Squishy Dream", C.pinkHot)
local spawn = Instance.new("SpawnLocation")
spawn.Name = "SpawnLocation"
spawn.Size = Vector3.new(10, 0.4, 6)
spawn.CFrame = lookAt(Vector3.new(0, 0.3, 78), Vector3.new(0, 0.3, 0))
spawn.Anchored = true
spawn.Neutral = true
spawn.Duration = 0
spawn.Transparency = 1
spawn.CanCollide = false
spawn.Parent = entrance

-- Ponds & bridges -------------------------------------------------------------------
local water = folder("Water", Map)
pond(water, -95, 140, { { 0, 0, 18 }, { 8, 6, 12 } })
pond(water, 95, -140, { { 0, 0, 18 }, { -8, 6, 12 } })

-- Fences along the island edge (gap at the south entrance) -------------------------
local fences = folder("Fences", Map)
-- South edge keeps a road-width gate so the entrance stays open.
fenceRun(fences, -240, 320, -16, 320, 0)
fenceRun(fences, 16, 320, 240, 320, 0)
fenceRun(fences, -240, -320, 240, -320, 0)
fenceRun(fences, -240, -320, -240, 320, 0)
fenceRun(fences, 240, -320, 240, 320, 0)

-- Invisible boundary walls just inside the grass edge.
local boundary = folder("Boundary", Map)
local function wall(x1, z1, x2, z2)
	local dx, dz = x2 - x1, z2 - z1
	local len = math.sqrt(dx * dx + dz * dz)
	local yaw = math.atan2(-dz, dx)
	local w = P({ name = "BoundaryWall", size = Vector3.new(len + 2, 80, 2), cf = CFrame.new(x1 + dx / 2, 35, z1 + dz / 2) * CFrame.Angles(0, yaw, 0), transparency = 1, shadow = false, parent = boundary })
	w.CanTouch = false
end
wall(-248, -330, 248, -330)
wall(-248, 330, 248, 330)
wall(-248, -330, -248, 330)
wall(248, -330, 248, 330)

-- Trees, bushes, lanterns ------------------------------------------------------------
local nature = folder("Nature", Map)
-- Anything inside a building, the road, the square or the games court is left clear.
local function blocked(x: number, z: number): boolean
	if math.abs(x) < ROAD_W / 2 + 2 then
		return true -- the road
	end
	if x * x + z * z < 46 * 46 then
		return true -- plaza
	end
	if (x - GAMES_X) ^ 2 + (z - GAMES_Z) ^ 2 < 26 * 26 then
		return true
	end
	if (x - CAFE_X) ^ 2 / (28 * 28) + (z - CAFE_Z) ^ 2 / (24 * 24) < 1 then
		return true -- café
	end
	if (x - REWARD_X) ^ 2 / (22 * 22) + (z - REWARD_Z) ^ 2 / (20 * 20) < 1 then
		return true -- rewards
	end
	for _, sz in SHOP_Z do
		if math.abs(x + SHOP_X) < 42 and math.abs(z - sz) < 40 then
			return true
		end
		if math.abs(x - SHOP_X) < 42 and math.abs(z - sz) < 40 then
			return true
		end
	end
	return false
end

-- Keep props from overlapping each other (radius ≈ footprint half-width).
local placedNature: { { number } } = {}
local function tooClose(x: number, z: number, radius: number): boolean
	for _, p in placedNature do
		local dx, dz = p[1] - x, p[2] - z
		local minD = radius + p[3]
		if dx * dx + dz * dz < minD * minD then
			return true
		end
	end
	return false
end
local function tryPlace(kind: string, x: number, z: number, scale: number, radius: number): boolean
	if math.abs(x) >= 240 or math.abs(z) >= 300 then
		return false
	end
	if blocked(x, z) or tooClose(x, z, radius) then
		return false
	end
	placeNature(nature, kind, x, 0, z, scale)
	table.insert(placedNature, { x, z, radius })
	return true
end

-- Large props first so bushes fill gaps around them.
local treeKinds = {
	{ kind = "sakura", scale = 1.05, radius = 14, count = 22 },
	{ kind = "bonsai", scale = 1.35, radius = 12, count = 10 },
	{ kind = "bamboo", scale = 1.15, radius = 12, count = 12 },
	{ kind = "moss", scale = 1.35, radius = 10, count = 14 },
}
for _, spec in treeKinds do
	local placed = 0
	local attempts = 0
	while placed < spec.count and attempts < spec.count * 40 do
		attempts += 1
		local a = rr(0, math.pi * 2)
		local r = rr(55, 235)
		local x, z = math.cos(a) * r, math.sin(a) * r
		local scale = spec.scale * (0.92 + rr(0, 0.16))
		if tryPlace(spec.kind, x, z, scale, spec.radius) then
			placed += 1
		end
	end
end
-- Accent sakuras along the shop corridors (still clear of the road / shops).
for _, gap in { -165, -55, 55, 165 } do
	for _, side in { -1, 1 } do
		tryPlace("sakura", side * 108, gap, 1.1, 14)
	end
end
do
	local bushes, attempts = 0, 0
	while bushes < 36 and attempts < 800 do
		attempts += 1
		local a = rr(0, math.pi * 2)
		local r = rr(52, 230)
		local x, z = math.cos(a) * r, math.sin(a) * r
		if tryPlace("bush", x, z, 0.85 + rr(0, 0.35), 7) then
			bushes += 1
		end
	end
end
-- Stone lanterns stay as map-built props (not in the Blender nature set).
for _, sp in { { -18, 48 }, { 18, 48 }, { -18, -48 }, { 18, -48 }, { -18, 130 }, { 18, 130 }, { -18, -130 }, { 18, -130 } } do
	if not blocked(sp[1], sp[2]) and not tooClose(sp[1], sp[2], 6) then
		stoneLantern(nature, sp[1], 0, sp[2])
		table.insert(placedNature, { sp[1], sp[2], 6 })
	end
end

------------------------------------------------------------------------------
-- 1. SHOP TEMPLATE (cloned into ten plots along the road)
------------------------------------------------------------------------------
local mainShop = building(Map, {
	name = "MainShop",
	cx = 0,
	cz = -88,
	floorY = 4,
	w = 64,
	d = 44,
	h = 16,
	door = "S",
	doorWidth = 9,
	signText = "Squishy Dream Shop",
	hole = { side = "N", a = -5.5, b = 5.5, y0 = 4, y1 = 13 },
})
-- Replace part of the north wall with a big sakura window behind the bench area.
do
	local shell = mainShop:FindFirstChild("Shell")
	local fy = 4
	local zN = -110 + 0.8 -- interior face of the north wall
	-- interior
	local interior = folder("Interior", mainShop)
	-- rug with bear face
	local cf, size = vcyl(0, fy + 0.06, -90, 16, 0.1)
	P({ name = "BearRug", size = size, cf = cf, shape = "Cylinder", color = rgb(250, 196, 210), material = Enum.Material.SmoothPlastic, collide = false, parent = interior })
	for _, ex in { -1, 1 } do
		cf, size = vcyl(ex * 5.6, fy + 0.07, -96.2, 5, 0.1)
		P({ name = "BearRugEar", size = size, cf = cf, shape = "Cylinder", color = rgb(250, 196, 210), material = Enum.Material.SmoothPlastic, collide = false, parent = interior })
		cf, size = vcyl(ex * 2.4, fy + 0.13, -91, 1, 0.05)
		P({ name = "BearRugEye", size = size, cf = cf, shape = "Cylinder", color = C.dark, collide = false, parent = interior })
	end
	cf, size = vcyl(0, fy + 0.13, -88.6, 3.2, 0.05)
	P({ name = "BearRugSnout", size = size, cf = cf, shape = "Cylinder", color = C.cream, collide = false, parent = interior })

	-- north wall decor: wallpaper strip + window light
	P({ name = "Wallpaper", size = Vector3.new(62, 6, 0.1), cf = at(0, fy + 13, zN + 0.05), color = rgb(255, 230, 236), collide = false, parent = interior })

	------------------------------------------------------------------ WORKBENCH
	local wb = folder("Workbench", mainShop)
	local bx, bz = -16, -106.6 -- bench centre (depth 5)
	local topY = fy + 3.3
	P({ name = "BenchTop", size = Vector3.new(16, 0.5, 5), cf = at(bx, topY - 0.25, bz), color = C.woodLight, material = Enum.Material.Wood, parent = wb })
	P({ name = "WorkMat", size = Vector3.new(7, 0.06, 3.4), cf = at(bx, topY + 0.03, bz + 0.3), color = rgb(250, 206, 220), material = Enum.Material.SmoothPlastic, collide = false, parent = wb })
	for _, side in { -1, 1 } do
		P({ name = "DrawerStack", size = Vector3.new(4.6, 2.8, 4.6), cf = at(bx + side * 5.4, fy + 1.4, bz), color = rgb(240, 214, 190), material = Enum.Material.Wood, parent = wb })
		for row = 0, 2 do
			local dy = fy + 0.5 + row * 0.9
			P({ name = "Drawer", size = Vector3.new(4.2, 0.75, 0.1), cf = at(bx + side * 5.4, dy, bz + 2.33), color = (row % 2 == 0) and rgb(220, 205, 245) or rgb(250, 214, 224), parent = wb })
			P({ name = "BearKnob", size = Vector3.new(0.35, 0.35, 0.25), cf = at(bx + side * 5.4, dy, bz + 2.45), shape = "Ball", color = C.woodDark, parent = wb })
		end
	end
	P({ name = "LegCenter", size = Vector3.new(0.5, 2.8, 4.4), cf = at(bx, fy + 1.4, bz), color = C.woodMid, material = Enum.Material.Wood, parent = wb })
	-- pegboard with molds + tools
	local pegY = topY + 4.5
	P({ name = "Pegboard", size = Vector3.new(14, 6, 0.3), cf = at(bx, pegY, zN + 0.3), color = rgb(240, 214, 190), material = Enum.Material.Wood, parent = wb })
	-- (peg holes omitted for performance)
	local moldColors = { C.pink, C.lavender, C.sky, C.mint, C.lemon, C.peach }
	for i = 0, 5 do
		local mx = bx - 5.5 + i * 1.6
		local my = pegY + 1.2
		P({ name = "MoldIcon", size = Vector3.new(1.2, 1.1, 0.3), cf = at(mx, my, zN + 0.6), shape = "Ball", color = moldColors[i + 1], parent = wb })
		for _, ex in { -1, 1 } do
			P({ name = "MoldIconEar", size = Vector3.new(0.45, 0.45, 0.25), cf = at(mx + ex * 0.45, my + 0.55, zN + 0.6), shape = "Ball", color = moldColors[i + 1], parent = wb })
		end
	end
	-- hanging tools (knife, scissors, spatula, brush)
	for i = 0, 3 do
		local tx = bx + 0.5 + i * 1.5
		P({ name = "ToolHandle", size = Vector3.new(0.25, 1.4, 0.25), cf = at(tx, pegY - 1.2, zN + 0.6), color = ({ C.pinkHot, C.lavender, C.woodMid, C.sky })[i + 1], parent = wb })
		P({ name = "ToolHead", size = Vector3.new(0.4, 1.0, 0.1), cf = at(tx, pegY - 2.3, zN + 0.6), color = rgb(220, 220, 230), material = Enum.Material.Metal, parent = wb })
	end
	-- upper shelf with jars / plushies
	P({ name = "UpperShelf", size = Vector3.new(16, 0.4, 1.8), cf = at(bx, pegY + 3.8, zN + 1), color = C.woodLight, material = Enum.Material.Wood, parent = wb })
	for i = 0, 9 do
		local jx = bx - 7 + i * 1.55
		local col = ({ C.pink, C.lavender, C.mint, C.lemon, C.sky })[1 + (i % 5)]
		if i % 3 == 1 then
			-- mini bear plush
			P({ name = "PlushBody", size = Vector3.new(1, 1, 0.9), cf = at(jx, pegY + 4.5, zN + 1), shape = "Ball", color = rgb(255, 236, 222), parent = wb })
			P({ name = "PlushHead", size = Vector3.new(0.9, 0.85, 0.8), cf = at(jx, pegY + 5.25, zN + 1), shape = "Ball", color = rgb(255, 236, 222), parent = wb })
		else
			local ccf, csize = vcyl(jx, pegY + 4.6, zN + 1, 0.9, 1.4)
			P({ name = "Jar", size = csize, cf = ccf, shape = "Cylinder", color = col, material = Enum.Material.SmoothPlastic, parent = wb })
			ccf, csize = vcyl(jx, pegY + 5.4, zN + 1, 0.95, 0.25)
			P({ name = "JarLid", size = csize, cf = ccf, shape = "Cylinder", color = C.woodLight, parent = wb })
		end
	end
	-- material zone on the bench (left): silicone bottles, pigments, measuring cups
	for i = 0, 4 do
		local ccf, csize = vcyl(bx - 7 + i * 0.75, topY + 0.7, bz - 1.6, 0.6, 1.4)
		P({ name = "SiliconeBottle", size = csize, cf = ccf, shape = "Cylinder", color = ({ C.pink, C.sky, C.lemon, C.mint, C.lavender })[i + 1], material = Enum.Material.SmoothPlastic, parent = wb })
		ccf, csize = vcyl(bx - 7 + i * 0.75, topY + 1.55, bz - 1.6, 0.3, 0.35)
		P({ name = "Cap", size = csize, cf = ccf, shape = "Cylinder", color = C.white, parent = wb })
	end
	-- colour wheel palette (right side)
	local pcf, psize = vcyl(bx + 5.2, topY + 0.08, bz - 0.6, 2.2, 0.15)
	P({ name = "ColorWheel", size = psize, cf = pcf, shape = "Cylinder", color = C.white, parent = wb })
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		local ccf, csize = vcyl(bx + 5.2 + math.cos(a) * 0.7, topY + 0.17, bz - 0.6 + math.sin(a) * 0.7, 0.5, 0.06)
		P({ name = "Paint", size = csize, cf = ccf, shape = "Cylinder", color = ({ C.pink, C.peach, C.lemon, C.mint, C.sky, C.lavender })[i + 1], collide = false, parent = wb })
	end
	-- coating bottles (right back)
	for i = 0, 3 do
		local ccf, csize = vcyl(bx + 4.2 + i * 0.8, topY + 0.65, bz - 1.9, 0.55, 1.3)
		P({ name = "CoatingBottle", size = csize, cf = ccf, shape = "Cylinder", color = ({ rgb(255, 210, 140), rgb(255, 220, 245), rgb(210, 235, 255), rgb(230, 210, 255) })[i + 1], material = Enum.Material.SmoothPlastic, parent = wb })
	end
	-- small cart beside the bench
	P({ name = "Cart", size = Vector3.new(2.6, 3.4, 2.4), cf = at(bx + 10.6, fy + 1.9, bz + 0.6), color = rgb(250, 214, 224), parent = wb })
	for row = 0, 2 do
		P({ name = "CartBin", size = Vector3.new(2.3, 0.8, 0.1), cf = at(bx + 10.6, fy + 0.9 + row * 1.05, bz + 1.85), color = (row % 2 == 0) and C.lavender or C.sky, parent = wb })
	end
	-- stool
	local scf, ssize = vcyl(bx, fy + 2.0, bz + 4.4, 2.2, 0.5)
	P({ name = "StoolSeat", size = ssize, cf = scf, shape = "Cylinder", color = C.pink, material = Enum.Material.SmoothPlastic, collide = false, parent = wb })
	scf, ssize = vcyl(bx, fy + 0.9, bz + 4.4, 0.4, 1.8)
	P({ name = "StoolPole", size = ssize, cf = scf, shape = "Cylinder", color = C.white, collide = false, parent = wb })
	-- gameplay markers
	marker(wb, "StandPoint", lookAt(Vector3.new(bx, fy + 0.1, bz + 4.6), Vector3.new(bx, fy + 0.1, bz - 10)))
	marker(wb, "WorkArea", lookAt(Vector3.new(bx, topY, bz + 0.6), Vector3.new(bx, topY, bz + 10)))
	marker(wb, "CameraPoint", lookAt(Vector3.new(bx, topY + 2.9, bz + 5.0), Vector3.new(bx, topY + 0.2, bz + 0.2)))
	local benchSignPart = P({ name = "BenchSign", size = Vector3.new(5, 1.2, 0.2), cf = at(bx, pegY + 3, zN + 0.5), color = C.cream, parent = wb })
	sign(wb, benchSignPart, Enum.NormalId.Back, "Workbench", C.pinkHot)
	local wbPrompt = marker(wb, "PromptPoint", at(bx, fy + 3, bz + 3))
	prompt(wbPrompt, "BenchPrompt", "Use Workbench", "Workbench", 9)

	------------------------------------------------------------------ WINDOW
	local win = folder("SakuraWindow", interior)
	P({ name = "WindowGlass", size = Vector3.new(11, 9, 0.2), cf = at(0, fy + 8.5, -109.6), color = rgb(255, 230, 240), material = Enum.Material.Glass, transparency = 0.55, parent = win })
	for _, ex in { -5.7, 5.7 } do
		P({ name = "WindowFrame", size = Vector3.new(0.5, 9.6, 0.6), cf = at(ex, fy + 8.5, zN + 0.1), color = C.woodLight, material = Enum.Material.Wood, parent = win })
		P({ name = "Curtain", size = Vector3.new(2.4, 10, 0.3), cf = at(ex * 1.25, fy + 8.2, zN + 0.6), color = C.pinkSoft, material = Enum.Material.SmoothPlastic, collide = false, parent = win })
	end
	for _, ey in { fy + 4, fy + 13 } do
		P({ name = "WindowFrame", size = Vector3.new(12, 0.5, 0.6), cf = at(0, ey, zN + 0.1), color = C.woodLight, material = Enum.Material.Wood, parent = win })
	end
	P({ name = "Sill", size = Vector3.new(12, 0.3, 1.6), cf = at(0, fy + 4.2, zN + 0.8), color = C.woodLight, material = Enum.Material.Wood, parent = win })
	for i = -1, 1 do
		local pcf2, psz2 = vcyl(i * 3.5, fy + 4.85, zN + 0.8, 1, 1)
		P({ name = "Pot", size = psz2, cf = pcf2, shape = "Cylinder", color = C.cream, parent = win })
		P({ name = "Plant", size = Vector3.new(1.4, 1.2, 1.4), cf = at(i * 3.5, fy + 5.9, zN + 0.8), shape = "Ball", color = C.leaf, material = Enum.Material.Grass, collide = false, parent = win })
	end
	local soft = P({ name = "WindowLight", size = Vector3.new(1, 1, 1), cf = at(0, fy + 10, zN + 2), transparency = 1, collide = false, parent = win })
	light(soft, rgb(255, 214, 226), 22, 0.7)

	------------------------------------------------------------------ PC DESK
	local pc = folder("PCDesk", mainShop)
	local px, pz = 16, -106.8
	local dTop = fy + 3.1
	P({ name = "DeskTop", size = Vector3.new(12, 0.45, 4.4), cf = at(px, dTop - 0.22, pz), color = C.woodLight, material = Enum.Material.Wood, parent = pc })
	P({ name = "DeskDrawers", size = Vector3.new(3.4, 2.7, 4), cf = at(px + 4, fy + 1.35, pz), color = rgb(240, 214, 190), material = Enum.Material.Wood, parent = pc })
	for row = 0, 2 do
		P({ name = "Drawer", size = Vector3.new(3, 0.7, 0.1), cf = at(px + 4, fy + 0.5 + row * 0.85, pz + 2.03), color = rgb(250, 214, 224), parent = pc })
	end
	P({ name = "DeskLeg", size = Vector3.new(0.5, 2.7, 4), cf = at(px - 5.6, fy + 1.35, pz), color = C.woodMid, material = Enum.Material.Wood, parent = pc })
	P({ name = "PCTower", size = Vector3.new(1.4, 2.6, 3), cf = at(px - 3.8, fy + 1.3, pz - 0.2), color = rgb(245, 240, 248), parent = pc })
	P({ name = "TowerLight", size = Vector3.new(0.1, 1.6, 0.2), cf = at(px - 3.05, fy + 1.4, pz + 1.0), color = C.pinkHot, material = Enum.Material.Neon, parent = pc })
	-- monitor
	P({ name = "MonitorStand", size = Vector3.new(1.4, 0.15, 1), cf = at(px, dTop + 0.08, pz - 1), color = C.white, parent = pc })
	P({ name = "MonitorNeck", size = Vector3.new(0.4, 1.2, 0.3), cf = at(px, dTop + 0.7, pz - 1.2), color = C.white, parent = pc })
	P({ name = "MonitorFrame", size = Vector3.new(6.2, 3.8, 0.35), cf = at(px, dTop + 2.6, pz - 1.1), color = C.white, parent = pc })
	local screen = P({ name = "Screen", size = Vector3.new(5.7, 3.3, 0.1), cf = at(px, dTop + 2.6, pz - 0.88), color = rgb(255, 236, 244), material = Enum.Material.Neon, transparency = 0, parent = pc })
	light(screen, rgb(255, 214, 236), 8, 0.6, "SurfaceLight").Face = Enum.NormalId.Front
	-- screen UI (static "My Shop" layout – live order counts are drawn by the client)
	do
		local g = Instance.new("SurfaceGui")
		g.Name = "ScreenGui"
		g.Face = Enum.NormalId.Front
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.PixelsPerStud = 80
		g.LightInfluence = 0
		g.Parent = screen
		local bg = Instance.new("Frame")
		bg.Name = "Bg"
		bg.Size = UDim2.fromScale(1, 1)
		bg.BackgroundColor3 = rgb(255, 240, 246)
		bg.Parent = g
		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.Size = UDim2.fromScale(1, 0.24)
		title.BackgroundColor3 = rgb(247, 168, 196)
		title.Text = "♡ My Shop"
		title.TextScaled = true
		title.FontFace = FREDOKA
		title.TextColor3 = C.white
		title.Parent = bg
		local lines = { { "NewOrders", "New Orders (–)" }, { "InProgress", "In Progress (0)" }, { "Completed", "Completed (0)" } }
		for i, l in lines do
			local t = Instance.new("TextLabel")
			t.Name = l[1]
			t.Position = UDim2.fromScale(0.08, 0.28 + (i - 1) * 0.22)
			t.Size = UDim2.fromScale(0.84, 0.18)
			t.BackgroundColor3 = C.white
			t.Text = "☐  " .. l[2]
			t.TextScaled = true
			t.TextXAlignment = Enum.TextXAlignment.Left
			t.FontFace = FREDOKA
			t.TextColor3 = rgb(160, 110, 140)
			t.Parent = bg
		end
	end
	-- keyboard, mouse, printer, lamp, plant, plush
	P({ name = "Keyboard", size = Vector3.new(3.6, 0.15, 1.1), cf = at(px - 0.3, dTop + 0.08, pz + 0.9), color = rgb(255, 230, 240), parent = pc })
	P({ name = "Mouse", size = Vector3.new(0.5, 0.25, 0.75), cf = at(px + 2.2, dTop + 0.12, pz + 0.9), shape = "Ball", color = C.pink, parent = pc })
	P({ name = "Printer", size = Vector3.new(2.6, 1.5, 2), cf = at(px + 4.5, dTop + 0.75, pz - 0.6), color = C.white, parent = pc })
	P({ name = "PrinterPaper", size = Vector3.new(1.8, 0.05, 1), cf = at(px + 4.5, dTop + 1.53, pz - 0.2), color = C.cream, parent = pc })
	local lampShade = P({ name = "LampShade", size = Vector3.new(1.3, 1, 1.3), cf = at(px - 5, dTop + 2.1, pz - 1.2), shape = "Ball", color = rgb(255, 214, 230), material = Enum.Material.Neon, transparency = 0.2, parent = pc })
	light(lampShade, rgb(255, 210, 220), 10, 0.8)
	P({ name = "LampPole", size = Vector3.new(0.2, 1.6, 0.2), cf = at(px - 5, dTop + 0.8, pz - 1.2), color = C.white, parent = pc })
	P({ name = "PlantLeaves", size = Vector3.new(1.3, 1.5, 1.3), cf = at(px - 4.8, dTop + 0.9, pz + 0.9), shape = "Ball", color = C.leaf, material = Enum.Material.Grass, parent = pc })
	-- gaming chair
	local chx, chz = px, pz + 4.4
	local ccf2, csz2 = vcyl(chx, fy + 2, chz, 2.6, 0.6)
	P({ name = "ChairSeat", size = csz2, cf = ccf2, shape = "Cylinder", color = rgb(250, 200, 214), material = Enum.Material.SmoothPlastic, parent = pc })
	P({ name = "ChairBack", size = Vector3.new(2.6, 3.4, 0.6), cf = at(chx, fy + 3.9, chz + 1.2), color = rgb(250, 200, 214), material = Enum.Material.SmoothPlastic, parent = pc })
	for _, ex in { -1, 1 } do
		P({ name = "ChairEar", size = Vector3.new(0.9, 0.9, 0.5), cf = at(chx + ex * 1.0, fy + 5.7, chz + 1.2), shape = "Ball", color = rgb(250, 200, 214), parent = pc })
	end
	ccf2, csz2 = vcyl(chx, fy + 0.9, chz, 0.4, 1.8)
	P({ name = "ChairPole", size = csz2, cf = ccf2, shape = "Cylinder", color = C.white, parent = pc })
	P({ name = "ChairBase", size = Vector3.new(2.4, 0.3, 2.4), cf = at(chx, fy + 0.15, chz), color = C.white, parent = pc })
	-- markers
	local ip = marker(pc, "InteractPoint", at(px, fy + 3, pz + 3.6))
	prompt(ip, "PCPrompt", "Check Orders", "PC Desk", 10)
	marker(pc, "CameraPoint", lookAt(Vector3.new(px, dTop + 3.0, pz + 4.6), Vector3.new(px, dTop + 2.5, pz - 0.9)))
	local pcSign = P({ name = "PCSign", size = Vector3.new(4.4, 1.2, 0.2), cf = at(px, dTop + 6.6, zN + 0.5), color = C.cream, parent = pc })
	sign(pc, pcSign, Enum.NormalId.Back, "PC Desk", C.pinkHot)
	-- wall frames above desk
	for i = -1, 1 do
		P({ name = "PhotoFrame", size = Vector3.new(1.6, 2, 0.2), cf = at(px + i * 2.6, dTop + 5.2, zN + 0.3), color = ({ C.sky, C.pinkSoft, C.lemon })[i + 2], parent = pc })
	end

	------------------------------------------------------------------ OTHER INTERIOR
	-- fridge (left wall)
	P({ name = "Fridge", size = Vector3.new(4, 7, 4), cf = at(-29, fy + 3.5, -104), color = rgb(250, 236, 240), parent = interior })
	P({ name = "FridgeLine", size = Vector3.new(0.1, 0.1, 3.9), cf = at(-26.95, fy + 4.6, -104), color = C.pink, parent = interior })
	-- left wall shelves with storage boxes
	for row = 0, 2 do
		P({ name = "Shelf", size = Vector3.new(2.4, 0.3, 12), cf = at(-30.4, fy + 2 + row * 3, -92), color = C.woodLight, material = Enum.Material.Wood, parent = interior })
		for i = 0, 3 do
			P({ name = "StorageBox", size = Vector3.new(2, 1.8, 2.4), cf = at(-30.4, fy + 3.05 + row * 3, -96.5 + i * 3), color = ({ C.pinkSoft, C.lavender, C.sky, C.mint })[1 + ((i + row) % 4)], parent = interior })
		end
	end
	-- shipping corner (front left)
	local ship = folder("ShippingCorner", interior)
	P({ name = "PackTable", size = Vector3.new(9, 0.4, 4), cf = at(-24, fy + 3, -71), color = C.woodLight, material = Enum.Material.Wood, parent = ship })
	for _, ex in { -4, 4 } do
		P({ name = "PackLeg", size = Vector3.new(0.4, 3, 3.6), cf = at(-24 + ex, fy + 1.5, -71), color = C.woodMid, parent = ship })
	end
	for i = 0, 3 do
		P({ name = "ShipBox", size = Vector3.new(2, 1.6, 2), cf = at(-27 + i * 2.2, fy + 4, -71) * CFrame.Angles(0, rr(-0.2, 0.2), 0), color = rgb(222, 184, 140), material = Enum.Material.Cardboard, parent = ship })
		P({ name = "ShipTape", size = Vector3.new(2.02, 0.12, 0.4), cf = at(-27 + i * 2.2, fy + 4.8, -71), color = C.pink, parent = ship })
	end
	local shipSign = P({ name = "ShipSign", size = Vector3.new(5, 1.2, 0.2), cf = at(-24, fy + 7, -68.8) * CFrame.Angles(0, math.pi, 0), color = C.cream, parent = ship })
	sign(ship, shipSign, Enum.NormalId.Front, "Shipping ♡", C.pinkHot)
	-- right wall: display shelves of finished squishies
	for row = 0, 2 do
		P({ name = "DisplayShelf", size = Vector3.new(2.4, 0.3, 14), cf = at(30.4, fy + 2.5 + row * 3, -86), color = C.woodLight, material = Enum.Material.Wood, parent = interior })
		for i = 0, 4 do
			local col = ({ C.pink, C.lavender, C.mint, C.lemon, C.sky, C.peach })[1 + ((i + row * 2) % 6)]
			P({ name = "DisplaySquishy", size = Vector3.new(1.4, 1.3, 1.3), cf = at(30.2, fy + 3.3 + row * 3, -91.5 + i * 2.8), shape = "Ball", color = col, parent = interior })
		end
	end
	-- potted plants by the door
	for _, ex in { -9, 9 } do
		local pcf3, psz3 = vcyl(ex, fy + 0.8, -68.5, 2, 1.6)
		P({ name = "Pot", size = psz3, cf = pcf3, shape = "Cylinder", color = C.cream, parent = interior })
		P({ name = "Monstera", size = Vector3.new(3, 3.4, 3), cf = at(ex, fy + 3, -68.5), shape = "Ball", color = C.leaf, material = Enum.Material.Grass, collide = false, parent = interior })
	end

	------------------------------------------------------------------ UPGRADE DECOR
	-- Each level is a folder the client shows once the player owns it.
	-- ViewPoint = camera CFrame for the upgrade reveal, Focus = sparkle spot.
	-- PlushSpot parts are filled with free Creator Store squishy models by the client.
	local deco = folder("UpgradeDecor", mainShop)
	local function view(parent, eye, look)
		marker(parent, "ViewPoint", lookAt(eye, look))
		marker(parent, "Focus", at(look.X, look.Y, look.Z))
	end
	local function plushSpot(parent, model, cf, color, scale)
		local sp = P({ name = "PlushSpot", size = Vector3.new(0.4, 0.4, 0.4), cf = cf, color = color, transparency = 1, collide = false, shadow = false, parent = parent })
		sp:SetAttribute("Model", model)
		sp:SetAttribute("Scale", scale or 0.55)
		return sp
	end
	local faceEast = CFrame.Angles(0, deg(-90), 0) -- model fronts (-Z) turned toward +X
	local faceWest = CFrame.Angles(0, deg(90), 0)
	local faceSouth = CFrame.Angles(0, math.pi, 0)

	-- L2: fairy lights all around + fluffy rug + floor cushions
	local l2 = folder("Level2", deco)
	local bulbCols = { C.lemon, C.pink, C.sky, C.mint, C.lavender }
	local nb = 0
	for i = 0, 29 do -- north wall
		local x = -29 + i * 2
		nb += 1
		P({ name = "FairyLight", size = Vector3.new(0.8, 0.8, 0.8), cf = at(x, fy + 10.4 + math.sin(i * 0.8) * 0.45, zN + 0.7), shape = "Ball", color = bulbCols[1 + (nb % 5)], material = Enum.Material.Neon, collide = false, shadow = false, parent = l2 })
	end
	for _, sx in { -1, 1 } do -- side walls
		for i = 0, 19 do
			local z = -108 + i * 2.1
			nb += 1
			P({ name = "FairyLight", size = Vector3.new(0.8, 0.8, 0.8), cf = at(sx * 31.2, fy + 9.6 + math.sin(i * 0.8) * 0.45, z), shape = "Ball", color = bulbCols[1 + (nb % 5)], material = Enum.Material.Neon, collide = false, shadow = false, parent = l2 })
		end
	end
	P({ name = "LightWire", size = Vector3.new(60, 0.06, 0.06), cf = at(0, fy + 10.4, zN + 0.65), color = C.dark, collide = false, shadow = false, parent = l2 })
	local glow1 = P({ name = "Glow", size = Vector3.new(1, 1, 1), cf = at(-14, fy + 9, -100), transparency = 1, collide = false, shadow = false, parent = l2 })
	light(glow1, rgb(255, 210, 230), 24, 0.8)
	local glow2 = P({ name = "Glow", size = Vector3.new(1, 1, 1), cf = at(14, fy + 9, -100), transparency = 1, collide = false, shadow = false, parent = l2 })
	light(glow2, rgb(255, 230, 200), 24, 0.8)
	local rcf, rsz = vcyl(0, fy + 0.09, -84, 20, 0.12)
	P({ name = "FluffyRug", size = rsz, cf = rcf, shape = "Cylinder", color = rgb(255, 214, 230), material = Enum.Material.SmoothPlastic, collide = false, parent = l2 })
	rcf, rsz = vcyl(0, fy + 0.1, -84, 14, 0.12)
	P({ name = "FluffyRugInner", size = rsz, cf = rcf, shape = "Cylinder", color = rgb(255, 240, 246), material = Enum.Material.SmoothPlastic, collide = false, parent = l2 })
	for k = 0, 3 do
		local a = k / 4 * math.pi * 2 + math.pi / 4
		P({ name = "Cushion", size = Vector3.new(3, 1.1, 3), cf = at(math.cos(a) * 6.5, fy + 0.6, -84 + math.sin(a) * 6.5), shape = "Ball", color = ({ C.lavender, C.mint, C.lemon, C.sky })[k + 1], material = Enum.Material.SmoothPlastic, collide = false, parent = l2 })
	end
	view(l2, Vector3.new(0, fy + 8.5, -70), Vector3.new(0, fy + 6, -100))

	-- L3: plushie gallery shelf (east wall, by the PC) + giant teddy + posters
	local l3 = folder("Level3", deco)
	for row = 0, 2 do
		P({ name = "GalleryShelf", size = Vector3.new(2.6, 0.3, 10), cf = at(30.3, fy + 1.4 + row * 2.6, -101.5), color = C.woodLight, material = Enum.Material.Wood, collide = false, parent = l3 })
	end
	P({ name = "GalleryBack", size = Vector3.new(0.3, 8.2, 10.4), cf = at(31.5, fy + 4.1, -101.5), color = rgb(255, 230, 238), collide = false, parent = l3 })
	local plushModels = { "bear", "bunny", "cat", "chick", "seal", "donut", "bean", "birdie", "strawberry" }
	local plushCols = { rgb(255, 214, 226), rgb(220, 205, 250), rgb(255, 240, 220), rgb(255, 236, 170), rgb(200, 225, 250), rgb(255, 200, 214), rgb(190, 235, 210), rgb(255, 220, 200), rgb(250, 180, 196) }
	for row = 0, 2 do
		for i = 0, 2 do
			local k = row * 3 + i + 1
			plushSpot(l3, plushModels[k], at(30.1, fy + 1.55 + row * 2.6, -104.6 + i * 3.1) * faceWest, plushCols[k], 0.6)
		end
	end
	plushSpot(l3, "teddy", at(-20, fy, -79) * faceSouth * CFrame.Angles(0, deg(-25), 0), rgb(255, 222, 200), 1.9)
	for i = -1, 1 do
		local poster = P({ name = "Poster", size = Vector3.new(0.2, 3.2, 2.4), cf = at(31.3, fy + 10.4, -86 + i * 4), color = ({ C.pinkSoft, C.sky, C.lemon })[i + 2], collide = false, parent = l3 })
		P({ name = "PosterHeart", size = Vector3.new(0.1, 1.2, 1.2), cf = poster.CFrame * CFrame.new(-0.12, 0.2, 0), shape = "Ball", color = ({ C.pinkHot, C.lavender, C.peach })[i + 2], collide = false, parent = l3 })
	end
	view(l3, Vector3.new(14, fy + 6.5, -88), Vector3.new(30.3, fy + 4, -101.5))

	-- L4: sakura garden room – indoor tree, flower boxes, paper lanterns
	local l4 = folder("Level4", deco)
	local tcf, tsz = vcyl(24, fy + 1, -74, 4.4, 2)
	P({ name = "BigPot", size = tsz, cf = tcf, shape = "Cylinder", color = C.pinkSoft, collide = false, parent = l4 })
	placeNature(l4, "sakura", 24, fy + 2, -74, 0.62, 20)
	for _, sx in { -1, 1 } do
		for i = 0, 1 do
			local bx3 = sx * (14 + i * 9)
			P({ name = "FlowerBox", size = Vector3.new(6, 1.2, 1.6), cf = at(bx3, fy + 0.6, -67.6), color = C.woodLight, material = Enum.Material.Wood, collide = false, parent = l4 })
			for f = 0, 4 do
				P({ name = "Flower", size = Vector3.new(0.8, 0.8, 0.8), cf = at(bx3 - 2.2 + f * 1.1, fy + 1.5, -67.6), shape = "Ball", color = ({ C.pinkHot, C.white, C.lemon, C.lavender, C.peach })[f + 1], collide = false, parent = l4 })
			end
		end
	end
	for k = 0, 3 do
		local lx = -18 + k * 12
		P({ name = "LanternCord", size = Vector3.new(0.1, 3, 0.1), cf = at(lx, fy + 14.5, -80), color = C.dark, collide = false, parent = l4 })
		P({ name = "PaperLantern", size = Vector3.new(1.8, 2.3, 1.8), cf = at(lx, fy + 12.2, -80), shape = "Ball", color = rgb(255, 150, 170), material = Enum.Material.Neon, collide = false, parent = l4 })
	end
	view(l4, Vector3.new(6, fy + 7, -88), Vector3.new(22, fy + 5, -74))

	-- L5: dream studio – neon sign, balloons, checkered floor and a display podium
	local l5 = folder("Level5", deco)
	local neon = P({ name = "NeonSign", size = Vector3.new(16, 2.2, 0.2), cf = at(0, fy + 14.8, zN + 0.35), color = C.pinkHot, material = Enum.Material.Neon, collide = false, parent = l5 })
	sign(l5, neon, Enum.NormalId.Back, "✦ Dream Studio ✦", C.white)
	for gx = 0, 5 do
		for gz = 0, 5 do
			P({ name = "FloorTile", size = Vector3.new(3, 0.06, 3), cf = at(-7.5 + gx * 3, fy + 0.04, -91.5 + gz * 3), color = ((gx + gz) % 2 == 0) and rgb(255, 214, 230) or C.white, collide = false, shadow = false, parent = l5 })
		end
	end
	local pcf2, psz2 = vcyl(0, fy + 0.8, -84, 5, 1.6)
	P({ name = "Podium", size = psz2, cf = pcf2, shape = "Cylinder", color = C.white, material = Enum.Material.Marble, collide = false, parent = l5 })
	pcf2, psz2 = vcyl(0, fy + 1.65, -84, 5.4, 0.2)
	P({ name = "PodiumRim", size = psz2, cf = pcf2, shape = "Cylinder", color = rgb(255, 205, 80), material = Enum.Material.Metal, collide = false, parent = l5 })
	plushSpot(l5, "mochi", at(0, fy + 1.75, -84) * faceSouth, rgb(255, 200, 220), 1.3)
	local sparkle = P({ name = "PodiumSparkle", size = Vector3.new(0.4, 0.4, 0.4), cf = at(0, fy + 3.5, -84), transparency = 1, collide = false, shadow = false, parent = l5 })
	local satt = Instance.new("Attachment")
	satt.Parent = sparkle
	local spe = Instance.new("ParticleEmitter")
	spe.Rate = 5
	spe.Lifetime = NumberRange.new(1, 1.6)
	spe.Speed = NumberRange.new(0.6, 1.2)
	spe.SpreadAngle = Vector2.new(180, 180)
	spe.Size = NumberSequence.new(0.25)
	spe.LightEmission = 0.8
	spe.Color = ColorSequence.new(rgb(255, 240, 200), rgb(255, 190, 230))
	spe.Parent = satt
	for i = 0, 3 do
		local bxp = ({ -10, 10, -10, 10 })[i + 1]
		local bzp = ({ -96, -96, -74, -74 })[i + 1]
		P({ name = "BalloonString", size = Vector3.new(0.06, 4, 0.06), cf = at(bxp, fy + 2, bzp), color = C.white, collide = false, parent = l5 })
		for j = 0, 2 do
			P({ name = "Balloon", size = Vector3.new(1.5, 1.8, 1.5), cf = at(bxp + (j - 1) * 0.9, fy + 4.6 + (j % 2) * 0.6, bzp + (j - 1) * 0.3), shape = "Ball", color = ({ C.pink, C.lavender, C.sky, C.mint, C.lemon, C.peach })[1 + ((i + j) % 6)], reflectance = 0.15, collide = false, parent = l5 })
		end
	end
	view(l5, Vector3.new(0, fy + 8, -66.5), Vector3.new(0, fy + 3, -88))

	-- Heart shelf, the customer, the front door and a supplies prompt.
	local shelf = folder("PlayerShelf", mainShop)
	P({ name = "ShelfBack", size = Vector3.new(8.4, 5.2, 0.4), cf = at(22, fy + 3.4, -74.2), color = C.woodLight, material = Enum.Material.Wood, parent = shelf })
	for row = 0, 1 do
		P({ name = "ShelfBoard", size = Vector3.new(8, 0.28, 1.8), cf = at(22, fy + 1.7 + row * 2.2, -74.8), color = C.woodMid, material = Enum.Material.Wood, parent = shelf })
		for col = 0, 2 do
			marker(shelf, "Slot" .. tostring(row * 3 + col + 1), at(22 - 2.4 + col * 2.4, fy + 2.05 + row * 2.2, -74.8))
		end
	end
	local shelfPrompt = marker(shelf, "Prompt", at(22, fy + 2.2, -72.2))
	prompt(shelfPrompt, "ShelfPrompt", "Shelf", "Your squishies", 8)
	marker(mainShop, "CustomerPoint", lookAt(Vector3.new(10, fy + 0.2, -100), Vector3.new(16, fy + 1, -106)))
	local doorSpawn = marker(mainShop, "SpawnPoint", lookAt(Vector3.new(0, fy + 0.2, -58), Vector3.new(0, fy + 1, -88)))
	prompt(doorSpawn, "NamePrompt", "Name your shop", "Sign", 14)
	local supply = marker(mainShop, "SupplyPoint", at(-10, fy + 3, -70))
	prompt(supply, "ShopPrompt", "Open Shop", "Supplies", 10)
end

-- Ten shops: five on the west side of the road (door faces east) and five on the east.
do
	local plots = folder("Plots", Map)
	local signBoard = mainShop:FindFirstChild("SignBoard", true)
	local signText = signBoard and signBoard:FindFirstChildWhichIsA("TextLabel", true)
	if signText then
		signText.Name = "StoreName"
	end
	local templateShell = mainShop:FindFirstChild("Shell")
	local templateFloor = templateShell and templateShell:FindFirstChild("Floor")
	local function placePlot(index: number, x: number, z: number, yawDeg: number)
		local clone = mainShop:Clone()
		clone.Name = "Plot" .. tostring(index)
		clone:SetAttribute("PlotIndex", index)
		clone.Parent = plots
		local cloneShell = clone:FindFirstChild("Shell")
		local floor = cloneShell and cloneShell:FindFirstChild("Floor")
		if not (templateFloor and floor) then
			return
		end
		local origin = templateFloor.CFrame
		local target = CFrame.new(x, -0.1, z) * CFrame.Angles(0, math.rad(yawDeg), 0)
		for _, d in clone:GetDescendants() do
			if d:IsA("BasePart") then
				d.CFrame = target * origin:ToObjectSpace(d.CFrame)
			end
		end
	end
	for i, z in SHOP_Z do
		placePlot(i, -SHOP_X, z, 90)
		placePlot(i + 5, SHOP_X, z, -90)
	end
	mainShop:Destroy()
end

------------------------------------------------------------------------------
-- 2. CAFÉ (west) – rest area with seats
------------------------------------------------------------------------------
local cafe = building(Map, {
	name = "Cafe",
	cx = -84,
	cz = 0,
	floorY = 1.2,
	w = 34,
	d = 30,
	h = 13,
	door = "E",
	doorWidth = 8,
	wallColor = rgb(250, 220, 206),
	signText = "Café Mochi",
})
do
	local fy = 1.2
	local inside = folder("Interior", cafe)
	P({ name = "Counter", size = Vector3.new(4, 3.4, 16), cf = at(-96, fy + 1.7, 0), color = C.woodLight, material = Enum.Material.Wood, parent = inside })
	P({ name = "CounterTop", size = Vector3.new(4.6, 0.4, 16.6), cf = at(-96, fy + 3.6, 0), color = C.pinkSoft, parent = inside })
	for i = 0, 1 do
		local ccf, csz = vcyl(-96, fy + 4.4, -6 + i * 2, 1.2, 1.2)
		P({ name = "Cake", size = csz, cf = ccf, shape = "Cylinder", color = ({ C.pink, C.cream, C.lavender, C.lemon, C.mint })[i + 1], parent = inside })
		P({ name = "Strawberry", size = Vector3.new(0.5, 0.55, 0.5), cf = at(-96, fy + 5.2, -6 + i * 2), shape = "Ball", color = rgb(240, 90, 110), parent = inside })
	end
	local menu = P({ name = "MenuBoard", size = Vector3.new(0.3, 4, 8), cf = at(-100.4, fy + 8, 0), color = C.woodDark, parent = inside })
	sign(inside, menu, Enum.NormalId.Right, "Free Mochi & Matcha ♡", C.cream)
	-- snack counter: the server places free Creator Store café models on the
	-- DisplaySpots and hands out a mochi + matcha tea from the prompt
	local snack = folder("SnackCounter", cafe)
	local spots = folder("DisplaySpots", snack)
	local faceE = CFrame.Angles(0, deg(-90), 0)
	local function spot(model, folderName, z, scale)
		local sp = P({ name = "Spot", size = Vector3.new(0.4, 0.4, 0.4), cf = at(-96, fy + 3.8, z) * faceE, transparency = 1, collide = false, shadow = false, parent = spots })
		sp:SetAttribute("Model", model)
		sp:SetAttribute("Folder", folderName)
		sp:SetAttribute("Scale", scale)
	end
	spot("cafeset", "Tools", 4.2, 0.9)
	spot("teacup", "Tools", 1.6, 0.9)
	spot("teacup", "Tools", 0.4, 0.9)
	spot("dango", "Squishies", -1.6, 0.5)
	local pp = marker(snack, "PromptPoint", at(-93, fy + 3, 2.5))
	local cp = prompt(pp, "CafePrompt", "Take mochi & tea", "Café Mochi", 10)
	cp.HoldDuration = 0.3
	for _, t in { { -84, -7 }, { -84, 7 }, { -76, 0 } } do
		local tcf, tsz = vcyl(t[1], fy + 2.4, t[2], 4, 0.4)
		P({ name = "Table", size = tsz, cf = tcf, shape = "Cylinder", color = C.woodLight, material = Enum.Material.Wood, parent = inside })
		tcf, tsz = vcyl(t[1], fy + 1.2, t[2], 0.5, 2.4)
		P({ name = "TableLeg", size = tsz, cf = tcf, shape = "Cylinder", color = C.woodMid, parent = inside })
		P({ name = "TeaCup", size = Vector3.new(0.6, 0.5, 0.6), cf = at(t[1], fy + 2.85, t[2]), color = C.white, parent = inside })
		for _, off in { { -3, 0 }, { 3, 0 } } do
			local seat = Instance.new("Seat")
			seat.Name = "Cushion"
			seat.Size = Vector3.new(2.2, 0.8, 2.2)
			seat.CFrame = lookAt(Vector3.new(t[1] + off[1], fy + 0.9, t[2] + off[2]), Vector3.new(t[1], fy + 0.9, t[2]))
			seat.Anchored = true
			seat.Color = C.pink
			seat.Material = Enum.Material.SmoothPlastic
			seat.Parent = inside
		end
	end
	-- outdoor terrace with parasols (south)
	local terrace = folder("Terrace", cafe)
	P({ name = "Deck", size = Vector3.new(30, 0.6, 16), cf = at(-84, 0.3, 24), color = C.woodLight, material = Enum.Material.WoodPlanks, parent = terrace })
	for _, t in { { -92, 22 }, { -78, 26 } } do
		local tcf, tsz = vcyl(t[1], 2.6, t[2], 4, 0.3)
		P({ name = "Table", size = tsz, cf = tcf, shape = "Cylinder", color = C.white, parent = terrace })
		tcf, tsz = vcyl(t[1], 5, t[2], 0.3, 9)
		P({ name = "ParasolPole", size = tsz, cf = tcf, shape = "Cylinder", color = C.white, parent = terrace })
		for k = 0, 7 do
			local a = k / 8 * math.pi * 2
			P({ name = "ParasolPanel", size = Vector3.new(4.2, 0.2, 2.6), cf = CFrame.new(t[1], 9.2, t[2]) * CFrame.Angles(0, a, 0) * CFrame.new(2, 0, 0) * CFrame.Angles(0, 0, deg(-18)), color = (k % 2 == 0) and C.pink or C.white, material = Enum.Material.SmoothPlastic, collide = false, parent = terrace })
		end
		for _, off in { -3, 3 } do
			local seat = Instance.new("Seat")
			seat.Name = "TerraceChair"
			seat.Size = Vector3.new(2, 0.6, 2)
			seat.CFrame = lookAt(Vector3.new(t[1] + off, 1.6, t[2]), Vector3.new(t[1], 1.6, t[2]))
			seat.Anchored = true
			seat.Color = C.woodLight
			seat.Material = Enum.Material.Wood
			seat.Parent = terrace
		end
	end
	fenceRun(terrace, -99, 32, -69, 32, 0.6)

	-- Seller, donation jar and the board of top donators.
	local seller = folder("Seller", cafe)
	local sellerCf = at(-101, fy + 2.6, 0)
	P({ name = "Body", size = Vector3.new(1.7, 1.6, 1.3), cf = sellerCf, shape = "Ball", color = rgb(255, 214, 226), collide = false, parent = seller })
	local head = P({ name = "Head", size = Vector3.new(1.4, 1.3, 1.25), cf = sellerCf * CFrame.new(0, 1.5, 0), shape = "Ball", color = rgb(255, 232, 220), collide = false, parent = seller })
	for _, side in { -1, 1 } do
		P({ name = "Ear", size = Vector3.new(0.42, 0.42, 0.3), cf = head.CFrame * CFrame.new(side * 0.5, 0.55, 0), shape = "Ball", color = rgb(255, 232, 220), collide = false, parent = seller })
		P({ name = "Eye", size = Vector3.new(0.16, 0.18, 0.08), cf = head.CFrame * CFrame.new(side * 0.22, 0.06, -0.58), shape = "Ball", color = C.dark, collide = false, parent = seller })
	end
	local talk = Instance.new("BillboardGui")
	talk.Name = "Dialogue"
	talk.Size = UDim2.fromOffset(220, 70)
	talk.StudsOffset = Vector3.new(0, 2.2, 0)
	talk.AlwaysOnTop = false
	talk.MaxDistance = 36
	talk.Parent = head
	local line = Instance.new("TextLabel")
	line.Name = "Line"
	line.Size = UDim2.fromScale(1, 1)
	line.BackgroundTransparency = 0.15
	line.BackgroundColor3 = C.cream
	line.Text = "Stay as long as you want."
	line.TextScaled = true
	line.TextWrapped = true
	line.FontFace = FREDOKA
	line.TextColor3 = C.dark
	line.Parent = talk
	local jar = P({ name = "DonationJar", size = Vector3.new(1.3, 1.6, 1.3), cf = at(-94.2, fy + 4.5, 6), shape = "Ball", color = rgb(255, 236, 210), material = Enum.Material.Glass, transparency = 0.25, parent = cafe })
	local letter = P({ name = "Letter", size = Vector3.new(1.1, 0.08, 0.8), cf = at(-94.2, fy + 5.35, 6), color = C.cream, parent = cafe })
	sign(cafe, letter, Enum.NormalId.Top, "Help our little store", C.pinkHot)
	local jarPrompt = marker(cafe, "JarPrompt", at(-93, fy + 4.2, 6))
	prompt(jarPrompt, "DonatePrompt", "Donate R$15", "Help our little store", 8)
	local donor = P({ name = "DonorBoard", size = Vector3.new(0.3, 4.5, 6), cf = at(-100.6, fy + 7, 8), color = C.woodDark, parent = cafe })
	local donorGui = sign(cafe, donor, Enum.NormalId.Right, "Top donators\nBe the first to help ♡", C.cream)
	local donorLabel = donorGui:FindFirstChildWhichIsA("TextLabel")
	if donorLabel then
		donorLabel.Name = "DonorList"
		donorLabel.TextWrapped = true
		donorLabel.TextYAlignment = Enum.TextYAlignment.Top
	end
end

------------------------------------------------------------------------------
-- 4. GACHA / REWARDS (south-east) – free daily gift + premium kiosk
------------------------------------------------------------------------------
local gacha = building(Map, {
	name = "Gacha",
	cx = 64,
	cz = 64,
	floorY = 1.2,
	w = 26,
	d = 24,
	h = 12,
	door = "W",
	doorWidth = 8,
	wallColor = rgb(252, 214, 230),
	signText = "Rewards ♡",
	windows = false,
})
do
	local fy = 1.2
	local machine = folder("GiftMachine", gacha)
	P({ name = "MachineBase", size = Vector3.new(5, 4, 5), cf = at(70, fy + 2, 58), color = C.pinkHot, parent = machine })
	P({ name = "Globe", size = Vector3.new(5.4, 5.4, 5.4), cf = at(70, fy + 6.6, 58), shape = "Ball", color = rgb(240, 248, 255), material = Enum.Material.Glass, transparency = 0.45, parent = machine })
	for i = 1, 14 do
		P({ name = "Capsule", size = Vector3.new(1.1, 1.1, 1.1), cf = at(70 + rr(-1.6, 1.6), fy + 5.2 + rr(0, 2.2), 58 + rr(-1.6, 1.6)), shape = "Ball", color = ({ C.pink, C.lavender, C.mint, C.lemon, C.sky })[1 + (i % 5)], parent = machine })
	end
	P({ name = "Knob", size = Vector3.new(0.6, 1.4, 1.4), cf = at(67.4, fy + 2.4, 58), shape = "Cylinder", color = C.white, parent = machine })
	local pp = marker(machine, "Prompt", at(66, fy + 3, 58))
	prompt(pp, "GiftPrompt", "Daily Gift", "Gift Machine", 10)
	local kiosk = folder("PremiumKiosk", gacha)
	P({ name = "Kiosk", size = Vector3.new(4, 5, 6), cf = at(72, fy + 2.5, 70), color = C.lavender, parent = kiosk })
	local ks = P({ name = "KioskScreen", size = Vector3.new(0.2, 3, 4.6), cf = at(69.9, fy + 4.2, 70), color = C.white, material = Enum.Material.Neon, parent = kiosk })
	sign(kiosk, ks, Enum.NormalId.Left, "✦ Premium Packs ✦", C.lavender, C.white)
	local kp = marker(kiosk, "Prompt", at(68, fy + 3, 70))
	prompt(kp, "PremiumPrompt", "Browse Packs", "Premium Kiosk", 10)
	-- decorative capsule piles
	for i = 1, 10 do
		P({ name = "Capsule", size = Vector3.new(1.4, 1.4, 1.4), cf = at(58 + rr(-3, 3), fy + 0.7, 72 + rr(-2, 2)), shape = "Ball", color = ({ C.pink, C.lavender, C.mint, C.lemon, C.sky })[1 + (i % 5)], parent = gacha })
	end
end

-- Slide the café and the rewards building in beside the square.
local function slide(model, x, z)
	local shell = model:FindFirstChild("Shell")
	local floor = shell and shell:FindFirstChild("Floor")
	if not floor then
		return
	end
	local dx = x - floor.CFrame.Position.X
	local dz = z - floor.CFrame.Position.Z
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CFrame = d.CFrame + Vector3.new(dx, 0, dz)
		end
	end
end
slide(cafe, CAFE_X, CAFE_Z)
slide(gacha, REWARD_X, REWARD_Z)

------------------------------------------------------------------------------
-- write
------------------------------------------------------------------------------
-- Only the ground, floors, walls and the sky-climb pads can bump the player
-- or the camera. Foundations, posts, path stones and little props used to
-- overlap those and trip people.
local SOLID = {
	Ground = true,
	Floor = true,
	Wall = true,
	Wainscot = true,
	Lintel = true,
	ObbyStep = true,
	ObbyStart = true,
	ObbyTop = true,
	BoundaryWall = true,
	FenceSolid = true,
}
local FURNITURE = {
	BenchTop = true,
	DeskTop = true,
	Counter = true,
	CounterTop = true,
	KioskBase = true,
	FountainBasin = true,
	BenchSeat = true,
	TerraceChair = true,
	Cushion = true,
	ViewPlatform = true,
}
for _, d in Map:GetDescendants() do
	if d:IsA("BasePart") then
		if SOLID[d.Name] then
			d.CanCollide = true
			d.CanQuery = d.Name ~= "FenceSolid"
			if d.Name == "FenceSolid" then
				d.Transparency = 1
			end
		elseif FURNITURE[d.Name] then
			d.CanCollide = true
			d.CanQuery = false
		else
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
		if d.Name == "BoostPad" then
			d.CanTouch = true
			d.CanCollide = false
			d.Transparency = 1
		end
	end
end
-- The top of the climb still has to notice the player.
local obbyTop = Map:FindFirstChild("ObbyTop", true)
if obbyTop and obbyTop:IsA("BasePart") then
	obbyTop.CanTouch = true
end

------------------------------------------------------------------------------
-- Archive the full island, then leave one shop on a small pad.
-- Gameplay lookups on Plot1 keep their names. Everything else is saved under
-- assets/map_library/ as kind_n models with kind_n_Role parts.
------------------------------------------------------------------------------
local PROTECT = {
	Workbench = true,
	StandPoint = true,
	WorkArea = true,
	CameraPoint = true,
	PromptPoint = true,
	PCDesk = true,
	InteractPoint = true,
	PlayerShelf = true,
	CustomerPoint = true,
	SpawnPoint = true,
	SupplyPoint = true,
	SignBoard = true,
	StoreName = true,
	NamePrompt = true,
	ShelfPrompt = true,
	ShopPrompt = true,
	PCPrompt = true,
	BenchPrompt = true,
	TakePrompt = true,
}
for slot = 1, 6 do
	PROTECT["Slot" .. slot] = true
end

local KIND_FROM = {
	StoneLantern = "lantern",
	LampPost = "lamp",
	Fence = "fence",
	Pond = "pond",
	Bridge = "bridge",
	Torii = "torii",
	Road = "road",
	Lane = "lane",
	Cafe = "cafe",
	Gacha = "gacha",
	Obby = "obby",
	Ground = "ground",
	Cliff = "cliff",
	RockChunk = "rockchunk",
	Moss = "lip",
	Plaza = "plaza",
	Entrance = "entrance",
	Boundary = "boundary",
	Island = "island",
	Table = "table",
	BenchTop = "bench",
}

local function kindOf(name: string): string
	local prefixed = string.match(name, "^(%a+)_%d+$")
	if prefixed == "sakura" or prefixed == "bonsai" or prefixed == "bamboo" or prefixed == "bush" or prefixed == "moss" then
		return prefixed
	end
	if string.match(name, "^Plot%d+$") then
		return "shop"
	end
	return KIND_FROM[name] or string.lower(name)
end

local function isNatureName(name: string): boolean
	local k = string.match(name, "^(%a+)_%d+$")
	return k == "sakura" or k == "bonsai" or k == "bamboo" or k == "bush" or k == "moss"
end

local libCounts: { [string]: number } = {}
local function alloc(kind: string): string
	libCounts[kind] = (libCounts[kind] or 0) + 1
	return kind .. "_" .. libCounts[kind]
end

-- World-axis box of every part, including rotated cylinders. The pivot
-- sits on the bottom face, at the center of X and Z.
local function bottomCenter(model): any
	local minX, minY, minZ = math.huge, math.huge, math.huge
	local maxX, maxZ = -math.huge, -math.huge
	local n = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and not string.match(d.Name, "_Pivot$") then
			n += 1
			local cf = d.CFrame
			local s = d.Size
			for _, sx in { -s.X / 2, s.X / 2 } do
				for _, sy in { -s.Y / 2, s.Y / 2 } do
					for _, sz in { -s.Z / 2, s.Z / 2 } do
						local p = cf * Vector3.new(sx, sy, sz)
						if p.X < minX then
							minX = p.X
						end
						if p.Y < minY then
							minY = p.Y
						end
						if p.Z < minZ then
							minZ = p.Z
						end
						if p.X > maxX then
							maxX = p.X
						end
						if p.Z > maxZ then
							maxZ = p.Z
						end
					end
				end
			end
		end
	end
	if n == 0 then
		return Vector3.zero
	end
	return Vector3.new((minX + maxX) / 2, minY, (minZ + maxZ) / 2)
end

-- Pivot sits on the bottom center with no rotation, so the move handles
-- match world X, Y and Z. Part rotations stay as they were built.
-- Lune does not write Model.WorldPivot into the rbxm, so an invisible
-- PrimaryPart records that same CFrame.
local function setIdentityPivot(model)
	local bottom = bottomCenter(model)
	local pivot = Instance.new("Part")
	pivot.Name = model.Name .. "_Pivot"
	pivot.Size = Vector3.new(0.4, 0.4, 0.4)
	pivot.Anchored = true
	pivot.CanCollide = false
	pivot.CanQuery = false
	pivot.CanTouch = false
	pivot.Transparency = 1
	pivot.CastShadow = false
	pivot.CFrame = CFrame.new(bottom)
	pivot.Parent = model
	model.PrimaryPart = pivot
	pcall(function()
		model.WorldPivot = CFrame.new(bottom)
	end)
end

local function renameContents(model, modelName: string, protect: boolean)
	local used: { [string]: number } = {}
	local pending = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Model") then
			table.insert(pending, d)
		end
	end
	for _, d in pending do
		if protect and PROTECT[d.Name] then
			continue
		end
		local role = d.Name
		local n = (used[role] or 0) + 1
		used[role] = n
		d.Name = modelName .. "_" .. role .. (n > 1 and ("_" .. n) or "")
	end
end

local function finishArchived(model, kind: string)
	local name = alloc(kind)
	model.Name = name
	renameContents(model, name, false)
	setIdentityPivot(model)
	return model
end

local function wrapLooseParts(container)
	local loose = {}
	for _, ch in container:GetChildren() do
		if ch:IsA("BasePart") then
			table.insert(loose, ch)
		end
	end
	for _, part in loose do
		local wrap = Instance.new("Model")
		wrap.Name = part.Name
		wrap.Parent = container
		part.Parent = wrap
	end
end

local FURNITURE_NEAR = {
	TableLeg = true,
	TeaCup = true,
	ParasolPole = true,
	ParasolPanel = true,
	Cushion = true,
	TerraceChair = true,
	BenchSeat = true,
}

local function extractFurniture(host, furnitureFolder)
	local anchors = {}
	for _, d in host:GetDescendants() do
		if d:IsA("BasePart") and (d.Name == "Table" or d.Name == "BenchTop") then
			table.insert(anchors, d)
		end
	end
	local claimed = {}
	for _, anchor in anchors do
		if claimed[anchor] then
			continue
		end
		local piece = Instance.new("Model")
		piece.Name = anchor.Name
		piece.Parent = furnitureFolder
		local origin = anchor.CFrame.Position
		anchor.Parent = piece
		claimed[anchor] = true
		local nearby = {}
		for _, d in host:GetDescendants() do
			if d:IsA("BasePart") and not claimed[d] and FURNITURE_NEAR[d.Name] then
				if (d.CFrame.Position - origin).Magnitude < 8 then
					table.insert(nearby, d)
				end
			end
		end
		for _, d in nearby do
			claimed[d] = true
			d.Parent = piece
		end
		finishArchived(piece, kindOf(anchor.Name))
	end
end

local library = Instance.new("Folder")
library.Name = "MapLibrary"
local buckets = {}
local function bucket(groupName: string)
	local found = buckets[groupName]
	if not found then
		found = Instance.new("Folder")
		found.Name = groupName
		found.Parent = library
		buckets[groupName] = found
	end
	return found
end

local function pullNature(container, natureBucket)
	local moved = {}
	for _, ch in container:GetChildren() do
		if ch:IsA("Model") and isNatureName(ch.Name) then
			table.insert(moved, ch)
		end
	end
	for _, ch in moved do
		ch.Parent = natureBucket
	end
end

local natureBucket = bucket("Nature")
local function archiveModel(model, groupName: string)
	model.Parent = bucket(groupName)
	finishArchived(model, kindOf(model.Name))
end

-- Nature props scattered on the lawn, plus the plaza planter flora.
local natureFolder = Map:FindFirstChild("Nature")
if natureFolder then
	for _, ch in natureFolder:GetChildren() do
		ch.Parent = natureBucket
	end
	natureFolder:Destroy()
end
local plaza = Map:FindFirstChild("Plaza")
if plaza then
	pullNature(plaza, natureBucket)
	wrapLooseParts(plaza)
	for _, ch in plaza:GetChildren() do
		if isNatureName(ch.Name) then
			ch.Parent = natureBucket
		elseif ch.Name == "LampPost" then
			archiveModel(ch, "Decor")
		else
			archiveModel(ch, "Decor")
		end
	end
	plaza:Destroy()
end
for _, ch in natureBucket:GetChildren() do
	finishArchived(ch, kindOf(ch.Name))
end

local buildings = bucket("Buildings")
local roads = bucket("Roads")
local minigames = bucket("Minigames")
local decor = bucket("Decor")
local furniture = bucket("Furniture")

local plots = Map:FindFirstChild("Plots")
local keptPlot = plots and plots:FindFirstChild("Plot1")
if plots then
	for _, plot in plots:GetChildren() do
		if plot ~= keptPlot and plot:IsA("Model") then
			extractFurniture(plot, furniture)
			plot.Parent = buildings
			finishArchived(plot, "shop")
		end
	end
end

for _, name in { "Cafe", "Gacha" } do
	local model = Map:FindFirstChild(name)
	if model then
		extractFurniture(model, furniture)
		model.Parent = buildings
		finishArchived(model, kindOf(name))
	end
end

local paths = Map:FindFirstChild("Paths")
if paths then
	for _, ch in paths:GetChildren() do
		if ch:IsA("Model") then
			archiveModel(ch, "Roads")
		end
	end
	paths:Destroy()
end
local boostsFolder = Map:FindFirstChild("Boosts")
if boostsFolder then
	for _, ch in boostsFolder:GetChildren() do
		if ch:IsA("Model") then
			archiveModel(ch, "Roads")
		end
	end
	boostsFolder:Destroy()
end

local obbyFolder = Map:FindFirstChild("Obby")
if obbyFolder then
	obbyFolder.Parent = minigames
	finishArchived(obbyFolder, "obby")
end

for _, name in { "Island", "Entrance", "Water", "Fences", "Boundary" } do
	local container = Map:FindFirstChild(name)
	if container then
		wrapLooseParts(container)
		pullNature(container, natureBucket)
		for _, ch in container:GetChildren() do
			if ch:IsA("Model") then
				local group = isNatureName(ch.Name) and "Nature" or "Decor"
				if group == "Nature" then
					ch.Parent = natureBucket
					finishArchived(ch, kindOf(ch.Name))
				else
					archiveModel(ch, "Decor")
				end
			end
		end
		container:Destroy()
	end
end

-- One grass pad and Plot1, with the shop door marker at the world origin.
if keptPlot then
	local spawn = keptPlot:FindFirstChild("SpawnPoint", true)
	if spawn and spawn:IsA("BasePart") then
		local delta = Vector3.new(0, 0, 0) - spawn.CFrame.Position
		for _, d in keptPlot:GetDescendants() do
			if d:IsA("BasePart") then
				d.CFrame = d.CFrame + delta
			end
		end
	end
	-- Decorations leave the live shop after the move, so dropping them back
	-- in lines up with this Plot1. Workbench, PC desk, shelf and markers stay.
	local interiorLib = bucket("Interior")
	local function archiveInterior(model, kind: string)
		model.Parent = interiorLib
		finishArchived(model, kind)
	end
	local function takeModel(parent, name: string, kind: string)
		local model = parent:FindFirstChild(name)
		if model and model:IsA("Model") then
			archiveInterior(model, kind)
		end
	end
	local function collectDirect(parent, names: { [string]: boolean })
		local parts = {}
		for _, ch in parent:GetChildren() do
			if ch:IsA("BasePart") and names[ch.Name] then
				table.insert(parts, ch)
			end
		end
		return parts
	end
	local function packDirect(parent, names: { [string]: boolean }, kind: string)
		local parts = collectDirect(parent, names)
		if #parts == 0 then
			return
		end
		local piece = Instance.new("Model")
		piece.Name = kind
		piece.Parent = interiorLib
		for _, part in parts do
			part.Parent = piece
		end
		finishArchived(piece, kind)
	end
	local function packPairs(anchors, partners, kind: string)
		local used = {}
		for _, anchor in anchors do
			local best = nil
			local bestD = math.huge
			for _, partner in partners do
				if not used[partner] then
					local dist = (partner.CFrame.Position - anchor.CFrame.Position).Magnitude
					if dist < bestD then
						best = partner
						bestD = dist
					end
				end
			end
			local piece = Instance.new("Model")
			piece.Name = kind
			piece.Parent = interiorLib
			anchor.Parent = piece
			if best then
				used[best] = true
				best.Parent = piece
			end
			finishArchived(piece, kind)
		end
	end

	local interior = keptPlot:FindFirstChild("Interior")
	if interior then
		takeModel(interior, "SakuraWindow", "window")
		takeModel(interior, "ShippingCorner", "shipping")
		packDirect(interior, {
			BearRug = true,
			BearRugEar = true,
			BearRugEye = true,
			BearRugSnout = true,
		}, "bearrug")
		packDirect(interior, { Wallpaper = true }, "wallpaper")
		packDirect(interior, { Fridge = true, FridgeLine = true }, "fridge")
		packDirect(interior, { Shelf = true, StorageBox = true }, "storage")
		packDirect(interior, { DisplayShelf = true, DisplaySquishy = true }, "display")
		packPairs(
			collectDirect(interior, { Pot = true }),
			collectDirect(interior, { Monstera = true }),
			"plant"
		)
		if #interior:GetChildren() == 0 then
			interior:Destroy()
		else
			local left = {}
			for _, ch in interior:GetChildren() do
				table.insert(left, ch.ClassName .. " " .. ch.Name)
			end
			print("interior leftovers: " .. table.concat(left, ", "))
		end
	end

	local deco = keptPlot:FindFirstChild("UpgradeDecor")
	if deco then
		takeModel(deco, "Level2", "fairylight")
		takeModel(deco, "Level3", "gallery")
		takeModel(deco, "Level4", "garden")
		takeModel(deco, "Level5", "studio")
		if #deco:GetChildren() == 0 then
			deco:Destroy()
		else
			local left = {}
			for _, ch in deco:GetChildren() do
				table.insert(left, ch.ClassName .. " " .. ch.Name)
			end
			print("upgrade leftovers: " .. table.concat(left, ", "))
		end
	end

	packPairs(
		collectDirect(keptPlot, { Cord = true }),
		collectDirect(keptPlot, { PaperLamp = true }),
		"ceilinglamp"
	)

	renameContents(keptPlot, "Plot1", true)
	setIdentityPivot(keptPlot)
end
P({
	name = "Ground",
	size = Vector3.new(120, 2, 120),
	cf = CFrame.new(0, -1, 0),
	color = C.grass,
	material = Enum.Material.Grass,
	parent = Map,
})

if not fs.isDir("assets/map_library") then
	fs.writeDir("assets/map_library")
end
local readme = {
	"Squishy Dream map library",
	"Insert any of these models back into Workspace when you want them.",
	"Each model is kind_n. Each part is kind_n_Role.",
	"kind_n_Pivot is an invisible part at the bottom center, rotation 0,0,0 (world X Y Z).",
	"",
}
local groupOrder = { "Nature", "Buildings", "Roads", "Furniture", "Minigames", "Interior", "Decor" }
for _, groupName in groupOrder do
	local group = buckets[groupName]
	local names = {}
	if group then
		for _, ch in group:GetChildren() do
			table.insert(names, ch.Name)
		end
		table.sort(names)
		local file = "assets/map_library/" .. groupName .. ".rbxm"
		fs.writeFile(file, roblox.serializeModel({ group }))
		table.insert(readme, groupName .. ".rbxm (" .. #names .. ")")
		for _, n in names do
			table.insert(readme, "  " .. n)
		end
		table.insert(readme, "")
		print(string.format("library %s: %d models", groupName, #names))
	end
end
fs.writeFile("assets/map_library/README.txt", table.concat(readme, "\n"))

local out = roblox.serializeModel({ Map })
fs.writeFile("assets/Map.rbxm", out)
print(string.format("Map written: %d parts, %d bytes", partCount, #out))

-- optional JSON dump for offline preview renders (tools/render_preview.py)
if process == nil then
	local ok, proc = pcall(require, "@lune/process")
	if ok and table.find(proc.args, "--dump") then
		local serde = require("@lune/serde")
		local list = {}
		for _, d in Map:GetDescendants() do
			if d:IsA("BasePart") then
				local cf = d.CFrame
				local rx, ry, rz = cf.XVector, cf.YVector, cf.ZVector
				local shape = "Block"
				if d:IsA("WedgePart") then
					shape = "Wedge"
				elseif d:IsA("Part") then
					shape = d.Shape.Name
					if d:FindFirstChildOfClass("SpecialMesh") then
						shape = "Ball"
					end
				end
				table.insert(list, {
					n = d.Name,
					p = { cf.Position.X, cf.Position.Y, cf.Position.Z },
					r = { rx.X, rx.Y, rx.Z, ry.X, ry.Y, ry.Z, rz.X, rz.Y, rz.Z },
					s = { d.Size.X, d.Size.Y, d.Size.Z },
					c = { d.Color.R, d.Color.G, d.Color.B },
					t = d.Transparency,
					m = d.Material.Name,
					sh = shape,
				})
			end
		end
		fs.writeFile("build/map_parts.json", serde.encode("json", list))
		print("dumped", #list)
	end
end
