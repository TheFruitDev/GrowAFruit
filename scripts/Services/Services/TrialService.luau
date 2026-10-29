--!strict
-- Awakening trials (Config/Trials). Each trial has a portal against its zone's wall; walking in
-- builds the player's PERSONAL instance far off the map (one slot per player):
--   * start area: the trial keeper (quest + "I am ready"), braziers, an exit portal
--   * arena: a walled lava-rimmed ring where the waves spawn (enemies are personal + always aggro)
-- TrialAction "Start" (after talking to the keeper; needs the trial's fruit absorbed) teleports you
-- into the arena: countdown, then the trial: "Waves" (clear every wave) or "Survive" (stay alive
-- SurviveSeconds while enemies keep coming). Dying = back to the start area (the instance stays).
-- Winning records "TrialWin" (the keeper's quest) and sends you back to the start area; claiming
-- from the keeper gives the passive (QuestService payReward). Fire Wave lives in CombatService;
-- Crystallize (trial move) and Crystal Guard (Prism passive) live here, blocked hits in EnemyService.
-- Walking out through the exit portal (or staying away) tears the instance down.
-- Each trial has a Theme for its instance look ("Fire": hot rocks + volcanoes, fire colosseum;
-- "Crystal": crystal spires + geode cave arena; "Cosmic": a floating platform in deep space with
-- giant planets, nebulae and stars, and a chain of planets to hop across instead of an arena).
-- "Obby" mode: low gravity (client), no fruit moves or hover (NoMoves attribute), falling off =
-- back to the start, standing on the last planet's star = win.
-- While you're in an instance the player attributes TrialZone/TrialName set the zone mood + banner;
-- InTrial = trial id while the trial runs. CrystalUntil (server time) = invulnerable + crystal look.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Trials = require(Shared.Config.Trials)
local Quests = require(Shared.Config.Quests)
local Zones = require(Shared.Config.Zones)
local Fruits = require(Shared.Config.Fruits)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local QuestService = require(script.Parent.QuestService)
local EnemyService = require(script.Parent.EnemyService)
local AnnouncementService = require(script.Parent.AnnouncementService)

local TrialService = {}

type Instance_ = {
	Player: Player,
	Trial: Trials.TrialDef,
	Slot: number,
	Model: Model,
	Origin: Vector3,
	StartSpawn: CFrame,
	ArenaCenter: Vector3,
	ArenaSpawn: CFrame,
	Status: string, -- "Idle" | "Countdown" | "Active"
	Wave: number,
	Run: any?,
	LastNear: number,
	EndsAt: number?, -- Survive mode: os.clock() when you've survived long enough
	Planets: { { Pos: Vector3, R: number } }?, -- Obby mode: the planets in order (last = goal)
	Progress: number?, -- Obby mode: furthest planet reached
}

local instances: { [Player]: Instance_ } = {}
local slots: { [number]: boolean } = {}
local runOwner: { [any]: Instance_ } = {} -- EnemyService run -> instance
local portalFront: { [string]: CFrame } = {} -- trial id -> where you come out in the world
local moveReady: { [Player]: number } = {} -- trial move cooldowns (os.clock)
local guardReady: { [Player]: number } = {} -- Crystal Guard passive cooldowns (os.clock)
local wellReady: { [Player]: number } = {} -- Gravitational Force passive cooldowns (os.clock)
local root: Folder

-- Building ------------------------------------------------------------------------------------

local M = Enum.Material

local function part(parent: Instance, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or M.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function wall(parent: Instance, size: Vector3, cf: CFrame)
	local p = part(parent, size, cf, Color3.new(), M.SmoothPlastic)
	p.Transparency = 1
	p.CastShadow = false
	p.Name = "Wall"
end

local function fire(parent: BasePart, size: number, color: Color3)
	local f = Instance.new("Fire")
	f.Size = size
	f.Heat = size
	f.Color = color
	f.SecondaryColor = Color3.fromHex("FFD34D")
	f.Parent = parent
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = size * 3
	light.Brightness = 2
	light.Parent = parent
end

local function brazier(parent: Instance, at: Vector3, color: Color3)
	local stone = Color3.fromHex("3A2E2A")
	part(parent, Vector3.new(3, 4, 3), CFrame.new(at + Vector3.new(0, 2, 0)), stone, M.Basalt)
	local bowl = part(parent, Vector3.new(1.4, 4.4, 4.4), CFrame.new(at + Vector3.new(0, 4.5, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromHex("2A2220"), M.Metal, Enum.PartType.Cylinder)
	local coals = part(parent, Vector3.new(0.4, 3.6, 3.6), CFrame.new(at + Vector3.new(0, 5.1, 0)) * CFrame.Angles(0, 0, math.pi / 2), color, M.Neon, Enum.PartType.Cylinder)
	coals.CanCollide = false
	fire(bowl, 7, color)
end

-- The portal model (world side and instance exit share the look). Returns (model, prompt part).
local function portal(parent: Instance, cf: CFrame, color: Color3, label: string): (Model, BasePart)
	local m = Instance.new("Model")
	m.Name = "Portal"
	local stone = Color3.fromHex("3A2E2A")
	for _, side in { -1, 1 } do
		part(m, Vector3.new(3, 16, 3), cf * CFrame.new(side * 7, 8, 0), stone, M.Basalt)
		part(m, Vector3.new(4, 2, 4), cf * CFrame.new(side * 7, 1, 0), stone, M.Basalt)
	end
	part(m, Vector3.new(18, 3, 3.4), cf * CFrame.new(0, 17, 0), stone, M.Basalt)
	local swirl = part(m, Vector3.new(0.6, 13, 13), cf * CFrame.new(0, 8.5, 0) * CFrame.Angles(0, math.pi / 2, 0), color, M.Neon, Enum.PartType.Cylinder)
	swirl.Transparency = 0.25
	swirl.CanCollide = false
	swirl.Name = "Swirl"
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/fire_main.dds"
	sparks.Color = ColorSequence.new(color, Color3.fromHex("FFD34D"))
	sparks.Size = NumberSequence.new(1.6, 0)
	sparks.Lifetime = NumberRange.new(0.8, 1.4)
	sparks.Rate = 25
	sparks.Speed = NumberRange.new(1, 3)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.LightEmission = 1
	sparks.Parent = swirl
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 22
	light.Brightness = 2.5
	light.Parent = swirl
	-- sign on the lintel (both faces)
	local board = part(m, Vector3.new(14, 2.4, 0.4), cf * CFrame.new(0, 17, -1.9), Color3.fromHex("2A2220"), M.Wood)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0
		local text = Instance.new("TextLabel")
		text.BackgroundTransparency = 1
		text.Size = UDim2.fromScale(1, 1)
		text.Font = Enum.Font.FredokaOne
		text.TextScaled = true
		text.TextColor3 = color
		text.Text = label
		text.Parent = gui
		gui.Parent = board
	end
	brazier(m, (cf * CFrame.new(-11, 0, -2)).Position, color)
	brazier(m, (cf * CFrame.new(11, 0, -2)).Position, color)
	m.PrimaryPart = swirl
	m.Parent = parent
	return m, swirl
end

local function prompt(parent: BasePart, name: string, action: string, object: string): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.Name = name
	p.ActionText = action
	p.ObjectText = object
	p.KeyboardKeyCode = Enum.KeyCode.E
	p.HoldDuration = 0.4
	p.MaxActivationDistance = 14
	p.RequiresLineOfSight = false
	p.Parent = parent
	return p
end

-- Enclosures (so a trial never feels like floating in the sky) ------------------------------------

-- Ring of segments around `center`: build(cf, width) is called with each segment's CFrame (facing
-- the center, at radius) and width.
local function ring(center: Vector3, radius: number, count: number, y: number, build: (cf: CFrame, width: number, i: number) -> ())
	local width = 2 * math.pi * radius / count + 0.6
	for i = 1, count do
		local a = (i - 0.5) / count * math.pi * 2
		local at = center + Vector3.new(math.cos(a) * radius, y, math.sin(a) * radius)
		build(CFrame.lookAt(at, Vector3.new(center.X, at.Y, center.Z)), width, i)
	end
end

local function smoke(parent: BasePart, color: Color3)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.fromHex("4A3A34"), Color3.fromHex("2A2220"))
	e.Size = NumberSequence.new(6, 16)
	e.Transparency = NumberSequence.new(0.35, 1)
	e.Lifetime = NumberRange.new(5, 8)
	e.Rate = 4
	e.Speed = NumberRange.new(6, 10)
	e.SpreadAngle = Vector2.new(15, 15)
	e.Parent = parent
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/fire_main.dds"
	sparks.Color = ColorSequence.new(color, Color3.fromHex("FFD34D"))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(2, 0)
	sparks.Lifetime = NumberRange.new(1, 2)
	sparks.Rate = 12
	sparks.Speed = NumberRange.new(12, 22)
	sparks.SpreadAngle = Vector2.new(25, 25)
	sparks.Acceleration = Vector3.new(0, -12, 0)
	sparks.Parent = parent
end

-- A volcano: stacked, narrowing basalt rings with lava streaks and a smoking crater.
local function volcano(parent: Instance, base: Vector3, height: number, radius: number, color: Color3)
	local layers = 7
	for i = 0, layers - 1 do
		local t = i / layers
		local r = radius * (1 - t * 0.68)
		local h = height / layers
		local shade = Color3.fromHex("2E2422"):Lerp(Color3.fromHex("4A3A34"), t)
		part(parent, Vector3.new(h + 0.5, r * 2, r * 2), CFrame.new(base + Vector3.new(0, h * (i + 0.5), 0)) * CFrame.Angles(0, 0, math.pi / 2), shade, M.Basalt, Enum.PartType.Cylinder)
	end
	-- lava running down two sides
	for _, a in { 0.6, 2.9 } do
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local streak = part(parent, Vector3.new(2.4, height * 0.85, 1), CFrame.lookAt(base + dir * radius * 0.62 + Vector3.new(0, height * 0.45, 0), base + Vector3.new(0, height * 1.6, 0)) * CFrame.Angles(math.rad(-90), 0, 0), Color3.fromHex("FF5A1F"), M.Neon)
		streak.CanCollide = false
	end
	local crater = part(parent, Vector3.new(1, radius * 0.55, radius * 0.55), CFrame.new(base + Vector3.new(0, height + 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromHex("FF7A1A"), M.Neon, Enum.PartType.Cylinder)
	crater.CanCollide = false
	smoke(crater, color)
	local glow = Instance.new("PointLight")
	glow.Color = color
	glow.Range = 40
	glow.Brightness = 3
	glow.Parent = crater
end

-- Start area: a ring of jagged hot rock spires (glowing cracks) and volcanoes all around.
local function hotRockRing(parent: Instance, origin: Vector3, color: Color3)
	local rng = Random.new(5)
	-- scorched ground out to the rocks
	part(parent, Vector3.new(2, 132, 132), CFrame.new(origin - Vector3.new(0, 5, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromHex("3A2420"), M.CrackedLava, Enum.PartType.Cylinder)
	ring(origin, 60, 26, 0, function(cf, width, i)
		local h = rng:NextNumber(26, 46)
		local w = width * rng:NextNumber(1.2, 1.6)
		local spire = cf * CFrame.new(0, h / 2 - 5, 0) * CFrame.Angles(rng:NextNumber(-0.12, 0.12), rng:NextNumber(-0.4, 0.4), rng:NextNumber(-0.12, 0.12))
		part(parent, Vector3.new(w, h, w * 0.8), spire, Color3.fromHex("2E2422"):Lerp(Color3.fromHex("4A3530"), rng:NextNumber()), M.Basalt)
		-- glowing crack facing the platform
		local crack = part(parent, Vector3.new(0.6, h * 0.6, 0.3), spire * CFrame.new(rng:NextNumber(-w * 0.25, w * 0.25), rng:NextNumber(-h * 0.15, h * 0.15), -w * 0.4 - 0.1) * CFrame.Angles(0, 0, rng:NextNumber(-0.4, 0.4)), Color3.fromHex("FF6A1A"), M.Neon)
		crack.CanCollide = false
		if i % 3 == 0 then
			-- a smaller boulder in front
			local b = rng:NextNumber(5, 8)
			part(parent, Vector3.new(b, b * 0.7, b), cf * CFrame.new(rng:NextNumber(-4, 4), b * 0.2 - 3, -6) * CFrame.Angles(rng:NextNumber(), rng:NextNumber(), 0), Color3.fromHex("2A2220"), M.Basalt)
		end
	end)
	-- volcanoes beyond the rocks (none toward the arena, +Z)
	for _, v in { { -2.4, 105, 70, 34 }, { -1.6, 125, 95, 44 }, { -0.8, 110, 60, 30 }, { -3.1, 120, 80, 38 }, { 0.1, 115, 66, 32 } } do
		local a = v[1]
		volcano(parent, origin + Vector3.new(math.cos(a) * v[2], -8, math.sin(a) * v[2]), v[3], v[4], color)
	end
	-- drifting embers over the platform
	local air = part(parent, Vector3.new(80, 1, 80), CFrame.new(origin + Vector3.new(0, 30, 0)), color)
	air.Transparency = 1
	air.CanCollide = false
	local embers = Instance.new("ParticleEmitter")
	embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	embers.Color = ColorSequence.new(Color3.fromHex("FF8A3D"), Color3.fromHex("FFD34D"))
	embers.LightEmission = 1
	embers.Size = NumberSequence.new(0.5, 0)
	embers.Lifetime = NumberRange.new(4, 7)
	embers.Rate = 18
	embers.Speed = NumberRange.new(1, 3)
	embers.EmissionDirection = Enum.NormalId.Bottom
	embers.SpreadAngle = Vector2.new(60, 60)
	embers.Parent = air
end

-- Arena: a fire colosseum. Podium wall, three tiers of seats, a tall arched outer wall with
-- banners and braziers, and a big iron gate behind where you enter.
local function fireColosseum(parent: Instance, center: Vector3, r: number, color: Color3)
	local stone = Color3.fromHex("4A3530")
	local dark = Color3.fromHex("2E2422")
	local lava = Color3.fromHex("FF5A1F")
	local cloth = Color3.fromHex("B3261E")
	local count = 32
	-- podium wall right behind the fighting ring
	ring(center, r + 5, count, 0, function(cf, width)
		part(parent, Vector3.new(width, 14, 3), cf * CFrame.new(0, 6, 0), stone, M.Basalt)
		local trim = part(parent, Vector3.new(width, 0.8, 3.4), cf * CFrame.new(0, 13.2, 0), lava, M.Neon)
		trim.CanCollide = false
	end)
	-- seating tiers
	for tier = 1, 3 do
		ring(center, r + 6 + tier * 6, count, 0, function(cf, width)
			part(parent, Vector3.new(width, 6, 6.2), cf * CFrame.new(0, 10 + tier * 5, 0), tier % 2 == 0 and dark or stone, M.Slate)
		end)
	end
	-- outer arched wall
	ring(center, r + 30, count, 0, function(cf, width, i)
		part(parent, Vector3.new(width, 44, 4), cf * CFrame.new(0, 20, 1), dark, M.Basalt)
		-- pillar between arches
		part(parent, Vector3.new(3, 46, 5), cf * CFrame.new(width / 2, 21, 0), stone, M.Basalt)
		-- glowing arch window
		local window = part(parent, Vector3.new(width * 0.38, 7, 0.4), cf * CFrame.new(0, 32, -1.1), Color3.fromHex("5A1A0C"), M.Neon)
		window.Transparency = 0.35
		window.CanCollide = false
		local arch = part(parent, Vector3.new(0.4, width * 0.38, width * 0.38), cf * CFrame.new(0, 35.5, -1.1) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromHex("5A1A0C"), M.Neon, Enum.PartType.Cylinder)
		arch.Transparency = 0.35
		arch.CanCollide = false
		part(parent, Vector3.new(width * 0.5 + 1.5, 1.2, 1), cf * CFrame.new(0, 36.6, -1.2), stone, M.Basalt)
		part(parent, Vector3.new(width + 1, 2, 6), cf * CFrame.new(0, 43, 0), stone, M.Basalt)
		if i % 4 == 0 then
			-- banner with a flame stripe
			local banner = part(parent, Vector3.new(width * 0.55, 14, 0.3), cf * CFrame.new(0, 22, -1.4), cloth, M.Fabric)
			banner.CanCollide = false
			local stripe = part(parent, Vector3.new(width * 0.18, 10, 0.32), cf * CFrame.new(0, 22, -1.45), Color3.fromHex("FFB13D"), M.Fabric)
			stripe.CanCollide = false
		elseif i % 4 == 2 then
			local bowl = part(parent, Vector3.new(2, 5, 5), cf * CFrame.new(0, 45, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromHex("2A2220"), M.Metal, Enum.PartType.Cylinder)
			fire(bowl, 9, color)
		end
	end)
	-- the gate you entered through (behind the spawn, -Z)
	local gateAt = center + Vector3.new(0, 0, -(r + 5.5))
	local gateCf = CFrame.lookAt(gateAt, Vector3.new(center.X, gateAt.Y, center.Z))
	for x = -6, 6, 2 do
		part(parent, Vector3.new(0.7, 13, 0.7), gateCf * CFrame.new(x, 6.5, -0.3), Color3.fromHex("1E1A18"), M.Metal)
	end
	for y = 2, 12, 3.5 do
		part(parent, Vector3.new(14, 0.6, 0.6), gateCf * CFrame.new(0, y, -0.3), Color3.fromHex("1E1A18"), M.Metal)
	end
	-- a lava sea far below everything
	local sea = part(parent, Vector3.new(700, 2, 700), CFrame.new(center + Vector3.new(0, -26, -85)), Color3.fromHex("FF4A12"), M.Neon)
	sea.CanCollide = false
	local seaCrust = part(parent, Vector3.new(700, 2, 700), CFrame.new(center + Vector3.new(0, -24.5, -85)), Color3.fromHex("3A1A12"), M.CrackedLava)
	seaCrust.Transparency = 0.35
	seaCrust.CanCollide = false
end

-- Crystal theme ----------------------------------------------------------------------------------

-- One glowing crystal: a tall hexagon-ish prism (two crossed blocks) with a pointed tip.
local function crystal(parent: Instance, cf: CFrame, height: number, width: number, color: Color3)
	for _, turn in { 0, math.pi / 3, -math.pi / 3 } do
		local body = part(parent, Vector3.new(width, height, width * 0.6), cf * CFrame.new(0, height / 2, 0) * CFrame.Angles(0, turn, 0), color, M.Glass)
		body.Transparency = 0.25
		body.CastShadow = false
	end
	local tip = Instance.new("WedgePart")
	tip.Anchored = true
	tip.Size = Vector3.new(width * 0.6, width * 0.9, width * 0.5)
	tip.CFrame = cf * CFrame.new(0, height + width * 0.45, 0)
	tip.Color = color
	tip.Material = M.Glass
	tip.Transparency = 0.2
	tip.Parent = parent
	local core = part(parent, Vector3.new(width * 0.35, height * 0.8, width * 0.35), cf * CFrame.new(0, height * 0.45, 0), color:Lerp(Color3.new(1, 1, 1), 0.4), M.Neon)
	core.CanCollide = false
	core.Transparency = 0.3
end

local function glow(parent: BasePart, color: Color3, range: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = 2
	light.Parent = parent
end

local function sparkles(parent: BasePart, color: Color3, rate: number)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	e.LightEmission = 1
	e.Size = NumberSequence.new(0.6, 0)
	e.Lifetime = NumberRange.new(2, 4)
	e.Rate = rate
	e.Speed = NumberRange.new(0.5, 2)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Parent = parent
end

-- Start area: a ring of big leaning crystal clusters and dark cave rock all around.
local function crystalRing(parent: Instance, origin: Vector3, color: Color3)
	local rng = Random.new(6)
	local palette = { color, Color3.fromHex("9FF3FF"), Color3.fromHex("FF8AD8"), Color3.fromHex("D8C2FF") }
	part(parent, Vector3.new(2, 132, 132), CFrame.new(origin - Vector3.new(0, 5, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromHex("2A2540"), M.Slate, Enum.PartType.Cylinder)
	ring(origin, 60, 22, 0, function(cf, width, i)
		local h = rng:NextNumber(30, 50)
		local w = width * rng:NextNumber(1.3, 1.7)
		part(parent, Vector3.new(w, h, w * 0.9), cf * CFrame.new(0, h / 2 - 5, 3) * CFrame.Angles(rng:NextNumber(-0.1, 0.1), rng:NextNumber(-0.4, 0.4), rng:NextNumber(-0.1, 0.1)), Color3.fromHex("3A3550"):Lerp(Color3.fromHex("4C4866"), rng:NextNumber()), M.Slate)
		local lean = CFrame.Angles(rng:NextNumber(-0.35, -0.1), 0, rng:NextNumber(-0.25, 0.25))
		crystal(parent, cf * CFrame.new(rng:NextNumber(-3, 3), -2, -3) * lean, rng:NextNumber(10, 22), rng:NextNumber(3, 5), palette[(i % #palette) + 1])
		if i % 2 == 0 then
			crystal(parent, cf * CFrame.new(rng:NextNumber(-5, 5), -2, -7) * CFrame.Angles(rng:NextNumber(-0.5, -0.2), 0, rng:NextNumber(-0.4, 0.4)), rng:NextNumber(5, 9), rng:NextNumber(1.8, 2.6), palette[((i + 1) % #palette) + 1])
		end
	end)
	-- cave ceiling far above (dark), with hanging crystals
	local roof = part(parent, Vector3.new(4, 150, 150), CFrame.new(origin + Vector3.new(0, 62, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromHex("1E1A2E"), M.Slate, Enum.PartType.Cylinder)
	roof.CastShadow = false
	for i = 1, 10 do
		local a = i / 10 * math.pi * 2
		local at = origin + Vector3.new(math.cos(a) * rng:NextNumber(15, 45), 60, math.sin(a) * rng:NextNumber(15, 45))
		crystal(parent, CFrame.new(at) * CFrame.Angles(math.pi, rng:NextNumber(0, 6), 0), rng:NextNumber(6, 12), rng:NextNumber(2, 3.5), palette[(i % #palette) + 1])
	end
	local air = part(parent, Vector3.new(80, 1, 80), CFrame.new(origin + Vector3.new(0, 20, 0)), color)
	air.Transparency = 1
	air.CanCollide = false
	sparkles(air, color, 14)
	glow(air, color, 60)
end

-- Arena: a geode cave. Tall crystal walls all around, hanging crystals and a dark cave roof.
local function crystalCavern(parent: Instance, center: Vector3, r: number, color: Color3)
	local rng = Random.new(16)
	local palette = { color, Color3.fromHex("9FF3FF"), Color3.fromHex("FF8AD8"), Color3.fromHex("D8C2FF") }
	-- geode rim: rock wall behind the fighting ring
	ring(center, r + 6, 30, 0, function(cf, width)
		part(parent, Vector3.new(width, 16, 5), cf * CFrame.new(0, 7, 1), Color3.fromHex("3A3550"), M.Slate)
		local vein = part(parent, Vector3.new(width, 0.8, 5.4), cf * CFrame.new(0, 14.6, 1), color, M.Neon)
		vein.CanCollide = false
	end)
	-- crystal wall: big crystals leaning in from the rim, rising like the inside of a geode
	ring(center, r + 12, 26, 0, function(cf, width, i)
		local h = rng:NextNumber(28, 46)
		crystal(parent, cf * CFrame.new(rng:NextNumber(-2, 2), 0, 2) * CFrame.Angles(rng:NextNumber(-0.45, -0.2), 0, rng:NextNumber(-0.2, 0.2)), h, rng:NextNumber(5, 8), palette[(i % #palette) + 1])
	end)
	ring(center, r + 26, 22, 0, function(cf, width)
		part(parent, Vector3.new(width + 2, 70, 8), cf * CFrame.new(0, 30, 2), Color3.fromHex("2A2540"), M.Slate)
	end)
	-- cave roof + hanging crystals
	local roof = part(parent, Vector3.new(6, (r + 30) * 2, (r + 30) * 2), CFrame.new(center + Vector3.new(0, 66, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromHex("1E1A2E"), M.Slate, Enum.PartType.Cylinder)
	roof.CastShadow = false
	for i = 1, 14 do
		local a = i / 14 * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
		local at = center + Vector3.new(math.cos(a) * rng:NextNumber(12, r), 63, math.sin(a) * rng:NextNumber(12, r))
		crystal(parent, CFrame.new(at) * CFrame.Angles(math.pi, rng:NextNumber(0, 6), 0), rng:NextNumber(8, 16), rng:NextNumber(2.5, 4), palette[(i % #palette) + 1])
	end
	local air = part(parent, Vector3.new(r * 2, 1, r * 2), CFrame.new(center + Vector3.new(0, 24, 0)), color)
	air.Transparency = 1
	air.CanCollide = false
	sparkles(air, color, 20)
	glow(air, color, 80)
end

-- Cosmic theme -----------------------------------------------------------------------------------

local function ball(parent: Instance, size: number, at: Vector3, color: Color3, material: Enum.Material?): Part
	local b = part(parent, Vector3.one * size, CFrame.new(at), color, material or M.SmoothPlastic, Enum.PartType.Ball)
	b.CastShadow = false
	return b
end

-- Saturn-style ring around a planet (decoration, not solid).
local function planetRing(parent: Instance, at: Vector3, radius: number, color: Color3, tilt: number)
	local ringPart = part(parent, Vector3.new(0.3, radius * 2, radius * 2), CFrame.new(at) * CFrame.Angles(tilt, 0.4, math.pi / 2), color, M.Neon, Enum.PartType.Cylinder)
	ringPart.Transparency = 0.55
	ringPart.CanCollide = false
	ringPart.CastShadow = false
end

-- Deep space all around: giant far planets, glowing nebula clouds and lots of stars.
local function cosmicSky(parent: Instance, center: Vector3, color: Color3)
	local rng = Random.new(8)
	local tints = { Color3.fromHex("FF8AD8"), Color3.fromHex("8C5CFF"), Color3.fromHex("3FC8E8"), Color3.fromHex("FFE066") }
	-- giant planets far away
	for i, info in { { 500, 160, -0.3 }, { 420, 90, 0.4 }, { 560, 220, 1.1 }, { 380, 60, 2.2 }, { 520, 120, 3.4 }, { 450, 70, 4.6 } } do
		local a = info[3]
		local at = center + Vector3.new(math.cos(a) * info[1], rng:NextNumber(-60, 120), math.sin(a) * info[1])
		local planet = ball(parent, info[2], at, tints[(i % #tints) + 1]:Lerp(Color3.fromHex("1E1430"), 0.35))
		planet.CanCollide = false
		if i % 2 == 1 then
			planetRing(parent, at, info[2] * 0.85, tints[((i + 1) % #tints) + 1], rng:NextNumber(-0.5, 0.5))
		end
	end
	-- nebula clouds (big soft glowing blobs)
	for i = 1, 10 do
		local a = rng:NextNumber(0, math.pi * 2)
		local at = center + Vector3.new(math.cos(a) * rng:NextNumber(250, 380), rng:NextNumber(-120, 160), math.sin(a) * rng:NextNumber(250, 380))
		local cloud = ball(parent, rng:NextNumber(80, 150), at, tints[(i % #tints) + 1], M.Neon)
		cloud.Transparency = 0.88
		cloud.CanCollide = false
	end
	-- stars
	for _ = 1, 160 do
		local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.6, 1), rng:NextNumber(-1, 1))
		if dir.Magnitude > 0.1 then
			local star = ball(parent, rng:NextNumber(0.8, 2.2), center + dir.Unit * rng:NextNumber(300, 480), Color3.new(1, 1, 1):Lerp(tints[rng:NextInteger(1, #tints)], 0.3), M.Neon)
			star.CanCollide = false
		end
	end
	local air = part(parent, Vector3.new(80, 1, 80), CFrame.new(center + Vector3.new(0, 25, 0)), color)
	air.Transparency = 1
	air.CanCollide = false
	sparkles(air, color, 10)
end

-- Start area decor: little moons and orbs floating around the platform.
local function cosmicRing(parent: Instance, origin: Vector3, color: Color3)
	local rng = Random.new(9)
	ring(origin, 44, 10, 0, function(cf, _width, i)
		local at = (cf * CFrame.new(0, rng:NextNumber(4, 18), 0)).Position
		local moon = ball(parent, rng:NextNumber(4, 9), at, i % 2 == 0 and Color3.fromHex("C9CED6") or color:Lerp(Color3.new(1, 1, 1), 0.3))
		moon.CanCollide = false
		if i % 3 == 0 then
			planetRing(parent, at, moon.Size.X * 0.9, color, rng:NextNumber(-0.6, 0.6))
		end
	end)
	cosmicSky(parent, origin, color)
end

-- A fading planet loops: solid -> blinking (warning) -> gone (see-through, no collision). Runs until
-- the instance is torn down. offset = where in the cycle it starts (so they don't all sync up).
local function fadeLoop(planet: BasePart, offset: number)
	local course = Trials.ObbyCourse
	local function look(transparency: number, solid: boolean)
		planet.Transparency = transparency
		planet.CanCollide = solid
		for _, d in planet:GetDescendants() do
			if d:IsA("BasePart") then
				d.Transparency = math.max(transparency, d:GetAttribute("BaseTransparency") or 0)
			end
		end
	end
	for _, d in planet:GetDescendants() do
		if d:IsA("BasePart") then
			d:SetAttribute("BaseTransparency", d.Transparency)
		end
	end
	task.wait(offset)
	while planet.Parent do
		look(0.15, true)
		task.wait(course.FadeSolid)
		-- warning: blink fast
		local blinkEnd = os.clock() + course.FadeWarn
		local on = false
		while planet.Parent and os.clock() < blinkEnd do
			on = not on
			look(on and 0.6 or 0.15, true)
			task.wait(0.12)
		end
		look(0.88, false)
		task.wait(course.FadeGone)
	end
end

-- The obby: a progressively tighter zigzag with alternating climbs and drops in low gravity, with
-- fading planets in the second half. The last planet is a safe finish.
local function cosmicObby(parent: Instance, from: Vector3, color: Color3): { { Pos: Vector3, R: number } }
	local course = Trials.ObbyCourse
	local rng = Random.new(course.Seed)
	local tints = { Color3.fromHex("8C5CFF"), Color3.fromHex("FF8AD8"), Color3.fromHex("3FC8E8"), Color3.fromHex("FFB13D"), Color3.fromHex("5BE36B"), Color3.fromHex("C9CED6") }
	local planets = {}
	local at = from
	local radius = course.StartRadius
	for i = 1, Trials.ObbyPlanets do
		if i > 1 then
			local difficulty = (i - 2) / math.max(Trials.ObbyPlanets - 2, 1)
			local nextRadius = i == Trials.ObbyPlanets and course.GoalRadius
				or course.RadiusStart + (course.RadiusEnd - course.RadiusStart) * difficulty
					+ rng:NextNumber(-course.RadiusVariation, course.RadiusVariation)
			local gap = course.GapStart + (course.GapEnd - course.GapStart) * difficulty
			local side = (i % 2 == 0 and 1 or -1)
				* (course.SideStart + (course.SideEnd - course.SideStart) * difficulty)
			local forward = math.sqrt(math.max((radius + nextRadius + gap) ^ 2 - side ^ 2, 1))
			local rise = course.HeightPattern[((i - 2) % #course.HeightPattern) + 1]
			at = at + Vector3.new(side, rise, forward)
			radius = nextRadius
		end
		local tint = tints[(i % #tints) + 1]
		local difficulty = (i - 2) / math.max(Trials.ObbyPlanets - 2, 1)
		-- fading planets: icy glass so players learn to spot them (never the first or last planet)
		local fades = i > 1 and i < Trials.ObbyPlanets and difficulty >= course.FadeFrom and i % course.FadeEvery == 0
		if fades then
			tint = Color3.fromHex("BFEFFF")
		end
		local planet = ball(parent, radius * 2, at, tint, fades and M.Glass or (i % 3 == 0 and M.Slate or M.SmoothPlastic))
		planet.CastShadow = true
		planet.Name = `Planet{i}`
		-- a few craters (children of the planet so they fade with it)
		for _ = 1, 3 do
			local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.2, 1), rng:NextNumber(-1, 1)).Unit
			local crater = ball(planet, radius * rng:NextNumber(0.35, 0.5), at + dir * radius * 0.92, tint:Lerp(Color3.new(0, 0, 0), 0.25))
			crater.CanCollide = false
		end
		if i % 3 == 1 and i < Trials.ObbyPlanets then
			planetRing(planet, at, radius * 1.7, tint:Lerp(Color3.new(1, 1, 1), 0.4), rng:NextNumber(-0.3, 0.3))
		end
		if fades then
			planet:SetAttribute("Fades", true)
			task.spawn(fadeLoop, planet, rng:NextNumber(0, course.FadeSolid + course.FadeWarn + course.FadeGone))
		end
		table.insert(planets, { Pos = at, R = radius })
	end
	-- the goal star on top of the last planet
	local goal = planets[#planets]
	local star = ball(parent, 5, goal.Pos + Vector3.new(0, goal.R + 5, 0), Color3.fromHex("FFE066"), M.Neon)
	star.CanCollide = false
	star.Name = "GoalStar"
	glow(star, Color3.fromHex("FFE066"), 40)
	sparkles(star, Color3.fromHex("FFE066"), 25)
	for _, side in { -1, 1 } do
		local spike = part(parent, Vector3.new(0.8, 9, 0.8), CFrame.new(star.Position) * CFrame.Angles(0, 0, side * math.pi / 4), Color3.fromHex("FFE066"), M.Neon)
		spike.CanCollide = false
	end
	return planets
end

-- A real landing on the next sphere is required; proximity during a jump is not enough.
local function landedOnPlanet(rootPart: BasePart, humanoid: Humanoid, planet: BasePart): boolean
	if rootPart.AssemblyLinearVelocity.Y > Trials.ObbyCourse.LandingMaxRiseSpeed then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { planet }
	local feet = humanoid.HipHeight + rootPart.Size.Y / 2 + Trials.ObbyCourse.LandingTolerance
	return workspace:Raycast(rootPart.Position, Vector3.new(0, -feet, 0), params) ~= nil
end

-- Player's instance: start platform at the slot origin, arena 170 studs further along +Z.
local function buildInstance(player: Player, trial: Trials.TrialDef, slot: number): Instance_
	local origin = Trials.SlotOrigin + Vector3.new((slot - 1) * Trials.SlotSpacing, 0, 0)
	local color = Color3.fromHex(trial.Color)
	local crystalTheme = trial.Theme == "Crystal"
	local cosmicTheme = trial.Theme == "Cosmic"
	local rock = cosmicTheme and Color3.fromHex("2E2A40") or crystalTheme and Color3.fromHex("3A3550") or Color3.fromHex("3A2E2A")
	local rockMat = (crystalTheme or cosmicTheme) and M.Slate or M.Basalt
	local lava = cosmicTheme and Color3.fromHex("FF8AD8") or crystalTheme and Color3.fromHex("9F6BFF") or Color3.fromHex("FF5A1F")
	local m = Instance.new("Model")
	m.Name = `Trial_{player.UserId}`

	-- start area: 70 x 70 basalt platform with a lava rim, braziers and boulders
	part(m, Vector3.new(70, 4, 70), CFrame.new(origin - Vector3.new(0, 2, 0)), rock, rockMat)
	part(m, Vector3.new(76, 3, 76), CFrame.new(origin - Vector3.new(0, 3, 0)), lava, M.Neon)
	for _, corner in { Vector3.new(-30, 0, -30), Vector3.new(30, 0, -30), Vector3.new(-30, 0, 30), Vector3.new(30, 0, 30) } do
		if crystalTheme then
			crystal(m, CFrame.new(origin + corner), 7, 2.5, color)
		elseif cosmicTheme then
			local orb = ball(m, 3, origin + corner + Vector3.new(0, 4, 0), color, M.Neon)
			orb.CanCollide = false
			glow(orb, color, 18)
			part(m, Vector3.new(1.5, 2.5, 1.5), CFrame.new(origin + corner + Vector3.new(0, 1.25, 0)), rock, M.Slate)
		else
			brazier(m, origin + corner, color)
		end
	end
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2 + 0.4
		local size = 3 + (i % 3) * 1.5
		part(m, Vector3.new(size, size * 0.8, size), CFrame.new(origin + Vector3.new(math.cos(a) * 26, size * 0.3, math.sin(a) * 26)) * CFrame.Angles(0.3 * i, i, 0), rock:Lerp(Color3.new(0, 0, 0), 0.25), rockMat)
	end
	for _, side in { -1, 1 } do
		wall(m, Vector3.new(2, 30, 74), CFrame.new(origin + Vector3.new(side * 36, 15, 0)))
		wall(m, Vector3.new(74, 30, 2), CFrame.new(origin + Vector3.new(0, 15, side * 36)))
	end
	if crystalTheme then
		crystalRing(m, origin, color)
	elseif cosmicTheme then
		cosmicRing(m, origin, color)
	else
		hotRockRing(m, origin, color)
	end
	-- the keeper stands at the back, facing the spawn
	local spot = part(m, Vector3.new(2, 1, 2), CFrame.lookAt(origin + Vector3.new(0, 0.5, -18), origin + Vector3.new(0, 0.5, 0)), color)
	spot.Transparency = 1
	spot.CanCollide = false
	spot.Name = "NpcSpot"
	-- exit portal on the left
	local _, exitPart = portal(m, CFrame.lookAt(origin + Vector3.new(-24, 0, 14), origin + Vector3.new(0, 0, 14)), color, "EXIT")
	local exitPrompt = prompt(exitPart, "TrialExit", "Leave", "Exit Portal")

	local center = origin + Vector3.new(0, 0, 170)
	local r = Trials.ArenaRadius
	local planets: { { Pos: Vector3, R: number } }? = nil
	if trial.Mode == "Obby" then
		-- planets start just past the start platform, below it
		planets = cosmicObby(m, origin + Vector3.new(0, -14, 70), color)
	else
		-- arena: lava-rimmed ring with fire pillars and invisible walls
		part(m, Vector3.new(4, r * 2 + 8, r * 2 + 8), CFrame.new(center - Vector3.new(0, 2, 0)) * CFrame.Angles(0, 0, math.pi / 2), rock, rockMat, Enum.PartType.Cylinder)
		part(m, Vector3.new(3, r * 2 + 16, r * 2 + 16), CFrame.new(center - Vector3.new(0, 3, 0)) * CFrame.Angles(0, 0, math.pi / 2), lava, M.Neon, Enum.PartType.Cylinder)
		part(m, Vector3.new(0.2, 18, 18), CFrame.new(center + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, 0, math.pi / 2), crystalTheme and Color3.fromHex("5A3C8A") or Color3.fromHex("5A2A1A"), crystalTheme and M.Glass or M.CrackedLava, Enum.PartType.Cylinder)
		for i = 1, 8 do
			local a = i / 8 * math.pi * 2
			local at = center + Vector3.new(math.cos(a) * (r + 1), 0, math.sin(a) * (r + 1))
			if crystalTheme then
				crystal(m, CFrame.new(at), 11, 3, color)
			else
				local pillar = part(m, Vector3.new(3.5, 12, 3.5), CFrame.new(at + Vector3.new(0, 6, 0)), rock, M.Basalt)
				local top = part(m, Vector3.new(2.5, 1, 2.5), CFrame.new(at + Vector3.new(0, 12.5, 0)), lava, M.Neon)
				top.CanCollide = false
				fire(top, 6, color)
				pillar.Name = "Pillar"
			end
		end
		if crystalTheme then
			crystalCavern(m, center, r, color)
		else
			fireColosseum(m, center, r, color)
		end
		for i = 1, 24 do
			local a = (i + 0.5) / 24 * math.pi * 2
			local at = center + Vector3.new(math.cos(a) * (r + 3), 15, math.sin(a) * (r + 3))
			wall(m, Vector3.new(2, 30, 2 * math.pi * (r + 3) / 24 + 1), CFrame.lookAt(at, center + Vector3.new(0, 15, 0)) * CFrame.Angles(0, math.pi / 2, 0))
		end
	end

	m.Parent = root
	local instance: Instance_ = {
		Player = player,
		Trial = trial,
		Slot = slot,
		Model = m,
		Origin = origin,
		StartSpawn = CFrame.lookAt(origin + Vector3.new(0, 3.5, 16), origin + Vector3.new(0, 3.5, -18)),
		ArenaCenter = center,
		ArenaSpawn = planets and CFrame.lookAt(planets[1].Pos + Vector3.new(0, planets[1].R + 3.5, 0), planets[2].Pos + Vector3.new(0, planets[1].R + 3.5, 0))
			or CFrame.lookAt(center + Vector3.new(0, 3.5, -(r - 12)), center + Vector3.new(0, 3.5, 0)),
		Planets = planets,
		Status = "Idle",
		Wave = 0,
		Run = nil,
		LastNear = os.clock(),
	}
	QuestService.SpawnNpc(spot, trial.Npc, m)
	exitPrompt.Triggered:Connect(function(who)
		if who == player then
			TrialService.Leave(player)
		end
	end)
	return instance
end

-- Helpers -------------------------------------------------------------------------------------

local function teleport(player: Player, cf: CFrame)
	local character = player.Character
	if not character then
		return
	end
	pcall(function()
		player:RequestStreamAroundAsync(cf.Position, 5)
	end)
	if player.Character == character then
		character:PivotTo(cf)
	end
end

local function pushState(instance: Instance_)
	local run = instance.Run
	Net.Fire("TrialState", instance.Player, {
		Active = instance.Status ~= "Idle",
		Name = instance.Trial.Name,
		Color = instance.Trial.Color,
		Mode = instance.Trial.Mode,
		Wave = instance.Wave,
		Waves = instance.Trial.Waves and #instance.Trial.Waves or 0,
		Left = run and run.Alive or 0,
		TimeLeft = instance.EndsAt and math.max(0, math.ceil(instance.EndsAt - os.clock())) or nil,
		Progress = instance.Progress,
		Planets = instance.Planets and #instance.Planets or nil,
		Status = instance.Status,
		Move = instance.Trial.Move and instance.Trial.Move.Name or nil,
		MoveKey = instance.Trial.Move and instance.Trial.Move.Key or nil,
	})
end

local function endRun(instance: Instance_)
	local run = instance.Run
	if run then
		runOwner[run] = nil
		EnemyService.ClearRun(run)
		if run.Folder then
			run.Folder:Destroy()
		end
	end
	instance.Run = nil
	instance.Status = "Idle"
	instance.Wave = 0
	instance.EndsAt = nil
	instance.Progress = nil
	instance.Player:SetAttribute("NoMoves", nil)
	instance.Player:SetAttribute("InTrial", nil)
end

local function spawnEnemies(instance: Instance_, enemyId: string, count: number)
	local run = instance.Run
	if not run then
		return
	end
	local zone = Zones.Get(instance.Trial.Zone)
	local scale = (zone and zone.Scale or 1) * instance.Trial.EnemyScale
	for i = 1, count do
		local a = (i / count) * math.pi * 2 + math.random() * 0.4
		local distance = 26 + math.random() * (Trials.ArenaRadius - 32)
		local at = instance.ArenaCenter + Vector3.new(math.cos(a) * distance, 0, math.sin(a) * distance)
		EnemyService.Spawn(enemyId, CFrame.lookAt(at, instance.ArenaCenter), scale, run)
	end
end

local function spawnWave(instance: Instance_, index: number)
	local run = instance.Run
	local wave = instance.Trial.Waves and instance.Trial.Waves[index]
	if not run or not wave or instances[instance.Player] ~= instance then
		return
	end
	instance.Wave = index
	for enemyId, count in wave do
		spawnEnemies(instance, enemyId, count)
	end
	pushState(instance)
end

local function fail(instance: Instance_)
	if instance.Status == "Idle" then
		return
	end
	endRun(instance)
	Net.Fire("TrialResult", instance.Player, false, instance.Trial.Name)
	pushState(instance)
end

local function win(instance: Instance_)
	local player = instance.Player
	local trial = instance.Trial
	endRun(instance)
	QuestService.Record(player, "TrialWin", { Fruit = trial.Fruit })
	Net.Fire("TrialResult", player, true, trial.Name)
	pushState(instance)
	local data = DataService.Get(player)
	if not (data and data.Trials and data.Trials[trial.Id]) then
		AnnouncementService.Notify(player, `{trial.Icon} You beat the {trial.Name}! Talk to the keeper.`, Color3.fromHex(trial.Color))
	end
	task.delay(2.5, function()
		if instances[player] == instance then
			teleport(player, instance.StartSpawn)
		end
	end)
end

-- Public / remotes -------------------------------------------------------------------------------

function TrialService.Enter(player: Player, trial: Trials.TrialDef): (boolean, string)
	local data = DataService.Get(player)
	if not data then
		return false, "Still loading..."
	end
	if (data.Bosses[tostring(trial.Zone)] or 0) == 0 then
		return false, "Beat this zone's boss first!"
	end
	local instance = instances[player]
	if instance and instance.Trial ~= trial then
		TrialService.Leave(player, true)
		instance = nil
	end
	if not instance then
		local slot: number? = nil
		for i = 1, Trials.MaxSlots do
			if not slots[i] then
				slot = i
				break
			end
		end
		if not slot then
			return false, "The trials are busy. Try again in a moment!"
		end
		slots[slot] = true
		instance = buildInstance(player, trial, slot)
		instances[player] = instance
	end
	player:SetAttribute("TrialZone", trial.Zone)
	player:SetAttribute("TrialName", trial.Name)
	player:SetAttribute("Hovering", false)
	teleport(player, (instance :: Instance_).StartSpawn)
	pushState(instance :: Instance_)
	return true, trial.Name
end

-- Out of the instance and back to the world portal (silent = no teleport: switching trials, leaving the game).
function TrialService.Leave(player: Player, silent: boolean?)
	local instance = instances[player]
	if not instance then
		return
	end
	instances[player] = nil
	endRun(instance)
	slots[instance.Slot] = nil
	instance.Model:Destroy()
	player:SetAttribute("TrialZone", nil)
	player:SetAttribute("TrialName", nil)
	Net.Fire("TrialState", player, { Active = false })
	if not silent and player.Parent then
		local front = portalFront[instance.Trial.Id]
		if front then
			teleport(player, front)
		end
	end
end

local function start(player: Player): (boolean, string)
	local instance = instances[player]
	local data = DataService.Get(player)
	if not instance or not data then
		return false, "Go through the trial portal first!"
	end
	local trial = instance.Trial
	if instance.Status ~= "Idle" then
		return false, "The trial is already running!"
	end
	if not QuestService.NearNpc(player, trial.Npc) then
		return false, "Talk to the keeper first!"
	end
	local q = data.Quests
	if q.Active[trial.Quest] == nil and not q.Done[trial.Quest] then
		return false, "Talk to the keeper first!"
	end
	if player:GetAttribute("EquippedFruit") ~= trial.Fruit then
		local fruit = Fruits.Get(trial.Fruit)
		return false, `You need the {fruit and fruit.DisplayName or trial.Fruit} absorbed!`
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false, "You can't start right now."
	end
	local folder = Instance.new("Folder")
	folder.Name = "Enemies"
	folder.Parent = instance.Model
	local run = {
		Player = player,
		Folder = folder,
		Alive = 0,
		AlwaysAggro = true,
		Bounds = { Center = instance.ArenaCenter, Radius = Trials.ArenaRadius - 4 },
	}
	runOwner[run] = instance
	instance.Run = run
	instance.Status = "Countdown"
	player:SetAttribute("InTrial", trial.Id)
	player:SetAttribute("Hovering", false)
	if trial.Mode == "Obby" then
		player:SetAttribute("NoMoves", true) -- no warping or hovering past the planets
	end
	humanoid.Health = humanoid.MaxHealth
	teleport(player, instance.ArenaSpawn)
	pushState(instance)
	task.delay(Trials.Countdown, function()
		if instance.Run ~= run or instance.Status ~= "Countdown" then
			return
		end
		instance.Status = "Active"
		if trial.Mode == "Obby" then
			-- hop to the star; falling below the planets = back to the start
			local planets = instance.Planets :: { { Pos: Vector3, R: number } }
			local lowest = math.huge
			for _, planet in planets do
				lowest = math.min(lowest, planet.Pos.Y - planet.R)
			end
			instance.Progress = 1
			instance.EndsAt = os.clock() + Trials.ObbyCourse.OxygenSeconds -- oxygen runs out
			local lastProgress = 0
			local lastSecond = -1
			while instance.Run == run and instance.Status == "Active" do
				local rootPart = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				local left = (instance.EndsAt :: number) - os.clock()
				if left <= 0 then
					Net.Fire("Notify", player, "Out of oxygen! Try again, faster.", "FF4D4D")
					fail(instance)
					teleport(player, instance.StartSpawn)
					return
				end
				if math.ceil(left) ~= lastSecond then
					lastSecond = math.ceil(left)
					lastProgress = -1 -- push the new time below
				end
				if rootPart then
					if rootPart.Position.Y < lowest - 40 then
						fail(instance)
						teleport(player, instance.StartSpawn)
						return
					end
					-- Count each planet in order; passing nearby or skipping ahead is not a landing.
					local nextIndex = (instance.Progress :: number) + 1
					local nextPlanet = planets[nextIndex]
					local landingPart = nextPlanet and instance.Model:FindFirstChild(`Planet{nextIndex}`)
					if landingPart and landingPart:IsA("BasePart") and landedOnPlanet(rootPart, humanoid, landingPart) then
						instance.Progress = nextIndex
					end
					if instance.Progress == #planets then
						win(instance)
						return
					end
				end
				if instance.Progress ~= lastProgress then
					pushState(instance)
					lastProgress = instance.Progress :: number
				end
				task.wait(Trials.ObbyCourse.CheckInterval)
			end
			return
		end
		if trial.Mode ~= "Survive" then
			spawnWave(instance, 1)
			return
		end
		-- Survive: a few enemies now, one more every Spawn.Every seconds (up to Max alive)
		local spawn = trial.Spawn :: any
		instance.EndsAt = os.clock() + (trial.SurviveSeconds or 45)
		spawnEnemies(instance, spawn.Enemy, spawn.Start)
		local nextSpawn = os.clock() + spawn.Every
		while instance.Run == run and instance.Status == "Active" do
			if os.clock() >= (instance.EndsAt :: number) then
				win(instance)
				return
			end
			if os.clock() >= nextSpawn then
				nextSpawn = os.clock() + spawn.Every
				if run.Alive < spawn.Max then
					spawnEnemies(instance, spawn.Enemy, 1)
				end
			end
			pushState(instance)
			task.wait(0.5)
		end
	end)
	local goal = trial.Mode == "Survive" and `survive {trial.SurviveSeconds} seconds!`
		or trial.Mode == "Obby" and "reach the star!"
		or `beat {trial.Waves and #trial.Waves or 0} waves!`
	return true, `{trial.Icon} {trial.Name}: {goal}`
end

-- The trial's own move (Prism: Crystallize = invulnerable for a few seconds), only while it runs.
local function useMove(player: Player): (boolean, string)
	local instance = instances[player]
	local move = instance and instance.Trial.Move
	if not instance or not move or instance.Status ~= "Active" then
		return false, ""
	end
	local now = os.clock()
	if (moveReady[player] or 0) > now then
		return false, `{move.Name} is recharging ({math.ceil(moveReady[player] - now)}s)`
	end
	moveReady[player] = now + move.Cooldown
	player:SetAttribute("CrystalSlow", nil) -- the trial move doesn't slow you
	player:SetAttribute("CrystalUntil", workspace:GetServerTimeNow() + move.Seconds)
	return true, ""
end

-- Crystal Guard (Prism passive): a knockout hit turns you to crystal instead, once per Cooldown.
local function lethalGuard(player: Player): boolean
	local trial = Trials.ByFruit[player:GetAttribute("EquippedFruit") or ""]
	local passive = trial and trial.Passive
	local data = DataService.Get(player)
	if not passive or passive.Kind ~= "CrystalGuard" or not (data and data.Trials and data.Trials[trial.Id]) then
		return false
	end
	local now = os.clock()
	if (guardReady[player] or 0) > now then
		return false
	end
	guardReady[player] = now + (passive.Cooldown or 120)
	local seconds = passive.Seconds or 12
	player:SetAttribute("CrystalUntil", workspace:GetServerTimeNow() + seconds)
	player:SetAttribute("CrystalSlow", passive.SlowFactor or 0.7) -- SprintController slows you while crystal
	Net.Fire("Notify", player, `{trial.Icon} Crystal Guard! Invulnerable for {seconds}s`, trial.Color)
	return true
end

-- Gravitational Force (Cosmic passive): a hit that leaves you at or below Threshold health makes
-- the enemies around you float, then crash down hard. Once per Cooldown.
local function afterHit(player: Player, run: any)
	local trial = Trials.ByFruit[player:GetAttribute("EquippedFruit") or ""]
	local passive = trial and trial.Passive
	local data = DataService.Get(player)
	if not passive or passive.Kind ~= "GravityWell" or not (data and data.Trials and data.Trials[trial.Id]) then
		return
	end
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local rootPart = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not rootPart or humanoid.Health > humanoid.MaxHealth * (passive.Threshold or 0.1) then
		return
	end
	local now = os.clock()
	if (wellReady[player] or 0) > now then
		return
	end
	wellReady[player] = now + (passive.Cooldown or 60)
	local floated = EnemyService.Float(run, rootPart.Position, passive.Radius or 40, passive.Seconds or 5, passive.DamageFraction or 0.25)
	player:SetAttribute("GravityPulse", workspace:GetServerTimeNow()) -- TrialController draws the pulse
	Net.Fire("Notify", player, `{trial.Icon} Gravitational Force! {floated} enemies lifted`, trial.Color)
end

local function onAction(player: Player, action: string): (boolean, string)
	if action == "Start" then
		return start(player)
	elseif action == "Move" then
		return useMove(player)
	elseif action == "Leave" then
		TrialService.Leave(player)
		return true, ""
	end
	return false, "Unknown action."
end

-- World portals ----------------------------------------------------------------------------------

local function buildPortals()
	local folder = Instance.new("Folder")
	folder.Name = "TrialPortals"
	folder.Parent = workspace
	for _, trial in Trials.List do
		local flat = Quests.ZonePoint(trial.Zone, trial.Portal.At, trial.Portal.Side)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { workspace.Terrain }
		local hit = workspace:Raycast(flat + Vector3.new(0, 25, 0), Vector3.new(0, -80, 0), params)
		local pos = hit and hit.Position or flat
		local center = Quests.ZonePoint(trial.Zone, trial.Portal.At, 0)
		local cf = CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z))
		local model, swirl = portal(folder, cf, Color3.fromHex(trial.Color), trial.Name:upper())
		model.Name = `TrialPortal_{trial.Id}`
		model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		local p = prompt(swirl, "TrialEnter", "Enter", trial.Name)
		p.Triggered:Connect(function(player)
			local ok, message = TrialService.Enter(player, trial)
			if not ok then
				Net.Fire("Notify", player, message, "FF4D4D")
			end
		end)
		portalFront[trial.Id] = cf * CFrame.new(0, 3.5, -10) * CFrame.Angles(0, math.pi, 0)
	end
end

-- Lifecycle ---------------------------------------------------------------------------------------

function TrialService.Init()
	root = Instance.new("Folder")
	root.Name = "TrialInstances"
	root.Parent = workspace
	Net.OnInvoke("TrialAction", onAction)
end

function TrialService.Start()
	buildPortals()
	EnemyService.LethalGuard = lethalGuard
	EnemyService.AfterHit = afterHit
	EnemyService.Died:Connect(function(_model, _def, run)
		local instance = runOwner[run]
		if not instance or instance.Run ~= run or instance.Status ~= "Active" then
			return
		end
		pushState(instance)
		if instance.Trial.Mode == "Survive" then
			return -- only the clock wins a survive trial
		end
		if run.Alive > 0 then
			return
		end
		if instance.Wave >= #instance.Trial.Waves then
			win(instance)
		else
			local nextWave = instance.Wave + 1
			task.delay(Trials.WaveGap, function()
				if instance.Run == run and instance.Status == "Active" then
					spawnWave(instance, nextWave)
				end
			end)
		end
	end)
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			local humanoid = character:WaitForChild("Humanoid") :: Humanoid
			humanoid.Died:Connect(function()
				local instance = instances[player]
				if instance then
					fail(instance)
				end
			end)
			-- respawned while you have an instance: back to its start area
			local instance = instances[player]
			if instance then
				task.wait(0.5)
				if instances[player] == instance then
					teleport(player, instance.StartSpawn)
				end
			end
		end)
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		TrialService.Leave(player, true)
		moveReady[player] = nil
		guardReady[player] = nil
		wellReady[player] = nil
	end)
	-- instances left behind (teleported home, etc.) are torn down after a while
	task.spawn(function()
		while true do
			task.wait(1)
			local now = os.clock()
			for player, instance in instances do
				local character = player.Character
				local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if rootPart and (rootPart.Position - instance.Origin).Magnitude < 400 then
					instance.LastNear = now
				elseif now - instance.LastNear > Trials.LeaveAfter then
					TrialService.Leave(player, true)
				end
			end
		end
	end)
end

return TrialService
