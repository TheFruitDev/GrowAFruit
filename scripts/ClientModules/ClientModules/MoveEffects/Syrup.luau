--!strict
local Players = game:GetService("Players")
local Modules = script.Parent.Parent
local CombatFX = require(Modules.CombatFX)
local MoveFX = require(Modules.MoveFX)
local Poses = require(Modules.Poses)
local Sounds = require(Modules.Sounds)
local Core = require(Modules.VFX.VFXCore)
local Parts = require(Modules.VFX.VFXParts)

local EFFECT = "SyrupBeeSwarm"
local GOLD = Color3.fromHex("FFC34D")
local AMBER = Color3.fromHex("EA8A24")
local COCOA = Color3.fromHex("44271B")
local CREAM = Color3.fromHex("FFF2C4")
local WING = Color3.fromHex("E6F9FF")
local FLIGHT_TIME = 0.13
local RETURN_TIME = 0.21
local SWARM_OUT = 0.23
local TAU = math.pi * 2

type Piece = {Part: Part, Offset: CFrame, Size: Vector3, Alpha: number, Wing: number?, Mesh: SpecialMesh?}
type Dart = {Started: number, From: Vector3, Target: Vector3}
type Bee = {Body: Part, Pieces: {Piece}, Dart: Dart?}
type Splat = {Parts: {Part}, Meshes: {SpecialMesh}, At: Vector3, Born: number}
type Swarm = {
	Scope: any, Bees: {Bee}, Splats: {Splat}, Caster: Player?, Character: Model?, Center: Vector3,
	Cursor: number, Ending: number?, Follow: boolean,
}
local active: {[string]: Swarm} = {}

local function sphere(part: Part): SpecialMesh
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return mesh
end

local function makeBee(scope: any, at: Vector3): Bee
	local pieces: {Piece} = {}
	local function piece(name: string, size: Vector3, offset: CFrame, color: Color3, shape: Enum.PartType, alpha: number, wing: number?): Part
		local p = Parts.Part(scope, size, CFrame.new(at), color, 1)
		p.Name = name
		p.Shape = shape
		p.Material = Enum.Material.SmoothPlastic
		local mesh = wing and sphere(p) or nil
		if mesh then p.Size = Vector3.one end
		table.insert(pieces, {Part = p, Offset = offset, Size = size, Alpha = alpha, Wing = wing, Mesh = mesh})
		return p
	end
	local body = piece("SwarmBee", Vector3.one * 1.24, CFrame.identity, GOLD, Enum.PartType.Ball, 0)
	local around = CFrame.Angles(0, math.pi / 2, 0)
	piece("BeeBand", Vector3.new(0.19, 1.26, 1.26), CFrame.new(0, 0, 0.13) * around, COCOA, Enum.PartType.Cylinder, 0)
	if scope.Quality ~= "Low" then
		piece("BeeBand", Vector3.new(0.14, 1.05, 1.05), CFrame.new(0, 0, 0.36) * around, COCOA, Enum.PartType.Cylinder, 0)
	end
	piece("BeeHead", Vector3.one * 0.78, CFrame.new(0, 0.02, -0.54), COCOA, Enum.PartType.Ball, 0)
	for _, side in {-1, 1} do
		piece("BeeEye", Vector3.one * 0.145, CFrame.new(side * 0.205, 0.11, -0.857), CREAM, Enum.PartType.Ball, 0)
		piece("BeeWing", Vector3.new(0.88, 0.11, 0.57), CFrame.new(side * 0.28, 0.42, 0.04), WING, Enum.PartType.Block, 0.14, side)
	end
	if scope.Quality ~= "Low" then
		Parts.Ribbon(scope, body, Vector3.new(0, 0.04, 0.52), ColorSequence.new(CREAM, AMBER))
	end
	return {Body = body, Pieces = pieces}
end

local function poseBee(bee: Bee, cf: CFrame, time: number, scale: number, fade: number)
	for _, piece in bee.Pieces do
		local localCF = CFrame.new(piece.Offset.Position * scale) * piece.Offset.Rotation
		local side = piece.Wing
		if side then
			local flap = 0.31 + math.sin(time * 58) * 0.88
			localCF *= CFrame.Angles(0, -side * 0.24, side * flap) * CFrame.new(side * 0.32 * scale, 0, 0)
		end
		piece.Part.CFrame = cf * localCF
		if piece.Mesh then piece.Mesh.Scale = piece.Size * scale else piece.Part.Size = piece.Size * scale end
		piece.Part.Transparency = piece.Alpha + (1 - piece.Alpha) * fade
	end
end

local function makeSplat(scope: any, at: Vector3): Splat
	local parts, meshes = {}, {}
	for i = 1, 2 do
		local p = Parts.Part(scope, Vector3.one, CFrame.new(at), if i == 1 then AMBER else GOLD, 1)
		p.Name = "BeeHoneySplat"
		p.Material = Enum.Material.SmoothPlastic
		parts[i] = p
		meshes[i] = sphere(p)
	end
	return {Parts = parts, Meshes = meshes, At = at, Born = math.huge}
end

local function drawSplat(splat: Splat, age: number)
	local t = age - splat.Born
	local visible = t >= 0 and t < 0.39
	for i, p in splat.Parts do
		if visible then
			local spread = 0.3 + 0.7 * (1 - (1 - math.min(1, t / 0.11)) ^ 2)
			local size = i == 1 and 3.2 or 1.6
			local offset = if i == 1 then Vector3.zero else Vector3.new(0.85, 0.04, -0.63) * spread
			p.Position = splat.At + offset + Vector3.new(0, 0.13, 0)
			splat.Meshes[i].Scale = Vector3.new(size * spread, 0.24 - math.min(1, t / 0.39) * 0.1, size * spread * 0.78)
			p.Transparency = 0.16 + 0.84 * math.clamp((t - 0.12) / 0.27, 0, 1)
		else
			p.Transparency = 1
		end
	end
end

local function cast(ctx: any)
	Poses.Named(ctx.Character, "CastUp")
	local scope = Core.Begin(ctx, 0.36)
	if not scope.Enabled then scope:Finish() return end
	Sounds.Event("Syrup", "Cast", ctx.Origin, 0.6)
	local hand = ctx.Character and ctx.Character:FindFirstChild("RightHand") :: BasePart?
	local anchor = Parts.Part(scope, Vector3.one * 0.1, CFrame.new(ctx.Origin), GOLD, 1)
	anchor.Name = "BeeCombSeal"
	local points, edges = {}, {}
	for i = 1, 6 do
		local a = Instance.new("Attachment")
		a.Parent = anchor
		points[i] = a
	end
	for i = 1, 6 do
		local edge = Instance.new("Beam")
		edge.Attachment0 = points[i]
		edge.Attachment1 = points[i % 6 + 1]
		edge.FaceCamera = true
		edge.Segments = 1
		edge.Width0 = 0.13
		edge.Width1 = 0.13
		edge.LightEmission = 0.8
		edge.Color = ColorSequence.new(CREAM, GOLD)
		edge.Parent = anchor
		edges[i] = edge
	end
	scope:Update(function(t: number)
		local at = (hand and hand.Position or ctx.Origin) + Vector3.new(0, 0.35, 0)
		local cam = workspace.CurrentCamera
		anchor.CFrame = (cam and CFrame.lookAt(at, cam.CFrame.Position) or CFrame.new(at)) * CFrame.Angles(0, 0, t * 2)
		local r = 0.36 + math.min(1, t / 0.17) * 0.92
		local fade = math.clamp((t - 0.11) / 0.25, 0, 1)
		for i, a in points do
			local angle = i / 6 * TAU
			a.Position = Vector3.new(math.cos(angle) * r, math.sin(angle) * r, 0)
			edges[i].Transparency = NumberSequence.new(fade)
		end
	end)
end

local function swarmFrame(entry: Swarm, t: number, dt: number)
	local now = os.clock()
	local character = entry.Character
	if not character and entry.Caster then
		character = entry.Caster.Character
		entry.Character = character
		entry.Scope.Character = character
	end
	local root = entry.Follow and character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		local offset = root.Position - entry.Center
		entry.Center = if offset.Magnitude > 18 then root.Position else entry.Center:Lerp(root.Position, 1 - math.exp(-dt * 14))
	end
	local fade = if entry.Ending then math.clamp((now - entry.Ending) / SWARM_OUT, 0, 1) else 0
	if fade >= 1 then entry.Scope:Finish() return end
	local spread = 1 - (1 - math.min(1, t / 0.24)) ^ 2
	for i, bee in entry.Bees do
		local angle = i / #entry.Bees * TAU + t * 2.5
		local r = (3.55 + 0.37 * math.sin(i * 1.7)) * spread + fade * 0.9
		local orbit = entry.Center + Vector3.new(math.cos(angle) * r, 2.25 + 0.48 * math.sin(t * 8 + i * 1.9), math.sin(angle) * r)
		local at = orbit
		local direction = Vector3.new(-math.sin(angle), 0, math.cos(angle))
		local dart = bee.Dart
		if dart then
			local elapsed = now - dart.Started
			if elapsed < FLIGHT_TIME then
				local u = math.clamp(elapsed / FLIGHT_TIME, 0, 1)
				at = dart.From:Lerp(dart.Target, u ^ 1.4) + Vector3.yAxis * (math.sin(u * math.pi) * 1.3)
				direction = dart.Target - dart.From
			elseif elapsed < FLIGHT_TIME + RETURN_TIME then
				local u = (elapsed - FLIGHT_TIME) / RETURN_TIME
				at = dart.Target:Lerp(orbit, 1 - (1 - u) ^ 2) + Vector3.yAxis * (math.sin(u * math.pi) * 1.65)
				direction = orbit - dart.Target
			else
				bee.Dart = nil
			end
		end
		at += Vector3.yAxis * (fade * 2)
		if direction.Magnitude < 0.01 then direction = -Vector3.zAxis end
		local cf = CFrame.lookAt(at, at + direction) * CFrame.Angles(0, 0, math.sin(t * 9 + i) * 0.13)
		poseBee(bee, cf, t + i * 0.27, (0.35 + 0.65 * spread) * (1 - fade * 0.62), fade)
	end
	for _, splat in entry.Splats do drawSplat(splat, t) end
end

local function summon(data: any, _theme: any, isMine: boolean)
	local caster = Players:GetPlayerByUserId(data.UserId)
	local character = caster and caster.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local center = root and root.Position or data.Positions[1]
	if not center then return end
	local previous = active[data.Id]
	if previous then previous.Scope:Finish() end
	local scope = Core.Begin({Origin = center, Character = character, IsLocal = isMine}, data.Duration + 0.55)
	if not scope.Enabled then scope:Finish() return end
	local entry: Swarm = {Scope = scope, Bees = {}, Splats = {}, Caster = caster, Character = character, Center = center, Cursor = 1, Follow = data.Follow == true}
	active[data.Id] = entry
	scope:Track(scope.Folder, function()
		if active[data.Id] == entry then active[data.Id] = nil end
	end)
	for _ = 1, if scope.Quality == "Low" then 3 else 4 do
		table.insert(entry.Bees, makeBee(scope, center))
	end
	for i = 1, 3 do entry.Splats[i] = makeSplat(scope, center) end
	scope:At(data.Duration + 0.3, function()
		entry.Ending = entry.Ending or os.clock()
	end)
	scope:Update(function(t: number, dt: number) swarmFrame(entry, t, dt) end)
end

local function attack(data: any, _theme: any, _isMine: boolean)
	local entry = active[data.Id]
	if not entry or entry.Ending then return end
	local started = os.clock()
	for i = 1, math.min(#data.Targets, #entry.Splats) do
		local target = data.Targets[i]
		local bee = entry.Bees[entry.Cursor]
		entry.Cursor = entry.Cursor % #entry.Bees + 1
		bee.Dart = {Started = started, From = bee.Body.Position, Target = target + Vector3.yAxis * 0.37}
		local splat = entry.Splats[i]
		splat.At = Parts.GroundAt(target)
		splat.Born = started - entry.Scope.Start + FLIGHT_TIME
	end
	if data.Targets[1] then Sounds.Event("Syrup", "Hit", data.Targets[1], 0.36) end
end

local function finish(data: any, _theme: any, _isMine: boolean)
	local entry = active[data.Id]
	if entry then entry.Ending = entry.Ending or os.clock() end
end

CombatFX.Register(EFFECT, cast)
MoveFX.Override("Summon", EFFECT, summon)
MoveFX.Override("SummonAttack", EFFECT, attack)
MoveFX.Override("SummonEnd", EFFECT, finish)

return {}
