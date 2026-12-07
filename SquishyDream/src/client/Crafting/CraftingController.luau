--!strict
--[[
	CraftingController
	Runs one crafting session at the workbench, stage by stage:

	  Base   : pick base / texture / colour / scent → measure the base to the
	           line (hold) → tap in colour drops → add a scent drop → pour
	  Mix    : stir in circles (spoon / whisk)
	  Mold   : pick a mold → pour → press (hold) → drag up to demold
	  Trim   : turntable – swipe across each piece of excess silicone that
	           hugs the squishy's edge until it is cut off
	  Coat   : pick a coating → pour while the squishy turns → rub to polish
	  Decorate: face (faceless molds) + topper
	  Finished: squeeze, pick wrapping + ribbon, ship (exact pay shown)

	Free choice: nothing is pre-selected and nothing is blocked. ★ marks what
	the customer wished for. Locked items can be previewed; trying to use one
	shows why it isn't available yet.

	The server is authoritative: each finished stage is reported with
	CompleteStage and only advances when the server agrees. Everything you see
	here is local to this player.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local OrderRules = require(Shared.OrderRules)
local Net = require(Shared.Net)
local SquishyBuilder = require(Shared.SquishyBuilder)

local Client = script.Parent.Parent
local Kit = require(Client.UI.Kit)
local State = require(Client.State)
local Audio = require(Client.Audio)
local CameraController = require(Client.CameraController)
local Pointer = require(Client.Pointer)
local Fx = require(Client.Fx)
local Controls = require(Client.Controls)
local Props = require(script.Parent.Props)
local CraftUI = require(script.Parent.CraftUI)

local T = Kit.Theme
local player = Players.LocalPlayer

local CraftingController = {}

local active = false
local token = 0
local ctx: any = nil
local finishedCallback: ((boolean, number?) -> ())? = nil

function CraftingController.isActive(): boolean
	return active
end

function CraftingController.onFinished(cb: (shipped: boolean, paid: number?) -> ())
	finishedCallback = cb
end

--------------------------------------------------------------------------------
-- helpers
--------------------------------------------------------------------------------
local function cam(): Camera
	return Workspace.CurrentCamera :: Camera
end

local function benchFrame(): CFrame?
	local plot = require(Client.Plot).model()
	local wb = plot and plot:FindFirstChild("Workbench")
	local wa = wb and wb:FindFirstChild("WorkArea") :: BasePart?
	local cp = wb and wb:FindFirstChild("CameraPoint") :: BasePart?
	if not wa or not cp then
		return nil
	end
	local flat = (wa.Position - cp.Position) * Vector3.new(1, 0, 1)
	return CFrame.lookAt(wa.Position, wa.Position + flat.Unit)
end

local SHOTS = {
	Base = { Vector3.new(0, 4.8, 5.6), Vector3.new(0, 0.4, -0.3) },
	Mix = { Vector3.new(0, 2.8, 3.4), Vector3.new(0, 0.5, 0) },
	Mold = { Vector3.new(0, 5.0, 7.4), Vector3.new(0, 1.6, 0) },
	Trim = { Vector3.new(0, 2.2, 3.7), Vector3.new(0, 0.55, 0) },
	Coat = { Vector3.new(0, 3.3, 5.2), Vector3.new(0, 1.3, 0) },
	Demold = { Vector3.new(0, 3.6, 5.2), Vector3.new(0, 0.6, 0) },
	Polish = { Vector3.new(0, 2.3, 3.6), Vector3.new(0, 0.95, 0) },
	Decorate = { Vector3.new(0, 2.3, 3.5), Vector3.new(0, 1.0, 0) },
	Finished = { Vector3.new(0.6, 2.7, 4.8), Vector3.new(0.6, 0.9, 0) },
}

local function shot(name: string, duration: number?)
	local s = SHOTS[name] or SHOTS.Base
	local base: CFrame = ctx.base
	local eye = base:PointToWorldSpace(s[1])
	local look = base:PointToWorldSpace(s[2])
	local d = duration or 0.8
	if not ctx.didFirstShot then
		ctx.didFirstShot = true
		d = 1.3
	end
	CameraController.focus(CFrame.lookAt(eye, look), 55, d, true)
end

local function alive(myToken: number): boolean
	return active and token == myToken and ctx ~= nil and not ctx.cancelled
end

local function waitUntil(myToken: number, cond: () -> boolean): boolean
	while alive(myToken) do
		if cond() then
			return true
		end
		RunService.RenderStepped:Wait()
	end
	return false
end

local function animate(myToken: number, duration: number, fn: (number) -> ()): boolean
	local t0 = os.clock()
	while alive(myToken) do
		local a = math.clamp((os.clock() - t0) / duration, 0, 1)
		fn(a)
		if a >= 1 then
			return true
		end
		RunService.RenderStepped:Wait()
	end
	return false
end

local function ease(a: number): number
	return a * a * (3 - 2 * a)
end

local function screenPoint(world: Vector3): Vector2
	local v = cam():WorldToViewportPoint(world)
	return Vector2.new(v.X, v.Y)
end

local function touchMode(): boolean
	return Pointer.lastInputWasTouch or Pointer.isTouchDevice()
end

-- Hold buttons (PRESS / POUR / …) are only for touch players.
local function showHold(text: string)
	local ui = ctx.ui
	ui.holdButton.Text = text
	ui.holdButton.Visible = touchMode()
end

local function hideHold()
	ctx.ui.holdButton.Visible = false
	Pointer.holdOverride = false
end

-- tap (mouse click, touch tap, Space or hold button) that didn't hit the UI.
-- Event-counted, so even very quick clicks register; one tap per call.
local function tapper(): () -> boolean
	local seen = Pointer.presses
	return function(): boolean
		if Pointer.presses > seen then
			seen += 1
			return true
		end
		return false
	end
end

local function submit(myToken: number, stage: string, payload: any): (boolean, string?)
	for _ = 1, 30 do
		if not alive(myToken) then
			return false, nil
		end
		local r = Net.call("CompleteStage", stage, payload)
		if r.ok then
			ctx.serverStage = r.stage
			if type(r.choices) == "table" then
				ctx.serverChoices = r.choices
			end
			return true, nil
		end
		if r.stage and r.stage ~= stage then
			local si = OrderRules.stageIndex(r.stage)
			local mine = OrderRules.stageIndex(stage) or 0
			if r.stage == OrderRules.FINISHED or (si and si > mine) then
				ctx.serverStage = r.stage
				return true, nil
			end
		end
		if r.err == "Take your time ♡" or r.err == "Slow down a little ♡" or r.err == "Still working on that…" then
			task.wait(0.4)
		elseif r.err == "Connection hiccup – please try again." then
			task.wait(1)
		else
			return false, r.err
		end
	end
	return false, "Couldn't reach the shop – please try again."
end

local function ownedSet(): { [string]: boolean }
	return State.data.owned or {}
end

local function bestTool(slot: string, fallback: string): any
	return Catalog.bestTool(slot, ownedSet()) or Catalog.get("Tools", fallback)
end

local function packNames(): { [string]: string }
	local out = {}
	for _, p in Config.PREMIUM_PACKS do
		out[p.key] = p.name
	end
	return out
end

local function lockReason(cat: string, id: string?): string?
	if not id then
		return nil
	end
	return Catalog.lockReason(ownedSet(), cat, id, packNames())
end

local function lockTag(cat: string, it: any): string?
	if Catalog.isOwned(ownedSet(), cat, it.id) then
		return nil
	end
	if it.premium then
		return "💎 Premium"
	end
	return "🔒 " .. Kit.formatCoins(it.price)
end

-- slider used by the custom colour picker
local function slider(parent: Instance, label: string, gradient: ColorSequence, value: number, order: number, onChange: (number) -> ()): Frame
	local holder = Kit.new("Frame", { Size = UDim2.new(1, 0, 0, 38), BackgroundTransparency = 1, LayoutOrder = order, Parent = parent })
	Kit.text({ Size = UDim2.new(0, 70, 1, 0), Text = label, TextSize = 13, FontFace = Kit.FontBold, TextXAlignment = Enum.TextXAlignment.Left, Parent = holder })
	local track = Kit.new("TextButton", { Text = "", AutoButtonColor = false, Position = UDim2.new(0, 74, 0.5, -9), Size = UDim2.new(1, -84, 0, 18), BackgroundColor3 = T.white, Parent = holder }) :: TextButton
	Kit.corner(9).Parent = track
	Kit.stroke(T.white, 2).Parent = track
	Kit.new("UIGradient", { Color = gradient, Parent = track })
	local knob = Kit.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(value, 0.5), Size = UDim2.fromOffset(22, 22), BackgroundColor3 = T.white, ZIndex = 2, Parent = track })
	Kit.corner(11).Parent = knob
	Kit.stroke(T.pinkHot, 3).Parent = knob
	local dragging = false
	local function update(x: number)
		local a = math.clamp((x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
		knob.Position = UDim2.fromScale(a, 0.5)
		onChange(a)
	end
	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			update(input.Position.X)
		end
	end)
	local c1 = UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			update(input.Position.X)
		end
	end)
	local c2 = UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	holder.Destroying:Connect(function()
		c1:Disconnect()
		c2:Disconnect()
	end)
	return holder
end

local function baseLiquidColor(baseId: string?): Color3
	if baseId == "foam" then
		return Color3.fromRGB(255, 246, 214)
	elseif baseId == "jelly" then
		return Color3.fromRGB(235, 245, 255)
	elseif baseId == "cloudfoam" then
		return Color3.fromRGB(255, 252, 246)
	elseif baseId == "dough" then
		return Color3.fromRGB(255, 240, 228)
	end
	return Color3.fromRGB(250, 248, 244)
end


--[[
	Generic picker. specs = list of sections:
	  { title, cat, items, get(): id?, set(id), wished: id?, swatch: (it)->Color3?, filter: (it)->boolean? }
	Every card is clickable (locked ones preview). onChange() refreshes 3D.
]]
local function renderPicker(title: string, specs: { any }, onChange: () -> (), extra: ((number) -> ())?)
	local ui = ctx.ui
	local built = false
	local function rebuild()
		-- keep the scroll position when a card is clicked (rebuild in place)
		local keep = built and ui.pickerBody.CanvasPosition or Vector2.zero
		built = true
		CraftUI.clearPicker(ui)
		ui.pickerTitle.Text = title
		ui.picker.Visible = true
		local infoText = ""
		for si, spec in specs do
			if spec.note then
				CraftUI.note(ui, spec.note, si * 2)
				continue
			end
			local wishedItem = spec.wished and Catalog.get(spec.cat, spec.wished)
			local heading = spec.title
			if wishedItem then
				heading ..= "   " .. CraftUI.STAR
			end
			local grid = CraftUI.section(ui, heading, si * 2)
			local current = spec.get()
			for i, it in spec.items do
				if spec.filter and not spec.filter(it) then
					continue
				end
				local owned = Catalog.isOwned(ownedSet(), spec.cat, it.id)
				local sel = current == it.id
				local state = owned and (sel and "selected" or "available") or (sel and "lockedSelected" or "locked")
				CraftUI.card(grid, it.name, spec.swatch and spec.swatch(it) or nil, state, lockTag(spec.cat, it), i, function()
					spec.set(it.id)
					Audio.play("UiClick", 0.08)
					onChange()
					rebuild()
				end, spec.wished == it.id)
			end
			if current then
				local it = Catalog.get(spec.cat, current)
				local reason = lockReason(spec.cat, current)
				if reason then
					infoText = "🔒 " .. reason
				elseif it and it.desc then
					infoText = it.name .. ": " .. it.desc
				end
			end
		end
		if extra then
			extra(#specs + 1)
		end
		ui.pickerInfo.Text = infoText ~= "" and infoText or ("Pick anything you like – " .. CraftUI.STAR .. " = " .. tostring(ctx.order.npc) .. "'s wish")
		ui.pickerBody.CanvasPosition = keep
		if keep.Y > 0 then
			task.spawn(function()
				-- the canvas size updates after layout: restore again next frame
				RunService.RenderStepped:Wait()
				if ui.pickerBody.Parent then
					ui.pickerBody.CanvasPosition = keep
				end
			end)
		end
	end
	rebuild()
	return rebuild
end

-- Check selections before using them. Returns true if everything is usable.
local function checkUsable(list: { { cat: string, id: string?, label: string } }): boolean
	for _, e in list do
		if not e.id then
			State.toast("Choose a " .. e.label .. " first ♡")
			return false
		end
		local reason = lockReason(e.cat, e.id)
		if reason then
			State.toast(reason, "warn")
			Audio.play("UiClick", 0, 0.6)
			return false
		end
	end
	return true
end

local function confirmButton(text: string, color: Color3?): () -> boolean
	local ui = ctx.ui
	local pressed = false
	CraftUI.clearActions(ui)
	CraftUI.action(ui, text, color or T.pinkHot, function()
		pressed = true
	end)
	return function(): boolean
		local p = pressed
		pressed = false
		return p
	end
end

-- squishy on the turntable -----------------------------------------------------------
local function squishyCF(): CFrame
	return ctx.base * CFrame.Angles(0, math.pi + (ctx.spin or 0), 0)
end

local function placeSquishy()
	local sq = ctx.squishy
	if not sq then
		return
	end
	local cf = squishyCF()
	SquishyBuilder.place(sq, cf)
	if ctx.flash then
		for _, f in ctx.flash do
			if not f.cut and f.part.Parent then
				f.part.CFrame = cf * f.offset
			end
		end
	end
end

local function buildSquishy(withCoating: boolean, withDecor: boolean): Model
	local ch = ctx.choices
	local sq = SquishyBuilder.build({
		mold = ch.mold or "bear",
		color = ctx.bodyColor or SquishyBuilder.colorFromChoice(ch.color),
		texture = ch.texture,
		base = ch.base,
		coating = withCoating and ch.coating or nil,
		face = withDecor and ch.face or nil,
		topper = withDecor and ch.topper or nil,
	})
	sq.Parent = ctx.folder
	Fx.registerModel(sq)
	return sq
end

local function makeFlash()
	local sq = ctx.squishy
	if not sq then
		return
	end
	local fp = SquishyBuilder.footprint(sq, 0.1, 10)
	local body = SquishyBuilder.bodyParts(sq)[1]
	local material = body and body.Material or Enum.Material.SmoothPlastic
	if material == Enum.Material.Glass then
		material = Enum.Material.SmoothPlastic
	end
	ctx.flash = Props.flash(ctx.folder, fp, ctx.bodyColor, material, 0.09)
	placeSquishy()
end

local function spinTo(myToken: number, target: number, duration: number)
	local from = ctx.spin or 0
	local d = (target - from + math.pi) % (2 * math.pi) - math.pi
	animate(myToken, duration, function(a)
		ctx.spin = from + d * ease(a)
		placeSquishy()
	end)
	ctx.spin = from + d
end

--------------------------------------------------------------------------------
-- STAGE 1: base, texture, colour & scent → measure → drops → scent → pour
--------------------------------------------------------------------------------
local function stageBase(myToken: number): boolean
	local order = ctx.order
	local ui = ctx.ui
	local base: CFrame = ctx.base
	CraftUI.setStage(ui, "Base")
	CraftUI.setInstruction(ui, "Choose a base, texture, colour & scent", "Nothing is picked for you – " .. CraftUI.STAR .. " shows what " .. tostring(order.npc) .. " wished for ♡")
	shot("Base", 0.7)

	local choice = ctx.choices
	choice.base, choice.texture, choice.color, choice.scent = nil, nil, nil, nil

	-- props --------------------------------------------------------------------
	local beaker = Props.beaker(ctx.folder)
	Props.place(beaker, base, CFrame.new(-0.9, 0, 0.0))
	local bowl = Props.bowl(ctx.folder)
	Props.place(bowl, base, CFrame.new(1.0, 0, -0.5))
	ctx.bowl = bowl
	local baseBottle = Props.bottle(ctx.folder, Color3.fromRGB(230, 230, 236))
	local bottleHome = CFrame.new(-2.6, 0, -0.8)
	Props.place(baseBottle, base, bottleHome)
	local pigment = Props.bottle(ctx.folder, Color3.fromRGB(230, 230, 236), true)
	local pigmentHome = CFrame.new(-2.0, 0, 0.9)
	Props.place(pigment, base, pigmentHome)
	local scentBottle = Props.scentBottle(ctx.folder, Color3.fromRGB(240, 240, 245))
	local scentHome = CFrame.new(1.0, 0, 1.3)
	Props.place(scentBottle, base, scentHome)
	-- small preview blob on a saucer: shows colour + texture + base
	local saucer = Props.part(ctx.folder, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.08, 1.1, 1.1), Color = Color3.fromRGB(255, 240, 246) })
	saucer.CFrame = base * CFrame.new(0, 0.04, 1.6) * Props.UPRIGHT
	local blob = Props.part(ctx.folder, { Shape = Enum.PartType.Ball, Size = Vector3.new(0.8, 0.55, 0.8), Color = Color3.fromRGB(240, 238, 240) })
	blob.CFrame = base * CFrame.new(0, 0.33, 1.6)
	blob.Transparency = 0.6

	local function refresh3D()
		local bc = choice.base and baseLiquidColor(choice.base) or Color3.fromRGB(230, 230, 236)
		baseBottle.parts.Band.Color = bc
		local cc = choice.color and SquishyBuilder.colorFromChoice(choice.color) or Color3.fromRGB(230, 230, 236)
		pigment.parts.Band.Color = cc
		local sc = choice.scent and Catalog.get("Scents", choice.scent)
		scentBottle.parts.Body.Color = sc and SquishyBuilder.rgb(sc.rgb) or Color3.fromRGB(240, 240, 245)
		local tex = choice.texture and Catalog.get("Textures", choice.texture)
		blob.Color = choice.color and cc or Color3.fromRGB(240, 238, 240)
		blob.Material = choice.base == "jelly" and Enum.Material.Glass or ((Enum.Material :: any)[tex and tex.material or "SmoothPlastic"] :: Enum.Material)
		blob.Transparency = (choice.color or choice.texture or choice.base) and (choice.base == "jelly" and 0.3 or 0) or 0.6
	end
	refresh3D()

	local customOpen = false
	local rebuild: () -> ()
	rebuild = renderPicker("Base & Colour", {
		{ title = "Base", cat = "Bases", items = Catalog.Bases, wished = order.base, get = function()
			return choice.base
		end, set = function(id)
			choice.base = id
		end, swatch = function(it)
			return baseLiquidColor(it.id)
		end },
		{ title = "Texture", cat = "Textures", items = Catalog.Textures, wished = order.texture, get = function()
			return choice.texture
		end, set = function(id)
			choice.texture = id
		end },
		{ title = "Colour", cat = "Colors", items = Catalog.Colors, wished = order.color, get = function()
			return (choice.color and choice.color.kind == "palette") and choice.color.id or nil
		end, set = function(id)
			choice.color = { kind = "palette", id = id }
		end, swatch = function(it)
			return SquishyBuilder.rgb(it.rgb)
		end },
		{ title = "Scent", cat = "Scents", items = Catalog.Scents, wished = order.scent, get = function()
			return choice.scent
		end, set = function(id)
			choice.scent = id
		end, swatch = function(it)
			return SquishyBuilder.rgb(it.rgb)
		end },
	}, refresh3D, function(orderIndex: number)
		-- custom colour (sliders)
		local sec = Kit.new("Frame", { Name = "Custom", Size = UDim2.new(1, -4, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 7, Parent = ui.pickerBody })
		Kit.list(Enum.FillDirection.Vertical, 4, Enum.HorizontalAlignment.Left).Parent = sec
		Kit.button({ Text = customOpen and "Custom colour ▲" or "Custom colour ▼", Size = UDim2.new(1, 0, 0, 30), TextSize = 15, BackgroundColor3 = T.lavender, LayoutOrder = 0, Parent = sec }, function()
			customOpen = not customOpen
			rebuild()
		end)
		if customOpen then
			local cur = choice.color and SquishyBuilder.colorFromChoice(choice.color) or Color3.fromRGB(247, 168, 196)
			local h, s, v = cur:ToHSV()
			local swatch = Kit.new("Frame", { Size = UDim2.new(1, 0, 0, 20), BackgroundColor3 = cur, LayoutOrder = 1, Parent = sec })
			Kit.corner(10).Parent = swatch
			local function apply()
				local c3 = Color3.fromHSV(h, s, v)
				swatch.BackgroundColor3 = c3
				choice.color = { kind = "custom", r = c3.R, g = c3.G, b = c3.B }
				refresh3D()
			end
			local hueKeys = {}
			for k = 0, 6 do
				table.insert(hueKeys, ColorSequenceKeypoint.new(k / 6, Color3.fromHSV((k / 6) % 1, 0.6, 1)))
			end
			slider(sec, "Hue", ColorSequence.new(hueKeys), h, 2, function(a)
				h = a
				apply()
			end)
			slider(sec, "Softness", ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHSV(h, 1, 1)), s, 3, function(a)
				s = a
				apply()
			end)
			slider(sec, "Brightness", ColorSequence.new(Color3.fromRGB(60, 50, 60), Color3.new(1, 1, 1)), v, 4, function(a)
				v = math.max(0.25, a)
				apply()
			end)
		end
	end)

	local pressed = confirmButton("Measure & Pour  →")
	while true do
		if not waitUntil(myToken, pressed) then
			return false
		end
		if checkUsable({
			{ cat = "Bases", id = choice.base, label = "base" },
			{ cat = "Textures", id = choice.texture, label = "texture" },
			{ cat = "Colors", id = choice.color and (choice.color.kind == "palette" and choice.color.id or "sakura") or nil, label = "colour" },
			{ cat = "Scents", id = choice.scent, label = "scent" },
		}) then
			break
		end
	end
	CraftUI.clearActions(ui)
	ui.picker.Visible = false
	CraftUI.updateWishes(ui, order, choice)
	saucer:Destroy()
	blob:Destroy()

	local bodyColor = SquishyBuilder.colorFromChoice(choice.color)
	ctx.bodyColor = bodyColor
	local liquidColor = baseLiquidColor(choice.base)
	local clear = choice.base == "jelly"

	-- ① measure: hold to pour the base up to the fill line ------------------------------
	local lo = 0.5 + math.random() * 0.18
	local hi = lo + 0.14
	CraftUI.showGauge(ui, true, lo, hi)
	local touch = touchMode()
	CraftUI.setInstruction(ui, "Pour the base up to the green line", touch and "Hold POUR, let go inside the green band ♡" or "Hold the mouse button (or Space), let go inside the green band ♡", 0)
	showHold("POUR")
	local fill = 0
	local tilt = 0
	local stream: Part? = nil
	local wasHolding = false
	local loop = Audio.loop("CoatPour")
	table.insert(ctx.loops, loop)
	local pourPose = CFrame.new(-2.49, 2.03, 0.0) * CFrame.Angles(0, 0, -math.rad(105))
	local done = false
	while alive(myToken) and not done do
		local dt = RunService.RenderStepped:Wait()
		local holding = Pointer.isHolding()
		tilt = math.clamp(tilt + (holding and dt * 3 or -dt * 3), 0, 1)
		local e = ease(tilt)
		Props.place(baseBottle, base, bottleHome:Lerp(pourPose, e))
		local pouring = holding and tilt > 0.85
		if pouring then
			fill = math.min(1, fill + dt * 0.3)
			if not stream then
				stream = Props.stream(ctx.folder, base, Vector3.new(-0.76, 1.5, 0.0), Vector3.new(-0.84, 0.25, 0.0), liquidColor, 0.12, clear)
			end
			loop.setVolume(1)
		else
			if stream then
				stream:Destroy()
				stream = nil
			end
			loop.setVolume(0)
		end
		Props.setLiquid(beaker, base, fill, liquidColor, clear)
		local inBand = fill >= lo and fill <= hi
		CraftUI.setGauge(ui, fill, inBand)
		CraftUI.setProgress(ui, math.min(1, fill / lo))
		if (wasHolding and not holding and fill > 0.04) or fill >= 1 then
			if inBand then
				CraftUI.setInstruction(ui, "Perfect pour! ✓", "Right on the line ♡", 1)
				done = true
			elseif fill > hi then
				CraftUI.setInstruction(ui, "Oops, a little too much…", "Tipping a bit back into the bottle", 1)
				local target = (lo + hi) / 2
				local from = fill
				hideHold()
				animate(myToken, 0.9, function(a)
					fill = from + (target - from) * ease(a)
					Props.setLiquid(beaker, base, fill, liquidColor, clear)
					CraftUI.setGauge(ui, fill, fill <= hi)
				end)
				CraftUI.setInstruction(ui, "Nice save! ✓", "", 1)
				done = true
			else
				CraftUI.setInstruction(ui, "A little more…", touch and "Hold POUR again" or "Hold again to keep pouring", math.min(1, fill / lo))
			end
		end
		wasHolding = holding
	end
	if stream then
		stream:Destroy()
	end
	loop.setVolume(0)
	hideHold()
	CraftUI.showGauge(ui, false)
	if not alive(myToken) then
		return false
	end
	animate(myToken, 0.45, function(a)
		Props.place(baseBottle, base, bottleHome:Lerp(pourPose, ease(tilt * (1 - a))))
	end)
	task.wait(0.3)

	-- ② colour drops: tap three times -----------------------------------------------------
	CraftUI.setInstruction(ui, "Add colour drops", (touch and "Tap" or "Click") .. " 3 times – one drop each ♡", 0)
	local dropPose = CFrame.new(-0.4, 2.55, 0.0) * CFrame.Angles(0, 0, math.rad(150))
	animate(myToken, 0.5, function(a)
		Props.place(pigment, base, pigmentHome:Lerp(dropPose, ease(a)))
	end)
	local tap = tapper()
	local drops = 0
	while alive(myToken) and drops < 3 do
		RunService.RenderStepped:Wait()
		if tap() then
			drops += 1
			local k = drops
			Audio.play("CoatDrip", 0.15, 0.8)
			-- squeeze wiggle + falling drop
			task.spawn(function()
				local drop = Props.part(ctx.folder, { Shape = Enum.PartType.Ball, Size = Vector3.new(0.2, 0.26, 0.2), Color = bodyColor, CastShadow = false })
				local t0 = os.clock()
				while drop.Parent and os.clock() - t0 < 0.32 do
					local a = (os.clock() - t0) / 0.32
					drop.CFrame = base * CFrame.new(-0.93, 1.5 - 1.15 * a * a, 0.0)
					RunService.RenderStepped:Wait()
				end
				drop:Destroy()
				if ctx and ctx.folder and beaker.parts.Swirl.Parent then
					local swirl = beaker.parts.Swirl
					swirl.Color = bodyColor
					swirl.Transparency = 0
					Props.setLiquid(beaker, base, fill, liquidColor:Lerp(bodyColor, k / 3 * 0.85), clear)
				end
			end)
			CraftUI.setProgress(ui, drops / 3)
			animate(myToken, 0.12, function(a)
				Props.place(pigment, base, dropPose * CFrame.new(0, -0.08 * math.sin(a * math.pi), 0))
			end)
		end
	end
	if not alive(myToken) then
		return false
	end
	task.wait(0.35)
	Props.setLiquid(beaker, base, fill, liquidColor:Lerp(bodyColor, 0.85), clear)
	animate(myToken, 0.45, function(a)
		Props.place(pigment, base, dropPose:Lerp(pigmentHome, ease(a)))
	end)

	-- ③ scent drop: one tap ---------------------------------------------------------------
	local scent = Catalog.get("Scents", choice.scent)
	CraftUI.setInstruction(ui, "Add a drop of " .. (scent and scent.name or "scent"), (touch and "Tap" or "Click") .. " once ♡", 0)
	local scentPose = CFrame.new(-0.8, 1.62, 0.0) * CFrame.Angles(0, 0, math.rad(35))
	animate(myToken, 0.5, function(a)
		Props.place(scentBottle, base, scentHome:Lerp(scentPose, ease(a)))
	end)
	tap = tapper()
	if not waitUntil(myToken, tap) then
		return false
	end
	Audio.play("UiClick", 0.1, 1.2)
	animate(myToken, 0.25, function(a)
		local sq = 1 - 0.3 * math.sin(a * math.pi)
		scentBottle.parts.Bulb.Size = Vector3.new(0.28, 0.28 * sq, 0.28)
	end)
	Fx.wisps(base:PointToWorldSpace(Vector3.new(-0.9, 1.5, 0.0)), scent and SquishyBuilder.rgb(scent.rgb) or Color3.new(1, 1, 1), 2.4)
	CraftUI.setInstruction(ui, "Mmm, smells like " .. (scent and scent.name:lower() or "dreams") .. " ♡", "", 1)
	animate(myToken, 0.5, function(a)
		Props.place(scentBottle, base, scentPose:Lerp(scentHome, ease(a)))
	end)

	-- ④ pour the beaker into the bowl ------------------------------------------------------------
	CraftUI.setInstruction(ui, "Pouring into the mixing bowl…", "")
	Audio.play("PourMix", 0.05)
	local beakerHome = CFrame.new(-0.9, 0, 0.0)
	local beakerPour = CFrame.new(-0.35, 1.99, -0.5) * CFrame.Angles(0, 0, -math.rad(110))
	local s2: Part? = nil
	local mixColor = liquidColor:Lerp(bodyColor, 0.85)
	animate(myToken, 1.6, function(a)
		local e = ease(math.min(1, a * 2))
		Props.place(beaker, base, beakerHome:Lerp(beakerPour, e))
		Props.setLiquid(beaker, base, fill * (1 - math.max(0, a - 0.4) / 0.6), mixColor, clear)
		if a > 0.4 then
			if not s2 then
				s2 = Props.stream(ctx.folder, base, Vector3.new(1.02, 1.42, -0.5), Vector3.new(1.0, 0.35, -0.5), mixColor, 0.15, clear)
			end
			Props.setLiquid(bowl, base, (a - 0.4) / 0.6 * 0.6, mixColor, clear)
			bowl.parts.Swirl.Color = bodyColor
			bowl.parts.Swirl.Transparency = 0
		end
	end)
	if s2 then
		s2:Destroy()
	end
	animate(myToken, 0.5, function(a)
		Props.place(beaker, base, beakerPour:Lerp(beakerHome * CFrame.new(-2, 0, 0), ease(a)))
		Props.setTransparency(beaker, a)
	end)
	if not alive(myToken) then
		return false
	end

	local ok, err = submit(myToken, "Base", { base = choice.base, texture = choice.texture, color = choice.color, scent = choice.scent })
	if not ok then
		if err then
			State.toast(err, "warn")
		end
		return false
	end
	beaker.model:Destroy()
	baseBottle.model:Destroy()
	pigment.model:Destroy()
	scentBottle.model:Destroy()
	-- bowl slides to the centre for mixing
	animate(myToken, 0.6, function(a)
		Props.place(bowl, base, CFrame.new(1.0 * (1 - ease(a)), 0, -0.5 * (1 - ease(a))))
		Props.setLiquid(bowl, base, 0.6, mixColor, clear)
	end)
	ctx.mixStart = mixColor
	return true
end

--------------------------------------------------------------------------------
-- STAGE 2: mixing (circular stirring) with popping bubbles
--------------------------------------------------------------------------------
local function stageMix(myToken: number): boolean
	local ui = ctx.ui
	local base: CFrame = ctx.base
	local bowl = ctx.bowl
	local choice = ctx.choices
	CraftUI.setStage(ui, "Mix")
	shot("Mix", 0.7)
	local tool = bestTool("Mix", "spoon")
	local speed = tool.speed
	local stirrer = Props.spoon(ctx.folder, tool.id)
	local loop = Audio.loop(tool.id == "whisk" and "StirWhisk" or "StirSpoon")
	table.insert(ctx.loops, loop)
	local touch = touchMode()
	CraftUI.setInstruction(ui, touch and "Draw slow circles around the bowl" or "Move your mouse in slow circles around the bowl", "Stirring with " .. tool.name .. " • pop the bubbles as you go", 0)
	showHold("STIR")

	local clear = choice.base == "jelly"
	local TURNS = 7
	local progress = 0
	local lastAngle: number? = nil
	local spoonAngle = 0
	local startColor = ctx.mixStart or baseLiquidColor(choice.base)
	local target = ctx.bodyColor
	local center = base:PointToWorldSpace(Vector3.new(0, 0.6, 0))
	local smoothedSpeed = 0
	-- bubbles on the surface
	local bubbles: { Part } = {}
	local L = bowl.info.liquid
	local surfaceY = L and (L.bottom + L.height * 0.6) or 0.7
	for i = 1, 9 do
		local a = i / 9 * math.pi * 2 + math.random()
		local r = math.random() * 0.6
		local b = Props.part(ctx.folder, { Shape = Enum.PartType.Ball, Size = Vector3.new(0.14, 0.14, 0.14) * (0.7 + math.random() * 0.6), Color = Color3.new(1, 1, 1), Reflectance = 0.2, CastShadow = false })
		b.CFrame = base * CFrame.new(math.cos(a) * r, surfaceY + 0.03, math.sin(a) * r)
		table.insert(bubbles, b)
	end
	while alive(myToken) and progress < 1 do
		local dt = RunService.RenderStepped:Wait()
		local c = screenPoint(center)
		local rel = Pointer.position - c
		local gained = 0
		if rel.Magnitude > 18 and (not touch or Pointer.down) then
			local ang = math.atan2(rel.Y, rel.X)
			if lastAngle then
				local d = ang - lastAngle
				if d > math.pi then
					d -= 2 * math.pi
				elseif d < -math.pi then
					d += 2 * math.pi
				end
				d = math.clamp(d, -0.6, 0.6)
				gained = math.abs(d)
				spoonAngle += d
			end
			lastAngle = ang
		else
			lastAngle = nil
		end
		if Pointer.holdOverride or (Pointer.down and UserInputService:IsKeyDown(Enum.KeyCode.Space)) then
			gained += dt * 3.0
			spoonAngle += dt * 3.0
		end
		progress = math.min(1, progress + gained / (TURNS * 2 * math.pi) * speed)
		smoothedSpeed = smoothedSpeed + ((gained / math.max(dt, 1 / 240)) - smoothedSpeed) * math.min(1, dt * 8)
		loop.setVolume(math.clamp(smoothedSpeed / 9, 0, 1))
		-- visuals
		local mixColor = startColor:Lerp(target, math.clamp(progress ^ 0.6, 0, 1))
		Props.setLiquid(bowl, base, 0.6, mixColor, clear)
		local swirl = bowl.parts.Swirl
		swirl.Color = target
		swirl.Transparency = math.clamp(progress * 1.2, 0, 1)
		swirl.CFrame = base * CFrame.new(0, surfaceY + 0.02, 0) * CFrame.Angles(0, -spoonAngle * 1.3, 0) * CFrame.new(0.15, 0, 0) * Props.UPRIGHT
		-- pop bubbles progressively
		local keep = math.ceil(#bubbles * (1 - progress))
		for i = #bubbles, keep + 1, -1 do
			local b = bubbles[i]
			if b and b.Parent then
				Audio.play("UiClick", 0.3, 0.5)
				b:Destroy()
			end
			bubbles[i] = nil
		end
		local r = 0.45
		local bob = math.sin(os.clock() * 6) * 0.03
		Props.place(stirrer, base, CFrame.new(math.cos(spoonAngle) * r, 0.3 + bob, math.sin(spoonAngle) * r) * CFrame.Angles(math.sin(spoonAngle) * 0.22, spoonAngle, -math.cos(spoonAngle) * 0.22))
		CraftUI.setProgress(ui, progress)
	end
	loop.setVolume(0)
	hideHold()
	for _, b in bubbles do
		b:Destroy()
	end
	if not alive(myToken) then
		return false
	end
	CraftUI.setInstruction(ui, "Smooth and silky! ✓", "", 1)
	Fx.burst(base:PointToWorldSpace(Vector3.new(0, 1.2, 0)), target, 14)
	animate(myToken, 0.45, function(a)
		Props.place(stirrer, base, CFrame.new(0.45 + 1.6 * a, 0.3 + 1.6 * a, 0) * CFrame.Angles(0, 0, -0.25 - a))
	end)
	stirrer.model:Destroy()
	loop.stop()
	local ok, err = submit(myToken, "Mix", {})
	if not ok and err then
		State.toast(err, "warn")
	end
	return ok
end

--------------------------------------------------------------------------------
-- STAGE 3: mold → pour → press → demold
--------------------------------------------------------------------------------
local function stageMold(myToken: number): boolean
	local ui = ctx.ui
	local base: CFrame = ctx.base
	local order = ctx.order
	local choice = ctx.choices
	local clear = choice.base == "jelly"
	CraftUI.setStage(ui, "Mold")
	CraftUI.setInstruction(ui, "Pick a mold", "Every mold is shown – try any of them on the bench ♡")
	shot("Mold", 0.8)
	choice.mold = nil
	local bowl = ctx.bowl
	animate(myToken, 0.5, function(a)
		Props.place(bowl, base, CFrame.new(-1.9 * ease(a), 0, -0.4 * ease(a)))
		Props.setLiquid(bowl, base, 0.6, ctx.bodyColor, clear)
	end)

	local preview: Model? = nil
	local previewConn: RBXScriptConnection? = nil
	local function refresh3D()
		if previewConn then
			previewConn:Disconnect()
			previewConn = nil
		end
		if preview then
			preview:Destroy()
			preview = nil
		end
		if not choice.mold then
			return
		end
		local m = SquishyBuilder.build({ mold = choice.mold, color = ctx.bodyColor, texture = choice.texture, base = choice.base })
		m.Parent = ctx.folder
		preview = m
		previewConn = RunService.RenderStepped:Connect(function()
			if m.Parent then
				SquishyBuilder.place(m, base * CFrame.new(0.6, 0.02, 0) * CFrame.Angles(0, math.pi + math.sin(os.clock() * 0.9) * 0.5, 0))
			end
		end)
	end
	renderPicker("Molds", {
		{ title = "Shapes", cat = "Molds", items = Catalog.shop("Molds"), wished = order.mold, get = function()
			return choice.mold
		end, set = function(id)
			choice.mold = id
		end },
	}, refresh3D)
	local pressed = confirmButton("Pour into mold  →")
	while true do
		if not waitUntil(myToken, pressed) then
			if previewConn then
				previewConn:Disconnect()
			end
			return false
		end
		if checkUsable({ { cat = "Molds", id = choice.mold, label = "mold" } }) then
			break
		end
	end
	if previewConn then
		previewConn:Disconnect()
	end
	if preview then
		preview:Destroy()
	end
	CraftUI.clearActions(ui)
	ui.picker.Visible = false
	CraftUI.updateWishes(ui, order, choice)

	-- mold rises, bowl pours ---------------------------------------------------------------
	local moldColor = Color3.fromRGB(255, 196, 214)
	local mold = Props.mold(ctx.folder, moldColor)
	Props.place(mold, base, CFrame.new(0, -3, 0))
	animate(myToken, 0.5, function(a)
		Props.place(mold, base, CFrame.new(0, -1 + ease(a), 0))
	end)
	Audio.play("PourMix", 0.05, 0.8)
	local stream: Part? = nil
	local bowlHome = CFrame.new(-1.9, 0, -0.4)
	local bowlPour = CFrame.new(-1.18, 2.11, 0) * CFrame.Angles(0, 0, -math.rad(100))
	animate(myToken, 1.6, function(a)
		local e = ease(math.min(1, a * 2.2))
		Props.place(bowl, base, bowlHome:Lerp(bowlPour, e))
		Props.setLiquid(bowl, base, 0.6 * (1 - math.max(0, a - 0.35) / 0.65), ctx.bodyColor, clear)
		if a > 0.35 then
			if not stream then
				stream = Props.stream(ctx.folder, base, Vector3.new(-0.12, 1.85, 0), Vector3.new(0, 0.35, 0), ctx.bodyColor, 0.18, clear)
			end
			local f = (a - 0.35) / 0.65
			mold.parts.Fill.Transparency = clear and 0.3 or 0
			mold.parts.Fill.Material = clear and Enum.Material.Glass or Enum.Material.SmoothPlastic
			mold.parts.Fill.Color = ctx.bodyColor
			mold.parts.Fill.Size = Vector3.new(2.25, 0.1 + 0.8 * f, 2.25)
			mold.offsets.Fill = CFrame.new(0, 0.25 + 0.45 * f, 0)
			Props.place(mold, base, CFrame.new())
		end
	end)
	if stream then
		stream:Destroy()
	end
	animate(myToken, 0.5, function(a)
		Props.place(bowl, base, bowlPour:Lerp(bowlHome * CFrame.new(-1.5, 0, 0), ease(a)))
		Props.setTransparency(bowl, a)
	end)
	bowl.model:Destroy()
	ctx.bowl = nil

	-- press ------------------------------------------------------------------------------
	local tool = bestTool("Mold", "handpress")
	local press = Props.press(ctx.folder, tool.id)
	Props.place(press, base, CFrame.new())
	Props.setPress(press, base, 0)
	local touch = touchMode()
	CraftUI.setInstruction(ui, touch and "Hold PRESS to press the mold" or "Hold the left mouse button to press down", "Using " .. tool.name .. " • release any time, it stays put", 0)
	showHold("PRESS")
	local depth = 0
	local wasHolding = false
	local lastThud = 0
	while alive(myToken) and depth < 1 do
		local dt = RunService.RenderStepped:Wait()
		local holding = Pointer.isHolding()
		if holding then
			depth = math.min(1, depth + dt / 2.6 * tool.speed)
			if not wasHolding and os.clock() - lastThud > 0.5 then
				Audio.play(tool.id == "springpress" and "PressSpring" or "PressHand", 0.06)
				lastThud = os.clock()
			end
		end
		wasHolding = holding
		local wobble = holding and math.sin(os.clock() * 30) * 0.01 or 0
		Props.setPress(press, base, math.clamp(depth + wobble, 0, 1))
		mold.parts.Fill.Size = Vector3.new(2.25 + depth * 0.04, 0.9 - depth * 0.15, 2.25 + depth * 0.04)
		mold.offsets.Fill = CFrame.new(0, 0.7 - depth * 0.075, 0)
		Props.place(mold, base, CFrame.new())
		CraftUI.setProgress(ui, depth)
	end
	hideHold()
	if not alive(myToken) then
		return false
	end
	Audio.play("PressDone", 0.05)
	CraftUI.setInstruction(ui, "Perfect press! ✓", "", 1)
	animate(myToken, 0.6, function(a)
		Props.setPress(press, base, 1 - ease(a))
		Props.place(press, base, CFrame.new(0, 2.5 * ease(a), 0))
		Props.setTransparency(press, a)
	end)
	press.model:Destroy()

	-- demold: drag upward to pop it out ---------------------------------------------------------
	local squishy = buildSquishy(false, false)
	ctx.squishy = squishy
	ctx.spin = 0
	SquishyBuilder.applySquash(squishy, Vector3.new(1, 0.55, 1))
	placeSquishy()
	for _, d in squishy:GetChildren() do
		if d:IsA("BasePart") and d.Name ~= "Root" then
			d:SetAttribute("DemoldT", d.Transparency)
			d.Transparency = 1
		end
	end
	shot("Demold", 0.6)
	CraftUI.setInstruction(ui, "Demold it!", touch and "Drag your finger upward to peel the mold off ♡" or "Hold the mouse button and drag upward (or hold Space) ♡", 0)
	local progress = 0
	local lastY = Pointer.position.Y
	local goal = cam().ViewportSize.Y * 0.32
	local revealed = false
	while alive(myToken) and progress < 1 do
		local dt = RunService.RenderStepped:Wait()
		local y = Pointer.position.Y
		local dy = lastY - y
		lastY = y
		if Pointer.down and dy > 0 then
			progress = math.min(1, progress + dy / goal)
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) or Pointer.holdOverride then
			progress = math.min(1, progress + dt * 0.45)
		end
		Props.setMoldOpen(mold, base, progress)
		if progress > 0.25 and not revealed then
			revealed = true
			mold.parts.Fill.Transparency = 1
			for _, d in squishy:GetChildren() do
				if d:IsA("BasePart") and d.Name ~= "Root" then
					local t0 = d:GetAttribute("DemoldT")
					d.Transparency = type(t0) == "number" and t0 or 0
				end
			end
		end
		SquishyBuilder.applySquash(squishy, Vector3.new(1, 0.55 + 0.35 * progress, 1))
		CraftUI.setProgress(ui, progress)
	end
	if not alive(myToken) then
		return false
	end
	-- pop!
	Audio.play("PressDone", 0.1, 1.2)
	Fx.burst(base:PointToWorldSpace(Vector3.new(0, 1.0, 0)), ctx.bodyColor, 22)
	animate(myToken, 0.5, function(a)
		local b = math.sin(a * math.pi * 2.5) * (1 - a) * 0.12
		SquishyBuilder.applySquash(squishy, Vector3.new(1 - b * 0.5, 0.9 + 0.1 * a + b, 1 - b * 0.5))
		Props.setMoldOpen(mold, base, 1)
		Props.setTransparency(mold, a)
	end)
	SquishyBuilder.applySquash(squishy, Vector3.new(1, 1, 1))
	mold.model:Destroy()
	CraftUI.setInstruction(ui, "Popped out! ✓", "Now trim the extra edges", 1)
	makeFlash()

	local ok, err = submit(myToken, "Mold", { mold = choice.mold })
	if not ok and err then
		State.toast(err, "warn")
	end
	return ok
end

--------------------------------------------------------------------------------
-- STAGE 4: trimming on a turntable – cut each edge piece off the squishy
--------------------------------------------------------------------------------
local function stageTrim(myToken: number): boolean
	local ui = ctx.ui
	local base: CFrame = ctx.base
	CraftUI.setStage(ui, "Trim")
	shot("Trim", 0.6)
	if not ctx.flash then
		makeFlash()
	end
	local pieces = ctx.flash or {}
	local total = #pieces
	local tool = bestTool("Trim", "knife")
	local cutter = Props.cutter(ctx.folder, tool.id)
	local touch = touchMode()
	CraftUI.setInstruction(ui, touch and "Swipe left ↔ right across the edge" or "Swipe your mouse left ↔ right across the edge", "Trimming with " .. tool.name .. " – the squishy turns to the next piece ✂", 0)
	local cut = 0
	local credit = 0
	local acc = 0
	local dir = 0
	local lastX = Pointer.position.X
	local swipeGoal = cam().ViewportSize.X * 0.08
	local cutterX = 0
	-- order pieces around the circle starting from the front
	local function frontSpinFor(angle: number): number
		return angle - 3 * math.pi / 2
	end
	table.sort(pieces, function(a, b)
		return a.angle < b.angle
	end)
	-- start with the piece nearest the front
	local startIdx = 1
	local bestD = math.huge
	for i, f in pieces do
		local d = math.abs((frontSpinFor(f.angle) - (ctx.spin or 0) + math.pi) % (2 * math.pi) - math.pi)
		if d < bestD then
			bestD, startIdx = d, i
		end
	end
	local idx = startIdx
	if total > 0 then
		spinTo(myToken, frontSpinFor(pieces[idx].angle), 0.4)
	end
	while alive(myToken) and cut < total do
		RunService.RenderStepped:Wait()
		local cur = pieces[idx]
		local x = Pointer.position.X
		local dx = x - lastX
		lastX = x
		local counts = (not touch) or Pointer.down
		if counts and math.abs(dx) > 0 and cur and not cur.cut then
			local d = dx > 0 and 1 or -1
			if d ~= dir then
				dir = d
				acc = 0
			end
			acc += math.abs(dx)
			if acc >= swipeGoal then
				acc = 0
				dir = -dir
				credit += tool.speed * 0.5
				Audio.play(tool.id == "scissors" and "CutScissors" or "CutKnife", 0.08, 0.7, 0.15)
				if credit >= 1 then
					credit = 0
					cur.cut = true
					cut += 1
					local piece = cur.part
					local from = piece.CFrame
					local size0 = piece.Size
					local out = (piece.Position - squishyCF().Position) * Vector3.new(1, 0, 1)
					out = out.Magnitude > 0 and out.Unit or base.LookVector
					Audio.play(tool.id == "scissors" and "CutScissors" or "CutKnife", 0.05, 1.1, 0.25)
					task.spawn(function()
						local t0 = os.clock()
						while piece.Parent and os.clock() - t0 < 0.45 do
							local a = (os.clock() - t0) / 0.45
							local e = 1 - (1 - a) * (1 - a)
							-- the knife shears the flap: it peels down and away, then thins out
							piece.CFrame = from * CFrame.new(0, -0.22 * a, 0) + out * (0.28 * a) + Vector3.new(0, -0.35 * e, 0)
							piece.Size = Vector3.new(size0.X * (1 - 0.15 * a), math.max(0.01, size0.Y * (1 - 0.85 * e)), size0.Z)
							piece.Transparency = 0.12 + 0.88 * e
							RunService.RenderStepped:Wait()
						end
						piece:Destroy()
					end)
					CraftUI.setProgress(ui, cut / total)
					if cut < total then
						-- next uncut piece around the circle
						for k = 1, total do
							local j = ((idx - 1 + k) % total) + 1
							if not pieces[j].cut then
								idx = j
								break
							end
						end
						task.wait(0.12)
						spinTo(myToken, frontSpinFor(pieces[idx].angle), 0.45)
						lastX = Pointer.position.X
					end
				end
			end
		end
		-- cutter follows the pointer just in front of the current piece
		local c = screenPoint(squishyCF().Position)
		local nx = math.clamp((x - c.X) / (cam().ViewportSize.X * 0.16), -1, 1)
		cutterX = cutterX + (nx * 0.9 - cutterX) * 0.35
		local r = cur and (cur.offset.Position * Vector3.new(1, 0, 1)).Magnitude or 1
		Props.place(cutter, base, CFrame.new(cutterX, 0.14, r + 0.32) * CFrame.Angles(0, math.pi + cutterX * 0.15, math.rad(12)))
	end
	if not alive(myToken) then
		return false
	end
	cutter.model:Destroy()
	ctx.flash = nil
	spinTo(myToken, 0, 0.5)
	CraftUI.setInstruction(ui, "Neat and tidy! ✓", "", 1)
	Fx.burst(base:PointToWorldSpace(Vector3.new(0, 1, 0)), Color3.fromRGB(255, 255, 255), 12)
	local ok, err = submit(myToken, "Trim", {})
	if not ok and err then
		State.toast(err, "warn")
	end
	return ok
end

local function Debris(inst: Instance, t: number)
	task.delay(t, function()
		if inst.Parent then
			inst:Destroy()
		end
	end)
end

--------------------------------------------------------------------------------
-- STAGE 5: coating – choose (with live preview) → pour on the turntable → polish
--------------------------------------------------------------------------------
local function stageCoat(myToken: number): boolean
	local ui = ctx.ui
	local base: CFrame = ctx.base
	local order = ctx.order
	local choice = ctx.choices
	local squishy: Model = ctx.squishy
	CraftUI.setStage(ui, "Coat")
	CraftUI.setInstruction(ui, "Choose a coating", "Tap any finish to preview it on your squishy ✨")
	shot("Coat", 0.7)
	choice.coating = nil
	local spinConn = RunService.RenderStepped:Connect(function(dt: number)
		-- slow showcase spin while choosing
		ctx.spin = (ctx.spin or 0) + dt * 0.35
		placeSquishy()
	end)
	local function refresh3D()
		if choice.coating then
			SquishyBuilder.applyCoating(squishy, choice.coating, 1)
			SquishyBuilder.setShine(squishy, 1)
			Fx.registerModel(squishy)
			Fx.resetGlints(squishy)
		else
			SquishyBuilder.applyCoating(squishy, "", 0)
		end
		placeSquishy()
	end
	renderPicker("Coatings", {
		{ title = "Finish", cat = "Coatings", items = Catalog.Coatings, wished = order.coating, get = function()
			return choice.coating
		end, set = function(id)
			choice.coating = id
		end, swatch = function(it)
			return SquishyBuilder.rgb(it.shell.rgb)
		end },
	}, refresh3D)
	local pressed = confirmButton("Start coating  →")
	while true do
		if not waitUntil(myToken, pressed) then
			spinConn:Disconnect()
			return false
		end
		if checkUsable({ { cat = "Coatings", id = choice.coating, label = "coating" } }) then
			break
		end
	end
	spinConn:Disconnect()
	CraftUI.clearActions(ui)
	ui.picker.Visible = false
	CraftUI.updateWishes(ui, order, choice)
	spinTo(myToken, 0, 0.5)

	local coating = Catalog.get("Coatings", choice.coating)
	local coatColor = SquishyBuilder.rgb(coating.shell.rgb)
	SquishyBuilder.applyCoating(squishy, choice.coating, 0)
	SquishyBuilder.setShine(squishy, 0)
	Fx.registerModel(squishy)
	placeSquishy()
	local bottle = Props.coatBottle(ctx.folder, coatColor)
	local mn, mx = SquishyBuilder.bounds(squishy)
	local topY = mx.Y
	local pourPivot = CFrame.new(0.55, topY + 1.35, 0.35) * CFrame.Angles(0, 0, math.rad(130))
	animate(myToken, 0.5, function(a)
		local e = ease(a)
		Props.place(bottle, base, CFrame.new(2.6, 1.0, 0.3):Lerp(pourPivot, e))
	end)
	local touch = touchMode()
	CraftUI.setInstruction(ui, touch and "Hold POUR to coat it all around" or "Hold the mouse button to pour", "It turns by itself ♡ (drag sideways to spin it faster)", 0)
	showHold("POUR")
	local loop = Audio.loop("CoatPour")
	table.insert(ctx.loops, loop)
	local SECTORS = 8
	local coverage = table.create(SECTORS, 0)
	local stream: Part? = nil
	local nozzleLocal = (pourPivot * CFrame.new(bottle.info.nozzle or Vector3.new(0, 1, 0))).Position
	local lastDrip = 0
	local lastX = Pointer.position.X
	local amount = 0
	while alive(myToken) and amount < 1 do
		local dt = RunService.RenderStepped:Wait()
		local holding = Pointer.isHolding()
		local x = Pointer.position.X
		local dx = x - lastX
		lastX = x
		if holding then
			ctx.spin = (ctx.spin or 0) + dt * 1.15
			if Pointer.down then
				ctx.spin += dx * 0.01
			end
			-- which sector faces the bottle (front)
			local a = ((-(ctx.spin or 0)) % (2 * math.pi))
			local s = math.floor(a / (2 * math.pi) * SECTORS) % SECTORS + 1
			coverage[s] = math.min(1, coverage[s] + dt * 1.9)
			-- neighbours get a little too
			local nb = (s % SECTORS) + 1
			coverage[nb] = math.min(1, coverage[nb] + dt * 0.5)
			if not stream then
				stream = Props.stream(ctx.folder, base, nozzleLocal, Vector3.new(0.15, topY - 0.05, 0.25), coatColor:Lerp(Color3.new(1, 1, 1), 0.15), 0.12, false)
				if stream and (coating.fx == "glitter" or coating.fx == "stars") then
					stream.Material = Enum.Material.Neon
				end
			end
			if os.clock() - lastDrip > 0.5 then
				lastDrip = os.clock()
				Audio.play("CoatDrip", 0.2, 0.6)
			end
			loop.setVolume(1)
		else
			if stream then
				stream:Destroy()
				stream = nil
			end
			loop.setVolume(0)
		end
		placeSquishy()
		local sum, minC = 0, 1
		for _, c in coverage do
			sum += c
			minC = math.min(minC, c)
		end
		amount = (minC >= 1) and 1 or math.min(0.99, sum / SECTORS)
		Props.place(bottle, base, pourPivot * CFrame.Angles(0, 0, holding and math.rad(8) or 0))
		SquishyBuilder.setCoatingAmount(squishy, amount)
		CraftUI.setProgress(ui, amount)
	end
	if stream then
		stream:Destroy()
	end
	loop.setVolume(0)
	hideHold()
	if not alive(myToken) then
		return false
	end
	animate(myToken, 0.4, function(a)
		Props.place(bottle, base, pourPivot:Lerp(CFrame.new(2.6, 1.0, 0.3), ease(a)))
		Props.setTransparency(bottle, a)
	end)
	bottle.model:Destroy()
	loop.stop()
	SquishyBuilder.setCoatingAmount(squishy, 1)
	spinTo(myToken, 0, 0.5)

	-- polish: rub back and forth over the squishy ---------------------------------------------------
	shot("Polish", 0.6)
	local ptool = bestTool("Polish", "cloth")
	local cloth = Props.cloth(ctx.folder, ptool.id)
	local glossy = (coating.gloss or 0) > 0.3
	CraftUI.setInstruction(ui, glossy and "Polish it until it shines" or "Buff it to a soft satin finish", (touch and "Drag back and forth over the squishy" or "Hold the mouse button and rub back and forth (or hold Space)") .. " • " .. ptool.name, 0)
	local rubLoop = Audio.loop("Polish")
	table.insert(ctx.loops, rubLoop)
	local shine = 0
	local last = Pointer.position
	local center = squishyCF():PointToWorldSpace(Vector3.new(0, (mn.Y + mx.Y) / 2, 0))
	local radiusPx = math.max(60, (screenPoint(center + Vector3.new(0, (mx.Y - mn.Y) / 2, 0)) - screenPoint(center)).Magnitude * 1.4)
	local clothPos = Vector3.new(0, (mn.Y + mx.Y) / 2, -mn.Z + 0.15)
	while alive(myToken) and shine < 1 do
		local dt = RunService.RenderStepped:Wait()
		local p = Pointer.position
		local delta = (p - last).Magnitude
		last = p
		local over = (p - screenPoint(center)).Magnitude < radiusPx
		local rubbing = (Pointer.down and over and delta > 0.5)
		local gain = 0
		if rubbing then
			gain = math.min(delta, 40) / (cam().ViewportSize.X * 2.4) * ptool.speed
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) or Pointer.holdOverride then
			gain += dt * 0.28 * ptool.speed
		end
		shine = math.min(1, shine + gain)
		rubLoop.setVolume(gain > 0 and 0.8 or 0)
		SquishyBuilder.setShine(squishy, shine)
		-- cloth follows the pointer across the squishy's front
		local rel = (p - screenPoint(center)) / radiusPx
		local targetPos = Vector3.new(math.clamp(rel.X, -1, 1) * 0.8, (mn.Y + mx.Y) / 2 - math.clamp(rel.Y, -1, 1) * 0.6, -mn.Z + 0.15)
		clothPos = clothPos:Lerp(targetPos, math.min(1, dt * 14))
		Props.place(cloth, base, CFrame.new(clothPos) * CFrame.Angles(math.rad(80), 0, math.sin(os.clock() * 8) * 0.15))
		CraftUI.setProgress(ui, shine)
	end
	rubLoop.setVolume(0)
	if not alive(myToken) then
		return false
	end
	cloth.model:Destroy()
	Fx.resetGlints(squishy)
	-- shine flash across the whole squishy
	local hl = Instance.new("Highlight")
	hl.FillColor = Color3.new(1, 1, 1)
	hl.OutlineTransparency = 1
	hl.FillTransparency = 1
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = squishy
	hl.Parent = squishy
	local t1 = TweenService:Create(hl, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FillTransparency = 0.45 })
	t1:Play()
	t1.Completed:Wait()
	TweenService:Create(hl, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { FillTransparency = 1 }):Play()
	Debris(hl, 0.6)
	Fx.burst(center, Color3.fromRGB(255, 255, 255), 18)
	Audio.play("Sparkle", 0.05)
	CraftUI.flashBanner(ui, glossy and "So shiny! ✨" or "Silky soft ♡", 1.2)
	task.wait(0.4)
	local ok, err = submit(myToken, "Coat", { coating = choice.coating })
	if not ok and err then
		State.toast(err, "warn")
	end
	return ok
end

--------------------------------------------------------------------------------
-- STAGE 6: decorate – face (faceless molds) + topper
--------------------------------------------------------------------------------
local function stageDecorate(myToken: number): boolean
	local ui = ctx.ui
	local order = ctx.order
	local choice = ctx.choices
	local squishy: Model = ctx.squishy
	CraftUI.setStage(ui, "Decorate")
	CraftUI.setInstruction(ui, "Decorate your squishy", "Add a cute face and a topper – or keep it simple ♡")
	shot("Decorate", 0.7)
	local mold = Catalog.get("Molds", choice.mold)
	local faceless = mold and mold.faceless
	if faceless then
		choice.face = nil
	else
		choice.face = "none"
	end
	choice.topper = nil
	local function refresh3D()
		SquishyBuilder.applyDecor(squishy, choice.face, choice.topper)
		placeSquishy()
	end
	local specs: { any } = {}
	if faceless then
		table.insert(specs, { title = "Face", cat = "Faces", items = Catalog.Faces, wished = order.face, get = function()
			return choice.face
		end, set = function(id)
			choice.face = id
		end })
	else
		table.insert(specs, { note = "This mold already has its own cute face ♡" })
	end
	table.insert(specs, { title = "Topper", cat = "Toppers", items = Catalog.Toppers, wished = order.topper, get = function()
		return choice.topper
	end, set = function(id)
		choice.topper = id
	end })
	renderPicker("Decorations", specs, refresh3D)
	local pressed = confirmButton("Decorate  ✓")
	while true do
		if not waitUntil(myToken, pressed) then
			return false
		end
		local list = { { cat = "Toppers", id = choice.topper, label = "topper (or No Topper)" } }
		if faceless then
			table.insert(list, 1, { cat = "Faces", id = choice.face, label = "face (or No Face)" })
		end
		if checkUsable(list) then
			break
		end
	end
	CraftUI.clearActions(ui)
	ui.picker.Visible = false
	CraftUI.updateWishes(ui, order, choice)
	Fx.burst(squishyCF():PointToWorldSpace(Vector3.new(0, 1.6, 0)), Color3.fromRGB(255, 220, 240), 16)
	Audio.play("Sparkle", 0.05)
	-- happy little bounce
	animate(myToken, 0.5, function(a)
		local b = math.sin(a * math.pi * 2) * (1 - a) * 0.1
		SquishyBuilder.applySquash(squishy, Vector3.new(1 - b * 0.4, 1 + b, 1 - b * 0.4))
	end)
	SquishyBuilder.applySquash(squishy, Vector3.new(1, 1, 1))
	local ok, err = submit(myToken, "Decorate", { face = choice.face or "none", topper = choice.topper })
	if not ok and err then
		State.toast(err, "warn")
	end
	return ok
end

--------------------------------------------------------------------------------
-- STAGE 7: finished – squeeze, wrap & ship
--------------------------------------------------------------------------------
local function squeeze(myToken: number)
	if ctx.squeezing or not ctx.squishy then
		return
	end
	ctx.squeezing = true
	local squishy: Model = ctx.squishy
	local baseId = ctx.choices.base
	local rise = (baseId == "cloudfoam" and 2.0) or (baseId == "foam" and 1.4) or (baseId == "dough" and 1.1) or (baseId == "jelly" and 0.5) or 0.8
	Audio.play("Squeeze", 0.12)
	ctx.squeezes = (ctx.squeezes or 0) + 1
	animate(myToken, 0.14, function(a)
		local e = ease(a)
		SquishyBuilder.applySquash(squishy, Vector3.new(1 + 0.22 * e, 1 - 0.32 * e, 1 + 0.22 * e))
	end)
	animate(myToken, rise, function(a)
		local e = 1 - (1 - a) ^ 3
		local wob = baseId == "jelly" and math.sin(a * 18) * 0.05 * (1 - a) or 0
		SquishyBuilder.applySquash(squishy, Vector3.new(1.22 - 0.22 * e - wob, 0.68 + 0.32 * e + wob, 1.22 - 0.22 * e - wob))
	end)
	ctx.squeezing = false
end

local function stageFinish(myToken: number): boolean
	local ui = ctx.ui
	local base: CFrame = ctx.base
	local order = ctx.order
	local choice = ctx.choices
	CraftUI.setStage(ui, "Finished")
	shot("Finished", 0.7)
	if not ctx.squishy then
		ctx.bodyColor = ctx.bodyColor or SquishyBuilder.colorFromChoice(choice.color)
		ctx.squishy = buildSquishy(true, true)
		ctx.spin = 0
		placeSquishy()
	end
	CraftUI.flashBanner(ui, "Finished! ✨", 1.6)
	Fx.burst(base:PointToWorldSpace(Vector3.new(0, 1.4, 0)), Color3.fromRGB(255, 230, 245), 26)
	local touch = touchMode()
	CraftUI.setInstruction(ui, (touch and "Tap" or "Click") .. " the squishy to squeeze it ♡", "Then choose a wrapping & ribbon and ship it to " .. tostring(order.npc))
	CraftUI.updateWishes(ui, order, choice)

	choice.wrap, choice.ribbon = nil, nil
	local preview: any = nil
	local quoteText = ""
	local shipButton: TextButton? = nil
	local quoteSerial = 0
	local function updateShipLabel()
		if not shipButton then
			return
		end
		local missed = 0
		local matched, total, missList = OrderRules.matchWishes(order, { mold = choice.mold, color = choice.color, base = choice.base, texture = choice.texture, scent = choice.scent, coating = choice.coating, face = choice.face, topper = choice.topper, wrap = choice.wrap })
		missed = #missList
		local paid = OrderRules.payout(order.payment, missed)
		shipButton.Text = "📦  Ship  (+" .. Kit.formatCoins(paid) .. " coins)"
		if total > 0 then
			quoteText = string.format("%s %d / %d wishes followed – %s", CraftUI.STAR, matched, total, missed == 0 and "full pay ♡" or string.format("pays %d%%", math.floor(paid / order.payment * 100 + 0.5)))
		else
			quoteText = "Paid in full ♡"
		end
		ui.pickerInfo.Text = quoteText
		-- confirm with the server (authoritative), async
		quoteSerial += 1
		local mySerial = quoteSerial
		task.spawn(function()
			local r = Net.call("QuoteShip", { wrap = choice.wrap })
			if r.ok and mySerial == quoteSerial and shipButton and shipButton.Parent then
				shipButton.Text = "📦  Ship  (+" .. Kit.formatCoins(r.paid) .. " coins)"
			end
		end)
	end
	local function refresh3D()
		if preview then
			preview.model:Destroy()
			preview = nil
		end
		local wrap = choice.wrap and Catalog.get("Wraps", choice.wrap)
		local rib = choice.ribbon and Catalog.get("Ribbons", choice.ribbon)
		if wrap or rib then
			preview = Props.box(ctx.folder, wrap and SquishyBuilder.rgb(wrap.rgb) or Color3.fromRGB(240, 236, 232), wrap and wrap.pattern or "none", rib and SquishyBuilder.rgb(rib.rgb) or Color3.fromRGB(230, 230, 230))
			Props.place(preview, base, CFrame.new(1.6, 0, -1.0) * CFrame.Angles(0, math.rad(-20), 0))
			Props.setFlaps(preview, base, 0)
			for _, p in preview.parts do
				p.Size *= 0.55
			end
			for k, off in preview.offsets do
				preview.offsets[k] = CFrame.new(off.Position * 0.55) * off.Rotation
			end
			Props.place(preview, base, preview.pivot)
		end
		updateShipLabel()
	end
	local rebuildPicker = renderPicker("Pack it", {
		{ title = "Wrapping", cat = "Wraps", items = Catalog.Wraps, wished = order.wrap, get = function()
			return choice.wrap
		end, set = function(id)
			choice.wrap = id
		end, swatch = function(it)
			return SquishyBuilder.rgb(it.rgb)
		end },
		{ title = "Ribbon", cat = "Ribbons", items = Catalog.Ribbons, get = function()
			return choice.ribbon
		end, set = function(id)
			choice.ribbon = id
		end, swatch = function(it)
			return SquishyBuilder.rgb(it.rgb)
		end },
	}, refresh3D)
	local _ = rebuildPicker

	if touch then
		showHold("SQUISH")
	end
	local shipRequested = false
	local keepCopy = false
	local inputConn = UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			task.spawn(squeeze, myToken)
		end
	end)
	local holdConn = ui.holdButton.Activated:Connect(function()
		task.spawn(squeeze, myToken)
	end)
	CraftUI.clearActions(ui)
	shipButton = CraftUI.action(ui, "📦  Ship", Color3.fromRGB(120, 196, 140), function()
		if shipRequested then
			return
		end
		if not checkUsable({
			{ cat = "Wraps", id = choice.wrap, label = "wrapping" },
			{ cat = "Ribbons", id = choice.ribbon, label = "ribbon colour" },
		}) then
			return
		end
		keepCopy = false
		shipRequested = true
		ctx.shipping = true
		if shipButton then
			Kit.setEnabled(shipButton, false)
		end
	end);
	(shipButton :: TextButton).Size = UDim2.fromOffset(280, 60)
	local shelf = State.data.shelf
	local shelfRoom = State.data.shelfOwned == true and type(shelf) == "table" and #shelf < 6 and State.data.carrying ~= true
	if shelfRoom then
		local keepButton = CraftUI.action(ui, "♡  Keep & Ship", Color3.fromRGB(240, 150, 186), function()
			if shipRequested then
				return
			end
			if not checkUsable({
				{ cat = "Wraps", id = choice.wrap, label = "wrapping" },
				{ cat = "Ribbons", id = choice.ribbon, label = "ribbon colour" },
			}) then
				return
			end
			keepCopy = true
			shipRequested = true
			ctx.shipping = true
		end)
		keepButton.Size = UDim2.fromOffset(280, 60)
	end
	updateShipLabel()

	local function cleanupConns()
		inputConn:Disconnect()
		holdConn:Disconnect()
	end
	while alive(myToken) do
		if not waitUntil(myToken, function()
			return shipRequested
		end) then
			cleanupConns()
			return false
		end
		hideHold()
		ui.picker.Visible = false
		if preview then
			preview.model:Destroy()
			preview = nil
		end
		CraftUI.setInstruction(ui, "Packing your squishy…", "")
		local wrap = Catalog.get("Wraps", choice.wrap)
		local rib = Catalog.get("Ribbons", choice.ribbon)
		local box = Props.box(ctx.folder, SquishyBuilder.rgb(wrap.rgb), wrap.pattern, SquishyBuilder.rgb(rib.rgb))
		Props.place(box, base, CFrame.new(0, -2.4, 0))
		Props.setFlaps(box, base, 1)
		local result: any = nil
		task.spawn(function()
			result = Net.call("ShipOrder", { wrap = choice.wrap, ribbon = choice.ribbon, keep = keepCopy })
		end)
		local squishy: Model = ctx.squishy
		animate(myToken, 0.7, function(a)
			Props.place(box, base, CFrame.new(0, -2.4 + 2.4 * ease(a), 0))
			Props.setFlaps(box, base, 1)
			SquishyBuilder.applySquash(squishy, Vector3.new(1 - 0.3 * a, 1 - 0.3 * a, 1 - 0.3 * a))
		end)
		animate(myToken, 0.6, function(a)
			Props.setFlaps(box, base, 1 - ease(a))
		end)
		Audio.play("PressHand", 0.1, 0.6)
		Fx.burst(base:PointToWorldSpace(Vector3.new(0, 2.0, 0)), SquishyBuilder.rgb(rib.rgb), 14)
		task.wait(0.5)
		for _, d in squishy:GetDescendants() do
			if d:IsA("BasePart") then
				d.Transparency = 1
			elseif d:IsA("Decal") then -- also covers Texture
				d.Transparency = 1
			elseif d:IsA("ParticleEmitter") then
				d.Enabled = false
			end
		end
		if not waitUntil(myToken, function()
			return result ~= nil
		end) then
			cleanupConns()
			return false
		end
		if result.ok then
			Audio.play("Ship", 0.05)
			if (result.heartsGained or 0) > 0 then
				State.toast("Five perfect squishies in a row! +1 heart ♡")
			end
			if (result.collectionCoins or 0) > 0 then
				State.toast("New squishy in your collection! +5 coins")
			end
			if keepCopy and result.kept then
				State.toast("A copy is on your shelf ♡")
			elseif keepCopy then
				State.toast("Shipped. The shelf couldn't hold a copy.")
			end
			animate(myToken, 0.9, function(a)
				local e = ease(a)
				Props.place(box, base, CFrame.new(0, 0.6 * math.sin(e * math.pi), -2.2 * e) * CFrame.Angles(0, e * 0.6, 0))
				Props.setTransparency(box, math.max(0, (a - 0.5) * 2))
			end)
			cleanupConns()
			ctx.paid = result.paid
			return true
		end
		-- failed: reopen and let the player retry
		State.toast(result.err or "Couldn't ship – please try again.", "warn")
		if result.stage and result.stage ~= OrderRules.FINISHED then
			cleanupConns()
			return false
		end
		box.model:Destroy()
		squishy:Destroy()
		ctx.squishy = buildSquishy(true, true)
		placeSquishy()
		shipRequested = false
		ctx.shipping = false
		ui.picker.Visible = true
		if shipButton then
			Kit.setEnabled(shipButton, true)
		end
		CraftUI.setInstruction(ui, "Ready to ship again ♡", "")
	end
	cleanupConns()
	return false
end

--------------------------------------------------------------------------------
-- session lifecycle
--------------------------------------------------------------------------------
local function cleanup()
	if not ctx then
		return
	end
	if ctx.loops then
		for _, l in ctx.loops do
			l.stop()
		end
	end
	if ctx.folder then
		ctx.folder:Destroy()
	end
	if ctx.ui then
		CraftUI.destroy(ctx.ui)
	end
	Pointer.reset()
	ctx = nil
end

local function finish(shipped: boolean, paid: number?)
	local wasActive = active
	cleanup()
	active = false
	ProximityPromptService.Enabled = true
	Controls.unlock("crafting")
	if wasActive then
		task.spawn(CameraController.toThirdPerson, 1.0)
		if finishedCallback then
			finishedCallback(shipped, paid)
		end
	end
end

local function leave()
	if not ctx or ctx.leaving then
		return
	end
	ctx.leaving = true
	ctx.cancelled = true
	task.spawn(function()
		Net.call("CancelOrder")
	end)
	State.toast("Order returned to your PC list ♡")
	finish(false, nil)
end

function CraftingController.abort()
	if not active then
		return
	end
	if ctx then
		ctx.cancelled = true
	end
	finish(false, nil)
end

function CraftingController.begin(session: any)
	if active or type(session) ~= "table" or type(session.order) ~= "table" then
		return
	end
	local base = benchFrame()
	if not base then
		State.toast("Workbench not found.", "warn")
		return
	end
	active = true
	token += 1
	local myToken = token
	ProximityPromptService.Enabled = false
	Controls.lock("crafting")
	local folder = Instance.new("Model")
	folder.Name = "SD_Crafting_" .. player.UserId
	folder.Parent = Workspace
	ctx = {
		order = session.order,
		base = base,
		folder = folder,
		choices = table.clone(session.choices or {}),
		serverStage = session.stage,
		cancelled = false,
		loops = {},
		spin = 0,
	}
	ctx.ui = CraftUI.build(session.order, leave)
	if ctx.choices.color then
		ctx.bodyColor = SquishyBuilder.colorFromChoice(ctx.choices.color)
	end

	task.spawn(function()
		local stages: { [string]: (number) -> boolean } = {
			Base = stageBase,
			Mix = stageMix,
			Mold = stageMold,
			Trim = stageTrim,
			Coat = stageCoat,
			Decorate = stageDecorate,
		}
		-- resuming mid-way: rebuild what earlier stages would have produced
		local start = ctx.serverStage or "Base"
		if start ~= "Base" then
			ctx.bodyColor = ctx.bodyColor or SquishyBuilder.colorFromChoice(ctx.choices.color)
			local clear = ctx.choices.base == "jelly"
			if start == "Mix" or start == "Mold" then
				local bowl = Props.bowl(folder)
				Props.place(bowl, base, CFrame.new())
				Props.setLiquid(bowl, base, 0.6, ctx.bodyColor, clear)
				ctx.bowl = bowl
				ctx.mixStart = ctx.bodyColor
			elseif start == "Trim" then
				ctx.squishy = buildSquishy(false, false)
				placeSquishy()
				makeFlash()
			elseif start == "Coat" then
				ctx.squishy = buildSquishy(false, false)
				placeSquishy()
			elseif start == "Decorate" then
				ctx.squishy = buildSquishy(true, false)
				placeSquishy()
			end
			CraftUI.updateWishes(ctx.ui, ctx.order, ctx.choices)
		end
		local stage = start
		while alive(myToken) and stage ~= OrderRules.FINISHED do
			local fn = stages[stage]
			if not fn then
				break
			end
			local ok = fn(myToken)
			if not alive(myToken) then
				return
			end
			if ok then
				stage = ctx.serverStage or OrderRules.nextStage(stage)
			else
				task.wait(0.3)
			end
		end
		if not alive(myToken) then
			return
		end
		local shipped = stageFinish(myToken)
		if alive(myToken) and shipped then
			local paid = ctx.paid
			finish(true, paid)
		end
	end)
end

-- If the server says our session is gone while we're crafting, exit.
State.Changed:Connect(function(s)
	if active and ctx and not ctx.leaving and not ctx.shipping and s.ready and s.session == nil then
		task.delay(0.5, function()
			local cur = State.data
			if active and ctx and not ctx.shipping and not ctx.leaving and cur.session == nil then
				State.toast("Your order was paused – it's back on your PC ♡")
				CraftingController.abort()
			end
		end)
	end
end)

return CraftingController
