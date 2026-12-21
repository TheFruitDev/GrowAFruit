--!strict
-- Bubble C only: cosmetic flight prediction, server-driven capture/release.
local Players = game:GetService("Players")
local Collection = game:GetService("CollectionService")
local CombatFX = require(script.Parent.Parent.CombatFX)
local MoveFX = require(script.Parent.Parent.MoveFX)
local Poses = require(script.Parent.Parent.Poses)
local Sounds = require(script.Parent.Parent.Sounds)
local VFX = script.Parent.Parent.VFX
local Core = require(VFX.VFXCore)
local Parts = require(VFX.VFXParts)
local Soap = require(VFX.VFXBubble)
local Camera = require(VFX.VFXCamera)
local Pose = require(VFX.BubblePose)
local recent: {[number]: number} = {}
local predicted: {[Model]: number} = setmetatable({}, {__mode = "k"}) :: any
local CYAN = Color3.fromHex("7FD6FF")
local function facing(at: Vector3): CFrame
	local cam = workspace.CurrentCamera
	return cam and CFrame.lookAt(at, cam.CFrame.Position) or CFrame.new(at)
end
local function ownerOf(ctx: any): number?
	local who = ctx.Character and Players:GetPlayerFromCharacter(ctx.Character)
	return who and who.UserId or (ctx.IsLocal and Players.LocalPlayer.UserId or nil)
end
local function firstEnemy(from: Vector3, dir: Vector3, ability: any, owner: number?): (Model?, number)
	local best, distance = nil, ability.Range
	for _, model in Collection:GetTagged("Enemy") do
		if not model:IsA("Model") or model:GetAttribute("OwnerUserId") ~= owner then continue end
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = model:FindFirstChildOfClass("Humanoid")
		if not root or not hum or hum.Health <= 0 then continue end
		local rel = root.Position - from
		local along = rel:Dot(dir)
		if along > 0 and along <= distance and (rel - dir * along).Magnitude <= ability.Radius + 2 then best = model distance = along end
	end
	return best, distance
end
local function cast(ctx: any)
	local ability = ctx.Ability
	local delay = ability.Delay or Pose.Impact
	local frames = {}
	for _, f in Pose.Frames do table.insert(frames, {T = f.T * delay / Pose.Impact, J = f.J}) end
	Poses.Play(ctx.Character, frames, Pose.Length * delay / Pose.Impact)
	local scope = Core.Begin(ctx, delay + ability.Range / ability.Speed + 0.55)
	if not scope.Enabled then scope:Finish() return end
	local root = ctx.Character and ctx.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local from = root and root.Position or ctx.Origin
	local offset = ctx.Target - from
	local base = offset.Magnitude > 0.1 and offset.Unit or (root and root.CFrame.LookVector or Vector3.new(0, 0, -1))
	local owner = ownerOf(ctx)
	local expires = os.clock() + delay + ability.Range / ability.Speed + ability.Float.Seconds + 0.3
	if owner then recent[owner] = expires end
	for id, untilTime in recent do if untilTime < os.clock() then recent[id] = nil end end
	local flights = {}
	for i = 1, ability.Count do
		local angle = (i - (ability.Count + 1) / 2) * math.rad(ability.Spread) / math.max(ability.Count - 1, 1)
		local dir = CFrame.fromAxisAngle(Vector3.yAxis, angle):VectorToWorldSpace(base)
		local victim, distance = firstEnemy(from, dir, ability, owner)
		if victim then predicted[victim] = expires end
		table.insert(flights, {Direction = dir, Distance = distance, Victim = victim, Done = false, Phase = i * 1.7})
	end
	local charge = Soap.Create(scope, from + base * 2, 0.4)
	Parts.Light(scope, charge.Part, CYAN, delay)
	Sounds.Event("Bubble", "Cast", ctx.Origin, 0.4)
	scope:At(delay, function()
		charge:Release()
		for _, flight in flights do flight.Bubble = Soap.Create(scope, from, ability.Radius * 2) end
		if ctx.IsLocal then Camera.Shake(0.3, 0.08) end
	end)
	scope:Update(function(t: number)
		if charge.Alive then
			charge:Set(facing(from + base * 2), 0.4 + 1.7 * math.clamp(t / delay, 0, 1))
		end
		for _, flight in flights do
			if not flight.Bubble or flight.Done then continue end
			local travel = math.clamp((t - delay) * ability.Speed, 0, flight.Distance)
			local at = from + flight.Direction * travel
			flight.Bubble:Set(facing(at), ability.Radius * 2, math.sin(t * 18 + flight.Phase) * 0.045)
			if travel >= flight.Distance then
				flight.Done = true flight.Bubble:Release()
				if not flight.Victim or not flight.Victim.Parent or flight.Victim:GetAttribute("IsBoss") then Soap.Pop(at, ability.Radius * 1.15, ctx.IsLocal) end
			end
		end
	end)
end
local function defaultFloating(model: Model, head: BasePart): () -> ()
	-- Preserve the existing placeholder on other fruit families until their own briefs.
	local bb = Instance.new("BillboardGui") bb.Size = UDim2.fromOffset(120, 34)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 4.2, 0) bb.AlwaysOnTop = true bb.LightInfluence = 0 bb.MaxDistance = 120 bb.Adornee = head
	local label = Instance.new("TextLabel") label.BackgroundTransparency = 1 label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne label.TextScaled = true label.Text = "~ FLOATING ~"
	label.TextColor3 = CYAN label.TextStrokeTransparency = 0 label.Parent = bb bb.Parent = CombatFX.Folder()
	local highlight = Instance.new("Highlight") highlight.FillColor = Color3.fromHex("B9E8FF") highlight.FillTransparency = 0.5 highlight.OutlineColor = CYAN highlight.Parent = model
	return function() bb:Destroy() highlight:Destroy() end
end
local function floating(model: Model, head: BasePart): () -> ()
	if Players.LocalPlayer:GetAttribute("VFXEnabled") == false then return function() end end
	local owner = model:GetAttribute("OwnerUserId")
	local source = model:GetAttribute("FloatingEffect")
	local claimed = source == "BubbleBubbleTrap" or (source == nil and ((predicted[model] or 0) >= os.clock() or (owner and (recent[owner] or 0) >= os.clock())))
	if not claimed then return defaultFloating(model, head) end
	local root = (model:FindFirstChild("HumanoidRootPart") or head) :: BasePart
	local isMine = owner == Players.LocalPlayer.UserId
	local untilTime = model:GetAttribute("FloatingUntil")
	local remaining = typeof(untilTime) == "number" and math.max(0.1, untilTime - workspace:GetServerTimeNow()) or 2
	local scope = Core.Begin({Origin = root.Position, IsLocal = isMine}, remaining + 0.65)
	if not scope.Enabled then scope:Finish() return function() end end
	local extents = model:GetExtentsSize()
	-- EnemyService owns an invisible logic rig; the owner's visible body is separate.
	local visuals = workspace:FindFirstChild("MyEnemies")
	local nearest = math.huge
	if visuals then
		for _, visual in visuals:GetChildren() do
			if visual:IsA("Model") and visual.Name == model.Name then
				local cf, size = visual:GetBoundingBox()
				local distance = (cf.Position - root.Position).Magnitude
				if distance < 12 and distance < nearest then nearest = distance extents = size end
			end
		end
	end
	local diameter = math.clamp(math.max(extents.X, extents.Y, extents.Z) * 1.12 + 1, 7, 18)
	local bubble = Soap.Create(scope, root.Position, diameter)
	bubble.Part.Name = "BubblePrison"
	Sounds.Event("Bubble", "Hit", root.Position, 0.4)
	local done = false
	local function stop()
		if done then return end done = true
		local pop = scope.Alive and model.Parent ~= nil and root.Parent ~= nil
		local at = root.Position
		scope:Finish()
		if pop then
			Soap.Pop(at, diameter, isMine)
			Sounds.Event("Bubble", "Impact", at, 0.5)
			if isMine and Core.IsNear(at, 80) then Camera.Shake(0.4, 0.1) end
		end
	end
	scope:Update(function(t: number)
		local hum = model:FindFirstChildOfClass("Humanoid")
		if not root.Parent or not model.Parent then scope:Finish() return end
		if hum and hum.Health <= 0 then stop() return end
		local squash = math.sin(t * 12) * 0.035
		bubble:Set(facing(root.Position), diameter * (0.72 + 0.28 * math.min(1, t / 0.09)), squash)
	end)
	return stop
end
local function foamGeyser(ctx: any)
	local delay = ctx.Ability.Delay
	local radius = ctx.Ability.Radius
	local ground = Parts.GroundAt(ctx.Target)
	local waterline = ground + Vector3.new(0, 0.1, 0)
	local scope = Core.Begin({Origin = ground, IsLocal = ctx.IsLocal}, delay + 0.92)
	Poses.Named(ctx.Character, "Eruption")
	if not scope.Enabled then scope:Finish() return end

	local white = Color3.fromHex("F4FCFF")
	local pool = Parts.Part(scope, Vector3.new(0.09, radius * 2, radius * 2), CFrame.new(waterline) * CFrame.Angles(0, 0, math.pi / 2), CYAN, 0.9)
	pool.Name = "FoamGeyserTell"
	pool.Shape = Enum.PartType.Cylinder
	pool.Material = Enum.Material.SmoothPlastic
	local boil = Soap.Create(scope, waterline, 0.7)
	Sounds.Event("Bubble", "Cast", ctx.Origin, 0.45)
	scope:Update(function(t: number)
		if not boil.Alive then return end
		local charge = math.clamp(t / delay, 0, 1)
		local at = waterline + Vector3.new(0, 0.45 + charge * 0.65, 0)
		boil:Set(facing(at), 0.7 + charge * 1.4, math.sin(t * 32) * 0.085)
		pool.Transparency = 0.91 - charge * 0.15
	end)
	scope:At(delay, function()
		boil:Release()
		pool.Name = "FoamGeyserWash"
		local plume = Parts.Part(scope, Vector3.one, CFrame.new(waterline), Color3.fromHex("C7F4FF"), 0.2)
		plume.Name = "FoamGeyserPlume"
		plume.Material = Enum.Material.SmoothPlastic
		local jet = Instance.new("SpecialMesh")
		jet.MeshType = Enum.MeshType.Sphere
		jet.Parent = plume
		Parts.Ring(scope, waterline + Vector3.new(0, 0.13, 0), radius, CYAN, 0.36)
		Sounds.Event("Bubble", "Impact", ground, 0.65)
		if ctx.IsLocal then Camera.Shake(0.5, 0.13) end

		local count = if scope.Quality == "High" then 12 elseif scope.Quality == "Medium" then 9 else 6
		local drops = {}
		for i = 1, count do
			local angle = (i / count) * math.pi * 2 + scope.Random:NextNumber(-0.12, 0.12)
			local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local center = i <= math.ceil(count * 0.55)
			local size = scope.Random:NextNumber(0.85, 1.85)
			local speed = if center then radius * 0.95 else radius * 1.65
			local lift = if center then scope.Random:NextNumber(82, 94) else scope.Random:NextNumber(18, 26)
			local p = Parts.Part(scope, Vector3.one * size, CFrame.new(waterline), i % 3 == 0 and CYAN or white, 0.12)
			p.Name = "FoamGeyserDrop"
			p.Shape = Enum.PartType.Ball
			p.Material = Enum.Material.SmoothPlastic
			table.insert(drops, {Part = p, Size = size, Velocity = outward * speed + Vector3.new(0, lift, 0)})
		end
		local beads = {}
		for i = 1, if scope.Quality == "Low" then 1 else 2 do
			local bead = Soap.Create(scope, waterline, 1.3)
			table.insert(beads, {Bubble = bead, Velocity = Vector3.new(i == 1 and -8 or 9, 83 + i * 4, i == 1 and 5 or -4)})
		end
		scope:Update(function(t: number)
			local age = math.max(0, t - delay)
			local fade = math.clamp((age - 0.29) / 0.5, 0, 1)
			local rise = math.clamp(age / 0.16, 0, 1)
			local fall = math.clamp((age - 0.28) / 0.39, 0, 1)
			local height = 0.2 + 21.8 * (1 - (1 - rise) ^ 2) * (1 - fall ^ 1.6)
			jet.Scale = Vector3.new(5.6 - fall * 3.7, height, 5.2 - fall * 3.2)
			plume.Position = waterline + Vector3.yAxis * (height / 2)
			plume.Transparency = 0.34 + fall * 0.66
			pool.Transparency = 0.73 + 0.27 * fade
			for _, drop in drops do
				local lift = drop.Velocity.Y * age - 95 * age * age
				local at = waterline + drop.Velocity * Vector3.new(1, 0, 1) * age + Vector3.yAxis * math.max(0.1, lift)
				drop.Part.Position = at
				drop.Part.Size = Vector3.one * (drop.Size * (1 - 0.62 * fade))
				drop.Part.Transparency = 0.12 + 0.88 * fade
			end
			for _, bead in beads do
				local at = waterline + bead.Velocity * age - Vector3.yAxis * (95 * age * age)
				bead.Bubble:Set(facing(at), 1.1 + age, math.sin(age * 16) * 0.06)
				bead.Bubble:Fade(fade)
			end
		end)
	end)
end

CombatFX.Register("BubbleFoamGeyser", foamGeyser)
CombatFX.Register("BubbleBubbleTrap", cast)
MoveFX.StatusLook("Floating", floating)
return {Cast = cast, Floating = floating}
