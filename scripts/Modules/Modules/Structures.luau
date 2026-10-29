--!strict
-- Part-built structures shared by the Studio world tools (TownGen) and runtime services
-- (ChestService builds its chests here). Every builder takes a CFrame on the ground (front =
-- LookVector) and returns a Model; nothing here has scripts.
--
-- Themes: 0 = hub town, 1-8 = the zones (see THEMES). Huts have an open doorway and a real
-- interior so NPCs can stand inside.

local Structures = {}

local M = Enum.Material
local function hex(h: string): Color3
	return Color3.fromHex(h)
end

export type Theme = {
	Wall: Color3, WallMat: Enum.Material,
	Trim: Color3, TrimMat: Enum.Material,
	Roof: Color3, RoofMat: Enum.Material, RoofStyle: string, -- "gable" | "flat" | "dome"
	Floor: Color3, FloorMat: Enum.Material,
	Light: Color3,
	Stilts: boolean?, Crystals: boolean?, Chimney: boolean?, Antenna: boolean?, Awning: Color3?,
}

Structures.Themes = {
	[0] = { Wall = hex("EAD7B2"), WallMat = M.WoodPlanks, Trim = hex("7A4E2D"), TrimMat = M.Wood, Roof = hex("C2453A"), RoofMat = M.SmoothPlastic, RoofStyle = "gable", Floor = hex("9C6B44"), FloorMat = M.WoodPlanks, Light = hex("FFD9A0"), Chimney = true },
	[1] = { Wall = hex("D9B98C"), WallMat = M.WoodPlanks, Trim = hex("6B4423"), TrimMat = M.Wood, Roof = hex("B5452F"), RoofMat = M.SmoothPlastic, RoofStyle = "gable", Floor = hex("8C5E3C"), FloorMat = M.WoodPlanks, Light = hex("FFD9A0"), Chimney = true },
	[2] = { Wall = hex("E0B97A"), WallMat = M.Sandstone, Trim = hex("9C6B3C"), TrimMat = M.Wood, Roof = hex("C99A5B"), RoofMat = M.Sandstone, RoofStyle = "flat", Floor = hex("C9A06A"), FloorMat = M.Sand, Light = hex("FFC27A"), Awning = hex("D9483B") },
	[3] = { Wall = hex("5B4A33"), WallMat = M.Wood, Trim = hex("3B2F20"), TrimMat = M.Wood, Roof = hex("4F6B3A"), RoofMat = M.Grass, RoofStyle = "gable", Floor = hex("4A3B29"), FloorMat = M.WoodPlanks, Light = hex("A6FF8C"), Stilts = true },
	[4] = { Wall = hex("7A5232"), WallMat = M.Wood, Trim = hex("4A3220"), TrimMat = M.Wood, Roof = hex("F4F8FF"), RoofMat = M.Snow, RoofStyle = "gable", Floor = hex("6B4A2E"), FloorMat = M.WoodPlanks, Light = hex("FFB869"), Chimney = true },
	[5] = { Wall = hex("3A3533"), WallMat = M.Basalt, Trim = hex("FF6A1A"), TrimMat = M.Neon, Roof = hex("2B2626"), RoofMat = M.DiamondPlate, RoofStyle = "flat", Floor = hex("2E2A28"), FloorMat = M.Slate, Light = hex("FF8A3D"), Chimney = true },
	[6] = { Wall = hex("6E6A8F"), WallMat = M.Slate, Trim = hex("B98CFF"), TrimMat = M.Neon, Roof = hex("9FE8FF"), RoofMat = M.Glass, RoofStyle = "dome", Floor = hex("4C4866"), FloorMat = M.Slate, Light = hex("C9A6FF"), Crystals = true },
	[7] = { Wall = hex("F5F2EA"), WallMat = M.Marble, Trim = hex("E8C65A"), TrimMat = M.SmoothPlastic, Roof = hex("6EC6FF"), RoofMat = M.SmoothPlastic, RoofStyle = "dome", Floor = hex("E6E1D6"), FloorMat = M.Marble, Light = hex("FFF4C2") },
	[8] = { Wall = hex("C9CED6"), WallMat = M.Metal, Trim = hex("FF8AD8"), TrimMat = M.Neon, Roof = hex("D8DDE6"), RoofMat = M.Metal, RoofStyle = "dome", Floor = hex("5A6070"), FloorMat = M.DiamondPlate, Light = hex("FFB8EC"), Antenna = true },
} :: { [number]: Theme }

local function part(parent: Instance, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or M.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end
Structures.Part = part

local function model(name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	return m
end

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- turns a Cylinder part upright

local function light(parent: Instance, color: Color3, range: number, brightness: number?)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness or 1.2
	l.Shadows = false
	l.Parent = parent
end

local function sign(parent: BasePart, text: string, face: Enum.NormalId, textColor: Color3?)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.3
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = textColor or Color3.new(1, 1, 1)
	label.Text = text
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.fromHex("2E1A0C")
	stroke.Parent = label
	label.Parent = gui
	gui.Parent = parent
end
Structures.Sign = sign

-- Hut: 24 x 20 footprint (local X x Z), 12-stud walls, open 6-wide doorway in the front
-- (local -Z, the CFrame's LookVector side). Returns the model and the CFrame of the spot
-- inside where an NPC should stand (facing the door).
-- opts (all optional) turn the same hut into many different houses:
--   Wall/WallMat/Trim/TrimMat/Roof/RoofMat/RoofStyle/Chimney  override the theme
--   Width, Depth, Stories (1-2), FrontWindows, Porch, Shutters (Color3), FlowerBoxes (Color3),
--   StoneBase, Fence (picket fence around a front yard), Scale (whole hut, default 1)
export type HutOptions = { [string]: any }
-- Top half of a sphere (diameter d) whose flat bottom sits on cf (a full ball would poke down
-- into the room). Cut with GeometryService; if that fails, a short stack of discs instead.
function Structures.HalfDome(parent: Instance, d: number, cf: CFrame, color: Color3, material: Enum.Material): BasePart
	local ball = part(parent, Vector3.one * d, cf, color, material, Enum.PartType.Ball)
	local cutter = Instance.new("Part")
	cutter.Anchored = true
	cutter.Size = Vector3.new(d + 2, d / 2 + 1, d + 2)
	cutter.CFrame = cf * CFrame.new(0, -(d / 4 + 0.5), 0)
	local ok, result = pcall(function()
		return game:GetService("GeometryService"):SubtractAsync(ball, { cutter })
	end)
	cutter:Destroy()
	if ok and result and result[1] then
		local half = result[1] :: BasePart
		half.Anchored = true
		half.Name = "Dome"
		half.Parent = parent
		ball:Destroy()
		return half
	end
	ball:Destroy()
	local layers = 6
	local first: BasePart? = nil
	for i = 0, layers - 1 do
		local y = (i + 0.5) / layers * d / 2
		local r = math.sqrt(math.max((d / 2) ^ 2 - y ^ 2, 0))
		local disc = part(parent, Vector3.new(d / 2 / layers + 0.1, r * 2, r * 2), cf * CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.pi / 2), color, material, Enum.PartType.Cylinder)
		first = first or disc
	end
	return first :: BasePart
end

-- A wall with real openings. cf = the middle of the wall's bottom edge, local X runs along it.
-- holes = { { x, y, w, h } }: centers along / above the bottom edge. Built from vertical strips,
-- each filled around whatever openings cross it.
type Hole = { x: number, y: number, w: number, h: number }
local function holedWall(parent: Instance, cf: CFrame, length: number, height: number, thick: number, holes: { Hole }, color: Color3, mat: Enum.Material)
	local xs = { -length / 2, length / 2 }
	for _, h in holes do
		table.insert(xs, math.clamp(h.x - h.w / 2, -length / 2, length / 2))
		table.insert(xs, math.clamp(h.x + h.w / 2, -length / 2, length / 2))
	end
	table.sort(xs)
	for i = 1, #xs - 1 do
		local x0, x1 = xs[i], xs[i + 1]
		if x1 - x0 > 0.01 then
			local mid = (x0 + x1) / 2
			local cuts = {}
			for _, h in holes do
				if math.abs(mid - h.x) < h.w / 2 then
					table.insert(cuts, h)
				end
			end
			table.sort(cuts, function(a, b)
				return a.y < b.y
			end)
			local y = 0
			local function fill(top: number)
				if top - y > 0.01 then
					part(parent, Vector3.new(x1 - x0, top - y, thick), cf * CFrame.new(mid, (y + top) / 2, 0), color, mat)
				end
			end
			for _, h in cuts do
				fill(h.y - h.h / 2)
				y = h.y + h.h / 2
			end
			fill(height)
		end
	end
end
Structures.HoledWall = holedWall

function Structures.Hut(themeId: number, cf: CFrame, name: string?, opts: HutOptions?): (Model, CFrame)
	local o: HutOptions = opts or {}
	local th = table.clone(Structures.Themes[themeId] or Structures.Themes[0]) :: any
	for _, key in { "Wall", "WallMat", "Trim", "TrimMat", "Roof", "RoofMat", "RoofStyle", "Chimney", "Light" } do
		if o[key] ~= nil then
			th[key] = o[key]
		end
	end
	local m = model(name or "Hut")
	local W, D, T = o.Width or 24, o.Depth or 20, 1
	local stories = o.Stories or 1
	local H = 12 * stories
	local lift = th.Stilts and 6 or 0
	local base = cf * CFrame.new(0, lift, 0)
	if th.Stilts then
		for _, x in { -W / 2 + 1, W / 2 - 1 } do
			for _, z in { -D / 2 + 1, D / 2 - 1, 0 } do
				part(m, Vector3.new(1.6, lift + 4, 1.6), cf * CFrame.new(x, (lift - 4) / 2, z), th.Trim, th.TrimMat)
			end
		end
		-- ramp up to the door
		local rampLen = 14
		local angle = math.atan2(lift, rampLen)
		part(m, Vector3.new(6, 0.8, math.sqrt(rampLen ^ 2 + lift ^ 2)), cf * CFrame.new(0, lift / 2, -D / 2 - rampLen / 2) * CFrame.Angles(-angle, 0, 0), th.Trim, M.WoodPlanks)
	end
	-- floor (named: PlaceZoneNpcs finds it)
	local floor = part(m, Vector3.new(W, 1, D), base * CFrame.new(0, 0.5, 0), th.Floor, th.FloorMat)
	floor.Name = "Floor"
	-- walls with real openings (windows are see-through, not glass stuck on a solid wall)
	local doorW, doorH = 6, 9
	local frontZ = -D / 2 + T / 2
	local segW = (W - doorW) / 2
	local frontWindows = o.FrontWindows ~= false and segW >= 6
	local WIN = { 6, 4 } -- window center height above the floor, window height
	local UPPER = 18 -- 2nd-story window center height
	part(m, Vector3.new(W, H, T), base * CFrame.new(0, H / 2 + 1, D / 2 - T / 2), th.Wall, th.WallMat)
	for _, side in { -1, 1 } do
		-- side wall runs along local Z; its "along" axis points toward -Z, so a window at z = 1 is x = -1
		local holes = { { x = -1, y = WIN[1], w = 5, h = WIN[2] } }
		if stories > 1 then
			table.insert(holes, { x = -1, y = UPPER, w = 5, h = WIN[2] })
		end
		holedWall(m, base * CFrame.new(side * (W / 2 - T / 2), 1, 0) * CFrame.Angles(0, math.pi / 2, 0), D, H, T, holes, th.Wall, th.WallMat)
		local win = part(m, Vector3.new(0.2, 4, 5), base * CFrame.new(side * (W / 2 - T / 2), 7, 1), th.Light, M.Glass)
		win.Transparency = 0.6
		win.CastShadow = false
		part(m, Vector3.new(T + 0.4, 0.5, 6), base * CFrame.new(side * (W / 2 - T / 2), 4.8, 1), th.Trim, th.TrimMat)
	end
	local frontHoles = { { x = 0, y = doorH / 2, w = doorW, h = doorH } }
	if frontWindows then
		for _, side in { -1, 1 } do
			table.insert(frontHoles, { x = side * (doorW / 2 + segW / 2), y = WIN[1], w = math.min(5, segW - 2), h = WIN[2] })
		end
	end
	if stories > 1 then
		for _, x in { -W / 4 - 1, 0, W / 4 + 1 } do
			table.insert(frontHoles, { x = x, y = UPPER, w = 4, h = WIN[2] })
		end
	end
	holedWall(m, base * CFrame.new(0, 1, frontZ), W, H, T, frontHoles, th.Wall, th.WallMat)
	-- trim: corner posts + door frame
	for _, x in { -W / 2, W / 2 } do
		for _, z in { -D / 2, D / 2 } do
			part(m, Vector3.new(1.4, H + 0.4, 1.4), base * CFrame.new(x, H / 2 + 1, z), th.Trim, th.TrimMat)
		end
	end
	for _, side in { -1, 1 } do
		-- the frame pokes 0.1 into the opening so its faces never sit flush with the wall's (flicker)
		part(m, Vector3.new(0.8, doorH, 1.4), base * CFrame.new(side * (doorW / 2 + 0.3), doorH / 2 + 1, frontZ), th.Trim, th.TrimMat)
	end
	part(m, Vector3.new(doorW + 1.6, 0.8, 1.4), base * CFrame.new(0, doorH + 1.3, frontZ), th.Trim, th.TrimMat)
	-- roof
	local top = H + 1
	if th.RoofStyle == "gable" then
		local rise = math.max(7, W * 0.3)
		local slope = math.sqrt((W / 2 + 1.5) ^ 2 + rise ^ 2)
		local a = math.atan2(rise, W / 2 + 1.5)
		for _, side in { -1, 1 } do
			part(m, Vector3.new(slope, 1, D + 3), base * CFrame.new(side * (W / 4 + 0.75), top + rise / 2, 0) * CFrame.Angles(0, 0, -side * a), th.Roof, th.RoofMat)
		end
		-- gable ends (triangles from two wedges)
		for _, z in { -D / 2 + 0.5, D / 2 - 0.5 } do
			for _, side in { -1, 1 } do
				local w = Instance.new("WedgePart")
				w.Anchored = true
				w.Size = Vector3.new(T, rise, W / 2)
				w.CFrame = base * CFrame.new(side * W / 4, top + rise / 2, z) * CFrame.Angles(0, side > 0 and -math.pi / 2 or math.pi / 2, 0)
				w.Color = th.Wall
				w.Material = th.WallMat
				w.Parent = m
			end
		end
		part(m, Vector3.new(1.2, 1.2, D + 3.4), base * CFrame.new(0, top + rise, 0), th.Trim, th.TrimMat)
	elseif th.RoofStyle == "flat" then
		part(m, Vector3.new(W + 2, 1.2, D + 2), base * CFrame.new(0, top + 0.6, 0), th.Roof, th.RoofMat)
		for _, side in { -1, 1 } do
			part(m, Vector3.new(W + 2, 1.6, 1), base * CFrame.new(0, top + 2, side * (D / 2 + 0.5)), th.Roof, th.RoofMat)
			part(m, Vector3.new(1, 1.6, D + 2), base * CFrame.new(side * (W / 2 + 0.5), top + 2, 0), th.Roof, th.RoofMat)
		end
	else -- dome
		part(m, Vector3.new(W + 2, 1.2, D + 2), base * CFrame.new(0, top + 0.6, 0), th.Trim, th.TrimMat)
		local dome = Structures.HalfDome(m, D + 2, base * CFrame.new(0, top + 1.2, 0), th.Roof, th.RoofMat)
		if th.RoofMat == M.Glass then
			dome.Transparency = 0.4
		end
	end
	if th.Awning then
		local cloth = part(m, Vector3.new(W - 4, 0.4, 7), base * CFrame.new(0, doorH + 2.5, -D / 2 - 3.2) * CFrame.Angles(math.rad(-14), 0, 0), th.Awning, M.Fabric)
		cloth.CastShadow = true
		for _, side in { -1, 1 } do
			part(m, Vector3.new(0.6, doorH + 1.5, 0.6), base * CFrame.new(side * (W / 2 - 3), (doorH + 1.5) / 2, -D / 2 - 6.4), th.Trim, th.TrimMat)
		end
	end
	if th.Chimney then
		local ch = part(m, Vector3.new(3, 8, 3), base * CFrame.new(W / 4 + 2, top + 5, D / 4), th.Trim == th.Wall and th.Roof or Color3.fromHex("7D6E66"), M.Brick)
		local smoke = Instance.new("ParticleEmitter")
		smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
		smoke.Color = ColorSequence.new(Color3.fromHex(themeId == 5 and "3A2A26" or "D9D9D9"))
		smoke.Size = NumberSequence.new(2, 6)
		smoke.Transparency = NumberSequence.new(0.5, 1)
		smoke.Lifetime = NumberRange.new(3, 5)
		smoke.Speed = NumberRange.new(3, 5)
		smoke.Rate = 3
		smoke.EmissionDirection = Enum.NormalId.Top
		smoke.Parent = ch
	end
	if th.Crystals then
		for i = 1, 5 do
			local a = i / 5 * math.pi * 2
			local c = part(m, Vector3.new(2, 7 + i % 3 * 3, 2), base * CFrame.new(math.cos(a) * 7, top + 6 + i % 2 * 2, math.sin(a) * 6) * CFrame.Angles(math.cos(a) * 0.4, a, math.sin(a) * 0.4), i % 2 == 0 and th.Trim or th.Roof, M.Neon)
			c.Transparency = 0.15
		end
	end
	if th.Antenna then
		part(m, Vector3.new(0.6, 10, 0.6), base * CFrame.new(-W / 4, top + D / 2 + 4, 0), th.Trim, th.TrimMat)
		local dish = part(m, Vector3.new(0.6, 6, 6), base * CFrame.new(-W / 4, top + D / 2 + 8, 0) * CFrame.Angles(0, 0, math.rad(60)) * UPRIGHT, th.Wall, M.Metal, Enum.PartType.Cylinder)
		dish.CastShadow = false
	end
	-- house extras ------------------------------------------------------------------------
	local function window(at: CFrame, width: number)
		local pane = part(m, Vector3.new(width, 4, 0.2), at, th.Light, M.Glass)
		pane.Transparency = 0.6
		pane.CastShadow = false
		part(m, Vector3.new(width + 1, 0.5, T + 0.6), at * CFrame.new(0, -2.2, 0), th.Trim, th.TrimMat)
		part(m, Vector3.new(width + 1, 0.5, T + 0.6), at * CFrame.new(0, 2.2, 0), th.Trim, th.TrimMat)
		if o.Shutters then
			for _, side in { -1, 1 } do
				part(m, Vector3.new(1.2, 4.4, 0.3), at * CFrame.new(side * (width / 2 + 0.9), 0, -0.7), o.Shutters, M.WoodPlanks)
			end
		end
		if o.FlowerBoxes then
			part(m, Vector3.new(width + 0.6, 0.9, 1.2), at * CFrame.new(0, -2.9, -1), th.Trim, M.WoodPlanks) -- wider than the opening (no flush faces)
			for i = 1, 3 do
				local flower = part(m, Vector3.one * 0.8, at * CFrame.new(-width / 2 + i * width / 4, -2.2, -1), i == 2 and Color3.new(1, 1, 1) or o.FlowerBoxes, M.SmoothPlastic, Enum.PartType.Ball)
				flower.CanCollide = false
			end
		end
	end
	local frontFace = base * CFrame.new(0, 0, -D / 2 + T / 2)
	if frontWindows then
		for _, side in { -1, 1 } do
			window(frontFace * CFrame.new(side * (doorW / 2 + segW / 2), 7, 0), math.min(5, segW - 2))
		end
	end
	if stories > 1 then
		-- floor band + upper windows on the front and sides
		for _, side in { -1, 1 } do
			part(m, Vector3.new(W + 0.6, 0.8, 0.6), base * CFrame.new(0, 13, side * (D / 2 + 0.1)), th.Trim, th.TrimMat)
			part(m, Vector3.new(0.6, 0.8, D + 0.6), base * CFrame.new(side * (W / 2 + 0.1), 13, 0), th.Trim, th.TrimMat)
			window(base * CFrame.new(side * (W / 2 - T / 2), 19, 1) * CFrame.Angles(0, -side * math.pi / 2, 0), 5)
		end
		for _, x in { -W / 4 - 1, 0, W / 4 + 1 } do
			window(frontFace * CFrame.new(x, 19, 0), 4)
		end
	end
	if o.StoneBase then
		local stone = Color3.fromHex("9C958C")
		for _, side in { -1, 1 } do
			part(m, Vector3.new(W + 1.2, 2, 0.8), base * CFrame.new(0, 1, side * (D / 2 + 0.2)), stone, M.Cobblestone)
			part(m, Vector3.new(0.8, 2, D + 1.2), base * CFrame.new(side * (W / 2 + 0.2), 1, 0), stone, M.Cobblestone)
		end
	end
	if o.Porch then
		local porchD = 7
		-- deck reaches 2 studs below ground so grass can't poke up through it
		part(m, Vector3.new(W - 2, 2.8, porchD), base * CFrame.new(0, -0.6, -D / 2 - porchD / 2), th.Floor, M.WoodPlanks)
		local railZ = -D / 2 - porchD + 0.6
		for _, side in { -1, 1 } do
			part(m, Vector3.new(0.8, 9.6, 0.8), base * CFrame.new(side * (W / 2 - 1.8), 5, railZ), th.Trim, th.TrimMat)
			part(m, Vector3.new((W - doorW) / 2 - 4, 0.4, 0.4), base * CFrame.new(side * (doorW / 2 + (W - doorW) / 4), 3.2, railZ), th.Trim, th.TrimMat)
			-- newel post holding up the rail's inner end, plus balusters along it
			part(m, Vector3.new(0.7, 3.2, 0.7), base * CFrame.new(side * (doorW / 2 + 2), 2.2, railZ), th.Trim, th.TrimMat)
			local x0, x1 = doorW / 2 + 2, W / 2 - 1.8
			for i = 1, math.max(1, math.floor((x1 - x0) / 1.4)) - 1 do
				part(m, Vector3.new(0.25, 2.4, 0.25), base * CFrame.new(side * (x0 + i * (x1 - x0) / math.floor((x1 - x0) / 1.4)), 2, railZ), th.Trim, th.TrimMat)
			end
		end
		part(m, Vector3.new(W, 0.6, porchD + 1.5), base * CFrame.new(0, 10, -D / 2 - porchD / 2) * CFrame.Angles(math.rad(-10), 0, 0), th.Roof, th.RoofMat)
	end
	if o.Fence then
		local yard = 14
		local picket = Color3.fromHex("F5F0E6")
		local function run(a: Vector3, b: Vector3)
			local length = (b - a).Magnitude
			local n = math.max(1, math.floor(length / 1.6))
			for i = 0, n do
				part(m, Vector3.new(0.4, 3, 0.4), base * CFrame.new(a:Lerp(b, i / n) + Vector3.new(0, 1.5, 0)), picket, M.WoodPlanks)
			end
			local mid = (a + b) / 2 + Vector3.new(0, 2.3, 0)
			part(m, Vector3.new(0.2, 0.3, length), base * CFrame.lookAt(mid, b + Vector3.new(0, 2.3, 0)), picket, M.WoodPlanks)
		end
		local fz = -D / 2 - yard
		run(Vector3.new(-W / 2 - 2, 0, -D / 2), Vector3.new(-W / 2 - 2, 0, fz))
		run(Vector3.new(W / 2 + 2, 0, -D / 2), Vector3.new(W / 2 + 2, 0, fz))
		run(Vector3.new(-W / 2 - 2, 0, fz), Vector3.new(-4, 0, fz))
		run(Vector3.new(4, 0, fz), Vector3.new(W / 2 + 2, 0, fz))
	end

	-- interior: table, crates, warm lamp
	local inside = base * CFrame.new(0, 1, 0)
	part(m, Vector3.new(6, 0.6, 3.5), inside * CFrame.new(-6, 3, 5), th.Trim, M.WoodPlanks)
	for _, x in { -8.5, -3.5 } do
		part(m, Vector3.new(0.6, 3, 0.6), inside * CFrame.new(x, 1.5, 5), th.Trim, M.Wood)
	end
	part(m, Vector3.new(3, 3, 3), inside * CFrame.new(8, 1.5, 6.5), Color3.fromHex("9C6B3C"), M.WoodPlanks)
	part(m, Vector3.new(2.4, 2.4, 2.4), inside * CFrame.new(8.3, 4.2, 6.6) * CFrame.Angles(0, 0.4, 0), Color3.fromHex("B5824F"), M.WoodPlanks)
	local bulb = part(m, Vector3.new(1, 1, 1), inside * CFrame.new(0, 10, 0), th.Light, M.Neon, Enum.PartType.Ball)
	bulb.CanCollide = false
	light(bulb, th.Light, 22, 1.4)
	-- NPC stands at the back, facing the doorway
	local npcSpot = base * CFrame.new(0, 1, 4) -- faces the doorway (the CFrame's front)
	-- Scale: grows the whole hut around its ground CFrame (so tall avatars fit through the door)
	local s = o.Scale or 1
	if s ~= 1 then
		m.WorldPivot = cf
		m:ScaleTo(s)
		local rel = cf:ToObjectSpace(npcSpot)
		npcSpot = cf * CFrame.new(rel.Position * s) * rel.Rotation
	end
	m:SetAttribute("Scale", s)
	m.PrimaryPart = floor
	return m, npcSpot
end

-- Round stone fountain with a water bowl and a spray.
function Structures.Fountain(cf: CFrame): Model
	local m = model("Fountain")
	local stone, water = Color3.fromHex("BFB6A8"), Color3.fromHex("4FB7E8")
	part(m, Vector3.new(2, 30, 30), cf * CFrame.new(0, 1, 0) * UPRIGHT, stone, M.Cobblestone, Enum.PartType.Cylinder)
	local pool = part(m, Vector3.new(0.6, 26, 26), cf * CFrame.new(0, 2.1, 0) * UPRIGHT, water, M.Glass, Enum.PartType.Cylinder)
	pool.Transparency = 0.25
	part(m, Vector3.new(7, 3, 3), cf * CFrame.new(0, 5, 0) * UPRIGHT, stone, M.Cobblestone, Enum.PartType.Cylinder)
	part(m, Vector3.new(1.4, 12, 12), cf * CFrame.new(0, 9, 0) * UPRIGHT, stone, M.Cobblestone, Enum.PartType.Cylinder)
	local top = part(m, Vector3.new(0.5, 10, 10), cf * CFrame.new(0, 9.8, 0) * UPRIGHT, water, M.Glass, Enum.PartType.Cylinder)
	top.Transparency = 0.25
	local spout = part(m, Vector3.new(1.5, 4, 1.5), cf * CFrame.new(0, 11.5, 0), stone, M.Cobblestone)
	local spray = Instance.new("ParticleEmitter")
	spray.Color = ColorSequence.new(Color3.fromHex("D9F3FF"))
	spray.Size = NumberSequence.new(0.6, 0.2)
	spray.Transparency = NumberSequence.new(0.2, 1)
	spray.Lifetime = NumberRange.new(1, 1.3)
	spray.Speed = NumberRange.new(14, 18)
	spray.SpreadAngle = Vector2.new(18, 18)
	spray.Acceleration = Vector3.new(0, -30, 0)
	spray.Rate = 60
	spray.EmissionDirection = Enum.NormalId.Top
	spray.Parent = spout
	return m
end

-- Wooden notice board with pinned papers and a title sign. Board face = LookVector side.
function Structures.Board(cf: CFrame, title: string): Model
	local m = model("Board")
	local wood, dark = Color3.fromHex("A9784C"), Color3.fromHex("6B4423")
	for _, x in { -6, 6 } do
		part(m, Vector3.new(1, 11, 1), cf * CFrame.new(x, 5.5, 0), dark, M.Wood)
	end
	local board = part(m, Vector3.new(12, 7, 0.6), cf * CFrame.new(0, 6.5, 0), wood, M.WoodPlanks)
	local header = part(m, Vector3.new(14, 2.6, 0.8), cf * CFrame.new(0, 11.2, 0), Color3.fromHex("FFC21A"), M.SmoothPlastic)
	sign(header, title, Enum.NormalId.Front, Color3.new(1, 1, 1))
	local r = Random.new(7)
	for i = 1, 6 do
		local paper = part(m, Vector3.new(2.6, 3, 0.1), board.CFrame * CFrame.new(-4.2 + ((i - 1) % 3) * 4.2, i <= 3 and 1.5 or -1.7, -0.36) * CFrame.Angles(0, 0, r:NextNumber(-0.15, 0.15)), Color3.fromHex(i % 2 == 0 and "FFF4D6" or "F2DDAA"))
		paper.CanCollide = false
	end
	part(m, Vector3.new(14.6, 0.8, 2.2), cf * CFrame.new(0, 12.8, 0.2), dark, M.Wood) -- overhangs the header ends
	m.PrimaryPart = board
	return m
end

-- Street lamp.
function Structures.Lamp(cf: CFrame, color: Color3?): Model
	local m = model("Lamp")
	local dark = Color3.fromHex("3B3B44")
	part(m, Vector3.new(0.8, 10, 0.8), cf * CFrame.new(0, 5, 0), dark, M.Metal)
	part(m, Vector3.new(2.4, 0.5, 2.4), cf * CFrame.new(0, 10.2, 0), dark, M.Metal)
	local glow = part(m, Vector3.new(1.6, 1.8, 1.6), cf * CFrame.new(0, 11.3, 0), color or Color3.fromHex("FFE3A3"), M.Neon)
	glow.CanCollide = false
	light(glow, color or Color3.fromHex("FFE3A3"), 26, 1.1)
	part(m, Vector3.new(2.6, 0.5, 2.6), cf * CFrame.new(0, 12.4, 0), dark, M.Metal)
	return m
end

-- Market stall: plank counter with produce baskets, striped canopy with a scalloped edge, a
-- hanging title sign and a lantern. There's standing room BEHIND the counter for a vendor.
-- Front = the CFrame's LookVector. Returns the model and the CFrame where the vendor stands
-- (behind the counter, facing customers).
function Structures.Stall(cf: CFrame, color: Color3, title: string?): (Model, CFrame)
	local m = model("Stall")
	local wood, pale, dark = Color3.fromHex("A9784C"), Color3.fromHex("C49A6C"), Color3.fromHex("6B4423")
	local white = Color3.fromHex("FFF8EC")
	local W = 12
	-- counter: dark body, lighter front planks, cream top with a color trim strip
	part(m, Vector3.new(W, 3.2, 2.6), cf * CFrame.new(0, 1.6, 0), dark, M.WoodPlanks)
	for i = 0, 3 do
		part(m, Vector3.new(W - 0.4, 0.7, 0.2), cf * CFrame.new(0, 0.5 + i * 0.75, -1.35), i % 2 == 0 and wood or pale, M.WoodPlanks)
	end
	part(m, Vector3.new(W + 0.6, 0.35, 3.2), cf * CFrame.new(0, 3.35, 0), white, M.WoodPlanks)
	part(m, Vector3.new(W + 0.7, 0.18, 0.15), cf * CFrame.new(0, 3.2, -1.62), color, M.SmoothPlastic)
	-- produce baskets on the counter
	local r = Random.new(math.floor(cf.X * 7 + cf.Z * 3))
	for i, x in { -4.2, 4.2 } do -- baskets on the ends; the middle stays open for the vendor
		part(m, Vector3.new(0.8, 2.2, 2.2), cf * CFrame.new(x, 3.9, -0.3) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromHex("8C5E3C"), M.Fabric, Enum.PartType.Cylinder)
		for j = 1, 4 do
			local fruit = Color3.fromHSV((i * 0.27 + j * 0.05 + r:NextNumber(0, 0.05)) % 1, 0.75, 1)
			part(m, Vector3.one * 0.75, cf * CFrame.new(x + r:NextNumber(-0.5, 0.5), 4.45, -0.3 + r:NextNumber(-0.5, 0.5)), fruit, M.SmoothPlastic, Enum.PartType.Ball).CanCollide = false
		end
	end
	-- posts: front pair at the counter, back pair behind the vendor
	for _, x in { -W / 2 + 0.25, W / 2 - 0.25 } do -- 0.05 proud of the counter ends (no flush faces)
		part(m, Vector3.new(0.6, 9.4, 0.6), cf * CFrame.new(x, 4.7, -1.4), dark, M.Wood)
		part(m, Vector3.new(0.6, 10.4, 0.6), cf * CFrame.new(x, 5.2, 4.6), dark, M.Wood)
	end
	-- back wall with a shelf of jars
	part(m, Vector3.new(W, 6, 0.3), cf * CFrame.new(0, 3, 4.75), wood, M.WoodPlanks)
	part(m, Vector3.new(W - 1, 0.25, 0.9), cf * CFrame.new(0, 4.6, 4.3), pale, M.WoodPlanks)
	for i = 0, 6 do
		local jar = part(m, Vector3.new(0.9, 0.6, 0.6), cf * CFrame.new(-4.5 + i * 1.5, 5.15, 4.3) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromHSV(i / 7, 0.55, 1), M.Glass, Enum.PartType.Cylinder)
		jar.Transparency = 0.25
	end
	-- striped canopy sloping toward the front, with a scalloped valance
	local slope = math.rad(-12)
	for i = 0, 5 do
		-- stripes overlap a hair; the coloured ones are a bit thicker so the overlap never flickers
		part(m, Vector3.new(W / 6 + 0.05, i % 2 == 0 and 0.34 or 0.3, 7.6), cf * CFrame.new(-W / 2 + W / 12 + i * W / 6, 10.1, 1.6) * CFrame.Angles(slope, 0, 0), i % 2 == 0 and color or white, M.Fabric)
	end
	for i = 0, 8 do
		local ball = part(m, Vector3.one * 1.3, cf * CFrame.new(-W / 2 + 0.7 + i * (W - 1.4) / 8, 9.05, -2.25), i % 2 == 0 and color or white, M.Fabric, Enum.PartType.Ball)
		ball.CanCollide = false
	end
	-- title sign standing on the front edge of the canopy (clear of the vendor's face)
	if title then
		local signPart = part(m, Vector3.new(7, 1.6, 0.3), cf * CFrame.new(0, 11.2, -1.7), Color3.fromHex("2B1B12"), M.SmoothPlastic)
		part(m, Vector3.new(7.4, 2, 0.2), cf * CFrame.new(0, 11.2, -1.58), color, M.SmoothPlastic)
		sign(signPart, title, Enum.NormalId.Front, Color3.fromHex("FFF27A"))
	end
	-- lantern
	local lantern = part(m, Vector3.new(0.8, 1, 0.8), cf * CFrame.new(W / 2 - 1.2, 8.2, -1.2), Color3.fromHex("FFE3A3"), M.Neon)
	lantern.CanCollide = false
	light(lantern, Color3.fromHex("FFD9A0"), 16, 1)
	part(m, Vector3.new(1, 0.2, 1), cf * CFrame.new(W / 2 - 1.2, 8.8, -1.2), dark, M.Metal)
	m.PrimaryPart = m:FindFirstChildWhichIsA("BasePart")
	-- vendor stands on a step behind the counter (so they're seen over it), facing the front
	part(m, Vector3.new(W - 2, 1.4, 3.2), cf * CFrame.new(0, 0.7, 2.6), dark, M.WoodPlanks)
	return m, cf * CFrame.new(0, 2.4, 2.6)
end

-- Treasure chest (closed). Lid is a separate part named "Lid" so it can be swung open.
function Structures.Chest(cf: CFrame, tier: number?): Model
	local m = model("Chest")
	local wood = tier and tier >= 5 and Color3.fromHex("4A3B5C") or Color3.fromHex("8C5A2B")
	local gold = Color3.fromHex("FFC21A")
	local body = part(m, Vector3.new(4.4, 2.6, 3), cf * CFrame.new(0, 1.3, 0), wood, M.WoodPlanks)
	body.Name = "Body"
	local lid = part(m, Vector3.new(4.4, 1.2, 3), cf * CFrame.new(0, 3.2, 0), wood, M.WoodPlanks)
	lid.Name = "Lid"
	for _, x in { -1.6, 1.6 } do
		part(m, Vector3.new(0.4, 3.9, 3.1), cf * CFrame.new(x, 1.95, 0), gold, M.Metal)
	end
	local lock = part(m, Vector3.new(0.9, 1, 0.3), cf * CFrame.new(0, 2.5, -1.6), gold, M.Metal)
	lock.Name = "Lock"
	local glow = part(m, Vector3.new(1, 1, 1), cf * CFrame.new(0, 2, 0), gold, M.Neon)
	glow.Name = "Glow"
	glow.Transparency = 1
	glow.CanCollide = false
	light(glow, gold, 14, 1.5)
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Name = "Sparkle"
	sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkle.Color = ColorSequence.new(gold)
	sparkle.Size = NumberSequence.new(0.6, 0)
	sparkle.Lifetime = NumberRange.new(0.8, 1.4)
	sparkle.Speed = NumberRange.new(1, 3)
	sparkle.Rate = 6
	sparkle.SpreadAngle = Vector2.new(180, 180)
	sparkle.Parent = glow
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide = p.Name == "Body"
		end
	end
	m.PrimaryPart = body
	return m
end

-- Leaderboard-style sign (same look as the hub leaderboards): two posts, wooden frame, colored
-- roof and a dark screen with a title and a line of text. Returns the model and its screen part.
function Structures.Signboard(cf: CFrame, title: string, body: string, roofColor: Color3): (Model, BasePart)
	local m = model("Signboard")
	local wood, dark = Color3.fromHex("A9784C"), Color3.fromHex("7A5132")
	for _, x in { -9, 9 } do
		part(m, Vector3.new(1.6, 24, 1.6), cf * CFrame.new(x, 12, 0), dark, M.Wood)
	end
	part(m, Vector3.new(17.6, 19.6, 0.8), cf * CFrame.new(0, 13.5, 0), wood, M.Wood)
	part(m, Vector3.new(21, 1.2, 3.4), cf * CFrame.new(0, 24, 0), roofColor, M.SmoothPlastic)
	local screen = part(m, Vector3.new(16.4, 18.4, 0.4), cf * CFrame.new(0, 13.5, -0.55), Color3.fromHex("2B1B12"), M.SmoothPlastic)
	screen.Name = "Screen"
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Board"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0.2
	local function label(text: string, y: number, h: number, color: Color3)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromScale(0.05, y)
		l.Size = UDim2.fromScale(0.9, h)
		l.Font = Enum.Font.FredokaOne
		l.TextScaled = true
		l.TextWrapped = true
		l.TextColor3 = color
		l.Text = text
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 3
		stroke.Color = Color3.fromHex("1E1430")
		stroke.Parent = l
		l.Parent = gui
	end
	label(title, 0.04, 0.16, roofColor)
	label(body, 0.3, 0.5, Color3.new(1, 1, 1))
	label("[E]", 0.82, 0.12, Color3.fromHex("FFF27A"))
	gui.Parent = screen
	m.PrimaryPart = screen
	return m, screen
end

-- Egg stand: stone pedestal with a big glowing egg, a name + price sign and an "Open" prompt.
-- Returns the model and its ProximityPrompt (the caller names it and wires it up).
function Structures.EggStand(cf: CFrame, title: string, price: number, color: Color3): (Model, ProximityPrompt)
	local m = model("EggStand")
	local stone = Color3.fromHex("BFB6A8")
	part(m, Vector3.new(1.4, 9, 9), cf * CFrame.new(0, 0.7, 0) * UPRIGHT, stone, M.Cobblestone, Enum.PartType.Cylinder)
	part(m, Vector3.new(2.2, 6, 6), cf * CFrame.new(0, 2.5, 0) * UPRIGHT, stone, M.Cobblestone, Enum.PartType.Cylinder)
	local ring = part(m, Vector3.new(0.4, 7, 7), cf * CFrame.new(0, 3.7, 0) * UPRIGHT, color, M.Neon, Enum.PartType.Cylinder)
	ring.Transparency = 0.3
	local egg = part(m, Vector3.one * 5, cf * CFrame.new(0, 6.6, 0), color, M.SmoothPlastic, Enum.PartType.Ball)
	egg.Name = "Egg"
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = Vector3.new(1, 1.3, 1)
	mesh.Parent = egg
	-- spots on the egg
	local r = Random.new(math.floor(cf.X + cf.Z))
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2
		local spot = part(m, Vector3.one * 1.1, cf * CFrame.new(math.cos(a) * 2.2, 6.6 + r:NextNumber(-1.6, 1.8), math.sin(a) * 2.2), Color3.new(1, 1, 1), M.SmoothPlastic, Enum.PartType.Ball)
		spot.Transparency = 0.15
		spot.CanCollide = false
	end
	light(egg, color, 18, 1.4)
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkle.Color = ColorSequence.new(color)
	sparkle.Size = NumberSequence.new(0.8, 0)
	sparkle.Lifetime = NumberRange.new(1, 1.6)
	sparkle.Speed = NumberRange.new(1, 3)
	sparkle.Rate = 8
	sparkle.SpreadAngle = Vector2.new(180, 180)
	sparkle.Parent = egg
	-- name + price floating over the egg (readable from any side)
	local label = Instance.new("BillboardGui")
	label.Name = "EggLabel"
	label.Size = UDim2.fromOffset(220, 74)
	label.StudsOffset = Vector3.new(0, 5.4, 0)
	label.MaxDistance = 90
	label.LightInfluence = 0
	local function line(text: string, y: number, h: number, textColor: Color3)
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Position = UDim2.fromOffset(0, y)
		t.Size = UDim2.new(1, 0, 0, h)
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.TextColor3 = textColor
		t.Text = text
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 3
		stroke.Color = Color3.fromHex("2E1A0C")
		stroke.Parent = t
		t.Parent = label
	end
	line(title, 0, 40, Color3.new(1, 1, 1))
	line(`\u{1F43E} {price} tokens`, 42, 30, Color3.fromHex("FFD34D"))
	label.Parent = egg
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Open"
	prompt.ObjectText = title
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = egg
	m.PrimaryPart = egg
	return m, prompt
end

-- Small campfire with crackling light.
function Structures.Campfire(cf: CFrame): Model
	local m = model("Campfire")
	for i = 1, 4 do
		part(m, Vector3.new(0.8, 0.8, 4), cf * CFrame.Angles(0, i * math.pi / 4, 0) * CFrame.new(0, 0.4, 0), Color3.fromHex("5C3B22"), M.Wood)
	end
	local flame = part(m, Vector3.new(1, 1, 1), cf * CFrame.new(0, 1, 0), Color3.fromHex("FF8A3D"), M.Neon)
	flame.Transparency = 1
	flame.CanCollide = false
	local fire = Instance.new("Fire")
	fire.Size = 4
	fire.Heat = 6
	fire.Parent = flame
	light(flame, Color3.fromHex("FF9A4D"), 18, 1.6)
	return m
end

-- Crate stack / barrels (decor).
function Structures.Crates(cf: CFrame): Model
	local m = model("Crates")
	part(m, Vector3.new(3, 3, 3), cf * CFrame.new(0, 1.5, 0), Color3.fromHex("9C6B3C"), M.WoodPlanks)
	part(m, Vector3.new(3, 3, 3), cf * CFrame.new(3.2, 1.5, 0.4) * CFrame.Angles(0, 0.3, 0), Color3.fromHex("8C5E3C"), M.WoodPlanks)
	part(m, Vector3.new(2.6, 2.6, 2.6), cf * CFrame.new(1.4, 4.3, 0.2) * CFrame.Angles(0, -0.2, 0), Color3.fromHex("B5824F"), M.WoodPlanks)
	part(m, Vector3.new(3.4, 2.4, 2.4), cf * CFrame.new(-3, 1.7, 1) * UPRIGHT, Color3.fromHex("7A4E2D"), M.Wood, Enum.PartType.Cylinder)
	return m
end

-- Zone camps ------------------------------------------------------------------------------------
-- Each zone's camp hut gets its own shape (Hut opts) and its own props, so no two camps look
-- copy-pasted. Scale: the huts are built 1.45x so max-height avatars fit comfortably.
Structures.CampScale = 1.45
Structures.CampHuts = {
	[1] = { Width = 26, Porch = true, FlowerBoxes = hex("FF6FA0"), Shutters = hex("3E7CB1") }, -- Meadow farmhouse
	[2] = { Width = 30, Depth = 20, FrontWindows = true }, -- Desert trading house (flat roof + awning)
	[3] = { Shutters = hex("2E3B23") }, -- Swamp witch hut on stilts (same design, just bigger)
	[4] = { Width = 26, Depth = 22, Stories = 2, StoneBase = true, Shutters = hex("B5452F") }, -- Tundra lodge
	[5] = { Width = 28, Depth = 20, StoneBase = true }, -- Ember forge
	[6] = { Width = 24, Depth = 22 }, -- Crystal mine house (glass dome + crystals)
	[7] = { Width = 26, Depth = 22, Porch = true }, -- Sky temple
	[8] = { Width = 26, Depth = 22 }, -- Celestial observatory
} :: { [number]: HutOptions }

local function ball(m: Instance, d: number, cf: CFrame, color: Color3, mat: Enum.Material?): Part
	return part(m, Vector3.one * d, cf, color, mat, Enum.PartType.Ball)
end
local function cyl(m: Instance, len: number, d: number, cf: CFrame, color: Color3, mat: Enum.Material?): Part
	-- upright cylinder standing on cf
	return part(m, Vector3.new(len, d, d), cf * CFrame.new(0, len / 2, 0) * UPRIGHT, color, mat, Enum.PartType.Cylinder)
end
local function glow(p: BasePart, color: Color3, range: number)
	p.Material = M.Neon
	p.CanCollide = false
	light(p, color, range, 1.3)
end

local PROPS = {}
-- each prop: (m, cf on the ground) -> builds into m

function PROPS.HayBale(m: Instance, cf: CFrame)
	part(m, Vector3.new(4, 3, 3), cf * CFrame.new(0, 1.5, 0), hex("E8C35A"), M.Fabric, Enum.PartType.Cylinder)
	part(m, Vector3.new(4, 3, 3), cf * CFrame.new(3.1, 1.5, 0.6) * CFrame.Angles(0, 0.4, 0) * UPRIGHT, hex("DDB54A"), M.Fabric, Enum.PartType.Cylinder)
	part(m, Vector3.new(4, 3, 3), cf * CFrame.new(1.5, 4.2, 0.3) * CFrame.Angles(0, 0.2, 0) * UPRIGHT, hex("F0CC66"), M.Fabric, Enum.PartType.Cylinder)
end
function PROPS.VeggiePatch(m: Instance, cf: CFrame)
	for row = -1, 1 do
		part(m, Vector3.new(10, 0.6, 1.8), cf * CFrame.new(0, 0.3, row * 2.6), hex("6B4423"), M.Ground)
		for i = -2, 2 do
			local at = cf * CFrame.new(i * 2, 0.6, row * 2.6)
			if row == 0 then -- carrots
				part(m, Vector3.new(0.8, 0.8, 0.8), at * CFrame.new(0, 0.2, 0), hex("FF8A1A"))
				part(m, Vector3.new(0.3, 1.2, 0.3), at * CFrame.new(0, 1.1, 0), hex("4CAF50"))
			else -- cabbages
				ball(m, 1.5, at * CFrame.new(0, 0.6, 0), row < 0 and hex("8BD16A") or hex("A6E07A"))
			end
		end
	end
end
function PROPS.Scarecrow(m: Instance, cf: CFrame)
	local wood = hex("8C5E3C")
	part(m, Vector3.new(0.6, 7, 0.6), cf * CFrame.new(0, 3.5, 0), wood, M.Wood)
	part(m, Vector3.new(6, 0.5, 0.5), cf * CFrame.new(0, 5.2, 0), wood, M.Wood)
	part(m, Vector3.new(2.6, 3, 1.2), cf * CFrame.new(0, 4.6, 0), hex("3E7CB1"), M.Fabric)
	ball(m, 2, cf * CFrame.new(0, 7.2, 0), hex("E8C35A"), M.Fabric)
	cyl(m, 0.4, 3.4, cf * CFrame.new(0, 7.9, 0), hex("8C5E3C"), M.Fabric)
	cyl(m, 1, 1.8, cf * CFrame.new(0, 8.2, 0), hex("8C5E3C"), M.Fabric)
end
function PROPS.Pots(m: Instance, cf: CFrame)
	for i, d in { { 0, 0, 2.6 }, { 2.4, 0.8, 2 }, { -1.6, 1.8, 1.6 } } do
		local at = cf * CFrame.new(d[1], 0, d[2])
		local c = i == 2 and hex("D9483B") or hex("C2653A")
		ball(m, d[3] + 0.4, at * CFrame.new(0, d[3] * 0.55, 0), c, M.Sandstone)
		cyl(m, 0.6, d[3] * 0.55, at * CFrame.new(0, d[3] * 1.05, 0), c, M.Sandstone)
	end
end
function PROPS.Palm(m: Instance, cf: CFrame)
	local trunk = hex("9C6B3C")
	for i = 0, 6 do
		part(m, Vector3.new(1.3 - i * 0.05, 1.6, 1.3 - i * 0.05), cf * CFrame.new(i * 0.25, 0.8 + i * 1.5, 0) * CFrame.Angles(0, i * 0.5, -0.06 * i), i % 2 == 0 and trunk or hex("B5824F"), M.Wood)
	end
	local top = cf * CFrame.new(1.8, 11, 0)
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		part(m, Vector3.new(1.6, 0.3, 6), top * CFrame.Angles(0, a, 0) * CFrame.new(0, -0.6, -2.8) * CFrame.Angles(math.rad(-22), 0, 0), hex("4CAF50"), M.Grass)
	end
	for i = 0, 2 do
		ball(m, 0.9, top * CFrame.new(math.cos(i * 2.1) * 0.6, -0.9, math.sin(i * 2.1) * 0.6), hex("6B4423"))
	end
end
function PROPS.Rug(m: Instance, cf: CFrame)
	part(m, Vector3.new(8, 0.2, 5), cf * CFrame.new(0, 0.1, 0), hex("B5452F"), M.Fabric)
	part(m, Vector3.new(6.4, 0.22, 3.4), cf * CFrame.new(0, 0.12, 0), hex("FFC21A"), M.Fabric)
	part(m, Vector3.new(4.8, 0.24, 1.8), cf * CFrame.new(0, 0.14, 0), hex("3E7CB1"), M.Fabric)
	for _, x in { -2.6, 2.6 } do
		part(m, Vector3.new(1.8, 0.8, 1.6), cf * CFrame.new(x, 0.5, 0), hex("A259FF"), M.Fabric)
	end
end
function PROPS.PetPen(m: Instance, cf: CFrame)
	local wood = hex("C49A6C")
	local function run(a: Vector3, b: Vector3)
		for i = 0, 4 do
			part(m, Vector3.new(0.6, 2.6, 0.6), cf * CFrame.new(a:Lerp(b, i / 4) + Vector3.new(0, 1.3, 0)), wood, M.Wood)
		end
		for _, y in { 1, 2.1 } do
			part(m, Vector3.new(0.3, 0.4, (b - a).Magnitude), cf * CFrame.lookAt((a + b) / 2 + Vector3.new(0, y, 0), b + Vector3.new(0, y, 0)), wood, M.Wood)
		end
	end
	run(Vector3.new(-5, 0, -4), Vector3.new(5, 0, -4))
	run(Vector3.new(5, 0, -4), Vector3.new(5, 0, 4))
	run(Vector3.new(5, 0, 4), Vector3.new(-5, 0, 4))
	run(Vector3.new(-5, 0, 4), Vector3.new(-5, 0, 0))
	part(m, Vector3.new(3, 0.8, 1.4), cf * CFrame.new(-2, 0.4, 2), hex("8C5E3C"), M.WoodPlanks) -- food trough
	part(m, Vector3.new(2.6, 0.3, 1), cf * CFrame.new(-2, 0.85, 2), hex("E8C35A"), M.Fabric)
	ball(m, 1.6, cf * CFrame.new(2, 0.8, -1), hex("FF6FA0")) -- toy ball
end
function PROPS.Cauldron(m: Instance, cf: CFrame)
	-- every layer clears the one below, so nothing flickers: pot ball top 3.9 < rim top 4.0 < brew top 4.08
	ball(m, 4, cf * CFrame.new(0, 1.9, 0), hex("2B2626"), M.Metal)
	cyl(m, 0.45, 4.3, cf * CFrame.new(0, 3.55, 0), hex("1E1A1A"), M.Metal)
	local brew = cyl(m, 0.14, 3.7, cf * CFrame.new(0, 3.94, 0), hex("7CFF4F"))
	glow(brew, hex("7CFF4F"), 16)
	local fx = Instance.new("ParticleEmitter")
	fx.Texture = "rbxasset://textures/particles/smoke_main.dds"
	fx.Color = ColorSequence.new(hex("9CFF7A"))
	fx.Size = NumberSequence.new(1, 3)
	fx.Transparency = NumberSequence.new(0.4, 1)
	fx.Lifetime = NumberRange.new(1.5, 2.5)
	fx.Speed = NumberRange.new(2, 3)
	fx.Rate = 4
	fx.Parent = brew
	for i = 0, 2 do
		local a = i / 3 * math.pi * 2
		part(m, Vector3.new(0.8, 1.6, 0.8), cf * CFrame.new(math.cos(a) * 1.6, 0.5, math.sin(a) * 1.6), hex("2B2626"), M.Metal)
	end
end
function PROPS.Mushrooms(m: Instance, cf: CFrame)
	for i, d in { { 0, 0, 5, hex("A259FF") }, { 3, 1.5, 3.4, hex("FF6FA0") }, { -2.4, 2, 2.4, hex("7CFF4F") } } do
		local at = cf * CFrame.new(d[1], 0, d[2])
		cyl(m, d[3], d[3] * 0.22, at, hex("EDE3CF"))
		local cap = part(m, Vector3.new(d[3] * 0.9, d[3] * 0.45, d[3] * 0.9), at * CFrame.new(0, d[3], 0), d[4], M.SmoothPlastic, Enum.PartType.Ball)
		if i == 3 then
			glow(cap, d[4], 10)
		end
		ball(m, d[3] * 0.14, at * CFrame.new(d[3] * 0.2, d[3] * 1.15, -d[3] * 0.15), hex("FFFFFF"))
	end
end
function PROPS.Firewood(m: Instance, cf: CFrame)
	for row = 0, 2 do
		for i = 0, 3 - row do
			part(m, Vector3.new(4, 1.1, 1.1), cf * CFrame.new(0, 0.55 + row * 1, (i - (3 - row) / 2) * 1.15), i % 2 == 0 and hex("8C5E3C") or hex("7A4E2D"), M.Wood, Enum.PartType.Cylinder)
		end
	end
	part(m, Vector3.new(4.6, 0.3, 5.4), cf * CFrame.new(0, 3.4, 0), hex("F4F8FF"), M.Snow)
end
function PROPS.Snowman(m: Instance, cf: CFrame)
	local snow = hex("F4F8FF")
	ball(m, 4, cf * CFrame.new(0, 1.8, 0), snow, M.Snow)
	ball(m, 3, cf * CFrame.new(0, 4.6, 0), snow, M.Snow)
	ball(m, 2.2, cf * CFrame.new(0, 6.6, 0), snow, M.Snow)
	part(m, Vector3.new(0.4, 0.4, 1.4), cf * CFrame.new(0, 6.6, -1.3), hex("FF8A1A"))
	for _, x in { -0.45, 0.45 } do
		ball(m, 0.35, cf * CFrame.new(x, 7, -0.95), hex("1E1A1A"))
	end
	cyl(m, 0.6, 3.2, cf * CFrame.new(0, 5.4, 0), hex("D9483B"), M.Fabric) -- scarf
	cyl(m, 1.4, 1.8, cf * CFrame.new(0, 7.5, 0), hex("2B2626"))
end
function PROPS.Sled(m: Instance, cf: CFrame)
	local wood = hex("B5452F")
	part(m, Vector3.new(2.6, 0.4, 5), cf * CFrame.new(0, 1.2, 0), wood, M.WoodPlanks)
	for _, x in { -1.1, 1.1 } do
		part(m, Vector3.new(0.3, 0.3, 5.6), cf * CFrame.new(x, 0.3, 0), hex("C9CED6"), M.Metal)
		part(m, Vector3.new(0.3, 1, 0.3), cf * CFrame.new(x, 0.75, -1.6), hex("C9CED6"), M.Metal)
		part(m, Vector3.new(0.3, 1, 0.3), cf * CFrame.new(x, 0.75, 1.6), hex("C9CED6"), M.Metal)
	end
	part(m, Vector3.new(0.3, 1.2, 0.3), cf * CFrame.new(0, 1.2, -3) * CFrame.Angles(math.rad(-50), 0, 0), hex("C9CED6"), M.Metal)
	part(m, Vector3.new(2.2, 1.4, 2), cf * CFrame.new(0, 2.1, 0.8), hex("3E7CB1"), M.Fabric) -- gift sack
end
function PROPS.Anvil(m: Instance, cf: CFrame)
	local iron = hex("4A4646")
	part(m, Vector3.new(2.4, 2.4, 2.4), cf * CFrame.new(0, 1.2, 0), hex("5C3B22"), M.Wood)
	part(m, Vector3.new(1.4, 1, 1), cf * CFrame.new(0, 2.9, 0), iron, M.Metal)
	part(m, Vector3.new(3.4, 0.9, 1.6), cf * CFrame.new(0, 3.8, 0), iron, M.Metal)
	part(m, Vector3.new(1.2, 0.6, 1), cf * CFrame.new(-2.2, 3.9, 0) * CFrame.Angles(0, 0, math.rad(-8)), iron, M.Metal)
	local hot = part(m, Vector3.new(1.8, 0.3, 0.4), cf * CFrame.new(0.4, 4.4, 0), hex("FF8A3D"))
	glow(hot, hex("FF8A3D"), 8)
	part(m, Vector3.new(0.4, 3, 0.4), cf * CFrame.new(1.8, 1.6, -1.6) * CFrame.Angles(0.3, 0, 0.2), hex("8C5E3C"), M.Wood) -- hammer leaning on it
	part(m, Vector3.new(1.4, 0.8, 0.8), cf * CFrame.new(2.1, 3.1, -1.2) * CFrame.Angles(0.3, 0, 0.2), iron, M.Metal)
end
function PROPS.LavaTrough(m: Instance, cf: CFrame)
	local stone = hex("3A3533")
	part(m, Vector3.new(9, 1.6, 1), cf * CFrame.new(0, 0.8, -1.6), stone, M.Basalt)
	part(m, Vector3.new(9, 1.6, 1), cf * CFrame.new(0, 0.8, 1.6), stone, M.Basalt)
	part(m, Vector3.new(1, 1.6, 4.2), cf * CFrame.new(-4, 0.8, 0), stone, M.Basalt)
	part(m, Vector3.new(1, 1.6, 4.2), cf * CFrame.new(4, 0.8, 0), stone, M.Basalt)
	local lava = part(m, Vector3.new(7, 0.4, 2.2), cf * CFrame.new(0, 1.1, 0), hex("FF6A1A"))
	glow(lava, hex("FF6A1A"), 18)
end
function PROPS.WeaponRack(m: Instance, cf: CFrame)
	local wood = hex("5C3B22")
	for _, x in { -2.6, 2.6 } do
		part(m, Vector3.new(0.6, 5, 0.6), cf * CFrame.new(x, 2.5, 0), wood, M.Wood)
	end
	part(m, Vector3.new(6, 0.5, 0.5), cf * CFrame.new(0, 4.4, 0), wood, M.Wood)
	for i = -1, 1 do
		part(m, Vector3.new(0.3, 4.4, 0.15), cf * CFrame.new(i * 1.5, 2.6, -0.4) * CFrame.Angles(0, 0, i * 0.08), hex("C9CED6"), M.Metal)
		part(m, Vector3.new(1.2, 0.3, 0.3), cf * CFrame.new(i * 1.5, 1.6, -0.4), hex("FFC21A"), M.Metal)
	end
end
function PROPS.MineCart(m: Instance, cf: CFrame)
	for _, x in { -1.4, 1.4 } do
		part(m, Vector3.new(0.3, 0.3, 14), cf * CFrame.new(x, 0.15, 0), hex("8A8A8A"), M.Metal)
	end
	for i = -3, 3 do
		part(m, Vector3.new(4, 0.25, 0.8), cf * CFrame.new(0, 0.05, i * 2), hex("6B4423"), M.Wood)
	end
	local body = cf * CFrame.new(0, 1.9, 1)
	part(m, Vector3.new(3.4, 2, 4.4), body, hex("6B5D52"), M.Metal)
	for _, x in { -1.4, 1.4 } do
		for _, z in { -1.4, 1.4 } do
			part(m, Vector3.new(0.5, 1.2, 1.2), cf * CFrame.new(x, 0.7, 1 + z) * UPRIGHT * CFrame.Angles(0, 0, math.pi / 2), hex("2B2626"), M.Metal, Enum.PartType.Cylinder)
		end
	end
	for i = 0, 4 do
		local gem = part(m, Vector3.new(0.9, 1.4, 0.9), body * CFrame.new(-1 + i * 0.5, 1.3, (i % 2) * 0.8 - 0.4) * CFrame.Angles(0.3 * i, i, 0.2), i % 2 == 0 and hex("B98CFF") or hex("9FE8FF"), M.Neon)
		gem.Transparency = 0.1
	end
end
function PROPS.GemCluster(m: Instance, cf: CFrame)
	for i = 0, 6 do
		local a = i / 7 * math.pi * 2
		local h = 3 + (i * 37 % 5)
		local c = part(m, Vector3.new(1.4, h, 1.4), cf * CFrame.new(math.cos(a) * 1.2, h / 2 - 0.3, math.sin(a) * 1.2) * CFrame.Angles(math.cos(a) * 0.35, a, math.sin(a) * 0.35), i % 2 == 0 and hex("B98CFF") or hex("D8C2FF"), M.Glass)
		c.Transparency = 0.15
	end
	local core = part(m, Vector3.new(1.8, 5, 1.8), cf * CFrame.new(0, 2.2, 0), hex("C9A6FF"), M.Neon)
	core.CanCollide = false
	light(core, hex("C9A6FF"), 14, 1.2)
end
function PROPS.Columns(m: Instance, cf: CFrame)
	local marble = hex("F5F2EA")
	for i, h in { 9, 6, 3.5 } do
		local at = cf * CFrame.new((i - 2) * 5, 0, (i % 2) * 1.5)
		part(m, Vector3.new(2.8, 0.8, 2.8), at * CFrame.new(0, 0.4, 0), marble, M.Marble)
		cyl(m, h, 2, at * CFrame.new(0, 0.8, 0), marble, M.Marble)
		if h > 8 then
			part(m, Vector3.new(2.8, 0.8, 2.8), at * CFrame.new(0, h + 1.2, 0), hex("E8C65A"))
		end
	end
	part(m, Vector3.new(2.6, 1.6, 1.8), cf * CFrame.new(3.2, 0.8, -2) * CFrame.Angles(0.2, 0.6, 0.3), marble, M.Marble) -- fallen chunk
end
function PROPS.Flags(m: Instance, cf: CFrame)
	for i, c in { hex("6EC6FF"), hex("E8C65A"), hex("FF8AD8") } do
		local at = cf * CFrame.new((i - 2) * 3.5, 0, 0)
		cyl(m, 10, 0.4, at, hex("E8C65A"), M.Metal)
		part(m, Vector3.new(3.4, 2, 0.15), at * CFrame.new(1.7, 8.8, 0), c, M.Fabric)
		ball(m, 0.7, at * CFrame.new(0, 10.3, 0), hex("FFF4C2"))
	end
end
function PROPS.Telescope(m: Instance, cf: CFrame)
	local metal, brass = hex("5A6070"), hex("E8C65A")
	for i = 0, 2 do
		local a = i / 3 * math.pi * 2
		part(m, Vector3.new(0.4, 5, 0.4), cf * CFrame.new(math.cos(a) * 1, 2.3, math.sin(a) * 1) * CFrame.Angles(math.sin(a) * 0.25, 0, -math.cos(a) * 0.25), metal, M.Metal)
	end
	local tube = cf * CFrame.new(0, 5, 0) * CFrame.Angles(math.rad(35), 0, 0)
	part(m, Vector3.new(7, 1.6, 1.6), tube * CFrame.new(0, 0, -1) * CFrame.Angles(0, math.pi / 2, 0), hex("3E5C8A"), M.Metal, Enum.PartType.Cylinder)
	part(m, Vector3.new(0.6, 2, 2), tube * CFrame.new(0, 0, -4.6) * CFrame.Angles(0, math.pi / 2, 0), brass, M.Metal, Enum.PartType.Cylinder)
	part(m, Vector3.new(0.5, 1.2, 1.2), tube * CFrame.new(0, 0, 2.6) * CFrame.Angles(0, math.pi / 2, 0), brass, M.Metal, Enum.PartType.Cylinder)
end
function PROPS.StarGlobes(m: Instance, cf: CFrame)
	for i, c in { hex("FFB8EC"), hex("9FE8FF"), hex("FFF4C2") } do
		local at = cf * CFrame.new((i - 2) * 3, 0, (i % 2) * 1.2)
		cyl(m, 2.6 + i * 0.6, 0.6, at, hex("5A6070"), M.Metal)
		local orb = ball(m, 1.6, at * CFrame.new(0, 3.6 + i * 0.6, 0), c)
		glow(orb, c, 10)
		part(m, Vector3.new(2.6, 0.15, 2.6), at * CFrame.new(0, 3.6 + i * 0.6, 0) * CFrame.Angles(0.5, i, 0.3), hex("E8C65A"), M.Metal, Enum.PartType.Cylinder).Size = Vector3.new(0.15, 2.6, 2.6)
	end
end
function PROPS.Campfire(m: Instance, cf: CFrame)
	Structures.Campfire(cf).Parent = m
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		part(m, Vector3.new(1.2, 0.8, 1.2), cf * CFrame.new(math.cos(a) * 2.6, 0.3, math.sin(a) * 2.6) * CFrame.Angles(0, a, 0), hex("8A8A8A"), M.Slate)
	end
	part(m, Vector3.new(5, 1.2, 1.4), cf * CFrame.new(0, 0.6, 5.5), hex("7A4E2D"), M.Wood) -- log bench
end
function PROPS.Brazier(m: Instance, cf: CFrame)
	cyl(m, 3, 0.8, cf, hex("2B2626"), M.Metal)
	local bowl = part(m, Vector3.new(1, 2.6, 2.6), cf * CFrame.new(0, 3.3, 0) * UPRIGHT, hex("3A3533"), M.Metal, Enum.PartType.Cylinder)
	local flame = part(m, Vector3.one, bowl.CFrame * CFrame.new(0.8, 0, 0), hex("FF8A3D"))
	flame.Transparency = 1
	flame.CanCollide = false
	local fire = Instance.new("Fire")
	fire.Size = 3
	fire.Heat = 5
	fire.Parent = flame
	light(flame, hex("FF9A4D"), 16, 1.4)
end

-- props per zone: { prop, x, z, yaw } in hut space (hut center at 0, door toward -Z), before scaling
Structures.CampLayouts = {
	[1] = { { "VeggiePatch", 24, -6, 0 }, { "Scarecrow", 24, 6, 0.3 }, { "HayBale", -22, 4, 0.6 }, { "Campfire", -14, -28, 0 } },
	[2] = { { "PetPen", -25, -6, 0 }, { "Palm", 24, 6, 0 }, { "Palm", 31, -31, 2 }, { "Rug", -1, -25, 0 }, { "Pots", 27, -12, 0.4 } },
	[3] = { { "Cauldron", -6, -28, 0 }, { "Mushrooms", 20, -10, 0.5 }, { "Mushrooms", -22, 6, 2.1 } },
	[4] = { { "Firewood", 23, 4, 0 }, { "Snowman", -22, -19, 0.4 }, { "Sled", 24, -11, 0.5 }, { "Campfire", -27, -31, 0 } },
	[5] = { { "Anvil", 6, -24, 0.2 }, { "LavaTrough", -22, -8, 1.57 }, { "WeaponRack", 23, -2, -1.57 }, { "Brazier", -12, -26, 0 }, { "Brazier", 18, -24, 0 } },
	[6] = { { "MineCart", 24, -4, 0 }, { "GemCluster", -22, -10, 0 }, { "GemCluster", 2, -30, 1 } },
	[7] = { { "Columns", -24, -6, 1.57 }, { "Flags", 22, -12, -0.4 } },
	[8] = { { "Telescope", 20, -18, 2.6 }, { "StarGlobes", -22, -10, 1.57 } },
}

-- Name board spot per zone (hut space, before scaling). In the even zones the egg stand stands
-- at about (+13, -26), so their boards go on the other side.
Structures.CampBoards = {
	[1] = { 12, -30 }, [2] = { -14, -30 }, [3] = { 14, -30 }, [4] = { -8, -33 },
	[5] = { -2, -35 }, [6] = { -16, -32 }, [7] = { 12, -30 }, [8] = { -12, -32 },
}

-- Builds one zone's props. place(x, z) returns the ground CFrame (hut space, already scaled
-- by the caller) for each prop; each prop is grown by `scale` around its ground spot.
function Structures.CampDecor(zoneId: number, place: (x: number, z: number) -> CFrame, scale: number?): Model
	local m = model("Decor")
	for _, entry in Structures.CampLayouts[zoneId] or {} do
		local build = PROPS[entry[1]]
		if build then
			local cf = place(entry[2], entry[3]) * CFrame.Angles(0, entry[4], 0)
			local prop = model(entry[1])
			build(prop, cf)
			prop.WorldPivot = cf
			if scale and scale ~= 1 then
				prop:ScaleTo(scale)
			end
			prop.Parent = m
		end
	end
	return m
end
Structures.Props = PROPS

-- Name board for a zone camp: two posts, a plank with the zone name, theme-colored cap.
function Structures.NameBoard(cf: CFrame, text: string, themeId: number): Model
	local th = Structures.Themes[themeId] or Structures.Themes[0]
	local m = model("NameBoard")
	-- posts sit just outside the plank's ends so they never cover the text
	for _, x in { -6.85, 6.85 } do
		part(m, Vector3.new(0.9, 9, 0.9), cf * CFrame.new(x, 4.5, 0), th.Trim, th.TrimMat == M.Neon and M.SmoothPlastic or th.TrimMat)
		ball(m, 1.4, cf * CFrame.new(x, 9.3, 0), th.Light, M.Neon).CanCollide = false
	end
	local plank = part(m, Vector3.new(12.8, 3, 0.6), cf * CFrame.new(0, 6.8, 0), th.Wall, th.WallMat)
	part(m, Vector3.new(15.2, 0.6, 1.3), cf * CFrame.new(0, 8.5, 0), th.Roof, th.RoofMat == M.Glass and M.SmoothPlastic or th.RoofMat) -- overhangs the posts
	sign(plank, text, Enum.NormalId.Front, Color3.fromHex("FFF4D6"))
	sign(plank, text, Enum.NormalId.Back, Color3.fromHex("FFF4D6"))
	return m
end

-- Signpost with one plank.
function Structures.Signpost(cf: CFrame, text: string): Model
	local m = model("Signpost")
	local wood = Color3.fromHex("8C5E3C")
	part(m, Vector3.new(0.8, 8, 0.8), cf * CFrame.new(0, 4, 0), wood, M.Wood)
	local plank = part(m, Vector3.new(8, 2, 0.5), cf * CFrame.new(0, 6.8, -0.5), Color3.fromHex("C49A6C"), M.WoodPlanks)
	sign(plank, text, Enum.NormalId.Front, Color3.fromHex("FFF4D6"))
	return m
end

return Structures
