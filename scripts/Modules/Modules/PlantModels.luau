--!strict
-- Builds the plant shown on a garden plot. Every fruit grows on its own kind of plant.
-- Preferred: a hand-picked painted plant mesh from ServerStorage.Assets.PlantModels.<FruitId>
-- (parts "Leaves" = canopy, "Trunk" = the rest; attributes Hang1..3 = where the fruits hang,
-- model-local with the pivot on the soil, ~8 studs tall at scale 1). Falls back to the
-- primitive builders below when a fruit has no template yet.
--
-- (Builders below: oak, rock tree, windswept tree, flame tree, bubble coral, honey flower, snowy
-- pine, storm tree, magnet arch, crystal tree, giant mushroom, void tree, floating tree, storm
-- cloud, sun/moon tree), all built from primitives so they cost nothing to import. Each ripe fruit slot hangs
-- its own fruit under the canopy, using the real model from ReplicatedStorage.Assets.FruitModels
-- (Model named after the fruit id, e.g. "Ember") when one exists, otherwise a placeholder ball.
-- Every fruit is sized by its weight roll and styled by its own mutation; the leaves/canopy show
-- the plant's BEST mutation ever (what it earns from). Built at scale 1 with the pivot on the
-- soil; GardenService scales it (BaseScale attribute, rarer = bigger) and places it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local Fruits = require(Shared.Config.Fruits)
local Mutations = require(Shared.Config.Mutations)
local Weights = require(Shared.Config.Weights)
local Economy = require(Shared.Economy)

local PlantModels = {}

local TRUNK_COLOR = Color3.fromHex("6B4A2B")
local LEAF_GREEN = Color3.fromHex("4FAE3A")
local FRUIT_SIZE = 1.2 -- fruit size at scale 1 for an average-weight fruit (heavy rolls grow it, see Weights)
-- Imported fruit models show their front when turned 90 degrees; plants are viewed from -Z, so +180.
local FRUIT_FRONT_YAW = 90
local GIANT_SCALE = 1.35
local GIANT_FRUIT = 1.25
local STAGES = 5 -- seed -> sprout -> small -> leafy -> fruiting -> ripe
local SPARKLES = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"


local function part(model: Instance, name: string, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

-- Shape helpers for the plant builders ----------------------------------------------------

local UP = CFrame.Angles(0, 0, math.rad(90)) -- turns a Cylinder part upright
local FIRE = "rbxasset://textures/particles/fire_main.dds"

local function c(hex: string): Color3
	return Color3.fromHex(hex)
end

local function ball(m: Model, name: string, d: number, pos: Vector3, color: Color3, material: Enum.Material?): Part
	local p = part(m, name, Enum.PartType.Ball, Vector3.one * d, CFrame.new(pos), color)
	p.Material = material or Enum.Material.SmoothPlastic
	return p
end

-- Stretched sphere (SpecialMesh follows the part size, so it scales with the model).
local function ellipsoid(m: Model, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = part(m, name, Enum.PartType.Block, size, cf, color)
	p.Material = material or Enum.Material.SmoothPlastic
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

local function block(m: Model, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = part(m, name, Enum.PartType.Block, size, cf, color)
	p.Material = material or Enum.Material.SmoothPlastic
	return p
end

-- Cylinder from a to b.
local function segment(m: Model, name: string, a: Vector3, b: Vector3, d: number, color: Color3, material: Enum.Material?): Part
	local length = (b - a).Magnitude
	local cf = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0)
	local p = part(m, name, Enum.PartType.Cylinder, Vector3.new(length, d, d), cf, color)
	p.Material = material or Enum.Material.SmoothPlastic
	return p
end

-- A bent trunk/branch through several points, with ball joints so the bends look smooth.
local function limb(m: Model, name: string, points: { Vector3 }, d: number, color: Color3, material: Enum.Material?)
	for i = 1, #points - 1 do
		segment(m, name, points[i], points[i + 1], d, color, material)
		if i > 1 then
			ball(m, name, d, points[i], color, material)
		end
	end
end

-- Flat round disc lying in the XZ plane.
local function disc(m: Model, name: string, d: number, h: number, pos: Vector3, color: Color3, material: Enum.Material?): Part
	local p = part(m, name, Enum.PartType.Cylinder, Vector3.new(h, d, d), CFrame.new(pos) * UP, color)
	p.Material = material or Enum.Material.SmoothPlastic
	return p
end

local function glow(parent: Instance, color: Color3, brightness: number, range: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = brightness
	l.Range = range
	l.Parent = parent
end

local function sparkle(parent: Instance, texture: string, color: Color3, rate: number, size: number)
	local e = Instance.new("ParticleEmitter")
	e.Texture = texture
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.Rate = rate
	e.Lifetime = NumberRange.new(0.6, 1.2)
	e.Speed = NumberRange.new(0.5, 1.5)
	e.SpreadAngle = Vector2.new(30, 30)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = parent
end

-- Points on a circle (for hang points / rings).
local function around(radius: number, y: number, count: number, offset: number?): { Vector3 }
	local list = {}
	for i = 1, count do
		local a = (offset or 0) + (i - 1) * math.pi * 2 / count
		table.insert(list, Vector3.new(math.sin(a) * radius, y, -math.cos(a) * radius))
	end
	return list
end

-- Plant builders ---------------------------------------------------------------------------
-- Each builds one fruit's plant at scale 1 (pivot on the soil, front = -Z, about 6-9 studs tall)
-- and returns where the 3 fruits hang (top of each stem). Parts named "Leaves" get recolored by
-- the plant's best mutation. Fruit hangs below its point, up to ~3.4 studs for a HUGE roll, so
-- keep hang points at least ~4 studs up.

type Builder = (model: Model, fruit: any) -> { Vector3 }
local Builders: { [string]: Builder } = {}

-- Sprout: classic round leafy tree.
Builders.Sprout = function(m, fruit)
	local leaf = LEAF_GREEN:Lerp(fruit.Colors[2], 0.25)
	limb(m, "Trunk", { Vector3.new(0, 0, 0), Vector3.new(0.1, 2.4, 0.05), Vector3.new(0, 4.4, 0) }, 0.7, TRUNK_COLOR, Enum.Material.Wood)
	segment(m, "Branch", Vector3.new(0, 3.4, 0), Vector3.new(1.2, 4.6, 0.3), 0.32, TRUNK_COLOR, Enum.Material.Wood)
	segment(m, "Branch", Vector3.new(0, 3.4, 0), Vector3.new(-1.2, 4.6, 0.2), 0.3, TRUNK_COLOR, Enum.Material.Wood)
	ball(m, "Leaves", 3.6, Vector3.new(0, 5.5, 0.1), leaf)
	ball(m, "Leaves", 2.4, Vector3.new(1.55, 5.05, 0.3), leaf)
	ball(m, "Leaves", 2.3, Vector3.new(-1.5, 5.0, 0.2), leaf)
	ball(m, "Leaves", 2.2, Vector3.new(0.2, 5.0, -1.15), leaf:Lerp(Color3.new(1, 1, 1), 0.08))
	ball(m, "Leaves", 2.1, Vector3.new(0, 5.15, 1.25), leaf:Lerp(Color3.new(0, 0, 0), 0.06))
	return { Vector3.new(0.3, 4.1, -1.3), Vector3.new(-1.4, 4.05, 0.7), Vector3.new(1.45, 4.1, 0.6) }
end

-- Stone: stacked rock trunk with mossy boulders.
Builders.Stone = function(m, fruit)
	local rock, moss = c("8D8A85"), c("6E9E4F")
	block(m, "Trunk", Vector3.new(1.8, 1.6, 1.8), CFrame.new(0, 0.8, 0) * CFrame.Angles(0, 0.3, 0), c("74716C"), Enum.Material.Slate)
	block(m, "Trunk", Vector3.new(1.4, 1.6, 1.4), CFrame.new(0.1, 2.3, 0) * CFrame.Angles(0.1, 0.9, 0.05), rock, Enum.Material.Slate)
	block(m, "Trunk", Vector3.new(1.1, 1.4, 1.1), CFrame.new(0, 3.7, 0.05) * CFrame.Angles(-0.08, 0.2, 0.1), c("9A968F"), Enum.Material.Slate)
	ball(m, "Boulder", 3.4, Vector3.new(0, 5.4, 0), rock, Enum.Material.Slate)
	ball(m, "Boulder", 2.4, Vector3.new(1.6, 4.9, 0.3), c("7D7A74"), Enum.Material.Slate)
	ball(m, "Boulder", 2.3, Vector3.new(-1.5, 4.85, 0.1), c("9A968F"), Enum.Material.Slate)
	ellipsoid(m, "Leaves", Vector3.new(3.4, 1.2, 3.2), CFrame.new(0, 6.8, 0), moss, Enum.Material.Grass)
	ellipsoid(m, "Leaves", Vector3.new(2.2, 0.8, 2), CFrame.new(1.6, 6, 0.3), moss, Enum.Material.Grass)
	ellipsoid(m, "Leaves", Vector3.new(2.1, 0.8, 1.9), CFrame.new(-1.5, 5.9, 0.1), moss, Enum.Material.Grass)
	block(m, "Pebble", Vector3.new(0.9, 0.6, 0.8), CFrame.new(1.1, 0.3, -0.8) * CFrame.Angles(0, 0.6, 0), rock, Enum.Material.Slate)
	return { Vector3.new(0.2, 4.0, -1.5), Vector3.new(-1.7, 3.9, -0.3), Vector3.new(1.8, 3.95, -0.2) }
end

-- Breeze: thin windswept trunk with wispy, swept-back leaves.
Builders.Breeze = function(m, fruit)
	local wisp = c("BDEFF5")
	limb(m, "Trunk", { Vector3.new(0, 0, 0), Vector3.new(0.4, 2.2, 0.2), Vector3.new(-0.3, 4.4, 0.1), Vector3.new(0.5, 6.2, 0) }, 0.45, c("C9B79C"), Enum.Material.Wood)
	segment(m, "Branch", Vector3.new(-0.2, 4.2, 0.1), Vector3.new(-1.8, 5.4, 0.4), 0.22, c("C9B79C"), Enum.Material.Wood)
	segment(m, "Branch", Vector3.new(0.3, 5, 0), Vector3.new(1.9, 5.9, -0.4), 0.22, c("C9B79C"), Enum.Material.Wood)
	ellipsoid(m, "Leaves", Vector3.new(4.2, 1, 2.4), CFrame.new(0.8, 6.6, 0) * CFrame.Angles(0, 0, 0.25), wisp)
	ellipsoid(m, "Leaves", Vector3.new(3.6, 0.9, 2.2), CFrame.new(-1.6, 5.8, 0.3) * CFrame.Angles(0, 0.3, -0.2), fruit.Colors[2])
	ellipsoid(m, "Leaves", Vector3.new(3.4, 0.8, 2), CFrame.new(2, 6.1, -0.4) * CFrame.Angles(0, -0.4, 0.3), fruit.Colors[2])
	ellipsoid(m, "Leaves", Vector3.new(2.6, 0.7, 1.8), CFrame.new(0.2, 7.4, 0.2) * CFrame.Angles(0, 0.8, 0.15), wisp)
	for i, y in { 5.2, 6.8 } do
		local streamer = block(m, "Streamer", Vector3.new(2.6, 0.08, 0.3), CFrame.new(2.6 - i, y, 1) * CFrame.Angles(0, 0.4, 0.2), Color3.new(1, 1, 1))
		streamer.Transparency = 0.4
	end
	return { Vector3.new(1.8, 5.3, -0.5), Vector3.new(-1.8, 5.0, 0.4), Vector3.new(0.4, 5.6, 1.2) }
end

-- Ember: charred trunk crowned with layered flames.
Builders.Ember = function(m, fruit)
	local char = c("2A1E1A")
	limb(m, "Trunk", { Vector3.new(0, 0, 0), Vector3.new(-0.2, 2.2, 0), Vector3.new(0.15, 4.4, 0) }, 0.75, char, Enum.Material.Basalt)
	segment(m, "Branch", Vector3.new(0, 3.6, 0), Vector3.new(1.5, 4.5, 0.2), 0.3, char, Enum.Material.Basalt)
	segment(m, "Branch", Vector3.new(0, 3.4, 0), Vector3.new(-1.5, 4.4, 0.1), 0.3, char, Enum.Material.Basalt)
	ellipsoid(m, "Leaves", Vector3.new(4, 3.2, 3.6), CFrame.new(0, 5.6, 0), c("FF7A1A"))
	ellipsoid(m, "Leaves", Vector3.new(2.6, 3.6, 2.4), CFrame.new(0.3, 7, 0.1) * CFrame.Angles(0, 0, -0.1), c("E8352B"))
	ellipsoid(m, "Leaves", Vector3.new(2.4, 2.6, 2.2), CFrame.new(-1.4, 6.2, 0.2) * CFrame.Angles(0, 0, 0.3), c("FF5A1F"))
	ellipsoid(m, "Leaves", Vector3.new(2.2, 2.4, 2), CFrame.new(1.5, 6, -0.1) * CFrame.Angles(0, 0, -0.35), c("FF5A1F"))
	local tip = ellipsoid(m, "Flame", Vector3.new(1.3, 2.6, 1.3), CFrame.new(0.4, 8.6, 0) * CFrame.Angles(0, 0, -0.15), c("FFD34D"), Enum.Material.Neon)
	ellipsoid(m, "Flame", Vector3.new(2.2, 1.8, 2.2), CFrame.new(0, 5.4, -1.2), c("FFB347"), Enum.Material.Neon)
	sparkle(tip, FIRE, c("FF8A3D"), 6, 1.2)
	glow(tip, c("FF8A3D"), 2, 14)
	return { Vector3.new(0.3, 4.2, -1.6), Vector3.new(-1.7, 4.4, 0.4), Vector3.new(1.7, 4.3, 0.5) }
end

-- Bubble: pink coral branches holding glassy bubbles.
Builders.Bubble = function(m, fruit)
	local coral = c("FF8AD8")
	segment(m, "Trunk", Vector3.new(0, 0, 0), Vector3.new(0, 2.6, 0), 0.8, coral)
	local tips = { Vector3.new(-1.8, 5.2, 0.3), Vector3.new(1.7, 5.6, -0.3), Vector3.new(0.2, 6.3, 1.3), Vector3.new(0.1, 6.6, -1.2) }
	for _, tip in tips do
		limb(m, "Trunk", { Vector3.new(0, 2.5, 0), (Vector3.new(0, 2.5, 0) + tip) / 2 + Vector3.new(0, 0.6, 0), tip }, 0.42, coral)
		ball(m, "Leaves", 0.8, tip, c("FFB3E6"))
	end
	for i, spec in { { 2.4, Vector3.new(0, 7.2, 0) }, { 1.6, Vector3.new(-1.6, 6.6, -0.6) }, { 1.4, Vector3.new(1.8, 7, 0.6) }, { 1.1, Vector3.new(0.9, 8.2, -0.4) }, { 0.9, Vector3.new(-0.8, 8.4, 0.7) } } do
		local bubble = ball(m, "Bubble", spec[1], spec[2], i % 2 == 0 and c("7FD6FF") or c("D8F4FF"), Enum.Material.Glass)
		bubble.Transparency = 0.45
	end
	return { Vector3.new(-1.8, 4.9, 0.3), Vector3.new(1.7, 5.3, -0.3), Vector3.new(0.2, 6.0, 1.3) }
end

-- Syrup: giant honey flower with a little beehive.
Builders.Syrup = function(m, fruit)
	local stem, petal = c("6E9E2F"), c("F2C230")
	limb(m, "Trunk", { Vector3.new(0, 0, 0), Vector3.new(0.3, 3, 0.1), Vector3.new(0, 6.2, -0.1) }, 0.6, stem, Enum.Material.Grass)
	ellipsoid(m, "Leaf", Vector3.new(2.4, 0.3, 1), CFrame.new(1, 2.2, 0) * CFrame.Angles(0, 0, 0.5), stem, Enum.Material.Grass)
	ellipsoid(m, "Leaf", Vector3.new(2.2, 0.3, 1), CFrame.new(-0.9, 3.4, 0.2) * CFrame.Angles(0, 0, -0.5), stem, Enum.Material.Grass)
	local head = CFrame.new(0, 6.6, -0.2) * CFrame.Angles(math.rad(-25), 0, 0)
	for i = 1, 10 do
		local a = i * math.pi * 2 / 10
		ellipsoid(m, "Leaves", Vector3.new(1.4, 0.35, 2.6), head * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -2) * CFrame.Angles(0.15, 0, 0), i % 2 == 0 and petal or c("FFD95A"))
	end
	local center = part(m, "Center", Enum.PartType.Cylinder, Vector3.new(0.7, 2.6, 2.6), head * UP, c("8A4B12"))
	center.Material = Enum.Material.Sand
	-- honey drips + hive
	for _, x in { -1.2, 0.4, 1.4 } do
		ellipsoid(m, "Drip", Vector3.new(0.45, 1.1, 0.45), CFrame.new(x, 5.2, -1.4), c("F2A922"), Enum.Material.Glass)
	end
	for i, d in { 1.6, 1.4, 1.0 } do
		ellipsoid(m, "Hive", Vector3.new(d, 0.55, d), CFrame.new(1.1, 1.6 - i * 0.45 + 1.2, 0.9), i % 2 == 0 and c("C98A2E") or c("E8B04A"))
	end
	return { Vector3.new(1.9, 5.4, -0.6), Vector3.new(-1.9, 5.5, -0.4), Vector3.new(0.1, 5.2, 1.6) }
end

-- Frost: snowy pine with an ice-crystal star.
Builders.Frost = function(m, fruit)
	local needle = c("2E6B5A")
	segment(m, "Trunk", Vector3.new(0, 0, 0), Vector3.new(0, 4.2, 0), 0.6, c("5B3A24"), Enum.Material.Wood)
	-- each tier is a short wide disc under a narrower one, so the outline steps in like a pine
	for _, spec in { { 5.6, 4.2 }, { 4.8, 5.0 }, { 4.0, 5.8 }, { 3.2, 6.6 }, { 2.3, 7.4 }, { 1.4, 8.1 } } do
		disc(m, "Leaves", spec[1], 0.9, Vector3.new(0, spec[2], 0), needle, Enum.Material.Grass)
		disc(m, "Leaves", spec[1] * 0.75, 0.5, Vector3.new(0, spec[2] + 0.6, 0), needle:Lerp(Color3.new(0, 0, 0), 0.1), Enum.Material.Grass)
		disc(m, "Snow", spec[1] * 0.55, 0.2, Vector3.new(0, spec[2] + 0.9, 0), c("F4FAFF"), Enum.Material.Snow)
	end
	local star = block(m, "Ice", Vector3.new(0.8, 1.6, 0.8), CFrame.new(0, 8.8, 0) * CFrame.Angles(0, math.rad(45), math.rad(45)), c("BFEFFF"), Enum.Material.Ice)
	star.Transparency = 0.15
	glow(star, c("9FE3FF"), 1.5, 12)
	for _, p in around(2.2, 0.5, 3, 0.5) do
		block(m, "Ice", Vector3.new(0.5, 1.4, 0.5), CFrame.new(p) * CFrame.Angles(0.3, 0, 0.3), c("BFEFFF"), Enum.Material.Ice).Transparency = 0.2
	end
	return { Vector3.new(0, 3.7, -2.3), Vector3.new(-2.1, 3.7, 1.1), Vector3.new(2.1, 3.7, 1.1) }
end

-- Volt: zig-zag storm tree with crackling neon tips.
Builders.Volt = function(m, fruit)
	local bark, spark, bolt = c("2B2F45"), c("FFE53B"), c("2F7DFF")
	limb(m, "Trunk", { Vector3.new(0, 0, 0), Vector3.new(0.6, 1.6, 0), Vector3.new(-0.5, 3.2, 0.1), Vector3.new(0.4, 4.8, 0) }, 0.6, bark, Enum.Material.Slate)
	local tips = { Vector3.new(-2, 6.4, 0.2), Vector3.new(2.1, 6.6, -0.2), Vector3.new(0.2, 7.6, 0.4) }
	for _, tip in tips do
		local start = Vector3.new(0.4, 4.8, 0)
		local mid = (start + tip) / 2 + Vector3.new(tip.X > 0 and -0.6 or 0.6, 0, 0)
		limb(m, "Branch", { start, mid, tip }, 0.32, bark, Enum.Material.Slate)
		local orb = ball(m, "Leaves", 1.6, tip, bolt, Enum.Material.Neon)
		glow(orb, bolt, 1, 8)
		ball(m, "Spark", 0.7, tip + Vector3.new(0, 0.9, 0), spark, Enum.Material.Neon)
	end
	-- little lightning bolts around the crown
	for _, p in around(1.6, 5.6, 4, 0.4) do
		limb(m, "Bolt", { p + Vector3.new(0, 1, 0), p + Vector3.new(0.3, 0.4, 0), p + Vector3.new(-0.2, -0.2, 0), p + Vector3.new(0.2, -0.8, 0) }, 0.12, spark, Enum.Material.Neon)
	end
	return { Vector3.new(-1.3, 5.2, -0.4), Vector3.new(1.4, 5.4, -0.5), Vector3.new(0.3, 6.2, 1.0) }
end

-- Magnet: a red/blue horseshoe arch with fruit hanging inside.
Builders.Magnet = function(m, fruit)
	local red, blue, metal = c("E8352B"), c("2F6BFF"), c("D9DEE5")
	local left = { Vector3.new(-2.2, 0, 0), Vector3.new(-2.3, 2.5, 0), Vector3.new(-2.1, 5, 0), Vector3.new(-1.3, 6.8, 0), Vector3.new(0, 7.4, 0) }
	local right = { Vector3.new(2.2, 0, 0), Vector3.new(2.3, 2.5, 0), Vector3.new(2.1, 5, 0), Vector3.new(1.3, 6.8, 0), Vector3.new(0, 7.4, 0) }
	limb(m, "Leaves", left, 1, red)
	limb(m, "Leaves", right, 1, blue)
	ball(m, "Leaves", 1, Vector3.new(0, 7.4, 0), c("A84AD0"))
	for _, x in { -2.2, 2.2 } do
		segment(m, "Tip", Vector3.new(x, 0, 0), Vector3.new(x, 0.9, 0), 1.15, metal, Enum.Material.Metal)
	end
	-- tufts of leaves on top
	for _, p in { Vector3.new(-0.9, 7.8, 0.2), Vector3.new(0.8, 7.9, -0.2), Vector3.new(0, 8.3, 0) } do
		ball(m, "Tuft", 1.2, p, LEAF_GREEN)
	end
	return { Vector3.new(0, 6.9, 0), Vector3.new(-1.3, 6.2, 0), Vector3.new(1.3, 6.2, 0) }
end

-- Prism: glass trunk with a crown of crystal shards.
Builders.Prism = function(m, fruit)
	local trunk = segment(m, "Trunk", Vector3.new(0, 0, 0), Vector3.new(0, 4.8, 0), 0.7, c("E6F7FF"), Enum.Material.Glass)
	trunk.Transparency = 0.2
	local colors = { c("E6F7FF"), c("C77DFF"), c("7FE3FF"), c("FFB8F0") }
	for i = 1, 9 do
		local a = i * math.pi * 2 / 9
		local lean = math.rad(i % 2 == 0 and 24 or 36)
		local tilt = CFrame.new(0, 4.8, 0) * CFrame.Angles(0, a, 0) * CFrame.Angles(lean, 0, 0)
		local shard = block(m, "Leaves", Vector3.new(0.9, i % 2 == 0 and 4.2 or 3.2, 0.9), tilt * CFrame.new(0, 1.8, -0.5) * CFrame.Angles(0, math.rad(45), 0), colors[i % #colors + 1], Enum.Material.Glass)
		shard.Transparency = 0.15
	end
	local core = block(m, "Leaves", Vector3.new(1.2, 4, 1.2), CFrame.new(0, 7, 0) * CFrame.Angles(0, math.rad(45), 0), c("FFFFFF"), Enum.Material.Neon)
	glow(core, c("E6CCFF"), 2, 14)
	return { Vector3.new(0.2, 5.0, -1.6), Vector3.new(-1.5, 5.0, 0.8), Vector3.new(1.5, 5.0, 0.8) }
end

-- Echo: giant speaker-like mushroom with glowing sound rings.
Builders.Echo = function(m, fruit)
	local cap, spots = c("4A5BD9"), c("5FD0F5")
	segment(m, "Trunk", Vector3.new(0, 0, 0), Vector3.new(0, 5.8, 0), 1.2, c("EDE6D6"))
	disc(m, "Ring", 2.2, 0.3, Vector3.new(0, 4.2, 0), c("D9D2C2"))
	ellipsoid(m, "Leaves", Vector3.new(6.4, 2.6, 6.4), CFrame.new(0, 6.6, 0), cap)
	disc(m, "Gills", 5.6, 0.25, Vector3.new(0, 5.5, 0), c("2E3A99"))
	for _, p in around(2, 7.6, 5, 0.3) do
		ball(m, "Spot", 0.7, p, spots, Enum.Material.Neon)
	end
	ball(m, "Spot", 0.8, Vector3.new(0, 7.9, 0), spots, Enum.Material.Neon)
	for i, y in { 1.2, 2.6 } do
		local ring = disc(m, "Wave", 2.2 + i * 0.8, 0.12, Vector3.new(0, y, 0), spots, Enum.Material.Neon)
		ring.Transparency = 0.55
	end
	return around(2.3, 5.3, 3)
end

-- Rift: twisted void trunk, floating rocks and a portal ring.
Builders.Rift = function(m, fruit)
	local bark, glowColor = c("2A1145"), c("C35BFF")
	limb(m, "Trunk", { Vector3.new(0, 0, 0), Vector3.new(0.5, 1.6, 0.3), Vector3.new(-0.4, 3.2, -0.2), Vector3.new(0.3, 4.6, 0.2) }, 0.65, bark, Enum.Material.Basalt)
	local rocks = { Vector3.new(-1.8, 5.3, 0.3), Vector3.new(1.8, 5.5, -0.2), Vector3.new(0.1, 5.2, 1.6), Vector3.new(0, 6.2, -0.4) }
	for i, p in rocks do
		ball(m, "Leaves", i == 4 and 2.6 or 1.9, p, c("3A1A66"), Enum.Material.Basalt)
		ball(m, "Crack", 0.6, p + Vector3.new(0, -0.7, 0), glowColor, Enum.Material.Neon)
	end
	-- portal ring above the crown
	for i, p in around(1.6, 0, 14) do
		block(m, "Portal", Vector3.new(0.5, 0.5, 0.5), CFrame.new(Vector3.new(p.X, 8.6 - p.Z, 0)) * CFrame.Angles(0, 0, i), glowColor, Enum.Material.Neon)
	end
	local center = ball(m, "PortalCore", 2, Vector3.new(0, 8.6, 0), c("12052A"), Enum.Material.Neon)
	center.Transparency = 0.3
	glow(center, glowColor, 2, 12)
	sparkle(center, "rbxasset://textures/particles/sparkles_main.dds", glowColor, 6, 0.5)
	return { Vector3.new(-1.8, 4.5, 0.3), Vector3.new(1.8, 4.7, -0.2), Vector3.new(0.1, 4.4, 1.6) }
end

-- Gravity: a stump with its crown floating above it, rocks in orbit.
Builders.Gravity = function(m, fruit)
	local bark, aura = c("3B2A55"), c("9B6BFF")
	segment(m, "Trunk", Vector3.new(0, 0, 0), Vector3.new(0, 3.2, 0), 1.1, bark, Enum.Material.Slate)
	disc(m, "Trunk", 1.2, 0.3, Vector3.new(0, 3.3, 0), c("6B4FA0"))
	segment(m, "Trunk", Vector3.new(0, 4.6, 0), Vector3.new(0, 5.6, 0), 0.9, bark, Enum.Material.Slate) -- floating piece
	ball(m, "Leaves", 4.2, Vector3.new(0, 7, 0), c("2A1145"))
	ball(m, "Leaves", 2.4, Vector3.new(1.8, 6.6, 0.4), c("3A1F66"))
	ball(m, "Leaves", 2.3, Vector3.new(-1.8, 6.5, 0.1), c("3A1F66"))
	local band = disc(m, "Orbit", 6.4, 0.15, Vector3.new(0, 6.8, 0), aura, Enum.Material.Neon)
	band.Transparency = 0.5
	for i, p in around(3.3, 6.8, 4, 0.6) do
		ball(m, "Moonlet", 0.7 + (i % 2) * 0.3, p, c("8A7FA8"), Enum.Material.Slate)
	end
	local beam = segment(m, "Pull", Vector3.new(0, 3.4, 0), Vector3.new(0, 4.6, 0), 0.5, aura, Enum.Material.Neon)
	beam.Transparency = 0.4
	glow(beam, aura, 2, 12)
	return { Vector3.new(0.3, 5.4, -1.8), Vector3.new(-1.9, 5.3, 0.5), Vector3.new(1.9, 5.4, 0.6) }
end

-- Tempest: slim trunk under a storm cloud with lightning.
Builders.Tempest = function(m, fruit)
	local cloudA, cloudB, bolt = c("D7DEE8"), c("9AA5B5"), c("2BB3B1")
	limb(m, "Trunk", { Vector3.new(0, 0, 0), Vector3.new(0.2, 3, 0), Vector3.new(-0.1, 5.8, 0) }, 0.5, c("5B6573"), Enum.Material.Slate)
	for _, spec in { { 3.4, Vector3.new(0, 7.2, 0), cloudB }, { 2.8, Vector3.new(1.7, 6.8, 0.2), cloudA }, { 2.7, Vector3.new(-1.7, 6.8, 0), cloudA }, { 2.4, Vector3.new(0.4, 6.7, -1.3), cloudA }, { 2.3, Vector3.new(-0.3, 6.9, 1.3), cloudB }, { 2.2, Vector3.new(0.6, 8.4, 0.2), cloudA } } do
		ball(m, "Leaves", spec[1], spec[2], spec[3])
	end
	for _, p in { Vector3.new(-1.2, 5.6, 0.9), Vector3.new(1.3, 5.6, 0.9) } do
		limb(m, "Bolt", { p, p + Vector3.new(0.4, -0.8, 0), p + Vector3.new(-0.2, -1.4, 0), p + Vector3.new(0.3, -2.4, 0) }, 0.16, bolt, Enum.Material.Neon)
	end
	for _, p in around(1.9, 5.4, 6, 0.2) do
		local drop = ellipsoid(m, "Rain", Vector3.new(0.15, 0.6, 0.15), CFrame.new(p - Vector3.new(0, 1.5, 0)), c("8FD3FF"), Enum.Material.Glass)
		drop.Transparency = 0.3
	end
	return { Vector3.new(0.2, 5.5, -1.7), Vector3.new(-2.0, 5.6, -0.2), Vector3.new(2.0, 5.6, -0.1) }
end

-- Eclipse: half-sun, half-moon crown with a glowing halo.
Builders.Eclipse = function(m, fruit)
	local sun, moon = c("FFC93C"), c("1B2A6B")
	limb(m, "Trunk", { Vector3.new(0, 0, 0), Vector3.new(-0.3, 2.6, 0), Vector3.new(0.2, 5, 0) }, 0.8, c("4A3A2A"), Enum.Material.Wood)
	ball(m, "Leaves", 3.6, Vector3.new(-0.9, 6.6, 0), sun)
	ball(m, "Leaves", 3.6, Vector3.new(0.9, 6.6, 0), moon)
	ball(m, "Leaves", 2.2, Vector3.new(-2.2, 5.9, 0.2), c("FFB020"))
	ball(m, "Leaves", 2.2, Vector3.new(2.2, 5.9, 0.2), c("2A3D8F"))
	local halo = part(m, "Halo", Enum.PartType.Cylinder, Vector3.new(0.2, 8, 8), CFrame.new(0, 6.6, 1.6) * CFrame.Angles(0, math.rad(90), 0), c("FFE9A8"))
	halo.Material = Enum.Material.Neon
	halo.Transparency = 0.6
	local sunOrb = ball(m, "Sun", 1.1, Vector3.new(-2.8, 8.4, -0.3), c("FFE066"), Enum.Material.Neon)
	ball(m, "Moon", 0.9, Vector3.new(2.8, 8.4, -0.3), c("E8EEFF"), Enum.Material.Neon)
	glow(sunOrb, c("FFD27A"), 2.5, 16)
	return { Vector3.new(-1.0, 4.7, -1.3), Vector3.new(1.0, 4.7, -1.3), Vector3.new(0, 4.6, 1.2) }
end

-- Template plants ------------------------------------------------------------------------

local function plantTemplate(fruitId: string): Model?
	local assets = ServerStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("PlantModels")
	local template = folder and folder:FindFirstChild(fruitId)
	return template and template:IsA("Model") and template or nil
end

-- Little living touches on top of the mesh (lights/particles), kept cheap for mobile.
local Extras: { [string]: (canopy: BasePart, color: Color3) -> () } = {
	Ember = function(canopy)
		sparkle(canopy, FIRE, c("FF8A3D"), 5, 1.4)
		glow(canopy, c("FF8A3D"), 2, 14)
	end,
	Volt = function(canopy)
		sparkle(canopy, SPARKLES, c("FFE66B"), 6, 0.8)
		glow(canopy, c("7FD6FF"), 1.5, 12)
	end,
	Frost = function(canopy)
		sparkle(canopy, SPARKLES, c("DFF7FF"), 4, 0.6)
	end,
	Bubble = function(canopy)
		sparkle(canopy, SPARKLES, c("E6C9FF"), 3, 0.7)
	end,
	Magnet = function(canopy)
		sparkle(canopy, SPARKLES, c("FF6B6B"), 3, 0.6)
		sparkle(canopy, SPARKLES, c("6BA8FF"), 3, 0.6)
	end,
	Prism = function(canopy)
		sparkle(canopy, SPARKLES, c("FFFFFF"), 4, 0.6)
		glow(canopy, c("E0B8FF"), 1.2, 10)
	end,
	Echo = function(canopy)
		glow(canopy, c("4F7BFF"), 1.5, 12)
	end,
	Rift = function(canopy)
		sparkle(canopy, SPARKLES, c("B26BFF"), 4, 0.7)
		glow(canopy, c("9B4DFF"), 2, 14)
	end,
	Gravity = function(canopy)
		glow(canopy, c("8C5CFF"), 1.5, 12)
	end,
	Tempest = function(canopy)
		sparkle(canopy, SPARKLES, c("BFF2FF"), 5, 0.8)
		glow(canopy, c("7FD6FF"), 1.5, 12)
	end,
	Eclipse = function(canopy)
		sparkle(canopy, SPARKLES, c("FFE08A"), 5, 0.7)
		glow(canopy, c("FFD34D"), 2, 16)
	end,
	-- boss fruits
	Bramble = function(canopy)
		sparkle(canopy, SPARKLES, c("C77DFF"), 3, 0.6)
	end,
	Dune = function(canopy)
		sparkle(canopy, SMOKE, c("E8C47A"), 2, 1.2)
	end,
	Venom = function(canopy)
		sparkle(canopy, SMOKE, c("7CFF4F"), 3, 1)
		glow(canopy, c("6BD13A"), 1.5, 12)
	end,
	Aurora = function(canopy)
		sparkle(canopy, SPARKLES, c("7FFFD4"), 5, 0.7)
		glow(canopy, c("9FE8FF"), 1.5, 14)
	end,
	Magma = function(canopy)
		sparkle(canopy, FIRE, c("FF6A1A"), 5, 1.3)
		glow(canopy, c("FF6A1A"), 2, 14)
	end,
	Gem = function(canopy)
		sparkle(canopy, SPARKLES, c("FF8AE8"), 6, 0.7)
		glow(canopy, c("FF4FD8"), 1.5, 12)
	end,
	Thunderbird = function(canopy)
		sparkle(canopy, SPARKLES, c("FFE066"), 6, 0.8)
		glow(canopy, c("3FC8FF"), 1.5, 14)
	end,
	Cosmic = function(canopy)
		sparkle(canopy, SPARKLES, c("FFFFFF"), 8, 0.6)
		glow(canopy, c("8C5CFF"), 2, 16)
	end,
}

local function buildFromTemplate(m: Model, template: Model, fruitId: string, color: Color3): { Vector3 }
	local tree = template:Clone()
	tree:PivotTo(CFrame.new())
	local canopy: BasePart? = nil
	for _, d in tree:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Parent = m -- flatten so styleLeaves finds every "Leaves" part
			if d.Name == "Leaves" and not canopy then
				canopy = d
			end
		end
	end
	tree:Destroy()
	local extra = Extras[fruitId]
	if extra and canopy then
		extra(canopy, color)
	end
	local hangs = {}
	for i = 1, 3 do
		local hang = template:GetAttribute(`Hang{i}`)
		if typeof(hang) == "Vector3" then
			table.insert(hangs, hang)
		end
	end
	return hangs
end

local function customFruit(fruitId: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("FruitModels")
	local source = folder and folder:FindFirstChild(fruitId)
	return source and source:Clone()
end

-- Fit a custom model/part into a size-stud box centred on cf.
local function placeCustom(instance: Instance, cf: CFrame, size: number)
	if instance:IsA("BasePart") then
		local largest = math.max(instance.Size.X, instance.Size.Y, instance.Size.Z)
		instance.Size *= size / largest
		instance.CFrame = cf
		instance.Anchored = true
		instance.CanCollide = false
	elseif instance:IsA("Model") then
		local _, box = instance:GetBoundingBox()
		local largest = math.max(box.X, box.Y, box.Z)
		instance:ScaleTo(instance:GetScale() * size / largest)
		instance:PivotTo(cf)
		for _, d in instance:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
			end
		end
	end
end

local function partsOf(instance: Instance): { BasePart }
	if instance:IsA("BasePart") then
		return { instance }
	end
	local list = {}
	for _, d in instance:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	return list
end

local function emitter(parent: Instance, texture: string, color: Color3, rate: number, size: number, speed: number)
	local e = Instance.new("ParticleEmitter")
	e.Name = "MutationFX"
	e.Texture = texture
	e.Color = ColorSequence.new(color)
	e.LightEmission = 0.8
	e.Rate = rate
	e.Lifetime = NumberRange.new(0.8, 1.6)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = parent
end

local function light(parent: Instance, color: Color3, brightness: number, range: number)
	local l = Instance.new("PointLight")
	l.Name = "MutationFX"
	l.Color = color
	l.Brightness = brightness
	l.Range = range
	l.Parent = parent
end

-- Textured meshes (SurfaceAppearance) ignore BasePart.Color, so tint the texture instead.
local function tint(p: BasePart, color: Color3)
	local appearance = p:FindFirstChildOfClass("SurfaceAppearance")
	if appearance then
		local ok = pcall(function()
			(appearance :: any).Color = color
		end)
		if ok then
			return
		end
		appearance:Destroy()
	end
	p.Color = color
end

-- Mutation look on one fruit. Kept modest so a full garden stays cheap on mobile.
local function styleFruit(parts: { BasePart }, mutationId: string)
	local mutation = Mutations.Get(mutationId)
	local anchor = parts[1]
	if not mutation or not anchor then
		return
	end
	if mutationId == "Glowing" then
		for _, p in parts do
			p.Material = Enum.Material.Neon
		end
		light(anchor, anchor.Color, 2, 10)
	elseif mutationId == "Golden" then
		for _, p in parts do
			tint(p, mutation.Color)
			p.Material = Enum.Material.Foil
			p.Reflectance = 0.25
		end
		emitter(anchor, SPARKLES, mutation.Color, 6, 0.5, 1.5)
	elseif mutationId == "Crystal" then
		for _, p in parts do
			tint(p, mutation.Color)
			p.Material = Enum.Material.Glass
			p.Transparency = 0.2
		end
		light(anchor, mutation.Color, 1, 8)
	elseif mutationId == "Corrupted" then
		for _, p in parts do
			tint(p, Color3.fromHex("6A3A82"))
		end
		emitter(anchor, SMOKE, mutation.Color, 5, 0.9, 1)
		light(anchor, mutation.Color, 1.5, 8)
	elseif mutationId == "Celestial" then
		for _, p in parts do
			tint(p, mutation.Color)
			p.Material = Enum.Material.Neon
		end
		emitter(anchor, SPARKLES, Color3.fromHex("FFFFFF"), 12, 0.6, 2.5)
		light(anchor, mutation.Color, 2.5, 12)
	end
	-- Giant is pure size, handled when the fruit is built.
end

-- The canopy shows the plant's best-ever mutation (the one it earns from).
local function styleLeaves(model: Model, mutationId: string)
	local mutation = Mutations.Get(mutationId)
	if not mutation then
		return
	end
	local leaves = {}
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child.Name == "Leaves" then
			table.insert(leaves, child)
		end
	end
	local top = leaves[1]
	if mutationId == "Golden" then
		for _, p in leaves do
			tint(p, Color3.fromHex("E8B83A"))
		end
		if top then
			emitter(top, SPARKLES, mutation.Color, 4, 0.6, 1.5)
		end
	elseif mutationId == "Crystal" then
		for _, p in leaves do
			tint(p, Color3.fromHex("BFF6FF"))
			p.Material = Enum.Material.Glass
			p.Transparency = 0.15
		end
	elseif mutationId == "Corrupted" then
		for _, p in leaves do
			tint(p, Color3.fromHex("2B1B33"))
		end
		if top then
			emitter(top, SMOKE, mutation.Color, 3, 1.2, 1)
		end
	elseif mutationId == "Celestial" then
		for _, p in leaves do
			tint(p, Color3.fromHex("25306B"))
			p.Material = Enum.Material.Neon
		end
		if top then
			emitter(top, SPARKLES, Color3.fromHex("FFFFFF"), 8, 0.7, 2)
		end
	elseif mutationId == "Glowing" then
		if top then
			light(top, mutation.Color, 1.5, 14)
		end
	end
end

-- float = the fruit hovers at hang (no stem), e.g. held in the Magnet tree's pull.
local function buildFruit(model: Model, fruitId: string, index: number, slot: any, hang: Vector3, leafColor: Color3, float: boolean?)
	local fruit = Fruits.Get(fruitId)
	if not fruit then
		return
	end
	local multiplier = Economy.WeightMultiplier(fruitId, slot.Kg)
	local size = FRUIT_SIZE * Weights.VisualScale(multiplier) * (slot.Mut == "Giant" and GIANT_FRUIT or 1)
	local holder = Instance.new("Model")
	holder.Name = `Fruit{index}`
	holder:SetAttribute("Slot", index)
	holder:SetAttribute("Mutation", slot.Mut)
	holder:SetAttribute("Kg", slot.Kg)
	holder.Parent = model

	local fruitCf
	if float then
		fruitCf = CFrame.new(hang) * CFrame.Angles(0, math.rad(FRUIT_FRONT_YAW + 180 - 25 + index * 15), 0)
	else
		part(holder, "Stem", Enum.PartType.Block, Vector3.new(0.14, 0.6, 0.14), CFrame.new(hang + Vector3.new(0, 0.1, 0)), TRUNK_COLOR)
		fruitCf = CFrame.new(hang - Vector3.new(0, size / 2 + 0.1, 0)) * CFrame.Angles(0, math.rad(FRUIT_FRONT_YAW + 180 - 25 + index * 15), math.rad(6))
	end
	local custom = customFruit(fruitId)
	local body: Instance
	if custom then
		placeCustom(custom, fruitCf, size)
		custom.Name = "Body"
		custom.Parent = holder
		body = custom
	else
		body = part(holder, "Body", Enum.PartType.Ball, Vector3.one * size, fruitCf, fruit.Colors[1])
		part(holder, "Leaf", Enum.PartType.Block, Vector3.new(0.6, 0.08, 0.3),
			CFrame.new(hang + Vector3.new(0.25, 0.02, 0)) * CFrame.Angles(0, 0, math.rad(-25)), leafColor)
	end
	local parts = partsOf(body)
	styleFruit(parts, slot.Mut)
	local tier = Weights.TierFor(multiplier)
	if tier and tier.Id == "Huge" and parts[1] then
		emitter(parts[1], SPARKLES, tier.Color, 8, 0.8, 2)
	end
end

-- Builds a tree at the origin (pivot = soil surface). slots = the plant's fruit slots; only ripe
-- ones get a fruit. Caller sets BaseScale, calls SetGrowth and pivots it onto the plot.
function PlantModels.Build(fruitId: string, bestMutation: string, slots: { any }?): Model
	local fruit = Fruits.Get(fruitId)
	assert(fruit, `PlantModels: unknown fruit {fruitId}`)
	local secondary = fruit.Colors[2]

	local model = Instance.new("Model")
	model.Name = "Plant"
	local root = part(model, "Root", Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.2), CFrame.new(), secondary)
	root.Transparency = 1
	model.PrimaryPart = root

	local leafColor = LEAF_GREEN:Lerp(secondary, 0.25)
	local template = plantTemplate(fruitId)
	local float = template ~= nil and template:GetAttribute("FloatFruit") == true
	local hangs
	if template then
		hangs = buildFromTemplate(model, template, fruitId, secondary)
	else
		local builder = Builders[fruitId] or Builders.Sprout
		hangs = builder(model, fruit)
	end

	for index, slot in slots or {} do
		if slot.Ripe and hangs[index] then
			buildFruit(model, fruitId, index, slot, hangs[index], leafColor, float)
		end
	end

	model.WorldPivot = CFrame.new()
	model:SetAttribute("BestMutation", bestMutation)
	if bestMutation ~= "" then
		styleLeaves(model, bestMutation)
	end
	return model
end

-- progress 0..1 -> one of the visible growth stages.
function PlantModels.SetGrowth(model: Model, progress: number)
	local stage = math.floor(math.clamp(progress, 0, 1) * STAGES + 1e-6) -- 0..5
	if model:GetAttribute("Stage") == stage then
		return
	end
	model:SetAttribute("Stage", stage)
	-- BaseScale (set by GardenService) makes rarer plants bigger
	local base = (model:GetAttribute("BaseScale") or 1) * (model:GetAttribute("BestMutation") == "Giant" and GIANT_SCALE or 1)
	model:ScaleTo(base * (0.2 + 0.8 * stage / STAGES))
end

return PlantModels
