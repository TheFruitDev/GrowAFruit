--!strict
-- Builds enemy rigs from primitives (placeholder art, swap for real models later).
-- Every rig: invisible HumanoidRootPart (moves with Humanoid:MoveTo), welded massless body
-- parts, a Humanoid, front = -Z (the way it walks).
--
-- Enemies are personal (each player fights their own), so the SERVER only spawns the logic rig
-- (EnemyModels.Rig: root + Humanoid, no visible parts) and the OWNER's client builds the visible
-- body with EnemyModels.Build and animates it (EnemyViewController). Other players never see it.
--
-- Real art: if ReplicatedStorage.Assets.EnemyModels has a Model named after the enemy id, its parts
-- replace the primitive body (same rig/hitbox). Templates are saved with their pivot at the
-- bottom-center, facing -Z, at final size; part names follow the animator's convention below.
--
-- Four body archetypes (critter, spitter, charger, boss) are recolored per zone with a palette.
-- Part names matter to the animator: "Head" (health bar + squash), "Foot"/"Leg" (step),
-- "Arm"/"Hand" (swing), everything else follows the body.

local EnemyModels = {}

local OUTLINE_DARK = Color3.fromHex("1E1A14")

type Palette = {
	Main: Color3,
	Light: Color3,
	Dark: Color3,
	Accent: Color3, -- thorns, crowns, spikes
	Leaf: Color3, -- top decoration
	Eye: Color3,
	Material: Enum.Material?,
	GlowEyes: boolean?,
}

local function c(hex: string): Color3
	return Color3.fromHex(hex)
end

local PALETTES: { [string]: Palette } = {
	Meadow = { Main = c("7BD14C"), Light = c("C8F09A"), Dark = c("3E7A2E"), Accent = c("E3C27A"), Leaf = c("4FAE3A"), Eye = OUTLINE_DARK },
	Desert = { Main = c("5FA04A"), Light = c("F0D28A"), Dark = c("B4733A"), Accent = c("FFF2C2"), Leaf = c("FF7AB8"), Eye = OUTLINE_DARK },
	Swamp = { Main = c("6F8F3A"), Light = c("B8C77A"), Dark = c("3D4A22"), Accent = c("8A6B45"), Leaf = c("A54FD8"), Eye = c("FFE14D"), GlowEyes = true },
	Tundra = { Main = c("DDEFFF"), Light = c("FFFFFF"), Dark = c("7FA8C9"), Accent = c("9FE3FF"), Leaf = c("BFEFFF"), Eye = c("2F6BFF"), GlowEyes = true },
	Ember = { Main = c("4A2E2A"), Light = c("FF8A3D"), Dark = c("2A1E1A"), Accent = c("FF5A1F"), Leaf = c("FFB347"), Eye = c("FFD34D"), GlowEyes = true, Material = Enum.Material.Basalt },
	Crystal = { Main = c("8E5BD9"), Light = c("C9A8FF"), Dark = c("3F3260"), Accent = c("7FE3FF"), Leaf = c("FF8AD8"), Eye = c("7FE3FF"), GlowEyes = true },
	Sky = { Main = c("F4FAFF"), Light = c("FFFFFF"), Dark = c("9FC7E8"), Accent = c("FFE53B"), Leaf = c("8FD3FF"), Eye = OUTLINE_DARK },
	Space = { Main = c("3B2A6B"), Light = c("9B6BFF"), Dark = c("1E1438"), Accent = c("FF8AD8"), Leaf = c("FFE9A8"), Eye = c("FF8AD8"), GlowEyes = true },
}

local function weldPart(model: Model, root: BasePart, name: string, shape: Enum.PartType, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.CFrame = root.CFrame * offset
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = true
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = p
	weld.Parent = p
	p.Parent = model
	return p
end

local function eyes(model: Model, root: BasePart, y: number, z: number, spread: number, size: number, color: Color3, glow: boolean)
	for _, x in { -spread, spread } do
		local eye = weldPart(model, root, "Eye", Enum.PartType.Ball, Vector3.one * size, CFrame.new(x, y, z), color, glow and Enum.Material.Neon or Enum.Material.SmoothPlastic)
		if not glow then
			weldPart(model, root, "Shine", Enum.PartType.Ball, Vector3.one * size * 0.35, CFrame.new(x + size * 0.15, y + size * 0.18, z - size * 0.35), Color3.new(1, 1, 1))
		end
		eye.CanQuery = false
	end
end

local function newRig(name: string, rootSize: Vector3, hipHeight: number): (Model, BasePart, Humanoid)
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = rootSize
	root.Transparency = 1
	root.CanCollide = false
	root.CFrame = CFrame.new(0, hipHeight + rootSize.Y / 2, 0)
	root.Parent = model
	model.PrimaryPart = root
	local humanoid = Instance.new("Humanoid")
	humanoid.HipHeight = hipHeight
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	humanoid.Parent = model
	return model, root, humanoid
end

-- Archetypes -----------------------------------------------------------------------------

-- Small round critter that runs up and bites (Melee).
local function critter(name: string, p: Palette): Model
	local model, root = newRig(name, Vector3.new(2.6, 2.6, 2.6), 0.2)
	weldPart(model, root, "Head", Enum.PartType.Ball, Vector3.one * 3.2, CFrame.new(0, 0.2, 0), p.Main, p.Material)
	weldPart(model, root, "Belly", Enum.PartType.Ball, Vector3.new(2.2, 2, 1), CFrame.new(0, -0.4, -1.05), p.Light)
	eyes(model, root, 0.55, -1.35, 0.6, 0.6, p.Eye, p.GlowEyes == true)
	weldPart(model, root, "Stem", Enum.PartType.Block, Vector3.new(0.25, 1.1, 0.25), CFrame.new(0, 2.1, 0), p.Dark)
	weldPart(model, root, "Leaf", Enum.PartType.Block, Vector3.new(1.4, 0.15, 0.7), CFrame.new(-0.6, 2.6, 0) * CFrame.Angles(0, 0, math.rad(25)), p.Leaf)
	weldPart(model, root, "Leaf", Enum.PartType.Block, Vector3.new(1.4, 0.15, 0.7), CFrame.new(0.6, 2.6, 0) * CFrame.Angles(0, 0, math.rad(-25)), p.Leaf)
	for _, x in { -0.8, 0.8 } do
		weldPart(model, root, "Foot", Enum.PartType.Ball, Vector3.new(1, 0.6, 1.3), CFrame.new(x, -1.3, -0.2), p.Dark)
	end
	return model
end

-- Bulb with a spout that lobs projectiles (Ranged).
local function spitter(name: string, p: Palette): Model
	local model, root = newRig(name, Vector3.new(3, 3, 3), 0.2)
	weldPart(model, root, "Head", Enum.PartType.Ball, Vector3.new(3.4, 3.8, 3.4), CFrame.new(0, 0.3, 0), p.Main, p.Material)
	weldPart(model, root, "Stripe", Enum.PartType.Ball, Vector3.new(3.5, 1, 3.5), CFrame.new(0, 0.2, 0), p.Light)
	eyes(model, root, 1, -1.45, 0.65, 0.55, p.Eye, p.GlowEyes == true)
	weldPart(model, root, "Spout", Enum.PartType.Cylinder, Vector3.new(1.4, 1.1, 1.1), CFrame.new(0, -0.1, -1.9) * CFrame.Angles(0, math.rad(90), 0), p.Dark)
	weldPart(model, root, "SpoutHole", Enum.PartType.Cylinder, Vector3.new(0.1, 0.7, 0.7), CFrame.new(0, -0.1, -2.62) * CFrame.Angles(0, math.rad(90), 0), OUTLINE_DARK)
	for i = 0, 2 do
		weldPart(model, root, "Leaf", Enum.PartType.Block, Vector3.new(1.6, 0.15, 0.6), CFrame.new(0, 2.4, 0) * CFrame.Angles(0, math.rad(i * 60), math.rad(30)) * CFrame.new(0.6, 0, 0), p.Leaf)
	end
	for _, x in { -0.9, 0.9 } do
		weldPart(model, root, "Foot", Enum.PartType.Ball, Vector3.new(1.1, 0.6, 1.3), CFrame.new(x, -1.55, 0), p.Dark)
	end
	return model
end

-- Heavy spiked beast that telegraphs and charges (Charger).
local function charger(name: string, p: Palette): Model
	local model, root = newRig(name, Vector3.new(5, 5, 5), 0.3)
	weldPart(model, root, "Head", Enum.PartType.Ball, Vector3.new(6.5, 5.6, 7), CFrame.new(0, 0.4, 0), p.Dark, p.Material or Enum.Material.Grass)
	eyes(model, root, 1.1, -3.1, 1.1, 0.8, Color3.fromHex("FF4D4D"), true)
	for i = 1, 9 do
		local angle = math.rad(i * 40)
		weldPart(model, root, "Thorn", Enum.PartType.Block, Vector3.new(0.6, 2.4, 0.6),
			CFrame.new(math.cos(angle) * 2.4, 2.4 + (i % 2) * 0.4, math.sin(angle) * 2.6 + 0.6) * CFrame.Angles(math.sin(angle) * 0.6, 0, -math.cos(angle) * 0.6), p.Accent)
	end
	for _, x in { -2, 2 } do
		for _, z in { -1.8, 1.8 } do
			weldPart(model, root, "Leg", Enum.PartType.Block, Vector3.new(1.4, 1.6, 1.4), CFrame.new(x, -2.2, z), p.Main)
		end
	end
	return model
end

-- Big zone boss (slam, volley, summons, enrage).
local function boss(name: string, p: Palette, crown: Color3): Model
	local model, root = newRig(name, Vector3.new(7, 12, 7), 0.5)
	weldPart(model, root, "Trunk", Enum.PartType.Cylinder, Vector3.new(12, 6, 6), CFrame.new(0, -0.5, 0) * CFrame.Angles(0, 0, math.rad(90)), p.Dark, p.Material or Enum.Material.Wood)
	weldPart(model, root, "Head", Enum.PartType.Ball, Vector3.new(10, 8, 9), CFrame.new(0, 6.5, 0), p.Main, p.Material or Enum.Material.Grass)
	weldPart(model, root, "Beard", Enum.PartType.Ball, Vector3.new(7, 4, 5), CFrame.new(0, 3.6, -1.6), p.Light, p.Material)
	eyes(model, root, 6.8, -4.1, 1.8, 1.3, p.GlowEyes and p.Eye or Color3.fromHex("FFE14D"), true)
	for i = 0, 7 do
		local angle = math.rad(i * 45)
		weldPart(model, root, "Crown", Enum.PartType.Block, Vector3.new(0.9, 3 + (i % 2), 0.9),
			CFrame.new(math.cos(angle) * 3.2, 11, math.sin(angle) * 3.2) * CFrame.Angles(math.sin(angle) * 0.35, 0, -math.cos(angle) * 0.35), crown, Enum.Material.Neon)
	end
	for _, side in { -1, 1 } do
		weldPart(model, root, "Arm", Enum.PartType.Cylinder, Vector3.new(7, 1.8, 1.8), CFrame.new(side * 5.5, 2, -0.5) * CFrame.Angles(0, 0, math.rad(side * -25)), p.Dark, p.Material or Enum.Material.Wood)
		weldPart(model, root, "Hand", Enum.PartType.Ball, Vector3.one * 3.2, CFrame.new(side * 8.6, 0.6, -0.8), p.Main, p.Material)
		for i = 1, 3 do
			weldPart(model, root, "Thorn", Enum.PartType.Block, Vector3.new(0.5, 1.6, 0.5), CFrame.new(side * (4 + i * 1.3), 2.6 + i * 0.3, -0.5) * CFrame.Angles(0, 0, math.rad(side * 20)), p.Accent)
		end
	end
	for i = 0, 3 do
		local angle = math.rad(45 + i * 90)
		weldPart(model, root, "Foot", Enum.PartType.Block, Vector3.new(1.6, 1.4, 4), CFrame.new(math.cos(angle) * 3.5, -5.6, math.sin(angle) * 3.5) * CFrame.Angles(0, -angle, 0), p.Dark, p.Material or Enum.Material.Wood)
	end
	return model
end

-- Roster ----------------------------------------------------------------------------------

local builders: { [string]: () -> Model } = {
	-- Zone 1: Verdant Meadows
	Sproutling = function() return critter("Sproutling", PALETTES.Meadow) end,
	SeedSpitter = function()
		local p = table.clone(PALETTES.Meadow)
		p.Main, p.Light, p.Dark = c("A0622E"), c("C9884A"), c("6B3E1A")
		return spitter("Seed Spitter", p)
	end,
	Thornback = function() return charger("Thornback", PALETTES.Meadow) end,
	BrambleKing = function()
		local p = table.clone(PALETTES.Meadow)
		p.Main, p.Dark, p.Light = c("2F7A2A"), c("6B4A2B"), c("3E9E22")
		return boss("Bramble King", p, c("FFC21A"))
	end,
	-- Zone 2: Sunscorch Desert
	Cactling = function() return critter("Cactling", PALETTES.Desert) end,
	DustSpitter = function()
		local p = table.clone(PALETTES.Desert)
		p.Main, p.Light, p.Dark = c("E0B470"), c("F5DBA0"), c("9C6A34")
		return spitter("Dust Spitter", p)
	end,
	SandScorpion = function()
		local p = table.clone(PALETTES.Desert)
		p.Dark, p.Main, p.Material = c("C97A2E"), c("8A4E1E"), Enum.Material.Sandstone
		return charger("Sand Scorpion", p)
	end,
	DuneWyrm = function()
		local p = table.clone(PALETTES.Desert)
		p.Main, p.Dark, p.Light, p.Material = c("D9A25F"), c("8A5A2E"), c("F0D28A"), Enum.Material.Sandstone
		return boss("Dune Wyrm", p, c("FFE066"))
	end,
	-- Zone 3: Murkmire Swamp
	Bogling = function() return critter("Bogling", PALETTES.Swamp) end,
	ToadSpitter = function() return spitter("Toad Spitter", PALETTES.Swamp) end,
	CrocCharger = function()
		local p = table.clone(PALETTES.Swamp)
		p.Dark, p.Main = c("4F6B2A"), c("2E3D18")
		return charger("Croc Charger", p)
	end,
	MurkHydra = function() return boss("Murk Hydra", PALETTES.Swamp, c("A54FD8")) end,
	-- Zone 4: Frostbite Tundra
	Frostling = function() return critter("Frostling", PALETTES.Tundra) end,
	IceArcher = function()
		local p = table.clone(PALETTES.Tundra)
		p.Main, p.Material = c("A8DCF5"), Enum.Material.Ice
		return spitter("Ice Archer", p)
	end,
	YetiCharger = function()
		local p = table.clone(PALETTES.Tundra)
		p.Dark, p.Material = c("F4FAFF"), Enum.Material.Snow
		return charger("Yeti Charger", p)
	end,
	FrostGiant = function()
		local p = table.clone(PALETTES.Tundra)
		p.Main, p.Dark, p.Material = c("BFE6FF"), c("6F9CC2"), Enum.Material.Ice
		return boss("Frost Giant", p, c("9FE3FF"))
	end,
	-- Zone 5: Ember Peaks
	Cinderling = function() return critter("Cinderling", PALETTES.Ember) end,
	MagmaSpitter = function() return spitter("Magma Spitter", PALETTES.Ember) end,
	LavaRam = function() return charger("Lava Ram", PALETTES.Ember) end,
	VolcanoGolem = function() return boss("Volcano Golem", PALETTES.Ember, c("FF5A1F")) end,
	-- Zone 6: Crystal Caverns
	Shardling = function() return critter("Shardling", PALETTES.Crystal) end,
	PrismTurret = function() return spitter("Prism Turret", PALETTES.Crystal) end,
	GeodeGolem = function() return charger("Geode Golem", PALETTES.Crystal) end,
	CrystalQueen = function() return boss("Crystal Queen", PALETTES.Crystal, c("7FE3FF")) end,
	-- Zone 7: Skyreach Isles
	Puffling = function() return critter("Puffling", PALETTES.Sky) end,
	StormSprite = function() return spitter("Storm Sprite", PALETTES.Sky) end,
	SkyRam = function() return charger("Sky Ram", PALETTES.Sky) end,
	StormRoc = function() return boss("Storm Roc", PALETTES.Sky, c("FFE53B")) end,
	-- Zone 8: Celestial Expanse
	Starling = function() return critter("Starling", PALETTES.Space) end,
	CometCaster = function() return spitter("Comet Caster", PALETTES.Space) end,
	MeteorBeast = function() return charger("Meteor Beast", PALETTES.Space) end,
	VoidEmperor = function() return boss("Void Emperor", PALETTES.Space, c("FF8AD8")) end,
}

local function template(enemyId: string): Model?
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("EnemyModels")
	local found = folder and folder:FindFirstChild(enemyId)
	return found and found:IsA("Model") and found or nil
end

-- Swap the primitive body for the art template's parts, keeping the rig (root + Humanoid).
local function applyTemplate(model: Model, art: Model)
	local root = model.PrimaryPart :: BasePart
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child ~= root then
			child:Destroy()
		end
	end
	local ground = root.CFrame * CFrame.new(0, -(root.Size.Y / 2 + humanoid.HipHeight), 0)
	local clone = art:Clone()
	clone:PivotTo(ground)
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanTouch = false
			d.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = root
			weld.Part1 = d
			weld.Parent = d
			d.Parent = model
		end
	end
	clone:Destroy()
end

-- Enemies that reuse another enemy's look (Config/Enemies reskins with their own logic).
local LOOKS_LIKE: { [string]: string } = { FireImp = "Cinderling", PrismGolem = "GeodeGolem" }

function EnemyModels.Has(enemyId: string): boolean
	enemyId = LOOKS_LIKE[enemyId] or enemyId
	return builders[enemyId] ~= nil
end

-- Full visual model (client side).
function EnemyModels.Build(enemyId: string): Model
	enemyId = LOOKS_LIKE[enemyId] or enemyId
	local builder = builders[enemyId]
	assert(builder, `EnemyModels: no builder for {enemyId}`)
	local model = builder()
	local art = template(enemyId)
	if art then
		applyTemplate(model, art)
	end
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	return model
end

-- Logic-only rig for the server: same root size and hip height, no visible parts.
function EnemyModels.Rig(enemyId: string): Model
	local model = EnemyModels.Build(enemyId)
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child ~= model.PrimaryPart then
			child:Destroy()
		end
	end
	return model
end

return EnemyModels
