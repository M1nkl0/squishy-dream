local RS = game:GetService("ReplicatedStorage")
local lib = RS:FindFirstChild("AssetLibrary_New") or Instance.new("Folder")
lib.Name = "AssetLibrary_New"
lib.Parent = RS
local report = {}
local function folder(n)
	local f = lib:FindFirstChild(n) or Instance.new("Folder")
	f.Name = n
	f.Parent = lib
	return f
end
for _, rootName in { "SD_Squishies", "SD_Tools" } do
	local root = workspace:FindFirstChild(rootName)
	if root then
		local kind = rootName == "SD_Squishies" and "Squishies" or "Tools"
		local rootPivot = root:GetPivot().Position
		table.insert(report, rootName .. " pivot " .. tostring(rootPivot))
		local models = {}
		for _, p in root:GetDescendants() do
			if p:IsA("MeshPart") then
				local bits = string.split(p.Name, "__")
				if #bits >= 5 then
					local mname, role, key, hex, mat = bits[1], bits[2], bits[3], bits[4], bits[5]
					local out = models[mname]
					if not out then
						out = Instance.new("Model")
						out.Name = mname
						models[mname] = out
					end
					local c = Color3.fromHex(hex)
					for _, ch in p:GetChildren() do
						if ch:IsA("SurfaceAppearance") or ch:IsA("Decal") or ch:IsA("Texture") then
							ch:Destroy()
						end
					end
					p.TextureID = ""
					p.Color = c
					p.Material = Enum.Material[mat] or Enum.Material.SmoothPlastic
					p.Anchored = true
					p.CanCollide = false
					p.CanTouch = false
					p.CanQuery = false
					p.Massless = true
					p.CastShadow = (role ~= "Detail")
					pcall(function()
						p.CollisionFidelity = Enum.CollisionFidelity.Box
					end)
					p:SetAttribute("Key", key)
					if role == "Part" then
						p.Name = key
					else
						p.Name = role
						p:SetAttribute("Role", role)
						p:SetAttribute("BaseColor", c)
					end
					p.Parent = out
				end
			end
		end
		for name, out in models do
			local cf, size = out:GetBoundingBox()
			local shift = Vector3.new(cf.X, cf.Y - size.Y / 2, cf.Z)
			if kind == "Tools" then
				shift = rootPivot
			end
			for _, p in out:GetChildren() do
				if p:IsA("BasePart") then
					p.CFrame = p.CFrame - shift
				end
			end
			out.WorldPivot = CFrame.new()
			out:SetAttribute("Source", "SquishyDream custom low-poly (models/sd_models.py)")
			out.Parent = folder(kind)
			local _, s2 = out:GetBoundingBox()
			table.insert(report, string.format("%s/%s %d parts size %.2f,%.2f,%.2f", kind, name, #out:GetChildren(), s2.X, s2.Y, s2.Z))
		end
	end
end
table.sort(report)
print("IMPORTED " .. #report .. "\n" .. table.concat(report, "\n"))
