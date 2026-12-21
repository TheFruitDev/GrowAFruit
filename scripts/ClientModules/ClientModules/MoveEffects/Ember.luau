--!strict
-- Phoenix Rise: full-lane eruption is the damage beat; the bird is follow-through.
local CombatFX = require(script.Parent.Parent.CombatFX)
local MoveFX = require(script.Parent.Parent.MoveFX)
local Poses = require(script.Parent.Parent.Poses)
local Sounds = require(script.Parent.Parent.Sounds)
local Clip = require(script.Parent.Parent.PoseDataVFX).Ember_PhoenixRise
local VFX = script.Parent.Parent.VFX
local Core = require(VFX.VFXCore)
local Parts = require(VFX.VFXParts)
local Emitters = require(VFX.VFXEmitters)
local Assets = require(VFX.VFXAssets)
local Camera = require(VFX.VFXCamera)
local YELLOW = Color3.fromHex("FFE066")
local WHITE = Color3.fromHex("FFF6D8")
local ORANGE = Color3.fromHex("FF7A1A")
local RED = Color3.fromHex("E8352B")
local COAL = Color3.fromHex("24120E")
local Kit = CombatFX.Kit
local function ground(at: Vector3): Vector3
	return Parts.GroundAt(at) + Vector3.new(0, 0.09, 0)
end
local function direction(ctx: any): Vector3
	local d = (ctx.Target - ctx.Origin) * Vector3.new(1, 0, 1)
	if d.Magnitude > 0.01 then return d.Unit end
	local root = ctx.Character and ctx.Character:FindFirstChild("HumanoidRootPart")
	return root and root.CFrame.LookVector * Vector3.new(1, 0, 1) or Vector3.new(0, 0, -1)
end
local function outline(scope: any, origin: Vector3, dir: Vector3, length: number, width: number, delay: number)
	local anchor = Parts.Part(scope, Vector3.one * 0.05, CFrame.lookAt(origin, origin + dir), ORANGE, 1)
	for _, side in { -1, 1 } do
		local a, b = Instance.new("Attachment"), Instance.new("Attachment")
		a.Position = Vector3.new(side * width / 2, 0, 0)
		b.Position = Vector3.new(side * width / 2, 0, -length)
		a.Parent = anchor b.Parent = anchor
		local beam = Instance.new("Beam")
		beam.Attachment0 = a beam.Attachment1 = b beam.FaceCamera = true beam.Width0 = 0.075 beam.Width1 = 0.075 beam.Color = ColorSequence.new(ORANGE) beam.LightEmission = 1 beam.Transparency = NumberSequence.new(0.45) beam.Parent = anchor
	end
	scope:At(delay + 0.2, function() scope:Release(anchor) end)
end
local function fly(scope: any, from: Vector3, dir: Vector3, length: number, width: number, impact: number)
	local bird = Assets.Phoenix(scope)
	if not bird then return end
	bird:ScaleTo(width / 9.9)
	local pivot = bird:GetPivot()
	local offsets, sizes = {}, {}
	for _, p in bird:GetDescendants() do
		if p:IsA("BasePart") then offsets[p] = pivot:ToObjectSpace(p.CFrame) sizes[p] = p.Size end
	end
	local flying = true
	local body = bird.PrimaryPart :: BasePart
	if scope.Quality ~= "Low" then
		for _, name in {"PhoenixWingLeft", "PhoenixWingRight"} do
			local wing = bird:FindFirstChild(name) :: BasePart?
			if wing then Parts.Ribbon(scope, wing, Vector3.new(math.sign(offsets[wing].Position.X) * wing.Size.X * 0.44, 0.2, 0), Emitters.FireColor) end
		end
		local tail = bird:FindFirstChild("PhoenixTail")
		if tail then
			local at = Instance.new("Attachment") at.Parent = tail scope:Track(at)
			Emitters.Fire(scope, at, 35, 1.7)
		end
	end
	scope:Update(function(t: number)
		if not flying then return end
		local u = math.clamp((t - impact) / 0.36, 0, 1)
		local rise = math.max(0, (t - impact - 0.36) / 0.18)
		local position = from + dir * (3 + (length - 3) * u) + Vector3.new(0, 2.4 + math.sin(u * math.pi) * 1.3 + rise * 4, 0)
		local cf = CFrame.lookAt(position, position + dir + Vector3.new(0, rise * 0.65, 0)) * CFrame.Angles(0, 0, math.sin(u * math.pi * 2) * 0.08)
		for p, offset in offsets do
			local wing = p.Name:find("Wing") ~= nil
			if wing then
				local side = math.sign(offset.Position.X)
				local hinge = CFrame.new(side * 0.35, 0.1, 0)
				p.CFrame = cf * hinge * CFrame.Angles(0, 0, side * (0.3 - math.sin(u * math.pi * 2.3) * 0.26)) * hinge:Inverse() * offset
			else p.CFrame = cf * offset end
			p.Transparency = math.clamp(rise * 0.8, 0, 1)
		end
	end)
	scope:At(impact + 0.54, function()
		flying = false
		local at = body.Position
		-- Detach all runtime emitters/trails before returning the model to its pool.
		for _, d in bird:GetDescendants() do if d:IsA("ParticleEmitter") then d.Enabled = false d:Clear() elseif d:IsA("Trail") then d.Enabled = false d:Clear() end end
		scope:Release(bird)
		if scope.Quality == "Low" then return end
		for i = 1, scope.Quality == "High" and 6 or 3 do
			local feather = Parts.Part(scope, Vector3.new(0.16, 0.08, 0.9), CFrame.new(at), i % 2 == 0 and YELLOW or ORANGE)
			local velocity = Vector3.new(scope.Random:NextNumber(-7, 7), scope.Random:NextNumber(2, 6), scope.Random:NextNumber(-7, 7))
			local born = os.clock()
			scope:Update(function()
				local dt = os.clock() - born
				feather.CFrame = CFrame.new(at + velocity * dt + Vector3.new(0, -4 * dt * dt, 0)) * CFrame.Angles(dt * 4, i, dt * 3)
				feather.Transparency = math.clamp(dt / 0.55, 0, 1)
			end)
		end
	end)
end

local function cast(ctx: any)
	-- Animation always plays, including the future animation-only mode.
	Poses.Play(ctx.Character, Clip.Frames, Clip.Length, {Baked = true})
	local impact = ctx.Ability.Delay or Clip.Impact
	local length, width = ctx.Ability.Range, ctx.Ability.Width
	local scope = Core.Begin(ctx, impact + 1.2)
	if not scope.Enabled then scope:Finish() return end
	local dir = direction(ctx)
	local from = ground(ctx.Origin)
	local flat = CFrame.lookAt(from, from + dir)
	Sounds.Event("Ember", "Cast", ctx.Origin, 0.5)
	outline(scope, from, dir, length, width, impact)
	local cracks = {}
	local n = scope.Quality == "Low" and 0 or scope.Quality == "Medium" and 3 or 5
	for i = 1, n do
		local at = ground(from + dir * ((i - 0.5) * length / n))
		local p = Parts.Part(scope, Vector3.new(0.16, 0.07, length / n * 0.8), CFrame.lookAt(at, at + dir) * CFrame.Angles(0, (i % 2 == 0 and 1 or -1) * 0.08, 0), ORANGE, 0.2)
		table.insert(cracks, p)
	end
	local hands = {}
	if ctx.Character then
		for _, side in {"Right", "Left"} do
			local hand = ctx.Character:FindFirstChild(side .. "Hand") :: BasePart?
			if hand then
				local orb = Parts.Part(scope, Vector3.one * 0.16, hand.CFrame, YELLOW, 0.15)
				orb.Shape = Enum.PartType.Ball
				if scope.Quality ~= "Low" then Emitters.Fire(scope, orb, 22, 0.8) end
				table.insert(hands, {Orb = orb, Hand = hand})
			end
		end
	end
	local charging = true
	scope:Update(function(t: number)
		if charging then for _, h in hands do if h.Hand.Parent then h.Orb.CFrame = h.Hand.CFrame h.Orb.Size = Vector3.one * (0.16 + math.clamp(t / impact, 0, 1) * 0.6) end end end
	end)
	scope:At(impact, function()
		charging = false
		for _, h in hands do scope:Release(h.Orb) end
		Sounds.Event("Ember", "Impact", from + dir * 3, 0.8)
		if ctx.IsLocal then Camera.Shake(1.2, 0.2) Camera.Flash(WHITE, 0.16, 0.07) end
		Parts.Ring(scope, from + dir * 3 + Vector3.new(0, 0.15, 0), width * 0.72, YELLOW, 0.32)
		if scope.Quality ~= "Low" then
			local flash = Parts.Part(scope, Vector3.new(width * 0.65, 0.4, 2), flat + dir * 3, WHITE, 0.15)
			Emitters.Fire(scope, flash, 0, 2.4):Emit(18)
			Parts.Light(scope, flash, ORANGE, 0.18)
			scope:At(impact + 0.12, function() scope:Release(flash) end)
			for i = 1, scope.Quality == "High" and 4 or 2 do
				local at = ground(from + dir * (length * (i - 0.5) / (scope.Quality == "High" and 4 or 2)))
				local spike = Parts.Part(scope, Vector3.new(width * 0.45, 0.1, 0.6), CFrame.lookAt(at, at + dir), ORANGE, 0.25)
				Kit.Tween(spike, 0.12, {Size = Vector3.new(width * 0.6, 3.5, 0.12), CFrame = spike.CFrame + Vector3.new(0, 1.6, 0), Transparency = 1})
				scope:At(impact + 0.18, function() scope:Release(spike) end)
			end
		end
		fly(scope, from, dir, length, width, impact)
	end)
	scope:At(impact + 0.23, function() for _, p in cracks do scope:Release(p) end end)
end

-- A single ground-hugging scar: shared cross-sections keep every segment joined.
-- Beams are fixed to the ground plane, never billboarded toward the camera.
local function scorchTrail(scope: any, from: Vector3, dir: Vector3, length: number, width: number)
	local anchor = Parts.Part(scope, Vector3.one * 0.05, CFrame.new(from), COAL, 1)
	anchor.Name = "PhoenixScorchTrail"
	local right = CFrame.lookAt(Vector3.zero, dir).RightVector
	local n = scope.Quality == "Low" and 6 or scope.Quality == "Medium" and 8 or 10
	local nodes, surfaces = {}, {}
	local function attachment(at: Vector3, lift: number): Attachment
		local a = Instance.new("Attachment")
		a.CFrame = anchor.CFrame:ToObjectSpace(CFrame.fromMatrix(at + Vector3.new(0, lift, 0), dir, right, dir:Cross(right)))
		a.Parent = anchor
		return a
	end
	local function ribbon(a: Attachment, b: Attachment, w0: number, w1: number, color: Color3, alpha: number, glow: number)
		local beam = Instance.new("Beam")
		beam.Name = glow == 0 and "CharredGround" or "EmberFissure"
		beam.Attachment0 = a beam.Attachment1 = b
		beam.FaceCamera = false beam.Segments = 1
		beam.Width0 = w0 beam.Width1 = w1
		beam.Color = ColorSequence.new(color) beam.Transparency = NumberSequence.new(alpha)
		beam.LightEmission = glow beam.LightInfluence = glow == 0 and 1 or 0
		beam.Parent = anchor
		table.insert(surfaces, {Beam = beam, Alpha = alpha, Color = color, Glow = glow})
	end
	for i = 0, n do
		local u = i / n
		local sideways = (i == 0 or i == n) and 0 or scope.Random:NextNumber(-0.09, 0.09) * width
		local at = ground(from + dir * (u * length) + right * sideways)
		local span = width * (i == 0 and 0.24 or i == n and 0.015 or scope.Random:NextNumber(0.62, 0.88))
		span = math.min(span, (width - 2 * math.abs(sideways)) / 1.18)
		local fissure = width * (i == 0 and 0.012 or i == n and 0.002 or scope.Random:NextNumber(0.009, 0.025))
		nodes[i + 1] = {At = at, Width = span, Fissure = fissure, Edge = attachment(at, 0), Ember = attachment(at, 0.025), Core = attachment(at, 0.045)}
	end
	for i = 1, n do
		local a, b = nodes[i], nodes[i + 1]
		ribbon(a.Edge, b.Edge, a.Width, b.Width, COAL, 0.5, 0)
		ribbon(a.Ember, b.Ember, a.Fissure * 2.2, b.Fissure * 2.2, RED, 0.6, 0.6)
		ribbon(a.Core, b.Core, a.Fissure, b.Fissure, ORANGE, 0.28, 1)
		if scope.Quality == "High" then
			ribbon(a.Edge, b.Edge, a.Width * 1.18, b.Width * 1.18, COAL, 0.78, 0)
		end
	end
	-- Connected, tapered offshoots suggest heat spreading from the flight path.
	if scope.Quality ~= "Low" then
		for i = 3, n - 1, 2 do
			local node = nodes[i]
			local side = i % 4 == 1 and -1 or 1
			local elbow = ground(node.At + dir * (length / n * 0.4) + right * (side * node.Width * 0.2))
			local tip = ground(node.At + dir * (length / n * 0.1) + right * (side * node.Width * 0.45))
			local a, b = attachment(elbow, 0.045), attachment(tip, 0.045)
			ribbon(node.Core, a, node.Fissure * 0.7, node.Fissure * 0.45, ORANGE, 0.32, 1)
			ribbon(a, b, node.Fissure * 0.45, 0, RED, 0.36, 0.7)
		end
	end
	return surfaces
end

local function lane(data: any, _theme: any, isMine: boolean)
	local scope = Core.Begin({Origin = data.Origin, IsLocal = isMine}, data.Duration + 0.4)
	if not scope.Enabled then scope:Finish() return end
	local from, dir = data.Origin, data.Direction
	local length, width, duration = data.Length, data.Width, data.Duration
	local surfaces = scorchTrail(scope, from, dir, length, width)
	local emitters = {}
	for i = 1, 2 do
		local at = ground(from + dir * ((i - 0.5) * length / 2))
		local anchor = Parts.Part(scope, Vector3.new(width, 0.08, length / 2), CFrame.lookAt(at + Vector3.new(0, 0.18, 0), at + dir + Vector3.new(0, 0.18, 0)), ORANGE, 1)
		table.insert(emitters, Emitters.Fire(scope, anchor, 100, 2.8, true))
		if i == 1 then Parts.Light(scope, anchor, ORANGE, duration) end
	end
	local extinguished = false
	scope:Update(function(t: number)
		if t >= duration and not extinguished then
			extinguished = true
			for _, e in emitters do e.Enabled = false end
		end
		if not extinguished then return end
		local fade = math.clamp((t - duration) / 0.35, 0, 1)
		for _, surface in surfaces do
			surface.Beam.Transparency = NumberSequence.new(surface.Alpha + fade * (1 - surface.Alpha))
			if fade > 0 and surface.Glow > 0 then surface.Beam.Color = ColorSequence.new(surface.Color:Lerp(COAL, fade)) end
		end
	end)
end
CombatFX.Register("EmberPhoenixRise", cast)
MoveFX.Override("Linger", "EmberPhoenixRise", lane)
return {Cast = cast, Lane = lane}
