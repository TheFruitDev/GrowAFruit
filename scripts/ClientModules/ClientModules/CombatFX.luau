--!strict
-- Client-only combat visuals. Nothing here affects gameplay; the server decides hits.
-- Every part is local, anchored, non-colliding and cleaned up automatically.
-- Effects are built from primitives + built-in particle textures for now; swap in custom
-- meshes/particles/sounds per effect later without touching combat logic.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Poses = require(script.Parent.Poses)
local Sounds = require(script.Parent.Sounds)
Sounds.Preload()

-- Pose for this ability in its fruit's fighting style. ability.Pose works as a role hint:
-- "Eruption" = a move from the sky, "PalmThrust" = a push/pull.
local function poseOf(ctx: any, role: string): string
	local hint = ctx.Ability.Pose
	if hint == "Eruption" then
		role = "Sky"
	elseif hint == "PalmThrust" then
		role = "Push"
	end
	return Poses.For(ctx.Ability.Theme, role)
end

local CombatFX = {}

local SPARKLES = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local LEAF_GREEN = Color3.fromHex("5DBB4A")
local VINE_GREEN = Color3.fromHex("3E9E22")
local ROOT_BROWN = Color3.fromHex("6B4A2B")
local PETAL_PINK = Color3.fromHex("FF8AD8")

local fxFolder: Folder

local function folder(): Folder
	if not fxFolder or not fxFolder.Parent then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "LocalFX"
		fxFolder.Parent = Workspace
	end
	return fxFolder
end

function CombatFX.Folder(): Folder
	return folder()
end

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = folder()
	return p
end

local function tween(object: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): Tween
	local t = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end

local function cleanup(instance: Instance, after: number)
	task.delay(after, function()
		instance:Destroy()
	end)
end

-- One-shot particle burst at a position.
local function burst(position: Vector3, color: Color3, count: number, speed: number, size: number, texture: string?)
	local anchor = part({ Size = Vector3.one * 0.2, Transparency = 1, Position = position })
	local attachment = Instance.new("Attachment")
	attachment.Parent = anchor
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = texture or SPARKLES
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 0.7
	emitter.Speed = NumberRange.new(speed * 0.4, speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Lifetime = NumberRange.new(0.4, 0.9)
	emitter.Drag = 4
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-200, 200)
	emitter.Enabled = false
	emitter.Parent = attachment
	emitter:Emit(count)
	cleanup(anchor, 1.5)
end

-- Floor height under a point (so ground effects sit on the floor).
local function groundAt(position: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { folder() }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	local result = Workspace:Raycast(position + Vector3.new(0, 6, 0), Vector3.new(0, -40, 0), params)
	return result and result.Position or position
end

local function shake(intensity: number, duration: number)
	local camera = Workspace.CurrentCamera
	local start = os.clock()
	task.spawn(function()
		while os.clock() - start < duration do
			local fade = 1 - (os.clock() - start) / duration
			camera.CFrame *= CFrame.Angles(
				math.rad((math.random() - 0.5) * intensity * fade),
				math.rad((math.random() - 0.5) * intensity * fade),
				0
			)
			task.wait()
		end
	end)
end

local function ring(center: Vector3, radius: number, color: Color3, seconds: number, transparency: number?)
	local ground = groundAt(center)
	local disc = part({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, 1, 1),
		CFrame = CFrame.new(ground + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Transparency = transparency or 0.35,
	})
	tween(disc, seconds * 0.5, { Size = Vector3.new(0.2, radius * 2, radius * 2) }, Enum.EasingStyle.Back)
	task.delay(seconds * 0.5, function()
		tween(disc, seconds * 0.5, { Transparency = 1 })
	end)
	cleanup(disc, seconds + 0.1)
	return disc
end

-- A straight beam that shoots out from origin to target and then fades.
local function lash(origin: Vector3, target: Vector3, thickness: number, color: Color3, outTime: number, holdTime: number)
	local distance = (target - origin).Magnitude
	local look = CFrame.lookAt(origin, target)
	local beam = part({ Size = Vector3.new(thickness, thickness, 0.1), CFrame = look, Color = color })
	local progress = Instance.new("NumberValue")
	progress.Changed:Connect(function(v)
		beam.Size = Vector3.new(thickness, thickness, math.max(0.1, distance * v))
		beam.CFrame = look * CFrame.new(0, 0, -distance * v / 2)
	end)
	tween(progress, outTime, { Value = 1 })
	task.delay(outTime + holdTime, function()
		tween(beam, 0.18, { Transparency = 1, Size = Vector3.new(0.05, 0.05, beam.Size.Z) })
	end)
	cleanup(beam, outTime + holdTime + 0.25)
	cleanup(progress, outTime + holdTime + 0.25)
end

local function projectile(origin: Vector3, target: Vector3, speed: number, color: Color3, trailColor: Color3, size: number, spiky: boolean, onHit: () -> ())
	local distance = (target - origin).Magnitude
	local duration = distance / speed
	local look = CFrame.lookAt(origin, target)
	local shape = spiky and Enum.PartType.Block or Enum.PartType.Ball
	local bolt = part({ Shape = shape, Size = spiky and Vector3.new(size * 0.6, size * 0.6, size * 2.2) or Vector3.one * size, CFrame = look, Color = color })
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, size * 0.3, 0)
	a0.Parent = bolt
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -size * 0.3, 0)
	a1.Parent = bolt
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new(trailColor)
	trail.LightEmission = 0.8
	trail.Lifetime = 0.25
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.FaceCamera = true
	trail.Parent = bolt
	local start = os.clock()
	task.spawn(function()
		while true do
			local t = math.min(1, (os.clock() - start) / math.max(duration, 0.01))
			bolt.CFrame = look * CFrame.new(0, 0, -distance * t) * CFrame.Angles(0, 0, t * 25)
			if t >= 1 then
				break
			end
			task.wait()
		end
		bolt.Transparency = 1
		onHit()
		cleanup(bolt, 0.3)
	end)
end

-- Effects ------------------------------------------------------------------------------

type Ctx = { Origin: Vector3, Target: Vector3, Ability: any, Primary: Color3, Secondary: Color3, IsLocal: boolean, Character: Model? }

local effects: { [string]: (Ctx) -> () } = {}

function effects.Punch(ctx: Ctx)
	Sounds.Event(nil, "Hit", ctx.Target, 0.4)
	local dir = (ctx.Target - ctx.Origin).Unit
	local at = ctx.Origin + dir * math.min(5, (ctx.Target - ctx.Origin).Magnitude)
	local puff = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.2, Position = at, Color = Color3.new(1, 1, 1), Transparency = 0.3 })
	tween(puff, 0.2, { Size = Vector3.one * 3.5, Transparency = 1 })
	cleanup(puff, 0.25)
end

function effects.VineWhip(ctx: Ctx)
	lash(ctx.Origin, ctx.Target, 0.7, VINE_GREEN, 0.09, 0.08)
	burst(ctx.Target, LEAF_GREEN, 10, 14, 0.7)
end

function effects.ThornShot(ctx: Ctx)
	projectile(ctx.Origin, ctx.Target, ctx.Ability.Speed or 100, LEAF_GREEN, VINE_GREEN, 1.2, true, function()
		burst(ctx.Target, LEAF_GREEN, 18, 18, 0.9)
	end)
end

function effects.RootSnare(ctx: Ctx)
	local radius = ctx.Ability.Radius or 10
	ring(ctx.Target, radius, LEAF_GREEN, 0.6 + (ctx.Ability.Root or 1), 0.55)
	local ground = groundAt(ctx.Target)
	local hold = ctx.Ability.Root or 1.5
	task.delay(ctx.Ability.Delay or 0.3, function()
		for i = 1, 10 do
			local angle = (i / 10) * math.pi * 2 + math.random() * 0.4
			local distance = radius * (0.35 + math.random() * 0.6)
			local at = ground + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
			local height = 3 + math.random() * 3
			local spike = part({
				Size = Vector3.new(0.7, 0.1, 0.7),
				CFrame = CFrame.new(at) * CFrame.Angles(math.rad(math.random(-20, 20)), math.random() * 6, math.rad(math.random(-20, 20))),
				Color = ROOT_BROWN,
				Material = Enum.Material.Wood,
			})
			local base = spike.CFrame
			tween(spike, 0.15, { Size = Vector3.new(0.8, height, 0.8), CFrame = base * CFrame.new(0, height / 2, 0) }, Enum.EasingStyle.Back)
			task.delay(hold, function()
				tween(spike, 0.3, { Size = Vector3.new(0.6, 0.1, 0.6), CFrame = base, Transparency = 1 })
			end)
			cleanup(spike, hold + 0.35)
		end
		burst(ground + Vector3.new(0, 1, 0), ROOT_BROWN, 20, 16, 1.2, SMOKE)
	end)
end

function effects.BloomBurst(ctx: Ctx)
	local radius = ctx.Ability.Radius or 16
	task.delay(ctx.Ability.Delay or 0.25, function()
		local sphere = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2, Position = ctx.Origin, Color = PETAL_PINK, Transparency = 0.35 })
		tween(sphere, 0.35, { Size = Vector3.one * radius * 2, Transparency = 1 })
		cleanup(sphere, 0.4)
		ring(ctx.Origin, radius, LEAF_GREEN, 0.6)
		burst(ctx.Origin, PETAL_PINK, 50, 45, 1.4)
		burst(ctx.Origin, LEAF_GREEN, 30, 35, 1)
		if ctx.IsLocal then
			shake(1.2, 0.3)
		end
	end)
	-- quick charge-up glow before the burst
	local glow = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 5, Position = ctx.Origin, Color = PETAL_PINK, Transparency = 0.7 })
	tween(glow, ctx.Ability.Delay or 0.25, { Size = Vector3.one * 1.5, Transparency = 0.2 })
	cleanup(glow, ctx.Ability.Delay or 0.25)
end

function effects.GenericStrike(ctx: Ctx)
	local dir = (ctx.Target - ctx.Origin) * Vector3.new(1, 0, 1)
	dir = dir.Magnitude > 0.1 and dir.Unit or Vector3.new(0, 0, -1)
	local center = ctx.Origin + dir * ((ctx.Ability.Range or 10) * 0.5)
	local slash = part({ Size = Vector3.new((ctx.Ability.Range or 10) * 1.1, 0.25, 1.4), CFrame = CFrame.lookAt(center, center + dir) * CFrame.Angles(0, math.rad(90), math.rad(-25)), Color = ctx.Primary, Transparency = 0.15 })
	tween(slash, 0.18, { Transparency = 1, Size = slash.Size * Vector3.new(1.1, 1, 0.2) })
	cleanup(slash, 0.2)
	burst(ctx.Target, ctx.Secondary, 8, 12, 0.6)
end

function effects.GenericBolt(ctx: Ctx)
	projectile(ctx.Origin, ctx.Target, ctx.Ability.Speed or 100, ctx.Primary, ctx.Secondary, 1.6, false, function()
		burst(ctx.Target, ctx.Primary, 18, 18, 1)
	end)
end

function effects.GenericBurst(ctx: Ctx)
	local radius = ctx.Ability.Radius or 9
	ring(ctx.Target, radius, ctx.Primary, 0.7)
	task.delay(ctx.Ability.Delay or 0.3, function()
		local ground = groundAt(ctx.Target)
		local pillar = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, radius * 1.4, radius * 1.4), CFrame = CFrame.new(ground) * CFrame.Angles(0, 0, math.rad(90)), Color = ctx.Secondary, Transparency = 0.3 })
		tween(pillar, 0.3, { Size = Vector3.new(14, radius * 1.6, radius * 1.6), CFrame = CFrame.new(ground + Vector3.new(0, 7, 0)) * CFrame.Angles(0, 0, math.rad(90)), Transparency = 1 })
		cleanup(pillar, 0.35)
		burst(ground + Vector3.new(0, 1, 0), ctx.Primary, 24, 22, 1.1)
	end)
end

function effects.GenericNova(ctx: Ctx)
	local radius = ctx.Ability.Radius or 15
	task.delay(ctx.Ability.Delay or 0.3, function()
		local sphere = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2, Position = ctx.Origin, Color = ctx.Primary, Transparency = 0.3 })
		tween(sphere, 0.35, { Size = Vector3.one * radius * 2, Transparency = 1 })
		cleanup(sphere, 0.4)
		ring(ctx.Origin, radius, ctx.Secondary, 0.6)
		burst(ctx.Origin, ctx.Primary, 40, 40, 1.2)
		if ctx.IsLocal then
			shake(1, 0.25)
		end
	end)
end

-- Ember ------------------------------------------------------------------------------------------
-- Fire brawler. Shared pieces: fire emitters (yellow -> orange -> red -> smoke), light flashes,
-- shockwave rings, scorch marks. Everything is short-lived and cleaned up automatically.

local FIRE = "rbxasset://textures/particles/fire_main.dds"
local FIRE_YELLOW = Color3.fromHex("FFE066")
local FIRE_ORANGE = Color3.fromHex("FF7A1A")
local FIRE_RED = Color3.fromHex("E8352B")
local FIRE_DARK = Color3.fromHex("3A1A10")
local FIRE_SEQUENCE = ColorSequence.new({
	ColorSequenceKeypoint.new(0, FIRE_YELLOW),
	ColorSequenceKeypoint.new(0.35, FIRE_ORANGE),
	ColorSequenceKeypoint.new(0.75, FIRE_RED),
	ColorSequenceKeypoint.new(1, FIRE_DARK),
})

local function fireEmitter(parent: Instance, rate: number, size: number, speed: number, spread: number, lifetime: number?): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = FIRE
	e.Color = FIRE_SEQUENCE
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Rate = rate
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(spread, spread)
	e.Lifetime = NumberRange.new((lifetime or 0.6) * 0.6, lifetime or 0.6)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-120, 120)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(0.4, size * 1.2), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.7, 0.4), NumberSequenceKeypoint.new(1, 1) })
	e.Acceleration = Vector3.new(0, 6, 0)
	e.Parent = parent
	return e
end

-- One-shot fire burst (direction = nil: all around).
local function fireBurst(position: Vector3, count: number, size: number, speed: number, direction: Vector3?, spread: number?)
	local anchor = part({ Size = Vector3.one * 0.2, Transparency = 1, CFrame = direction and CFrame.lookAt(position, position + direction) * CFrame.Angles(math.rad(-90), 0, 0) or CFrame.new(position) })
	local e = fireEmitter(anchor, 0, size, speed, spread or 180, 0.55)
	e.Drag = 3
	e.EmissionDirection = Enum.NormalId.Top
	e:Emit(count)
	cleanup(anchor, 1.2)
end

local function lightFlash(position: Vector3, brightness: number, range: number, seconds: number, color: Color3?)
	local anchor = part({ Size = Vector3.one * 0.2, Transparency = 1, Position = position })
	local light = Instance.new("PointLight")
	light.Color = color or FIRE_ORANGE
	light.Brightness = brightness
	light.Range = range
	light.Shadows = false
	light.Parent = anchor
	tween(light, seconds, { Brightness = 0 })
	cleanup(anchor, seconds + 0.05)
end

-- Flat expanding ring on the ground (shockwave).
local function shockwave(center: Vector3, radius: number, color: Color3, seconds: number, thickness: number?)
	local ground = groundAt(center) + Vector3.new(0, 0.15, 0)
	local band = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(thickness or 0.35, 2, 2), CFrame = CFrame.new(ground) * CFrame.Angles(0, 0, math.rad(90)), Color = color, Transparency = 0.15 })
	local inner = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new((thickness or 0.35) + 0.05, 1.6, 1.6), CFrame = band.CFrame, Color = FIRE_DARK, Transparency = 0.9 })
	tween(band, seconds, { Size = Vector3.new(0.1, radius * 2, radius * 2), Transparency = 1 })
	tween(inner, seconds, { Size = Vector3.new(0.12, radius * 1.8, radius * 1.8) })
	cleanup(band, seconds + 0.05)
	cleanup(inner, seconds + 0.05)
end

-- Dark burnt patch that fades out.
local function scorch(center: Vector3, radius: number, seconds: number)
	local ground = groundAt(center) + Vector3.new(0, 0.06, 0)
	local mark = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.08, radius * 2, radius * 2), CFrame = CFrame.new(ground) * CFrame.Angles(0, math.random() * 6, math.rad(90)), Color = Color3.fromHex("1C120E"), Material = Enum.Material.SmoothPlastic, Transparency = 0.25 })
	local glow = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.1, radius * 1.1, radius * 1.1), CFrame = mark.CFrame, Color = FIRE_RED, Transparency = 0.7 })
	tween(glow, seconds * 0.4, { Transparency = 1, Size = Vector3.new(0.1, radius * 0.4, radius * 0.4) })
	task.delay(seconds * 0.5, function()
		tween(mark, seconds * 0.5, { Transparency = 1 })
	end)
	cleanup(mark, seconds + 0.05)
	cleanup(glow, seconds * 0.4 + 0.05)
end

local function handOf(character: Model?, side: string): BasePart?
	return character and character:FindFirstChild(side .. "Hand") :: BasePart? or nil
end

local function sparks(position: Vector3, count: number, speed: number)
	burst(position, FIRE_YELLOW, count, speed, 0.35)
end

local emberCombo: { [Model]: { Count: number, Last: number } } = {}

-- M1: right jab, left jab, then a two-handed flame palm (the finisher).
function effects.EmberJab(ctx: Ctx)
	local key = ctx.Character or folder() :: any
	local now = os.clock()
	local state = emberCombo[key]
	if not state or now - state.Last > 1.1 then
		state = { Count = 0, Last = now }
		emberCombo[key] = state
	end
	state.Count = state.Count % (ctx.Ability.Combo or 3) + 1
	state.Last = now
	local finisher = state.Count == (ctx.Ability.Combo or 3)
	Poses.Named(ctx.Character, finisher and "PalmThrust" or (state.Count == 1 and "JabR" or "JabL"))
	Sounds.Event("Ember", "Swing", ctx.Origin, 0.35)

	local dir = (ctx.Target - ctx.Origin) * Vector3.new(1, 0, 1)
	dir = dir.Magnitude > 0.1 and dir.Unit or Vector3.new(0, 0, -1)
	local delay = finisher and 0.12 or 0.04
	task.delay(delay, function()
		local hand = handOf(ctx.Character, state.Count == 2 and "Left" or "Right")
		local from = hand and hand.Position or ctx.Origin
		local reach = (ctx.Ability.Range or 10) * (finisher and 1 or 0.8)
		Sounds.Event("Ember", finisher and "Impact" or "Hit", from + dir * 3, finisher and 0.7 or 0.45)
		local tip = from + dir * reach
		-- flame cone out of the fist
		fireBurst(from + dir * 1.2, finisher and 70 or 26, finisher and 2.6 or 1.5, finisher and 42 or 30, dir, finisher and 22 or 12)
		-- punch shock ring facing the hit direction
		local ringPart = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 1.2, 1.2), CFrame = CFrame.lookAt(from + dir * 2.5, from + dir * 10) * CFrame.Angles(0, math.rad(90), 0), Color = FIRE_YELLOW, Transparency = 0.2 })
		tween(ringPart, 0.18, { Size = Vector3.new(0.05, finisher and 9 or 4.5, finisher and 9 or 4.5), Transparency = 1, CFrame = ringPart.CFrame + dir * (finisher and 5 or 2.5) })
		cleanup(ringPart, 0.2)
		lightFlash(from + dir * 2, finisher and 6 or 3, finisher and 22 or 12, 0.25)
		sparks(tip, finisher and 22 or 8, finisher and 30 or 18)
		if finisher then
			-- a burning wave rolls forward
			local wave = part({ Size = Vector3.new(7, 4.5, 1.2), CFrame = CFrame.lookAt(from + dir * 2, from + dir * 10), Color = FIRE_ORANGE, Transparency = 0.35 })
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = wave
			fireEmitter(wave, 120, 2.2, 6, 40, 0.4)
			tween(wave, 0.3, { CFrame = wave.CFrame + dir * reach, Size = Vector3.new(11, 6, 0.5), Transparency = 1 })
			cleanup(wave, 0.35)
			if ctx.IsLocal then
				shake(1.4, 0.22)
			end
		end
	end)
end

-- Z: wind up a fireball in the right hand, hurl it, big explosion + scorch mark.
function effects.EmberFireball(ctx: Ctx)
	Poses.Named(ctx.Character, "Throw")
	Sounds.Event("Ember", "Cast", ctx.Origin, 0.5)
	local windup = ctx.Ability.Delay or 0.18
	local hand = handOf(ctx.Character, "Right")
	-- growing orb in the hand
	local orb = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.4, Position = hand and hand.Position or ctx.Origin, Color = FIRE_YELLOW })
	fireEmitter(orb, 60, 1.1, 2, 180, 0.35)
	tween(orb, windup, { Size = Vector3.one * 1.6 })
	task.spawn(function()
		local start = os.clock()
		while os.clock() - start < windup and orb.Parent do
			if hand and hand.Parent then
				orb.Position = hand.Position
			end
			task.wait()
		end
	end)
	task.delay(windup, function()
		local from = hand and hand.Position or ctx.Origin
		orb:Destroy()
		local direction = (ctx.Target - from)
		local distance = math.min(direction.Magnitude, ctx.Ability.Range or 90)
		direction = direction.Magnitude > 0.1 and direction.Unit or Vector3.new(0, 0, -1)
		local finish = from + direction * distance
		local look = CFrame.lookAt(from, finish)
		-- core + flaming shell + trail + light
		local core = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.9, CFrame = look, Color = FIRE_YELLOW })
		local shell = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 3.2, CFrame = look, Color = FIRE_ORANGE, Transparency = 0.45 })
		fireEmitter(shell, 140, 2.4, 3, 180, 0.4)
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0.9, 0)
		a0.Parent = core
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -0.9, 0)
		a1.Parent = core
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Color = ColorSequence.new(FIRE_ORANGE, FIRE_RED)
		trail.LightEmission = 1
		trail.Lifetime = 0.35
		trail.WidthScale = NumberSequence.new(1, 0)
		trail.Transparency = NumberSequence.new(0.1, 1)
		trail.FaceCamera = true
		trail.Parent = core
		local light = Instance.new("PointLight")
		light.Color = FIRE_ORANGE
		light.Brightness = 4
		light.Range = 18
		light.Parent = core
		local duration = distance / (ctx.Ability.Speed or 110)
		local start = os.clock()
		while true do
			local t = math.min(1, (os.clock() - start) / math.max(duration, 0.01))
			local cf = look * CFrame.new(0, math.sin(t * math.pi) * 0.8, -distance * t) * CFrame.Angles(0, 0, t * 30)
			core.CFrame = cf
			shell.CFrame = cf
			if t >= 1 then
				break
			end
			task.wait()
		end
		core:Destroy()
		shell:Destroy()
		-- explosion
		local splash = ctx.Ability.Splash or 8
		local flash = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2, Position = finish, Color = FIRE_ORANGE, Transparency = 0.45 })
		tween(flash, 0.22, { Size = Vector3.one * splash * 1.8, Transparency = 1 })
		cleanup(flash, 0.25)
		local core = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.5, Position = finish, Color = FIRE_YELLOW, Transparency = 0.2 })
		tween(core, 0.12, { Size = Vector3.one * splash * 0.7, Transparency = 1 })
		cleanup(core, 0.15)
		Sounds.Event("Ember", "Impact", finish, 0.8)
		fireBurst(finish, 90, 3.2, 38)
		burst(finish, FIRE_DARK, 18, 14, 3, SMOKE)
		sparks(finish, 40, 45)
		shockwave(finish, splash * 1.3, FIRE_YELLOW, 0.4)
		scorch(finish, splash * 0.8, 3)
		lightFlash(finish, 5, 28, 0.45)
		if ctx.IsLocal then
			shake(1.8, 0.3)
		end
	end)
end

-- X: lean in and blast forward, leaving a trail of fire on the ground.
function effects.EmberDash(ctx: Ctx)
	Poses.Named(ctx.Character, "Dash")
	Sounds.Event("Ember", "Dash", ctx.Origin, 0.6)
	local from = ctx.Origin
	local path = (ctx.Target - from) * Vector3.new(1, 0, 1)
	local length = math.min(path.Magnitude, ctx.Ability.Range or 30)
	local dir = path.Magnitude > 0.1 and path.Unit or Vector3.new(0, 0, -1)
	-- launch burst behind you
	fireBurst(from - dir * 1.5, 50, 2.4, 34, -dir, 35)
	shockwave(from, 7, FIRE_YELLOW, 0.3, 0.25)
	lightFlash(from, 6, 20, 0.3)
	-- streak
	local streak = part({ Size = Vector3.new(1.2, 2.6, length), CFrame = CFrame.lookAt(from + dir * length / 2, from + dir * length), Color = FIRE_ORANGE, Transparency = 0.35 })
	local streakMesh = Instance.new("SpecialMesh")
	streakMesh.MeshType = Enum.MeshType.Sphere
	streakMesh.Parent = streak
	tween(streak, 0.35, { Size = Vector3.new(0.2, 0.4, length), Transparency = 1 })
	cleanup(streak, 0.4)
	-- flames on the ground along the path, lit as you pass
	local steps = math.floor(length / 2.6)
	for i = 0, steps do
		task.delay(i * 0.009, function()
			local at = groundAt(from + dir * (i * 2.6)) + Vector3.new((math.random() - 0.5) * 1.2, 0.3, (math.random() - 0.5) * 1.2)
			local patch = part({ Size = Vector3.new(1.4, 0.2, 1.4), Position = at, Color = FIRE_ORANGE, Transparency = 0.25 })
			local e = fireEmitter(patch, 26, 1.6, 4, 20, 0.55)
			e.EmissionDirection = Enum.NormalId.Top
			local hold = 1.4 + math.random() * 0.5
			task.delay(hold, function()
				e.Enabled = false
				tween(patch, 0.4, { Transparency = 1 })
			end)
			cleanup(patch, hold + 0.8)
		end)
	end
	task.delay(0.24, function()
		fireBurst(from + dir * length, 40, 2, 26)
		sparks(from + dir * length, 20, 30)
	end)
	if ctx.IsLocal then
		shake(0.8, 0.2)
	end
end

-- Trial of Fire passive: a fast ring of fire bursts out from the caster (no pose, it's a proc).
function effects.FireWave(ctx: Ctx)
	local root = ctx.Character and ctx.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local ground = groundAt(root and root.Position or ctx.Origin)
	local radius = ctx.Ability.Radius or 16
	Sounds.Event("Ember", "Big", ground, 0.6)
	shockwave(ground + Vector3.new(0, 0.3, 0), radius, FIRE_ORANGE, 0.35)
	lightFlash(ground + Vector3.new(0, 3, 0), 4, radius * 1.5, 0.3)
	for i = 1, 12 do
		local a = i / 12 * math.pi * 2
		local direction = Vector3.new(math.cos(a), 0.15, math.sin(a))
		fireBurst(ground + direction * 2 + Vector3.new(0, 1, 0), 3, 1.6, radius * 2.2, direction, 15)
	end
	scorch(ground, radius * 0.7, 2)
end

-- C: gather flames overhead, slam, three rings of fire pillars erupt outward.
function effects.EmberEruption(ctx: Ctx)
	Poses.Named(ctx.Character, "Eruption")
	Sounds.Event("Ember", "Cast", ctx.Origin, 0.5)
	local center = ctx.Character and ctx.Character:FindFirstChild("HumanoidRootPart") and (ctx.Character :: any).HumanoidRootPart.Position or ctx.Origin
	local radius = ctx.Ability.Radius or 22
	local waves = ctx.Ability.Waves or 3
	local delay = ctx.Ability.Delay or 0.42
	-- charge: a fire orb grows above your head while sparks swirl in
	local orb = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.5, Position = center + Vector3.new(0, 5, 0), Color = FIRE_YELLOW })
	fireEmitter(orb, 90, 1.6, 3, 180, 0.4)
	tween(orb, delay * 0.8, { Size = Vector3.one * 3.4 })
	lightFlash(center + Vector3.new(0, 5, 0), 5, 20, delay)
	for i = 1, 10 do
		local a = i / 10 * math.pi * 2
		local ember = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.5, Position = center + Vector3.new(math.cos(a) * 8, 1 + math.random() * 3, math.sin(a) * 8), Color = FIRE_ORANGE })
		tween(ember, delay * 0.8, { Position = center + Vector3.new(0, 5, 0), Size = Vector3.one * 0.15 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		cleanup(ember, delay * 0.8)
	end
	task.delay(delay * 0.85, function()
		tween(orb, 0.08, { Position = center, Size = Vector3.one * 1 })
		cleanup(orb, 0.1)
	end)
	task.delay(delay, function()
		-- slam impact
		local ground = groundAt(center)
		Sounds.Event("Ember", "Big", ground, 0.9)
		fireBurst(ground + Vector3.new(0, 0.5, 0), 70, 3, 30, Vector3.new(0, 1, 0), 70)
		burst(ground + Vector3.new(0, 1, 0), FIRE_DARK, 24, 20, 3.5, SMOKE)
		lightFlash(ground + Vector3.new(0, 3, 0), 4, 34, 0.8)
		scorch(ground, radius * 0.5, 4)
		if ctx.IsLocal then
			shake(2.6, 0.45)
			local camera = Workspace.CurrentCamera
			local fov = camera.FieldOfView
			tween(camera, 0.08, { FieldOfView = fov + 8 })
			task.delay(0.1, function()
				tween(camera, 0.4, { FieldOfView = fov })
			end)
		end
		for wave = 1, waves do
			task.delay((wave - 1) * (ctx.Ability.WaveInterval or 0.2), function()
				local r = radius * wave / waves
				shockwave(ground, r + 2, wave == waves and FIRE_RED or FIRE_YELLOW, 0.35, 0.5)
				local count = 6 + wave * 5
				for i = 1, count do
					local a = (i / count) * math.pi * 2 + wave * 0.4
					local at = groundAt(ground + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
					local height = 4 + wave * 1.5 + math.random() * 2
					-- a slim glowing column wrapped in real flames
					local pillar = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 1.3, 1.3), CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90)), Color = i % 2 == 0 and FIRE_ORANGE or FIRE_RED, Transparency = 0.35 })
					tween(pillar, 0.12, { Size = Vector3.new(height, 1.5, 1.5), CFrame = CFrame.new(at + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)) }, Enum.EasingStyle.Back)
					local flames = fireEmitter(pillar, 70, 2.2, 7, 12, 0.45)
					flames.EmissionDirection = Enum.NormalId.Right
					task.delay(0.22, function()
						flames.Enabled = false
						tween(pillar, 0.3, { Size = Vector3.new(height * 1.15, 0.2, 0.2), Transparency = 1 })
					end)
					cleanup(pillar, 0.9)
					if i % 3 == 0 then
						fireBurst(at + Vector3.new(0, 0.5, 0), 14, 2, 22, Vector3.new(0, 1, 0), 18)
					end
				end
				if ctx.IsLocal and wave > 1 then
					shake(1.2, 0.2)
				end
			end)
		end
	end)
end

-- Burning enemies: flames on the body until the server's BurnUntil time passes.
local burning: { [Model]: { Instance } } = {}
function CombatFX.WatchBurn(model: Model)
	local function update()
		local untilTime = model:GetAttribute("BurnUntil")
		local root = (model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart) :: BasePart?
		local on = typeof(untilTime) == "number" and untilTime > Workspace:GetServerTimeNow() and root ~= nil
		local current = burning[model]
		if on and not current and root then
			-- flames over the whole body, rising above it, plus embers and a warm glow
			local e = fireEmitter(root, 70, 2.8, 9, 30, 0.75)
			e.Name = "BurnFX"
			local poison = model:GetAttribute("BurnKind") == "Poison"
			if poison then
				e.Texture = SPARKLES
				e.Color = ColorSequence.new(Color3.fromHex("C8FF5A"), Color3.fromHex("3A1F4F"))
				e.Rate = 40
			end
			e.EmissionDirection = Enum.NormalId.Top
			e.Shape = Enum.ParticleEmitterShape.Box
			e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
			e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
			local embers = Instance.new("ParticleEmitter")
			embers.Texture = SPARKLES
			embers.Color = ColorSequence.new(poison and Color3.fromHex("6BD13A") or FIRE_YELLOW)
			embers.LightEmission = 1
			embers.Rate = 14
			embers.Speed = NumberRange.new(5, 10)
			embers.SpreadAngle = Vector2.new(40, 40)
			embers.Lifetime = NumberRange.new(0.6, 1.1)
			embers.Size = NumberSequence.new(0.35, 0)
			embers.Acceleration = Vector3.new(0, 4, 0)
			embers.Parent = root
			local glowLight = Instance.new("PointLight")
			glowLight.Color = poison and Color3.fromHex("8CFF5A") or FIRE_ORANGE
			glowLight.Brightness = 1.5
			glowLight.Range = 10
			glowLight.Parent = root
			burning[model] = { e, embers, glowLight } :: any
			task.delay(math.max(0, (untilTime :: number) - Workspace:GetServerTimeNow()) + 0.1, update)
		elseif not on and current then
			for _, thing in current :: any do
				thing:Destroy()
			end
			burning[model] = nil
		elseif on and current then
			task.delay(math.max(0, (untilTime :: number) - Workspace:GetServerTimeNow()) + 0.1, update)
		end
	end
	model:GetAttributeChangedSignal("BurnUntil"):Connect(update)
	update()
end

-- Themed moves (every fruit except Ember's hand-made kit) -----------------------------------------
-- A theme gives a fruit its look: colors, particle texture and a signature "bit" (the little
-- pieces that fly around: leaves, rocks, ice shards, bubbles, sparks...). The move styles below
-- (T*) are shared but always drawn with the caster's theme, so each fruit looks like itself.

type Theme = { A: Color3, B: Color3, C: Color3, Tex: string, Bit: string, Light: Color3, Lightning: boolean? }

local function hex(h: string): Color3
	return Color3.fromHex(h)
end

local THEMES: { [string]: Theme } = {
	Sprout = { A = hex("5DBB4A"), B = hex("3E9E22"), C = hex("FF8AD8"), Tex = SPARKLES, Bit = "leaf", Light = hex("9BFF7A") },
	Stone = { A = hex("8D8A85"), B = hex("6E9E4F"), C = hex("C9B79C"), Tex = SMOKE, Bit = "rock", Light = hex("FFE2B0") },
	Breeze = { A = hex("DDF3F7"), B = hex("8FD3E0"), C = hex("FFFFFF"), Tex = SMOKE, Bit = "wind", Light = hex("CFF6FF") },
	Bubble = { A = hex("7FD6FF"), B = hex("FF8AD8"), C = hex("E6C9FF"), Tex = SPARKLES, Bit = "bubble", Light = hex("B9E8FF") },
	Syrup = { A = hex("F2A922"), B = hex("B8640F"), C = hex("FFE066"), Tex = SPARKLES, Bit = "honey", Light = hex("FFC94D") },
	Frost = { A = hex("BFEFFF"), B = hex("4FA8E0"), C = hex("FFFFFF"), Tex = SPARKLES, Bit = "ice", Light = hex("A8E6FF") },
	Volt = { A = hex("FFE53B"), B = hex("2F7DFF"), C = hex("FFFFFF"), Tex = SPARKLES, Bit = "spark", Light = hex("9FD0FF"), Lightning = true },
	Magnet = { A = hex("E8352B"), B = hex("2F6BFF"), C = hex("D7DEE8"), Tex = SPARKLES, Bit = "magnet", Light = hex("FF9AF0") },
	Prism = { A = hex("E6F7FF"), B = hex("C77DFF"), C = hex("7FFFE0"), Tex = SPARKLES, Bit = "crystal", Light = hex("F0D6FF") },
	Echo = { A = hex("4A5BD9"), B = hex("5FD0F5"), C = hex("FFFFFF"), Tex = SPARKLES, Bit = "sound", Light = hex("7FA2FF") },
	Rift = { A = hex("3A1A66"), B = hex("C35BFF"), C = hex("FF4FD8"), Tex = SPARKLES, Bit = "void", Light = hex("B26BFF") },
	Gravity = { A = hex("2A1145"), B = hex("9B6BFF"), C = hex("6E6A80"), Tex = SMOKE, Bit = "gravity", Light = hex("8C5CFF") },
	Tempest = { A = hex("D7DEE8"), B = hex("2BB3B1"), C = hex("FFE53B"), Tex = SMOKE, Bit = "storm", Light = hex("BFF2FF"), Lightning = true },
	Eclipse = { A = hex("FFC93C"), B = hex("1B2A6B"), C = hex("FFFFFF"), Tex = SPARKLES, Bit = "sun", Light = hex("FFE08A") },
	-- boss fruits
	Bramble = { A = hex("2E6B2A"), B = hex("8C3FA6"), C = hex("C7F27A"), Tex = SPARKLES, Bit = "thorn", Light = hex("B27BFF") },
	Dune = { A = hex("E8C47A"), B = hex("B5833A"), C = hex("FFF1C9"), Tex = SMOKE, Bit = "sand", Light = hex("FFD98A") },
	Venom = { A = hex("6BD13A"), B = hex("3A1F4F"), C = hex("C8FF5A"), Tex = SPARKLES, Bit = "venom", Light = hex("8CFF5A") },
	Aurora = { A = hex("7FFFD4"), B = hex("B98CFF"), C = hex("E6FFFF"), Tex = SPARKLES, Bit = "aurora", Light = hex("A8FFE8") },
	Magma = { A = hex("FF4A1A"), B = hex("2A1A1A"), C = hex("FFD34D"), Tex = FIRE, Bit = "magma", Light = hex("FF7A1A") },
	Gem = { A = hex("FF4FD8"), B = hex("5BE3FF"), C = hex("FFE066"), Tex = SPARKLES, Bit = "gem", Light = hex("FFB8F0") },
	Thunderbird = { A = hex("3FC8FF"), B = hex("FFD34D"), C = hex("FFFFFF"), Tex = SPARKLES, Bit = "feather", Light = hex("9FE6FF"), Lightning = true },
	Cosmic = { A = hex("8C5CFF"), B = hex("1A0B3D"), C = hex("FFFFFF"), Tex = SPARKLES, Bit = "cosmic", Light = hex("C9A8FF") },
}
local DEFAULT_THEME: Theme = { A = hex("FFFFFF"), B = hex("AAAAAA"), C = hex("FFFFFF"), Tex = SPARKLES, Bit = "orb", Light = hex("FFFFFF") }

local function themeOf(ctx: Ctx): Theme
	return THEMES[ctx.Ability.Theme or ""] or DEFAULT_THEME
end

-- Particles in the theme's colors.
local function themeEmitter(parent: Instance, th: Theme, rate: number, size: number, speed: number, spread: number, lifetime: number?): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = th.Tex
	e.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, th.C), ColorSequenceKeypoint.new(0.4, th.A), ColorSequenceKeypoint.new(1, th.B) })
	e.LightEmission = th.Tex == SMOKE and 0.3 or 1
	e.LightInfluence = 0
	e.Rate = rate
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(spread, spread)
	e.Lifetime = NumberRange.new((lifetime or 0.6) * 0.6, lifetime or 0.6)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-150, 150)
	e.Drag = 2
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(0.5, size * 1.1), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, th.Tex == SMOKE and 0.35 or 0.05), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = parent
	return e
end

local function themeBurst(position: Vector3, th: Theme, count: number, size: number, speed: number, direction: Vector3?, spread: number?)
	local anchor = part({ Size = Vector3.one * 0.2, Transparency = 1, CFrame = direction and CFrame.lookAt(position, position + direction) * CFrame.Angles(math.rad(-90), 0, 0) or CFrame.new(position) })
	local e = themeEmitter(anchor, th, 0, size, speed, spread or 180, 0.6)
	e.EmissionDirection = Enum.NormalId.Top
	e:Emit(count)
	cleanup(anchor, 1.3)
end

-- One signature piece of the theme (leaf, rock, ice shard...), unanchored-looking but tweened.
local function makeBit(th: Theme, at: Vector3, scale: number): Part
	local kind = th.Bit
	local p
	if kind == "leaf" then
		p = part({ Size = Vector3.new(0.9, 0.12, 0.5) * scale, Color = math.random() < 0.7 and th.A or th.C, Material = Enum.Material.SmoothPlastic })
	elseif kind == "rock" or kind == "gravity" then
		p = part({ Size = Vector3.new(1, 0.8, 0.9) * scale * (0.7 + math.random() * 0.6), Color = kind == "gravity" and th.C or th.A, Material = Enum.Material.Slate })
	elseif kind == "wind" then
		p = part({ Shape = Enum.PartType.Ball, Size = Vector3.new(1, 1, 1) * scale, Color = th.C, Transparency = 0.55 })
	elseif kind == "bubble" then
		p = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * scale * (0.6 + math.random() * 0.8), Color = math.random() < 0.5 and th.A or th.B, Material = Enum.Material.Glass, Transparency = 0.4 })
	elseif kind == "honey" then
		p = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * scale * (0.5 + math.random() * 0.6), Color = th.A, Material = Enum.Material.Glass, Transparency = 0.15, Reflectance = 0.15 })
	elseif kind == "ice" or kind == "crystal" then
		p = part({ Size = Vector3.new(0.45, 1.6, 0.45) * scale, Color = math.random() < 0.6 and th.A or th.B, Material = kind == "ice" and Enum.Material.Ice or Enum.Material.Neon, Transparency = kind == "ice" and 0.15 or 0.2 })
	elseif kind == "magnet" then
		p = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * scale * 0.6, Color = math.random() < 0.5 and th.A or th.B })
	elseif kind == "sound" then
		p = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, 1.4, 1.4) * scale, Color = math.random() < 0.5 and th.A or th.B, Transparency = 0.2 })
	elseif kind == "void" then
		p = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * scale * 0.7, Color = math.random() < 0.5 and th.B or th.C })
	elseif kind == "storm" then
		p = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * scale * (0.8 + math.random() * 0.6), Color = th.A, Material = Enum.Material.SmoothPlastic, Transparency = 0.25 })
	elseif kind == "sun" then
		p = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * scale * 0.6, Color = math.random() < 0.6 and th.A or th.C })
	elseif kind == "thorn" then
		p = part({ Size = Vector3.new(0.3, 0.3, 1.4) * scale, Color = math.random() < 0.6 and th.A or th.B, Material = Enum.Material.SmoothPlastic })
	elseif kind == "sand" then
		p = part({ Size = Vector3.one * scale * (0.3 + math.random() * 0.5), Color = math.random() < 0.6 and th.A or th.B, Material = Enum.Material.Sand })
	elseif kind == "venom" then
		p = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * scale * (0.4 + math.random() * 0.5), Color = math.random() < 0.7 and th.A or th.C, Material = Enum.Material.Glass, Transparency = 0.2 })
	elseif kind == "aurora" then
		p = part({ Size = Vector3.new(0.08, 1.6, 0.6) * scale, Color = math.random() < 0.5 and th.A or th.B, Transparency = 0.3 })
	elseif kind == "magma" then
		p = part({ Size = Vector3.new(0.9, 0.7, 0.8) * scale * (0.6 + math.random() * 0.6), Color = math.random() < 0.5 and th.B or th.A, Material = math.random() < 0.5 and Enum.Material.Basalt or Enum.Material.Neon })
	elseif kind == "gem" then
		p = part({ Size = Vector3.new(0.6, 0.9, 0.6) * scale, Color = ({ th.A, th.B, th.C })[math.random(1, 3)], Material = Enum.Material.Glass, Transparency = 0.1, Reflectance = 0.3 })
	elseif kind == "feather" then
		p = part({ Size = Vector3.new(0.5, 0.08, 1.5) * scale, Color = math.random() < 0.6 and th.A or th.B, Material = Enum.Material.SmoothPlastic })
	elseif kind == "cosmic" then
		p = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * scale * (0.25 + math.random() * 0.5), Color = math.random() < 0.6 and th.C or th.A })
	else -- spark / orb
		p = part({ Size = Vector3.new(0.25, 0.25, 1.2) * scale, Color = math.random() < 0.5 and th.A or th.C })
	end
	p.CFrame = CFrame.new(at) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
	return p
end

-- Bits fly out from a point and fade.
local function scatterBits(at: Vector3, th: Theme, count: number, power: number, scale: number?)
	for _ = 1, count do
		local bit = makeBit(th, at, scale or 1)
		local dir = Vector3.new(math.random() - 0.5, math.random() * 0.8 + 0.2, math.random() - 0.5).Unit
		local life = 0.45 + math.random() * 0.35
		tween(bit, life, { CFrame = bit.CFrame * CFrame.Angles(3, 2, 1) + dir * power * (0.6 + math.random() * 0.6), Transparency = 1 })
		cleanup(bit, life + 0.05)
	end
end

-- Zigzag lightning between two points.
local function lightning(from: Vector3, to: Vector3, th: Theme, thickness: number?)
	local points = { from }
	local steps = 7
	for i = 1, steps - 1 do
		local t = i / steps
		local jitter = (to - from).Magnitude * 0.06
		table.insert(points, from:Lerp(to, t) + Vector3.new((math.random() - 0.5) * jitter, (math.random() - 0.5) * jitter, (math.random() - 0.5) * jitter))
	end
	table.insert(points, to)
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local seg = part({ Size = Vector3.new(thickness or 0.35, thickness or 0.35, (b - a).Magnitude), CFrame = CFrame.lookAt((a + b) / 2, b), Color = i % 2 == 0 and th.C or th.A })
		tween(seg, 0.18, { Transparency = 1, Size = seg.Size * Vector3.new(0.3, 0.3, 1) })
		cleanup(seg, 0.2)
	end
end

-- Something that rises out of the ground (spike / pillar / column) in the theme.
local function riseFromGround(at: Vector3, th: Theme, height: number, width: number, hold: number)
	local ground = groundAt(at)
	local kind = th.Bit
	local color = (kind == "ice" or kind == "crystal") and th.A or (kind == "rock" and th.A or th.B)
	local material = kind == "ice" and Enum.Material.Ice or kind == "rock" and Enum.Material.Slate or kind == "leaf" and Enum.Material.Wood or Enum.Material.Neon
	local spike = part({ Size = Vector3.new(width, 0.1, width), CFrame = CFrame.new(ground) * CFrame.Angles(math.rad(math.random(-15, 15)), math.random() * 6, math.rad(math.random(-15, 15))), Color = color, Material = material, Transparency = material == Enum.Material.Neon and 0.25 or 0 })
	local base = spike.CFrame
	tween(spike, 0.14, { Size = Vector3.new(width * 0.8, height, width * 0.8), CFrame = base * CFrame.new(0, height / 2, 0) }, Enum.EasingStyle.Back)
	task.delay(hold, function()
		tween(spike, 0.3, { Size = Vector3.new(width * 0.5, 0.1, width * 0.5), CFrame = base, Transparency = 1 })
	end)
	cleanup(spike, hold + 0.35)
	if kind == "ice" or kind == "crystal" then
		spike.Size = Vector3.new(width, 0.1, width)
	end
end

local themeCombo: { [any]: { Count: number, Last: number } } = {}

-- M1: combo of punches; the last hit of a combo is a big themed palm blast.
function effects.TCombo(ctx: Ctx)
	local th = themeOf(ctx)
	local key = ctx.Character or folder() :: any
	local now = os.clock()
	local state = themeCombo[key]
	local combo = ctx.Ability.Combo or 1
	if not state or now - state.Last > 1.1 then
		state = { Count = 0, Last = now }
		themeCombo[key] = state
	end
	state.Count = state.Count % combo + 1
	state.Last = now
	local finisher = combo > 1 and state.Count == combo
	Poses.Named(ctx.Character, finisher and Poses.For(ctx.Ability.Theme, "Finisher") or Poses.For(ctx.Ability.Theme, "Combo", state.Count))
	Sounds.Event(ctx.Ability.Theme, "Swing", ctx.Origin, 0.35)
	local dir = (ctx.Target - ctx.Origin) * Vector3.new(1, 0, 1)
	dir = dir.Magnitude > 0.1 and dir.Unit or Vector3.new(0, 0, -1)
	task.delay(finisher and 0.12 or 0.04, function()
		local hand = handOf(ctx.Character, state.Count % 2 == 0 and "Left" or "Right")
		local from = hand and hand.Position or ctx.Origin
		local reach = ctx.Ability.Range or 10
		Sounds.Event(ctx.Ability.Theme, finisher and "Impact" or "Hit", from + dir * 3, finisher and 0.7 or 0.45)
		themeBurst(from + dir, th, finisher and 50 or 18, finisher and 2 or 1.2, finisher and 38 or 26, dir, finisher and 25 or 14)
		scatterBits(from + dir * reach * 0.8, th, finisher and 10 or 4, finisher and 9 or 5)
		local ringPart = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 1.2, 1.2), CFrame = CFrame.lookAt(from + dir * 2.5, from + dir * 10) * CFrame.Angles(0, math.rad(90), 0), Color = th.A, Transparency = 0.2 })
		tween(ringPart, 0.18, { Size = Vector3.new(0.05, finisher and 9 or 4.5, finisher and 9 or 4.5), Transparency = 1, CFrame = ringPart.CFrame + dir * (finisher and 5 or 2.5) })
		cleanup(ringPart, 0.2)
		lightFlash(from + dir * 2, finisher and 4 or 2, finisher and 18 or 10, 0.22, th.Light)
		if th.Lightning then
			lightning(from, from + dir * reach, th, finisher and 0.45 or 0.25)
		end
		if finisher then
			local wave = part({ Size = Vector3.new(7, 4.5, 1.2), CFrame = CFrame.lookAt(from + dir * 2, from + dir * 10), Color = th.A, Transparency = 0.45 })
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = wave
			themeEmitter(wave, th, 90, 1.8, 6, 40, 0.4)
			tween(wave, 0.3, { CFrame = wave.CFrame + dir * reach, Size = Vector3.new(11, 6, 0.5), Transparency = 1 })
			cleanup(wave, 0.35)
			if ctx.IsLocal then
				shake(1.2, 0.2)
			end
		end
	end)
end

-- Projectile(s): charge in the hand, throw. Count > 1 = fan. Pierce = beam (see TBeam).
function effects.TBolt(ctx: Ctx)
	local th = themeOf(ctx)
	local ability = ctx.Ability
	Poses.Named(ctx.Character, poseOf(ctx, "Bolt"))
	Sounds.Event(ability.Theme, "Cast", ctx.Origin, 0.5)
	local windup = ability.Delay or 0.15
	local hand = handOf(ctx.Character, "Right")
	local orb = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.4, Position = hand and hand.Position or ctx.Origin, Color = th.A })
	themeEmitter(orb, th, 50, 0.9, 2, 180, 0.35)
	tween(orb, windup, { Size = Vector3.one * 1.4 })
	cleanup(orb, windup)
	task.delay(windup, function()
		local from = hand and hand.Position or ctx.Origin
		local base = ctx.Target - from
		base = base.Magnitude > 0.1 and base.Unit or Vector3.new(0, 0, -1)
		local count = ability.Count or 1
		local spread = math.rad(ability.Spread or 30)
		for i = 1, count do
			local angle = count > 1 and (i - (count + 1) / 2) * spread / math.max(count - 1, 1) or 0
			local dir = CFrame.fromAxisAngle(Vector3.yAxis, angle):VectorToWorldSpace(base)
			local distance = count > 1 and (ability.Range or 60) * 0.8 or math.min((ctx.Target - from).Magnitude, ability.Range or 60)
			local finish = from + dir * distance
			local look = CFrame.lookAt(from, finish)
			local size = count > 1 and 1 or 1.6
			local core = makeBit(th, from, count > 1 and 1.3 or 2)
			core.Transparency = 0
			local shell = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * size * 1.8, CFrame = look, Color = th.A, Transparency = 0.55 })
			themeEmitter(shell, th, 70, size, 2, 180, 0.35)
			local a0 = Instance.new("Attachment")
			a0.Position = Vector3.new(0, size * 0.5, 0)
			a0.Parent = shell
			local a1 = Instance.new("Attachment")
			a1.Position = Vector3.new(0, -size * 0.5, 0)
			a1.Parent = shell
			local trail = Instance.new("Trail")
			trail.Attachment0 = a0
			trail.Attachment1 = a1
			trail.Color = ColorSequence.new(th.A, th.B)
			trail.LightEmission = 0.9
			trail.Lifetime = 0.3
			trail.WidthScale = NumberSequence.new(1, 0)
			trail.Transparency = NumberSequence.new(0.15, 1)
			trail.FaceCamera = true
			trail.Parent = shell
			local light = Instance.new("PointLight")
			light.Color = th.Light
			light.Brightness = 2.5
			light.Range = 14
			light.Parent = shell
			local duration = distance / (ability.Speed or 110)
			task.spawn(function()
				local start = os.clock()
				while true do
					local t = math.min(1, (os.clock() - start) / math.max(duration, 0.01))
					local cf = look * CFrame.new(0, math.sin(t * math.pi) * 0.6, -distance * t)
					shell.CFrame = cf
					core.CFrame = cf * CFrame.Angles(t * 12, t * 9, 0)
					if th.Lightning and math.random() < 0.3 then
						lightning(cf.Position, cf.Position + Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 6, th, 0.15)
					end
					if t >= 1 then
						break
					end
					task.wait()
				end
				shell:Destroy()
				core:Destroy()
				if i == 1 then
					Sounds.Event(ability.Theme, ability.Splash and "Impact" or "Hit", finish, ability.Splash and 0.8 or 0.45)
				end
				local splash = ability.Splash or 4
				local flash = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2, Position = finish, Color = th.A, Transparency = 0.45 })
				tween(flash, 0.22, { Size = Vector3.one * splash * 1.8, Transparency = 1 })
				cleanup(flash, 0.25)
				themeBurst(finish, th, ability.Splash and 60 or 22, ability.Splash and 2.4 or 1.4, ability.Splash and 32 or 20)
				scatterBits(finish, th, ability.Splash and 12 or 5, ability.Splash and 12 or 7)
				if ability.Splash then
					shockwave(finish, splash * 1.3, th.A, 0.35)
					if ctx.IsLocal then
						shake(1.2, 0.25)
					end
				end
				lightFlash(finish, 3, 22, 0.35, th.Light)
			end)
		end
	end)
end

-- Beam (Pierce): a straight blast from the hands that hits everything on the line.
function effects.TBeam(ctx: Ctx)
	local th = themeOf(ctx)
	Poses.Named(ctx.Character, poseOf(ctx, "Beam"))
	Sounds.Event(ctx.Ability.Theme, "Cast", ctx.Origin, 0.4)
	local windup = ctx.Ability.Delay or 0.25
	local root = ctx.Character and ctx.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local charge = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.5, Position = ctx.Origin, Color = th.C })
	themeEmitter(charge, th, 60, 1, 4, 180, 0.3)
	tween(charge, windup, { Size = Vector3.one * 2.4 })
	cleanup(charge, windup)
	task.delay(windup, function()
		local from = (root and root.Position or ctx.Origin) + Vector3.new(0, 1, 0)
		local dir = ctx.Target - from
		dir = dir.Magnitude > 0.1 and dir.Unit or Vector3.new(0, 0, -1)
		local length = ctx.Ability.Range or 60
		local width = (ctx.Ability.Radius or 3) * 1.2
		Sounds.Event(ctx.Ability.Theme, "Beam", from, 0.7)
		local finish = from + dir * length
		local cf = CFrame.lookAt(from + dir * length / 2, finish) * CFrame.Angles(0, math.rad(90), 0)
		local beam = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(length, width, width), CFrame = cf, Color = th.A, Transparency = 0.1 })
		local core = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(length, width * 0.4, width * 0.4), CFrame = cf, Color = th.C })
		themeEmitter(beam, th, 120, width * 0.6, 6, 30, 0.4)
		tween(beam, 0.45, { Size = Vector3.new(length, 0.1, 0.1), Transparency = 1 })
		tween(core, 0.35, { Size = Vector3.new(length, 0.05, 0.05), Transparency = 1 })
		cleanup(beam, 0.5)
		cleanup(core, 0.4)
		for i = 1, 6 do
			scatterBits(from + dir * length * i / 6, th, 3, 6)
		end
		if th.Lightning then
			lightning(from, finish, th, 0.6)
			lightning(from, finish, th, 0.4)
		end
		themeBurst(finish, th, 40, 2, 30)
		lightFlash(from + dir * 6, 4, 26, 0.4, th.Light)
		if ctx.IsLocal then
			shake(1.4, 0.3)
		end
	end)
end

-- Ground AoE at the aim: telegraph, then the theme erupts there (spikes, strikes from the sky...).
function effects.TBurst(ctx: Ctx)
	local th = themeOf(ctx)
	local ability = ctx.Ability
	Poses.Named(ctx.Character, poseOf(ctx, "Burst"))
	Sounds.Event(ability.Theme, "Cast", ctx.Origin, 0.45)
	local radius = ability.Radius or 10
	local delay = ability.Delay or 0.35
	local ground = groundAt(ctx.Target)
	ring(ctx.Target, radius, th.A, delay + 0.25, 0.6)
	local waves = ability.Waves or 1
	for wave = 1, waves do
		task.delay(delay + (wave - 1) * (ability.WaveInterval or 0.2), function()
			local r = radius * (waves == 1 and 1 or wave / waves)
			if ability.Sky then
				-- strikes from above (lightning / meteors / icicles)
				local strikes = 3 + math.floor(r / 3)
				for i = 1, strikes do
					local a = math.random() * math.pi * 2
					local at = groundAt(ground + Vector3.new(math.cos(a), 0, math.sin(a)) * r * math.sqrt(math.random()))
					task.delay(math.random() * 0.15, function()
						if th.Lightning then
							lightning(at + Vector3.new(0, 40, 0), at, th, 0.6)
						else
							local drop = makeBit(th, at + Vector3.new(0, 30, 0), 2.2)
							tween(drop, 0.18, { CFrame = CFrame.new(at) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
							cleanup(drop, 0.2)
						end
						task.delay(0.18, function()
							themeBurst(at + Vector3.new(0, 0.5, 0), th, 16, 1.6, 22, Vector3.yAxis, 60)
							scatterBits(at, th, 3, 6)
						end)
					end)
				end
			else
				local count = 6 + math.floor(r / 2)
				for i = 1, count do
					local a = (i / count) * math.pi * 2 + math.random() * 0.3
					local at = ground + Vector3.new(math.cos(a), 0, math.sin(a)) * r * (0.3 + math.random() * 0.7)
					riseFromGround(at, th, 3 + math.random() * 3, 1 + math.random() * 0.6, ability.Root or 0.4)
				end
			end
			Sounds.Event(ability.Theme, "Impact", ground, wave == 1 and 0.75 or 0.5)
			shockwave(ground, r + 1.5, th.A, 0.35, 0.3)
			themeBurst(ground + Vector3.new(0, 1, 0), th, 40, 2.2, 28, Vector3.yAxis, 70)
			scatterBits(ground + Vector3.new(0, 1, 0), th, 8, 10)
			lightFlash(ground + Vector3.new(0, 3, 0), 3, 28, 0.4, th.Light)
			if ctx.IsLocal then
				shake(1, 0.2)
			end
		end)
	end
end

-- Self AoE: charge (bits swirl in) -> waves rolling outward from you. Pull = they suck inward.
function effects.TNova(ctx: Ctx)
	local th = themeOf(ctx)
	local ability = ctx.Ability
	Poses.Named(ctx.Character, poseOf(ctx, "Nova"))
	Sounds.Event(ability.Theme, "Cast", ctx.Origin, 0.5)
	local root = ctx.Character and ctx.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local center = root and root.Position or ctx.Origin
	local radius = ability.Radius or 16
	local delay = ability.Delay or 0.35
	local waves = ability.Waves or 1
	local orb = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.5, Position = center + Vector3.new(0, 5, 0), Color = th.A })
	themeEmitter(orb, th, 70, 1.4, 3, 180, 0.4)
	tween(orb, delay * 0.8, { Size = Vector3.one * 3 })
	cleanup(orb, delay)
	for i = 1, 10 do
		local a = i / 10 * math.pi * 2
		local bit = makeBit(th, center + Vector3.new(math.cos(a) * 9, 1 + math.random() * 3, math.sin(a) * 9), 0.9)
		tween(bit, delay * 0.8, { CFrame = CFrame.new(center + Vector3.new(0, 5, 0)), Transparency = 0.6 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		cleanup(bit, delay * 0.8)
	end
	task.delay(delay, function()
		local ground = groundAt(center)
		Sounds.Event(ability.Theme, "Big", ground, 0.9)
		themeBurst(ground + Vector3.new(0, 0.5, 0), th, 60, 2.4, 28, Vector3.yAxis, 70)
		lightFlash(ground + Vector3.new(0, 3, 0), 4, 36, 0.7, th.Light)
		if ctx.IsLocal then
			shake(2, 0.4)
			local camera = Workspace.CurrentCamera
			local fov = camera.FieldOfView
			tween(camera, 0.08, { FieldOfView = fov + 7 })
			task.delay(0.1, function()
				tween(camera, 0.4, { FieldOfView = fov })
			end)
		end
		if ability.Pull then
			-- vortex: a dark core and bits spiralling into you
			local core = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * radius * 1.6, Position = center, Color = th.B, Transparency = 0.8 })
			tween(core, 0.5, { Size = Vector3.one * 2, Transparency = 0.3 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			cleanup(core, 0.55)
			for i = 1, 18 do
				local a = i / 18 * math.pi * 2
				local bit = makeBit(th, center + Vector3.new(math.cos(a), 0.3, math.sin(a)) * radius, 1.2)
				tween(bit, 0.5, { CFrame = CFrame.new(center + Vector3.new(0, 1, 0)) * CFrame.Angles(3, 3, 0), Transparency = 0.8 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				cleanup(bit, 0.5)
			end
		end
		for wave = 1, waves do
			task.delay((wave - 1) * (ability.WaveInterval or 0.2), function()
				local r = radius * wave / waves
				shockwave(ground, r + 2, wave % 2 == 0 and th.B or th.A, 0.35, 0.45)
				local count = 6 + wave * 4
				for i = 1, count do
					local a = (i / count) * math.pi * 2 + wave * 0.4
					local at = ground + Vector3.new(math.cos(a), 0, math.sin(a)) * r
					if th.Lightning and i % 2 == 0 then
						lightning(at + Vector3.new(0, 30, 0), at, th, 0.5)
					elseif th.Bit == "sound" then
						local band = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 2, 2), CFrame = CFrame.lookAt(at + Vector3.new(0, 2, 0), at + (at - ground) + Vector3.new(0, 2, 0)) * CFrame.Angles(0, math.rad(90), 0), Color = th.B, Transparency = 0.2 })
						tween(band, 0.3, { Size = Vector3.new(0.05, 5, 5), Transparency = 1 })
						cleanup(band, 0.32)
					else
						riseFromGround(at, th, 3 + wave + math.random() * 2, 1.2, 0.25)
					end
					if i % 3 == 0 then
						themeBurst(at + Vector3.new(0, 0.5, 0), th, 12, 1.8, 20, Vector3.yAxis, 20)
					end
				end
			end)
		end
	end)
end

-- Dash: lunge with a themed trail along the ground.
function effects.TDash(ctx: Ctx)
	local th = themeOf(ctx)
	Poses.Named(ctx.Character, poseOf(ctx, "Dash"))
	Sounds.Event(ctx.Ability.Theme, "Dash", ctx.Origin, 0.6)
	local from = ctx.Origin
	local path = (ctx.Target - from) * Vector3.new(1, 0, 1)
	local length = math.min(path.Magnitude, ctx.Ability.Range or 30)
	local dir = path.Magnitude > 0.1 and path.Unit or Vector3.new(0, 0, -1)
	themeBurst(from - dir * 1.5, th, 40, 2, 30, -dir, 35)
	shockwave(from, 6, th.A, 0.3, 0.25)
	local streak = part({ Size = Vector3.new(1.2, 2.6, math.max(length, 1)), CFrame = CFrame.lookAt(from + dir * length / 2, from + dir * length), Color = th.A, Transparency = 0.4 })
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = streak
	tween(streak, 0.35, { Size = Vector3.new(0.2, 0.4, math.max(length, 1)), Transparency = 1 })
	cleanup(streak, 0.4)
	local steps = math.floor(length / 3)
	for i = 0, steps do
		task.delay(i * 0.01, function()
			local at = groundAt(from + dir * (i * 3))
			scatterBits(at + Vector3.new(0, 0.5, 0), th, 2, 4)
			if th.Lightning and i % 2 == 0 then
				lightning(at + Vector3.new(0, 3, 0), at, th, 0.25)
			end
		end)
	end
	task.delay(0.24, function()
		themeBurst(from + dir * length, th, 30, 1.8, 24)
	end)
	if ctx.IsLocal then
		shake(0.7, 0.2)
	end
end

-- Buff activation flash (the lasting aura comes from CombatFX.WatchBuff).
function effects.TBuff(ctx: Ctx)
	local th = themeOf(ctx)
	Poses.Named(ctx.Character, poseOf(ctx, "Buff"))
	Sounds.Event(ctx.Ability.Theme, "Buff", ctx.Origin, 0.8)
	local root = ctx.Character and ctx.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local center = root and root.Position or ctx.Origin
	task.delay(0.4, function()
		local sphere = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2, Position = center, Color = th.C, Transparency = 0.2 })
		tween(sphere, 0.5, { Size = Vector3.one * 30, Transparency = 1 })
		cleanup(sphere, 0.55)
		themeBurst(center, th, 80, 2.6, 40)
		shockwave(center, 20, th.A, 0.5, 0.5)
		lightFlash(center, 6, 40, 1, th.C)
		if ctx.IsLocal then
			shake(2.2, 0.4)
		end
	end)
end

-- Lasting buff aura on any player (BuffUntil attribute from the server).
local buffed: { [Player]: { Instance } } = {}
function CombatFX.WatchBuff(who: Player)
	local function update()
		local untilTime = who:GetAttribute("BuffUntil")
		local character = who.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local on = typeof(untilTime) == "number" and untilTime > Workspace:GetServerTimeNow() and root ~= nil
		local current = buffed[who]
		if on and not current and root and character then
			local th = THEMES[who:GetAttribute("BuffTheme") or ""] or THEMES.Eclipse
			local highlight = Instance.new("Highlight")
			highlight.FillColor = th.C
			highlight.FillTransparency = 0.55
			highlight.OutlineColor = th.A
			highlight.Parent = character
			local glowLight = Instance.new("PointLight")
			glowLight.Color = th.C
			glowLight.Brightness = 3
			glowLight.Range = 18
			glowLight.Parent = root
			local aura = themeEmitter(root, th, 30, 1.4, 3, 180, 0.8)
			aura.Shape = Enum.ParticleEmitterShape.Box
			aura.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
			buffed[who] = { highlight, glowLight, aura }
			task.delay(math.max(0, (untilTime :: number) - Workspace:GetServerTimeNow()) + 0.1, update)
		elseif not on and current then
			for _, thing in current do
				thing:Destroy()
			end
			buffed[who] = nil
		end
	end
	who:GetAttributeChangedSignal("BuffUntil"):Connect(update)
	who.CharacterAdded:Connect(function()
		local current = buffed[who]
		if current then
			for _, thing in current do
				thing:Destroy()
			end
			buffed[who] = nil
		end
	end)
	update()
end

-- Slowed enemies get a frosty/sticky tint while slowed.
function CombatFX.WatchSlow(model: Model)
	model:GetAttributeChangedSignal("Slowed"):Connect(function()
		local existing = model:FindFirstChild("SlowFX")
		if model:GetAttribute("Slowed") and not existing then
			local h = Instance.new("Highlight")
			h.Name = "SlowFX"
			h.FillColor = Color3.fromHex("A8E6FF")
			h.FillTransparency = 0.6
			h.OutlineTransparency = 1
			h.Parent = model
		elseif not model:GetAttribute("Slowed") and existing then
			existing:Destroy()
		end
	end)
end

-- Hover travel looks ---------------------------------------------------------------------------
-- What carries you while hovering, per fruit: a rock slab (Stone, Toph style), a cloud (Breeze,
-- Tempest, Thunderbird, Dune), fire jets (Ember, Magma), two magnets (Magnet), a bubble around you
-- (Bubble), a crackling lightning board (Volt), a dark orb with an orbiting ring (Rift, Gravity,
-- Cosmic) or a themed disc (ice, crystal, leaves, honey, slime, sound, sun...).

local RIDES: { [string]: string } = {
	Stone = "slab", Breeze = "cloud", Tempest = "cloud", Thunderbird = "cloud", Dune = "cloud",
	Ember = "jets", Magma = "jets", Magnet = "magnets", Bubble = "bubble", Volt = "board",
	Rift = "orb", Gravity = "orb", Cosmic = "orb",
}
THEMES.Ember = THEMES.Ember or { A = hex("FF7A1A"), B = hex("E8352B"), C = hex("FFE066"), Tex = FIRE, Bit = "spark", Light = hex("FF8A3D") }
local WIND_THEME: Theme = { A = hex("FFFFFF"), B = hex("CFF6FF"), C = hex("FFFFFF"), Tex = SMOKE, Bit = "wind", Light = hex("FFFFFF") }

-- Starts the look on a character; returns a function that removes it.
function CombatFX.Hover(character: Model, fruitId: string?, lift: number?): () -> ()
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then
		return function() end
	end
	local th = THEMES[fruitId or ""] or WIND_THEME
	local ride = RIDES[fruitId or ""] or "disc"
	local parts: { { Part: BasePart, Offset: CFrame } } = {}
	local function add(p: BasePart, offset: CFrame)
		table.insert(parts, { Part = p, Offset = offset })
		return p
	end
	local anchor = add(part({ Size = Vector3.one * 0.2, Transparency = 1 }), CFrame.new(0, -0.4, 0))

	if ride == "slab" then
		local slab = add(part({ Size = Vector3.new(4.2, 0.9, 4.6), Color = th.A, Material = Enum.Material.Slate }), CFrame.new(0, -0.55, 0) * CFrame.Angles(0.05, 0.3, -0.04))
		add(part({ Size = Vector3.new(1.4, 0.8, 1.2), Color = th.C, Material = Enum.Material.Slate }), CFrame.new(1.6, -1.1, 1.2) * CFrame.Angles(0.4, 0.2, 0.3))
		add(part({ Size = Vector3.new(1, 0.6, 1.1), Color = th.A, Material = Enum.Material.Slate }), CFrame.new(-1.7, -1.2, -0.9) * CFrame.Angles(0.2, 0.7, 0.5))
		local dust = themeEmitter(slab, th, 14, 1.4, 2, 60, 0.8)
		dust.EmissionDirection = Enum.NormalId.Bottom
	elseif ride == "cloud" then
		for i = 1, 6 do
			local a = i / 6 * math.pi * 2
			add(part({ Shape = Enum.PartType.Ball, Size = Vector3.one * (1.6 + (i % 2) * 0.6), Color = i % 2 == 0 and th.A or th.C, Material = Enum.Material.SmoothPlastic, Transparency = 0.1 }), CFrame.new(math.cos(a) * 1.4, -0.7, math.sin(a) * 1.4))
		end
		add(part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2.4, Color = th.C, Material = Enum.Material.SmoothPlastic }), CFrame.new(0, -0.8, 0))
		themeEmitter(anchor, th, 16, 1.2, 3, 70, 0.7).EmissionDirection = Enum.NormalId.Bottom
	elseif ride == "jets" then
		for _, side in { -0.5, 0.5 } do
			local jet = add(part({ Size = Vector3.one * 0.2, Transparency = 1 }), CFrame.new(side, -0.6, 0))
			local e = fireEmitter(jet, 60, 1.3, 14, 10, 0.35)
			e.EmissionDirection = Enum.NormalId.Bottom
			e.Acceleration = Vector3.zero
		end
	elseif ride == "magnets" then
		for i, side in { -0.6, 0.6 } do
			local m = add(part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.1, Color = i == 1 and th.A or th.B }), CFrame.new(side, -0.7, 0))
			themeEmitter(m, th, 10, 0.5, 2, 180, 0.4)
		end
	elseif ride == "bubble" then
		local b = add(part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 7, Color = th.A, Material = Enum.Material.Glass, Transparency = 0.75 }), CFrame.new(0, 1.6, 0))
		themeEmitter(b, th, 6, 0.6, 1, 180, 1)
	elseif ride == "board" then
		local board = add(part({ Size = Vector3.new(1.6, 0.25, 4.6), Color = th.B }), CFrame.new(0, -0.5, 0))
		add(part({ Size = Vector3.new(1.75, 0.12, 4.75), Color = th.A }), CFrame.new(0, -0.65, 0))
		themeEmitter(board, th, 18, 0.6, 3, 90, 0.4)
	elseif ride == "orb" then
		add(part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2, Color = th.B }), CFrame.new(0, -1, 0))
		add(part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.15, 4.4, 4.4), Color = th.C, Transparency = 0.3 }), CFrame.new(0, -1, 0) * CFrame.Angles(0, 0, math.rad(90)))
		themeEmitter(anchor, th, 12, 0.8, 1.5, 180, 0.8)
	else -- disc: themed platform (ice, crystal, leaves, honey, slime, sound ring, sun...)
		local material = th.Bit == "ice" and Enum.Material.Ice or (th.Bit == "leaf" or th.Bit == "thorn") and Enum.Material.Grass or (th.Bit == "honey" or th.Bit == "venom") and Enum.Material.Glass or Enum.Material.Neon
		local disc = add(part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.35, 4.4, 4.4), Color = th.A, Material = material, Transparency = material == Enum.Material.Neon and 0.25 or 0.05 }), CFrame.new(0, -0.55, 0) * CFrame.Angles(0, 0, math.rad(90)))
		add(part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 4.9, 4.9), Color = th.B, Transparency = 0.55 }), CFrame.new(0, -0.6, 0) * CFrame.Angles(0, 0, math.rad(90)))
		themeEmitter(disc, th, 12, 0.9, 2, 80, 0.6).EmissionDirection = Enum.NormalId.Left
	end
	-- Extra layers per fruit on top of the ride ----------------------------------------------
	--  hands: streams from both hands · orbit: pieces circling your waist · wings · halo behind
	--  you · storm: little thundercloud overhead · pulse: rings rolling off your back · arcs:
	--  lightning crackling around your body · aura: particles all over you · trail: marks left
	--  on the ground (scorch, ice, puddles, flowers)
	local EXTRAS: { [string]: any } = {
		Cosmic = { hands = true, aura = true, orbit = 5 },
		Ember = { hands = true, trail = "scorch" },
		Magma = { hands = true, trail = "scorch", orbit = 3 },
		Stone = { orbit = 5 },
		Gravity = { orbit = 7, aura = true },
		Breeze = { aura = true, pulse = true },
		Tempest = { storm = true, aura = true },
		Thunderbird = { wings = true, arcs = true },
		Volt = { arcs = true, hands = true },
		Magnet = { orbit = 6, arcs = true },
		Bubble = { hands = true, orbit = 5 },
		Syrup = { hands = true, trail = "puddle" },
		Venom = { hands = true, trail = "puddle" },
		Frost = { aura = true, trail = "ice" },
		Aurora = { wings = true, trail = "ice" },
		Prism = { orbit = 6, hands = true },
		Gem = { orbit = 6, halo = true },
		Echo = { pulse = true, arcs = false, aura = true },
		Rift = { pulse = true, aura = true },
		Sprout = { orbit = 6, trail = "flowers" },
		Bramble = { orbit = 5, trail = "flowers" },
		Dune = { orbit = 8, aura = true },
		Eclipse = { halo = true, hands = true, orbit = 2 },
	}
	local extra = EXTRAS[fruitId or ""] or { aura = true }
	local owned: { Instance } = {}
	local updaters: { (dt: number, base: CFrame, moving: boolean) -> () } = {}

	if extra.hands then
		for _, side in { "Left", "Right" } do
			local hand = character:FindFirstChild(side .. "Hand") :: BasePart?
			if hand then
				local a = Instance.new("Attachment")
				a.Parent = hand
				local e = themeEmitter(a, th, 55, 1.2, 7, 30, 0.9)
				e.EmissionDirection = Enum.NormalId.Bottom
				e.LightEmission = 1
				-- glowing streak behind each hand
				local a0 = Instance.new("Attachment")
				a0.Position = Vector3.new(0, 0.35, 0)
				a0.Parent = hand
				local a1 = Instance.new("Attachment")
				a1.Position = Vector3.new(0, -0.35, 0)
				a1.Parent = hand
				local trail = Instance.new("Trail")
				trail.Attachment0 = a0
				trail.Attachment1 = a1
				trail.Color = ColorSequence.new(th.C, th.A)
				trail.LightEmission = 1
				trail.Lifetime = 0.45
				trail.WidthScale = NumberSequence.new(1, 0)
				trail.Transparency = NumberSequence.new(0.1, 1)
				trail.FaceCamera = true
				trail.Parent = hand
				local glow = Instance.new("PointLight")
				glow.Color = th.Light
				glow.Brightness = 1.5
				glow.Range = 6
				glow.Parent = a
				for _, thing in { a, a0, a1, trail } do
					table.insert(owned, thing)
				end
			end
		end
	end
	local torso = (character:FindFirstChild("UpperTorso") or root) :: BasePart
	if extra.aura then
		local e = themeEmitter(torso, th, 14, 0.5, 1, 180, 0.9)
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		table.insert(owned, e)
	end
	if extra.orbit then
		local bits = {}
		for i = 1, extra.orbit do
			local bit = makeBit(th, root.Position, 0.8)
			table.insert(bits, bit)
			table.insert(owned, bit)
		end
		local t = 0
		table.insert(updaters, function(dt, base)
			t += dt
			for i, bit in bits do
				local a = t * 2.2 + i / #bits * math.pi * 2
				local r = 2.6 + math.sin(t * 3 + i) * 0.3
				bit.CFrame = CFrame.new(base.Position + Vector3.new(math.cos(a) * r, 2.6 + math.sin(t * 4 + i) * 0.5, math.sin(a) * r)) * CFrame.Angles(t * 2, t * 3 + i, 0)
			end
		end)
	end
	if extra.wings then
		-- three layered feathers per side, spreading sideways from the shoulder blades and flapping
		local wings = {}
		for _, side in { -1, 1 } do
			for layer = 1, 3 do
				local length = 3.4 - layer * 0.6
				local w = part({ Size = Vector3.new(length, 0.9 - layer * 0.15, 0.12), Color = layer == 1 and th.A or (layer == 2 and th.B or th.C), Transparency = 0.05 + layer * 0.12, Material = th.Bit == "feather" and Enum.Material.SmoothPlastic or Enum.Material.Neon })
				table.insert(wings, { Part = w, Side = side, Layer = layer, Length = length })
				table.insert(owned, w)
			end
			if th.Bit ~= "feather" then
				-- glowing ribbon wings (Aurora) also drip light
				local tip = part({ Size = Vector3.one * 0.2, Transparency = 1 })
				themeEmitter(tip, th, 12, 0.5, 1, 40, 0.8)
				table.insert(wings, { Part = tip, Side = side, Layer = 0, Length = 6 })
				table.insert(owned, tip)
			end
		end
		local t = 0
		table.insert(updaters, function(dt)
			t += dt
			local flap = math.sin(t * 6)
			local back = root.CFrame * CFrame.new(0, 1.7, 0.55)
			for _, w in wings do
				local lift = math.rad(18 + w.Layer * 10) + flap * math.rad(22)
				local sweep = math.rad(15 + w.Layer * 8)
				w.Part.CFrame = back * CFrame.Angles(0, -w.Side * sweep, w.Side * lift) * CFrame.new(w.Side * (w.Length / 2 + 0.3), -w.Layer * 0.2, 0)
			end
		end)
	end
	if extra.halo then
		local halo = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.15, 4.2, 4.2), Color = th.A, Transparency = 0.2 })
		local inner = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.18, 3.6, 3.6), Color = th.B, Transparency = 0.5 })
		themeEmitter(halo, th, 10, 0.5, 1, 180, 0.6)
		table.insert(owned, halo)
		table.insert(owned, inner)
		local t = 0
		table.insert(updaters, function(dt)
			t += dt
			local cf = root.CFrame * CFrame.new(0, 2.2, 1.4) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(t * 1.5, 0, 0)
			halo.CFrame = cf
			inner.CFrame = cf
		end)
	end
	if extra.storm then
		local puffs = {}
		for i = 1, 5 do
			local puff = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * (1.4 + (i % 2) * 0.6), Color = i % 2 == 0 and Color3.fromHex("5C6575") or Color3.fromHex("8A93A3"), Material = Enum.Material.SmoothPlastic, Transparency = 0.1 })
			table.insert(puffs, puff)
			table.insert(owned, puff)
		end
		local t, nextBolt = 0, 0
		table.insert(updaters, function(dt, base)
			t += dt
			local top = root.Position + Vector3.new(0, 5.5, 0)
			for i, puff in puffs do
				local a = i / #puffs * math.pi * 2 + t * 0.6
				puff.CFrame = CFrame.new(top + Vector3.new(math.cos(a) * 1.3, math.sin(t * 2 + i) * 0.15, math.sin(a) * 1.3))
			end
			if t > nextBolt then
				nextBolt = t + 0.5 + math.random() * 0.7
				lightning(top - Vector3.new(0, 0.6, 0), base.Position + Vector3.new((math.random() - 0.5) * 6, -1.5, (math.random() - 0.5) * 6), th, 0.2)
			end
		end)
	end
	if extra.arcs then
		local t, nextArc = 0, 0
		table.insert(updaters, function(dt)
			t += dt
			if t > nextArc then
				nextArc = t + 0.12
				local c = torso.Position
				local a = c + Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 3
				local b = c + Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 3
				lightning(a, b, th, 0.1)
			end
		end)
	end
	if extra.pulse then
		local t, nextPulse = 0, 0
		table.insert(updaters, function(dt)
			t += dt
			if t > nextPulse then
				nextPulse = t + 0.35
				local cf = root.CFrame * CFrame.new(0, 0.5, 1.6) * CFrame.Angles(0, math.rad(90), 0)
				local ring2 = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, 2, 2), CFrame = cf, Color = th.A, Transparency = 0.25 })
				tween(ring2, 0.5, { Size = Vector3.new(0.05, 6.5, 6.5), Transparency = 1, CFrame = cf * CFrame.new(-2.5, 0, 0) })
				cleanup(ring2, 0.55)
			end
		end)
	end
	if extra.trail then
		local t, nextMark = 0, 0
		table.insert(updaters, function(dt, base, moving)
			t += dt
			if not moving or t < nextMark then
				return
			end
			nextMark = t + 0.09
			local ground = groundAt(base.Position) + Vector3.new(0, 0.06, 0)
			local kind = extra.trail
			local mark
			if kind == "flowers" then
				mark = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.6, Position = ground + Vector3.new((math.random() - 0.5) * 2, 0.2, (math.random() - 0.5) * 2), Color = math.random() < 0.5 and th.C or th.A })
			else
				local color = kind == "scorch" and Color3.fromHex("1C120E") or kind == "ice" and Color3.fromHex("CFF4FF") or th.A
				local material = kind == "ice" and Enum.Material.Ice or kind == "puddle" and Enum.Material.Glass or Enum.Material.SmoothPlastic
				mark = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.06, 2.2 + math.random(), 2.2 + math.random()), CFrame = CFrame.new(ground) * CFrame.Angles(0, math.random() * 6, math.rad(90)), Color = color, Material = material, Transparency = kind == "scorch" and 0.3 or 0.15 })
			end
			task.delay(0.9, function()
				tween(mark, 0.6, { Transparency = 1 })
			end)
			cleanup(mark, 1.6)
		end)
	end

	local light = Instance.new("PointLight")
	light.Color = th.Light
	light.Brightness = 1.2
	light.Range = 10
	light.Parent = anchor

	local spin = 0
	local lastBit = 0
	local connection = RunService.RenderStepped:Connect(function(dt)
		if not root.Parent then
			return
		end
		spin += dt
		-- HipHeight includes the hover lift, so the floating feet are `lift` above the ground
		local feet = root.Position.Y - root.Size.Y / 2 - humanoid.HipHeight + (lift or 2.6)
		local base = CFrame.new(root.Position.X, feet + math.sin(spin * 3) * 0.12, root.Position.Z) * root.CFrame.Rotation
		for _, entry in parts do
			local offset = entry.Offset
			if ride == "orb" or ride == "cloud" then
				offset = CFrame.Angles(0, spin * (ride == "orb" and 1.5 or 0.4), 0) * offset
			end
			entry.Part.CFrame = base * offset
		end
		local moving = humanoid.MoveDirection.Magnitude > 0.1
		for _, update in updaters do
			update(dt, base, moving)
		end
		-- a few trailing bits while moving (lightning for Volt)
		if moving and os.clock() - lastBit > 0.08 then
			lastBit = os.clock()
			if th.Lightning then
				lightning(base.Position, base.Position - root.CFrame.LookVector * 5 + Vector3.new(0, math.random() * 2, 0), th, 0.15)
			else
				local bit = makeBit(th, base.Position, 0.7)
				tween(bit, 0.5, { CFrame = bit.CFrame - root.CFrame.LookVector * 3 - Vector3.new(0, 1, 0), Transparency = 1 })
				cleanup(bit, 0.55)
			end
		end
	end)
	return function()
		connection:Disconnect()
		for _, thing in owned do
			if thing:IsA("BasePart") then
				tween(thing, 0.25, { Transparency = 1 })
				cleanup(thing, 0.3)
			else
				thing:Destroy()
			end
		end
		for _, entry in parts do
			local p = entry.Part
			tween(p, 0.25, { Transparency = 1 })
			cleanup(p, 0.3)
		end
		local th2 = th
		themeBurst(root.Position - Vector3.new(0, 2.5, 0), th2, 18, 1.2, 12)
	end
end

-- Public ------------------------------------------------------------------------------

-- Fallback look for effect ids nobody has built yet (the 2026-10-28 move overhaul added ~60).
-- Picks a generic themed T* effect from the move's Kind so every move is visible today.
-- CODEX: build the real effect, then CombatFX.Register("<EffectId>", fn) (see MOVES_HANDOFF.md);
-- a registered effect always wins over this fallback.
local function fallbackEffect(ability: any): ((Ctx) -> ())?
	local kind = ability.Kind
	if kind == "Projectile" then
		return ability.Pierce and effects.TBeam or effects.TBolt
	elseif kind == "GroundAoE" then
		return effects.TBurst
	elseif kind == "SelfAoE" then
		return effects.TNova
	elseif kind == "Dash" then
		return effects.TDash
	elseif kind == "Buff" then
		return effects.TBuff
	elseif kind == "Line" then
		-- TBeam reads Radius as the half-width
		return function(ctx: Ctx)
			ctx.Ability = setmetatable({ Radius = (ctx.Ability.Width or 8) / 2 }, { __index = ctx.Ability }) :: any
			effects.TBeam(ctx)
		end
	elseif kind == "Zone" then
		-- the lasting area itself comes from MoveFX ("Zone" event); this is the cast
		return ability.Anchor == "Caster" and effects.TNova or effects.TBurst
	elseif kind == "Melee" then
		return effects.GenericStrike
	end
	-- Chain / Summon / Mark: the server events (MoveFX) draw everything; just a cast flash here
	return function(ctx: Ctx)
		local th = themeOf(ctx)
		Poses.Named(ctx.Character, poseOf(ctx, "Bolt"))
		Sounds.Event(ctx.Ability.Theme, "Cast", ctx.Origin, 0.5)
		themeBurst(ctx.Origin, th, 30, 1.6, 18)
		lightFlash(ctx.Origin, 3, 18, 0.3, th.Light)
	end
end

local function playOne(ctx: Ctx)
	local fn = effects[ctx.Ability.Effect] or fallbackEffect(ctx.Ability)
	if fn then
		fn(ctx)
	end
end

function CombatFX.Play(ability: any, origin: Vector3, target: Vector3, primary: Color3, secondary: Color3, isLocal: boolean, character: Model?)
	local ctx = { Origin = origin, Target = target, Ability = ability, Primary = primary, Secondary = secondary, IsLocal = isLocal, Character = character }
	if not ability.Phases or effects[ability.Effect] then
		-- a registered effect for a phased move draws the whole sequence itself
		playOne(ctx)
		return
	end
	-- Phased move with no hand-made effect: a charge-up at the cast, then each phase's own effect
	-- (Effect "<Move>_<n>", falling back by the phase's Kind) at its At time, from where you are then.
	local th = themeOf(ctx)
	Poses.Named(character, poseOf(ctx, "Buff"))
	themeBurst(origin, th, 24, 1.4, 10)
	for _, phase in ability.Phases do
		task.delay(phase.At or 0, function()
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local from = root and root.Position + Vector3.new(0, 1.2, 0) or origin
			playOne({ Origin = from, Target = target, Ability = phase, Primary = primary, Secondary = secondary, IsLocal = isLocal, Character = character })
		end)
	end
end

-- Register / replace a visual: CombatFX.Register("EmberPhoenixRise", function(ctx) ... end).
-- ctx = { Origin, Target, Ability, Primary, Secondary, IsLocal, Character }.
function CombatFX.Register(effectId: string, fn: (any) -> ())
	effects[effectId] = fn
end

function CombatFX.Has(effectId: string): boolean
	return effects[effectId] ~= nil
end

-- Shared building blocks for MoveFX and future effect modules (all client-only, auto-cleaned).
function CombatFX.Theme(themeId: string?): any
	return THEMES[themeId or ""] or DEFAULT_THEME
end

CombatFX.Kit = {
	Part = part, -- (props) -> anchored neon Part in LocalFX
	Tween = tween, -- (instance, seconds, goal, style?, direction?)
	Cleanup = cleanup, -- (instance, afterSeconds)
	GroundAt = groundAt, -- (position) -> floor point under it
	Ring = ring, -- (center, radius, color, seconds, transparency?) flat telegraph ring
	Shockwave = shockwave, -- (center, radius, color, seconds, thickness?)
	LightFlash = lightFlash, -- (position, brightness, range, seconds, color?)
	Shake = shake, -- (intensity, seconds) local camera shake
	ThemeBurst = themeBurst, -- (position, theme, count, size, speed, direction?, spread?)
	ThemeEmitter = themeEmitter, -- (parent, theme, rate, size, speed, spread, lifetime?) -> ParticleEmitter
	ScatterBits = scatterBits, -- (at, theme, count, power, scale?)
	MakeBit = makeBit, -- (theme, at, scale) -> one signature piece (leaf, shard, feather...)
	Lightning = lightning, -- (from, to, theme, thickness?)
	RiseFromGround = riseFromGround, -- (at, theme, height, width, holdSeconds)
}

function CombatFX.DamageNumber(position: Vector3, amount: number, color: Color3, text: string?)
	local anchor = part({ Size = Vector3.one * 0.2, Transparency = 1, Position = position + Vector3.new((math.random() - 0.5) * 2, 0, (math.random() - 0.5) * 2) })
	-- numbers are always bold gold so they read on any background; special text (KO!) keeps its color
	color = text and color or Color3.fromHex("FFD93B")
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(150, 64)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = 120
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = text or tostring(amount)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 4
	stroke.Color = Color3.fromHex("2E1A0C")
	stroke.Parent = label
	label.Parent = bb
	local scale = Instance.new("UIScale")
	scale.Scale = 1.6
	scale.Parent = label
	bb.Parent = anchor
	tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	tween(anchor, 0.8, { Position = anchor.Position + Vector3.new(0, 4, 0) })
	task.delay(0.5, function()
		tween(label, 0.3, { TextTransparency = 1 })
		tween(stroke, 0.3, { Transparency = 1 })
	end)
	cleanup(anchor, 0.85)
end

-- Fruit pops out above the head, spins, shrinks into the mouth, then a burst.
function CombatFX.Eat(character: Model, fruitId: string, color: Color3)
	local head = character:FindFirstChild("Head") :: BasePart?
	if not head then
		return
	end
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local models = assets and assets:FindFirstChild("FruitModels")
	local source = models and models:FindFirstChild(fruitId)
	local holder: Instance
	if source and source:IsA("Model") then
		local clone = source:Clone()
		-- purely visual: a solid part here would shove the character into the air
		for _, p in clone:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored = true
				p.CanCollide = false
				p.CanTouch = false
				p.CanQuery = false
			end
		end
		clone:ScaleTo(clone:GetScale() * 2.2)
		clone.Parent = folder()
		holder = clone
	else
		holder = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2, Color = color, Material = Enum.Material.SmoothPlastic })
	end
	local start = os.clock()
	local duration = 0.9
	task.spawn(function()
		while os.clock() - start < duration and head.Parent do
			local t = (os.clock() - start) / duration
			local height = t < 0.5 and (2.5 + t * 2) or (3.5 - (t - 0.5) * 6)
			local cf = head.CFrame * CFrame.new(0, height, -0.6) * CFrame.Angles(0, t * 12, 0)
			local shrink = t < 0.6 and 1 or math.max(0.05, 1 - (t - 0.6) / 0.4)
			if holder:IsA("Model") then
				holder:PivotTo(cf)
				if shrink < 1 then
					holder:ScaleTo(math.max(0.05, holder:GetScale() * 0.92))
				end
			elseif holder:IsA("BasePart") then
				holder.CFrame = cf
				holder.Size = Vector3.one * 2 * shrink
			end
			task.wait()
		end
		holder:Destroy()
		burst(head.Position, color, 35, 20, 1.1)
		burst(head.Position, Color3.new(1, 1, 1), 20, 14, 0.8)
	end)
end

-- Enemy attacks (telegraphs are red so danger always reads the same) -----------------

local DANGER = Color3.fromHex("FF3B3B")

-- Generic attack telegraphs (zone 2+ enemies and bosses) ------------------------------------
-- spec tables come from the server (EnemyMoves): Shape = "Circle" | "Ring" | "Line",
-- Center/Radius, Center/Inner/Outer, Start/Dir/Length/Width, Windup, Color (hex).

local function flatDisc(center: Vector3, diameter: number, color: Color3, transparency: number, height: number?): Part
	return part({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height or 0.2, diameter, diameter),
		CFrame = CFrame.new(groundAt(center) + Vector3.new(0, 0.18, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Transparency = transparency,
	})
end

-- A ring (donut) drawn as segments.
local function ringBand(center: Vector3, inner: number, outer: number, color: Color3, transparency: number): { Part }
	local list = {}
	local ground = groundAt(center) + Vector3.new(0, 0.2, 0)
	local mid = (inner + outer) / 2
	local width = math.max(outer - inner, 0.5)
	local count = math.clamp(math.floor(mid * 1.2), 12, 48)
	local arc = 2 * math.pi * mid / count
	for i = 1, count do
		local a = (i / count) * math.pi * 2
		local pos = ground + Vector3.new(math.cos(a) * mid, 0, math.sin(a) * mid)
		table.insert(list, part({
			Size = Vector3.new(width, 0.2, arc + 0.3),
			CFrame = CFrame.lookAt(pos, ground) * CFrame.Angles(0, math.rad(90), 0),
			Color = color,
			Transparency = transparency,
		}))
	end
	return list
end

local function telegraph(spec: any)
	local color = spec.Color and Color3.fromHex(spec.Color) or DANGER
	local windup = spec.Windup or 1
	if spec.Shape == "Circle" then
		local edge = flatDisc(spec.Center, spec.Radius * 2, color, 0.75, 0.15)
		local fill = flatDisc(spec.Center, 1, color, 0.65)
		tween(fill, windup, { Size = Vector3.new(0.22, spec.Radius * 2, spec.Radius * 2), Transparency = 0.3 }, Enum.EasingStyle.Linear)
		cleanup(edge, windup + 0.05)
		cleanup(fill, windup + 0.05)
	elseif spec.Shape == "Ring" then
		for _, p in ringBand(spec.Center, spec.Inner, spec.Outer, color, 0.7) do
			tween(p, windup, { Transparency = 0.25 }, Enum.EasingStyle.Linear)
			cleanup(p, windup + 0.05)
		end
	elseif spec.Shape == "Line" then
		local dir = spec.Dir.Unit
		local start = groundAt(spec.Start)
		local center = start + dir * (spec.Length / 2) + Vector3.new(0, 0.2, 0)
		local cf = CFrame.lookAt(center, center + dir)
		local lane = part({ Size = Vector3.new(spec.Width, 0.2, spec.Length), CFrame = cf, Color = color, Transparency = 0.7 })
		local fill = part({ Size = Vector3.new(spec.Width, 0.22, 0.5), CFrame = CFrame.lookAt(start + Vector3.new(0, 0.21, 0), start + dir) * CFrame.new(0, 0, -0.25), Color = color, Transparency = 0.35 })
		tween(fill, windup, { Size = Vector3.new(spec.Width, 0.22, spec.Length), CFrame = cf }, Enum.EasingStyle.Linear)
		cleanup(lane, windup + 0.05)
		cleanup(fill, windup + 0.05)
	end
end

local function impact(spec: any)
	local color = spec.Color and Color3.fromHex(spec.Color) or Color3.fromHex("FFB347")
	local camera = Workspace.CurrentCamera
	local near = camera and spec.Center and (camera.CFrame.Position - spec.Center).Magnitude < 80
	if spec.Shape == "Circle" then
		local wave = flatDisc(spec.Center, spec.Radius * 0.6, color, 0.1, 1.2)
		tween(wave, 0.35, { Size = Vector3.new(0.3, spec.Radius * 2.2, spec.Radius * 2.2), Transparency = 1 })
		cleanup(wave, 0.4)
		burst(groundAt(spec.Center) + Vector3.new(0, 1, 0), color, math.floor(10 + spec.Radius * 2), 20 + spec.Radius, 0.8 + spec.Radius * 0.08, SMOKE)
		if near and spec.Radius >= 7 then
			shake(math.min(spec.Radius * 0.08, 1.4), 0.25)
		end
	elseif spec.Shape == "Ring" then
		for _, p in ringBand(spec.Center, spec.Inner, spec.Outer, color, 0.1) do
			tween(p, 0.4, { Transparency = 1, Size = p.Size + Vector3.new(0, 2.5, 0) })
			cleanup(p, 0.45)
		end
		if near then
			shake(0.7, 0.2)
		end
	elseif spec.Shape == "Line" then
		local dir = spec.Dir.Unit
		local start = groundAt(spec.Start)
		local center = start + dir * (spec.Length / 2) + Vector3.new(0, 1, 0)
		local beam = part({ Size = Vector3.new(spec.Width, 2, spec.Length), CFrame = CFrame.lookAt(center, center + dir), Color = color, Transparency = 0.15 })
		tween(beam, 0.35, { Size = Vector3.new(spec.Width * 0.2, 0.2, spec.Length), Transparency = 1 })
		cleanup(beam, 0.4)
		for i = 0, 4 do
			burst(start + dir * (spec.Length * i / 4) + Vector3.new(0, 1, 0), color, 6, 12, 1, SMOKE)
		end
	end
end

-- A lingering puddle (poison / lava / frost) that hurts while you stand in it.
local function pool(spec: any)
	local color = Color3.fromHex(spec.Color or "8CE65C")
	local disc = flatDisc(spec.Center, 1, color, 0.35, 0.3)
	disc.Material = Enum.Material.Neon
	tween(disc, 0.3, { Size = Vector3.new(0.3, spec.Radius * 2, spec.Radius * 2) }, Enum.EasingStyle.Back)
	local start = os.clock()
	task.spawn(function()
		while disc.Parent and os.clock() - start < spec.Duration do
			disc.Transparency = 0.35 + math.sin((os.clock() - start) * 4) * 0.12
			if math.random() < 0.25 then
				burst(groundAt(spec.Center) + Vector3.new((math.random() - 0.5) * spec.Radius, 0.4, (math.random() - 0.5) * spec.Radius), color, 2, 3, 0.5)
			end
			task.wait(0.15)
		end
		tween(disc, 0.3, { Transparency = 1 })
		cleanup(disc, 0.35)
	end)
end

-- A lobbed projectile with its own color + landing marker.
local function lob(spec: any)
	local color = Color3.fromHex(spec.Color or "7A4A26")
	ring(spec.Landing, spec.MarkerRadius or 4, DANGER, spec.Travel + 0.2, 0.5)
	local ball = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * (spec.Size or 1.2), Position = spec.Origin, Color = color })
	local start = os.clock()
	task.spawn(function()
		while true do
			local t = math.min(1, (os.clock() - start) / math.max(spec.Travel, 0.01))
			ball.Position = spec.Origin:Lerp(spec.Landing, t) + Vector3.new(0, math.sin(t * math.pi) * (spec.Arc or 8), 0)
			if t >= 1 then
				break
			end
			task.wait()
		end
		ball:Destroy()
		burst(spec.Landing + Vector3.new(0, 0.5, 0), color, 12, 14, 0.9, SMOKE)
	end)
end

-- Shared helpers for other client modules (enemy animation uses them for stomps and impacts).
function CombatFX.Shake(intensity: number, duration: number)
	shake(intensity, duration)
end

function CombatFX.Dust(position: Vector3, size: number, count: number?)
	burst(position, Color3.fromHex("B89A72"), count or 8, 8, size, SMOKE)
end

function CombatFX.EnemyFX(kind: string, a: any, b: any, c: any, d: any)
	if kind == "Windup" then
		local root = a :: BasePart
		if root and root.Parent then
			local highlight = Instance.new("Highlight")
			highlight.FillColor = DANGER
			highlight.FillTransparency = 0.55
			highlight.OutlineColor = Color3.new(1, 1, 1)
			highlight.DepthMode = Enum.HighlightDepthMode.Occluded
			highlight.Parent = root.Parent
			task.delay(math.min(b or 0.4, 1.2), function()
				highlight:Destroy()
			end)
		end
	elseif kind == "Bite" then
		burst(a, DANGER, 10, 12, 0.7)
	elseif kind == "Seed" then
		local origin, landing, travel, size = a :: Vector3, b :: Vector3, c :: number, (d or 1) :: number
		local marker = ring(landing, 4, DANGER, travel + 0.2, 0.5)
		marker.Name = "SeedWarning"
		local seed = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * size, Position = origin, Color = Color3.fromHex("7A4A26"), Material = Enum.Material.SmoothPlastic })
		local start = os.clock()
		task.spawn(function()
			while true do
				local t = math.min(1, (os.clock() - start) / math.max(travel, 0.01))
				local pos = origin:Lerp(landing, t) + Vector3.new(0, math.sin(t * math.pi) * 8, 0) -- lobbed arc
				seed.Position = pos
				if t >= 1 then
					break
				end
				task.wait()
			end
			seed:Destroy()
			burst(landing + Vector3.new(0, 0.5, 0), Color3.fromHex("A0622E"), 12, 14, 0.8, SMOKE)
		end)
	elseif kind == "ChargeWarn" then
		local start, dir, length, windup = a :: Vector3, b :: Vector3, c :: number, d :: number
		local center = start + dir * (length / 2) + Vector3.new(0, 0.2, 0)
		local lane = part({ Size = Vector3.new(6, 0.2, length), CFrame = CFrame.lookAt(center, center + dir), Color = DANGER, Transparency = 0.6 })
		tween(lane, windup, { Transparency = 0.25 })
		cleanup(lane, windup + 0.1)
	elseif kind == "SlamWarn" then
		local center, radius, windup = a :: Vector3, b :: number, c :: number
		local disc = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 1, 1), CFrame = CFrame.new(center + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = DANGER, Transparency = 0.6 })
		local edge = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.15, radius * 2, radius * 2), CFrame = disc.CFrame * CFrame.new(-0.02, 0, 0), Color = DANGER, Transparency = 0.8 })
		tween(disc, windup, { Size = Vector3.new(0.2, radius * 2, radius * 2), Transparency = 0.35 }, Enum.EasingStyle.Linear)
		cleanup(disc, windup + 0.05)
		cleanup(edge, windup + 0.05)
	elseif kind == "Slam" then
		local center, radius = a :: Vector3, b :: number
		local wave = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.5, 4, 4), CFrame = CFrame.new(center + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromHex("C9A063"), Transparency = 0.2 })
		tween(wave, 0.35, { Size = Vector3.new(0.4, radius * 2.2, radius * 2.2), Transparency = 1 })
		cleanup(wave, 0.4)
		burst(center + Vector3.new(0, 1, 0), Color3.fromHex("A8743F"), 40, 30, 1.6, SMOKE)
		shake(1.6, 0.35)
	elseif kind == "Roar" then
		local root = a :: BasePart
		if root and root.Parent then
			burst(root.Position + Vector3.new(0, 4, 0), Color3.fromHex("FFC21A"), 30, 30, 1.2)
			shake(1, 0.4)
		end
	elseif kind == "Tele" then
		telegraph(a)
	elseif kind == "Hit" then
		impact(a)
	elseif kind == "Pool" then
		pool(a)
	elseif kind == "Lob" then
		lob(a)
	elseif kind == "Spawn" then
		burst(a + Vector3.new(0, 1, 0), Color3.fromHex("74DB3F"), 14, 12, (b or 3) * 0.3, SMOKE)
	elseif kind == "Death" then
		burst(a, Color3.fromHex("74DB3F"), 22, 20, (b or 3) * 0.35)
		burst(a, Color3.new(1, 1, 1), 10, 14, (b or 3) * 0.25, SMOKE)
	end
end

return CombatFX
