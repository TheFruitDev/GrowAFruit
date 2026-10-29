--!strict
-- Draws and animates YOUR zone enemies. The server only spawns invisible logic rigs (root +
-- Humanoid, tagged "Enemy", OwnerUserId = you); this controller builds the visible body from
-- EnemyModels for rigs you own, moves it with the rig every frame and animates it procedurally,
-- cartoon style with squash & stretch on the real meshes:
--   * spawn: pops in with an elastic overshoot; death: hops, spins and shrinks away
--   * walk: one bounce per step (pace from real speed + body size), stretching on the way up and
--     squashing on landing; feet alternate (diagonal pairs on four legs), arms swing from the
--     shoulder; heavy enemies stomp (dust + a little camera shake)
--   * attacks: crouch-and-lean-back anticipation (red flash) -> stretched lunge
--   * boss: roar pose on waking, slam = rise up with arms high then crash down (squash, shake),
--     pulsing red outline + faster moves when enraged
--   * charger: low crouch with pawing and dust during the red lane, stretched-out dash
--   * hit: squash punch + white flash
-- Actions are started from the EnemyFX telegraph events, so animation always matches the attack.
-- Other players' enemies are never drawn, so everyone only sees their own fights.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Enemies = require(Shared.Config.Enemies)
local EnemyModels = require(Shared.EnemyModels)
local Net = require(Shared.Net)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local CombatFX = require(script.Parent.Parent.ClientModules.CombatFX)

local EnemyViewController = {}

local player = Players.LocalPlayer
local C = UIKit.Colors
local DANGER = Color3.fromHex("FF4D4D")

type PartInfo = {
	Part: BasePart,
	Offset: CFrame,
	Kind: string,
	Side: number,
	StepPhase: number,
	Pivot: Vector3,
	BaseSize: Vector3,
	LastScale: Vector3,
}
type Action = { Kind: string, Start: number, Duration: number }
type View = {
	Rig: Model,
	Root: BasePart,
	Humanoid: Humanoid,
	Model: Model,
	Parts: { PartInfo },
	Size: number,
	Heavy: boolean,
	IsBoss: boolean,
	GroundY: number, -- root-space height of the ground under the enemy
	Phase: number,
	Gait: number,
	LastStep: number,
	Speed: number,
	Bob: number,
	Pitch: number,
	Roll: number,
	Swing: number,
	Spread: number,
	Lift: number,
	Forward: number,
	ScaleY: number,
	ScaleXZ: number,
	ScaleZ: number,
	SpawnedAt: number,
	HitAt: number,
	Action: Action?,
	Highlight: Highlight,
	Bar: BillboardGui,
}

local views: { [Model]: View } = {}
local screen: ScreenGui
local viewsByRoot: { [BasePart]: View } = {}
local folder: Folder

local function kindOf(name: string): string
	if name == "Foot" or name == "Leg" then
		return "Foot"
	elseif name == "Arm" or name == "Hand" then
		return "Arm"
	end
	return "Body"
end

local function healthBar(view: View, head: BasePart, isBoss: boolean)
	local bb = Instance.new("BillboardGui")
	bb.Adornee = head
	bb.Size = UDim2.fromOffset(isBoss and 260 or 150, isBoss and 52 or 40)
	bb.StudsOffsetWorldSpace = Vector3.new(0, head.Size.Y / 2 + (isBoss and 3 or 1.6), 0)
	bb.MaxDistance = isBoss and 160 or 90
	bb.LightInfluence = 0
	local name = UIKit.Label({ Size = UDim2.new(1, 0, 0, isBoss and 24 or 18), Text = view.Rig:GetAttribute("EnemyId") and (Enemies.Get(view.Rig:GetAttribute("EnemyId")) :: any).DisplayName or view.Rig.Name, TextColor3 = isBoss and C.Gold or C.White, Parent = bb })
	UIKit.TextStroke(name, 2)
	local back = Instance.new("Frame")
	back.Position = UDim2.fromOffset(0, isBoss and 26 or 20)
	back.Size = UDim2.new(1, 0, 0, isBoss and 22 or 16)
	back.BackgroundColor3 = C.WoodDark
	UIKit.Corner(back, 8)
	UIKit.Stroke(back, 2.5)
	back.Parent = bb
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	UIKit.Corner(fill, 8)
	UIKit.Glossy(fill, isBoss and DANGER or C.Grass)
	fill.Parent = back
	local function update()
		fill.Size = UDim2.fromScale(math.clamp(view.Humanoid.Health / math.max(view.Humanoid.MaxHealth, 1), 0, 1), 1)
	end
	view.Humanoid.HealthChanged:Connect(update)
	update()
	bb.Parent = player:WaitForChild("PlayerGui")
	view.Bar = bb
end

-- Big health bar at the top of the screen while your boss is awake (like the old arena fight).
local function bossBar(view: View)
	-- sits below the top buttons + cash bar
	local frame = UIKit.Card({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 182), Size = UDim2.fromOffset(520, 64), Visible = false }, C.WoodDark)
	local title = UIKit.Label({ Size = UDim2.new(1, -20, 0, 26), Position = UDim2.fromOffset(10, 4), Text = `\u{1F451} {(Enemies.Get(view.Rig:GetAttribute("EnemyId")) :: any).DisplayName}`, TextColor3 = C.Gold, Parent = frame })
	UIKit.TextStroke(title, 2.5)
	local back = Instance.new("Frame")
	back.Position = UDim2.fromOffset(14, 34)
	back.Size = UDim2.new(1, -28, 0, 20)
	back.BackgroundColor3 = C.Outline
	UIKit.Corner(back, 10)
	back.Parent = frame
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	UIKit.Corner(fill, 10)
	UIKit.Glossy(fill, DANGER)
	fill.Parent = back
	local function update()
		fill.Size = UDim2.fromScale(math.clamp(view.Humanoid.Health / math.max(view.Humanoid.MaxHealth, 1), 0, 1), 1)
		frame.Visible = view.Rig:GetAttribute("Aggro") == true and view.Humanoid.Health > 0
	end
	view.Humanoid.HealthChanged:Connect(update)
	view.Rig:GetAttributeChangedSignal("Aggro"):Connect(update)
	update()
	frame.Parent = screen
	view.Rig.Destroying:Connect(function()
		frame:Destroy()
	end)
	view.Humanoid.Died:Connect(function()
		frame:Destroy()
	end)
end

local function despawn(view: View)
	views[view.Rig] = nil
	viewsByRoot[view.Root] = nil
	view.Bar:Destroy()
	-- little hop, spin and shrink away
	local spin = TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	for _, info in view.Parts do
		local p = info.Part
		local cf = p.CFrame
		TweenService:Create(p, spin, {
			Size = p.Size * 0.05,
			Transparency = 1,
			CFrame = cf * CFrame.new(0, view.Size * 0.4, 0) * CFrame.Angles(0, math.rad(200), 0),
		}):Play()
	end
	task.delay(0.5, function()
		view.Model:Destroy()
	end)
end

local function build(rig: Model)
	if views[rig] or rig:GetAttribute("OwnerUserId") ~= player.UserId then
		return
	end
	local enemyId = rig:GetAttribute("EnemyId")
	local root = rig:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	local humanoid = rig:WaitForChild("Humanoid", 10) :: Humanoid?
	if not root or not humanoid or not enemyId or not EnemyModels.Has(enemyId) or not rig.Parent then
		return
	end
	local model = EnemyModels.Build(enemyId)
	local visualRoot = model.PrimaryPart :: BasePart
	local parts: { PartInfo } = {}
	local head: BasePart? = nil
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child ~= visualRoot then
			for _, weld in child:GetChildren() do
				if weld:IsA("WeldConstraint") then
					weld:Destroy()
				end
			end
			child.Anchored = true
			child.CanCollide = false
			child.CanQuery = false
			child.CanTouch = false
			local offset = visualRoot.CFrame:ToObjectSpace(child.CFrame)
			local kind = kindOf(child.Name)
			local side = offset.X >= 0 and 1 or -1
			-- left/right feet alternate; four-legged enemies move diagonal pairs together
			local stepPhase = side > 0 and 0 or math.pi
			if child.Name == "Leg" and math.abs(offset.Z) > 0.3 then
				stepPhase = ((offset.X >= 0) == (offset.Z >= 0)) and 0 or math.pi
			end
			-- arms rotate around the shoulder (top of the part), not the body's center
			local pivot = offset.Position + Vector3.new(0, child.Size.Y * 0.4, 0)
			table.insert(parts, { Part = child, Offset = offset, Kind = kind, Side = side, StepPhase = stepPhase, Pivot = pivot, BaseSize = child.Size, LastScale = Vector3.one })
			if child.Name == "Head" then
				head = child
			end
		end
	end
	visualRoot:Destroy()
	local h = model:FindFirstChildOfClass("Humanoid")
	if h then
		h:Destroy()
	end
	model.PrimaryPart = nil
	local highlight = Instance.new("Highlight")
	highlight.FillTransparency = 1
	highlight.OutlineTransparency = 1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = model
	model.Parent = folder

	local def = Enemies.Get(enemyId)
	local size = def and def.Size or 3
	local view: View = {
		Rig = rig,
		Root = root,
		Humanoid = humanoid,
		Model = model,
		Parts = parts,
		Size = size,
		Heavy = size >= 6,
		IsBoss = def ~= nil and def.Kind == "Boss",
		GroundY = -(root.Size.Y / 2 + humanoid.HipHeight),
		Phase = math.random() * 10,
		Gait = 0,
		LastStep = 0,
		Speed = 0,
		Bob = 0,
		Pitch = 0,
		Roll = 0,
		Swing = 0,
		Spread = 0,
		Lift = 0,
		Forward = 0,
		ScaleY = 1,
		ScaleXZ = 1,
		ScaleZ = 1,
		SpawnedAt = os.clock(),
		HitAt = 0,
		Action = nil,
		Highlight = highlight,
		Bar = nil :: any,
	}
	views[rig] = view
	viewsByRoot[root] = view
	healthBar(view, head or (parts[1] and parts[1].Part) or root, def ~= nil and def.Kind == "Boss")
	if def and def.Kind == "Boss" then
		bossBar(view)
		view.Bar.Enabled = false -- the boss uses the big bar at the top of the screen instead
	end

	local last = humanoid.Health
	humanoid.HealthChanged:Connect(function(health)
		if health < last then
			view.HitAt = os.clock()
		end
		last = health
	end)
	rig.Destroying:Connect(function()
		if views[rig] then
			despawn(view)
		end
	end)
	humanoid.Died:Connect(function()
		if views[rig] then
			despawn(view)
		end
	end)
end

-- Animation ------------------------------------------------------------------------------------

local function approach(current: number, target: number, rate: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

local function startAction(view: View, kind: string, duration: number)
	view.Action = { Kind = kind, Start = os.clock(), Duration = duration }
end

-- The view of yours nearest to a world position (telegraph events carry positions, not rigs).
local function viewNear(position: Vector3, maxDistance: number, bossOnly: boolean?): View?
	local best, bestDistance = nil, maxDistance
	for _, view in views do
		if not bossOnly or view.IsBoss then
			local d = ((view.Root.Position - position) * Vector3.new(1, 0, 1)).Magnitude
			if d < bestDistance then
				best, bestDistance = view, d
			end
		end
	end
	return best
end

local function playerDistance(position: Vector3): number
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root and (root.Position - position).Magnitude or math.huge
end

-- Pose targets for the current action. Returns bob, pitch, roll, swing, spread, lift, forward,
-- scaleY, scaleXZ, scaleZ (or nil when no action is playing).
local function actionPose(view: View, now: number, s: number): (number?, number, number, number, number, number, number, number, number, number)
	local action = view.Action
	if not action then
		return nil, 0, 0, 0, 0, 0, 0, 1, 1, 1
	end
	local t = now - action.Start
	local k = math.clamp(t / math.max(action.Duration, 0.01), 0, 1)
	if t > action.Duration then
		-- chain: wind-ups strike when they end, slams crash down, crouches dash
		local nextKind = ({ Windup = "Strike", SlamRaise = "SlamHit", ChargeCrouch = "Charging" })[action.Kind]
		local nextLength = ({ Strike = 0.28, SlamHit = 0.55, Charging = 0.9 })[nextKind or ""]
		if nextKind and nextLength then
			startAction(view, nextKind, nextLength)
			if nextKind == "SlamHit" then
				CombatFX.Shake(view.IsBoss and 2.2 or 1, 0.4)
			end
			return actionPose(view, now, s)
		end
		view.Action = nil
		return nil, 0, 0, 0, 0, 0, 0, 1, 1, 1
	end
	local ease = 1 - (1 - k) ^ 3 -- fast in, soft out
	local wobble = math.sin(now * 40) * 0.03
	if action.Kind == "Windup" then
		-- anticipation: crouch, lean back, pull arms back, tremble
		return -0.12 * s * ease, 0.28 * ease + wobble, 0, -1.0 * ease, 0.2 * ease, 0, 0.25 * s * ease, 1 - 0.18 * ease, 1 + 0.1 * ease, 1
	elseif action.Kind == "Strike" then
		local punch = math.sin(k * math.pi)
		return 0.12 * s * punch, -0.45 * punch, 0, 1.1 * punch, 0, 0, -0.9 * s * punch, 1 + 0.16 * punch, 1 - 0.08 * punch, 1 + 0.12 * punch
	elseif action.Kind == "SlamRaise" then
		-- rise up, stretch tall, both arms high above the head, lean back
		return 0.35 * s * ease + wobble * s, 0.3 * ease, 0, -2.4 * ease, 0.5 * ease, 0, 0.3 * s * ease, 1 + 0.14 * ease, 1 - 0.06 * ease, 1
	elseif action.Kind == "SlamHit" then
		-- crash down: squash hard, arms slam forward and down, then recover
		local impact = k < 0.2 and k / 0.2 or 1 - (k - 0.2) / 0.8
		return -0.25 * s * impact, -0.35 * impact, 0, 1.3 * impact, 0.3 * impact, 0, -0.4 * s * impact, 1 - 0.28 * impact, 1 + 0.18 * impact, 1
	elseif action.Kind == "Roar" then
		-- chest out, head back, arms wide, shaking with rage
		local hold = k < 0.15 and k / 0.15 or (k > 0.85 and (1 - k) / 0.15 or 1)
		local shakeAmt = math.sin(now * 55) * 0.05 * hold
		return 0.2 * s * hold, 0.4 * hold + shakeAmt, shakeAmt, -1.6 * hold, 1.1 * hold, 0, 0.2 * s * hold, 1 + 0.12 * hold, 1 + 0.05 * hold, 1
	elseif action.Kind == "ChargeCrouch" then
		-- low and coiled, nose down, pawing the ground
		return -0.2 * s * ease, -0.3 * ease, math.sin(now * 18) * 0.06 * ease, 0, 0, 0, 0.3 * s * ease, 1 - 0.2 * ease, 1 + 0.12 * ease, 1 - 0.05 * ease
	elseif action.Kind == "Charging" then
		local dash = 1 - k * 0.6
		return -0.05 * s, -0.4 * dash, 0, 0.6 * dash, 0, 0, 0, 1 - 0.1 * dash, 1 - 0.05 * dash, 1 + 0.25 * dash
	elseif action.Kind == "Burrow" then
		-- dive: spin down into the ground
		return -0.6 * s * ease, -0.6 * ease, 0, 0.8, 0, 0, 0, 1 - 0.9 * ease, 1 - 0.6 * ease, 1
	elseif action.Kind == "Emerge" then
		-- burst out of the ground with a big stretch
		local pop = math.sin(k * math.pi)
		return 0.8 * s * pop, 0.2 * pop, 0, -1.2 * pop, 0.6 * pop, 0, 0, 1 + 0.3 * pop - (1 - k) ^ 4 * 0.8, 1 - 0.1 * pop, 1
	elseif action.Kind == "Leap" then
		-- crouch, launch into a high arc, land with a squash
		local crouch = k < 0.3 and k / 0.3 or 0
		local air = k >= 0.3 and k < 0.9 and (k - 0.3) / 0.6 or 0
		local land = k >= 0.9 and (k - 0.9) / 0.1 or 0
		local height = math.sin(air * math.pi) * 5 * s
		local sy = crouch > 0 and 1 - 0.25 * crouch or (air > 0 and 1 + 0.2 * math.sin(air * math.pi) or 1 - 0.3 * (1 - land))
		return height - 0.1 * s * crouch, air > 0 and -0.4 + air * 0.6 or 0.15 * crouch, 0, air > 0 and -1.4 or 0, 0.5 * air, 0, 0, sy, 2 - sy, 1
	elseif action.Kind == "Swell" then
		-- puff up bigger and bigger, trembling and flashing
		local grow = 1 + 0.6 * ease
		local tremble = math.sin(now * (20 + 40 * k)) * 0.06 * k
		return 0.1 * s * k, tremble, tremble, -0.8 * k, 0.5 * k, 0, 0, grow + tremble, grow - tremble, grow
	elseif action.Kind == "Cast" then
		-- arms raised, rising slightly, channelling
		local hum = math.sin(now * 12) * 0.03
		return 0.2 * s * ease + hum * s, 0.15 * ease, hum, -2.0 * ease, 0.9 * ease, 0, 0, 1 + 0.1 * ease, 1 + 0.04 * ease, 1
	elseif action.Kind == "Spin" then
		-- wind up then whirl: spins fast while the circle fills
		local spinAmt = k * k * 14
		return 0.1 * s * math.sin(k * math.pi), 0, math.sin(spinAmt) * 0.15, 0, 1.2 * ease, 0, 0, 1 - 0.1 * ease, 1 + 0.08 * ease, 1
	elseif action.Kind == "Recoil" then
		local kick = math.sin(k * math.pi)
		return 0, 0.3 * kick, 0, -0.3 * kick, 0, 0, 0.4 * s * kick, 1 - 0.12 * kick, 1 + 0.1 * kick, 1
	end
	return nil, 0, 0, 0, 0, 0, 0, 1, 1, 1
end

local function animate(dt: number)
	local now = os.clock()
	local moveParts: { BasePart } = {}
	local moveCFrames: { CFrame } = {}
	for _, view in views do
		if not view.Root.Parent then
			continue
		end
		local rootCf = view.Root.CFrame
		local velocity = view.Root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
		view.Speed = approach(view.Speed, velocity.Magnitude, 8, dt)
		local s = math.clamp(view.Size / 3, 0.6, 3)
		local enraged = view.Rig:GetAttribute("Enraged") == true
		local tempo = enraged and 1.4 or 1
		local walkSpeed = math.max(view.Humanoid.WalkSpeed, 1)
		local walking = view.Speed > 1
		local aggro = view.Rig:GetAttribute("Aggro") == true
		local t = (now + view.Phase) * tempo

		-- steps: bigger enemies take slower, heavier steps
		local stride = math.max(2.5, view.Size * 1.6)
		if walking then
			view.Gait += dt * (view.Speed / stride) * math.pi
		end
		local step = view.Gait
		local effort = math.clamp(view.Speed / walkSpeed, 0, 1)
		local stepIndex = math.floor(step / math.pi)
		if walking and stepIndex ~= view.LastStep then
			view.LastStep = stepIndex
			if view.Heavy then
				-- stomp: dust at the feet, and the ground shakes near a boss
				CombatFX.Dust(rootCf.Position + Vector3.new(0, view.GroundY + 0.5, 0), view.Size * 0.18, view.IsBoss and 10 or 5)
				if view.IsBoss and playerDistance(rootCf.Position) < 60 then
					CombatFX.Shake(0.5, 0.15)
				end
			end
		end

		-- base pose: walk / idle
		local bob, pitch, roll, swing, spread, lift, forward = 0, 0, 0, 0, 0, 0, 0
		local scaleY, scaleXZ, scaleZ = 1, 1, 1
		if walking then
			local hop = math.abs(math.sin(step))
			bob = hop * (view.Heavy and 0.12 or 0.3) * s * effort
			pitch = -0.14 * effort
			roll = math.sin(step) * (view.Heavy and 0.07 or 0.12) * effort
			-- stretch on the way up, squash on landing
			local landing = 1 - hop
			scaleY = 1 + (hop * 0.08 - landing ^ 4 * 0.12) * effort
			scaleXZ = 1 - (hop * 0.04 - landing ^ 4 * 0.08) * effort
		elseif aggro then
			-- ready stance: crouched, bouncing on its toes / heavy breathing
			local breathe = math.sin(t * (view.Heavy and 2.2 or 5))
			bob = breathe * (view.Heavy and 0.06 or 0.08) * s
			scaleY = 1 + breathe * (view.Heavy and 0.03 or 0.05)
			scaleXZ = 1 - breathe * 0.02
			pitch = -0.06
			swing = view.Heavy and -0.15 + breathe * 0.08 or 0
			spread = view.Heavy and 0.15 or 0
		else
			-- calm idle: slow breathing, sway, looking around
			local breathe = math.sin(t * 1.6)
			bob = breathe * 0.05 * s
			scaleY = 1 + breathe * 0.025
			scaleXZ = 1 - breathe * 0.012
			pitch = math.sin(t * 0.7) * 0.03
			roll = math.sin(t * 1.1) * 0.035
		end

		-- an action (attack / roar / charge) overrides the base pose
		local aBob, aPitch, aRoll, aSwing, aSpread, aLift, aForward, aY, aXZ, aZ = actionPose(view, now, s)
		local acting = aBob ~= nil
		if acting then
			bob, pitch, roll, swing, spread, lift, forward = aBob :: number, aPitch, aRoll, aSwing, aSpread, aLift, aForward
			scaleY, scaleXZ, scaleZ = aY, aXZ, aZ
		end

		-- hit: squash punch
		local hit = now - view.HitAt
		if hit < 0.25 then
			local punch = math.sin(hit / 0.25 * math.pi) * (view.IsBoss and 0.5 or 1)
			scaleY -= 0.14 * punch
			scaleXZ += 0.08 * punch
			pitch += 0.2 * punch
			forward += 0.4 * s * punch
		end

		-- underground: shrink to nothing below the surface, leave a dust trail
		if view.Rig:GetAttribute("Burrowed") and not acting then
			scaleY, scaleXZ = 0.03, 0.4
			bob = -0.5 * s
			if math.random() < dt * 8 then
				CombatFX.Dust(rootCf.Position + Vector3.new(0, view.GroundY + 0.3, 0), view.Size * 0.15, 3)
			end
		end

		-- spawn pop-in (elastic overshoot)
		local age = now - view.SpawnedAt
		local pop = 1
		if age < 0.5 then
			local k = age / 0.5
			pop = 1 + math.sin(k * math.pi * 1.5) * (1 - k) * 0.35 - (1 - k) ^ 3 * 0.9
		end

		local rate = acting and 22 or 12
		view.Bob = approach(view.Bob, bob, walking and not acting and 30 or rate, dt)
		view.Pitch = approach(view.Pitch, pitch, rate, dt)
		view.Roll = approach(view.Roll, roll, rate, dt)
		view.Swing = approach(view.Swing, swing, rate, dt)
		view.Spread = approach(view.Spread, spread, rate, dt)
		view.Lift = approach(view.Lift, lift, rate, dt)
		view.Forward = approach(view.Forward, forward, rate, dt)
		view.ScaleY = approach(view.ScaleY, scaleY, walking and not acting and 30 or rate, dt)
		view.ScaleXZ = approach(view.ScaleXZ, scaleXZ, walking and not acting and 30 or rate, dt)
		view.ScaleZ = approach(view.ScaleZ, scaleZ, rate, dt)

		local idleLook = (not walking and not acting and not aggro) and math.sin(t * 0.5) * 0.12 or 0
		local spinning = view.Action
		if spinning and spinning.Kind == "Spin" then
			-- whirl around faster and faster (two full turns)
			local k = math.clamp((now - spinning.Start) / spinning.Duration, 0, 1)
			idleLook += k * k * math.pi * 4
		end
		local scale = Vector3.new(view.ScaleXZ, view.ScaleY, view.ScaleXZ * view.ScaleZ) * pop
		local ground = view.GroundY
		local body = rootCf
			* CFrame.new(0, view.Bob, view.Forward * 0.5)
			* CFrame.new(0, ground, 0) * CFrame.Angles(view.Pitch, idleLook, view.Roll) * CFrame.new(0, -ground, 0)

		-- flashes: red during anticipation, white when hit, pulsing red outline when enraged
		local action = view.Action
		local warning = action ~= nil and (action.Kind == "Windup" or action.Kind == "SlamRaise" or action.Kind == "ChargeCrouch" or action.Kind == "Swell" or action.Kind == "Cast")
		view.Highlight.FillColor = warning and DANGER or Color3.new(1, 1, 1)
		view.Highlight.FillTransparency = warning and (0.45 + math.sin(now * 30) * 0.15) or (hit < 0.12 and 0.3 or 1)
		view.Highlight.OutlineColor = DANGER
		view.Highlight.OutlineTransparency = enraged and (0.3 + math.sin(now * 6) * 0.3) or 1

		for _, info in view.Parts do
			-- squash/stretch the offset around the ground point so feet stay planted
			local o = info.Offset
			local scaledPos = Vector3.new(o.X * scale.X, ground + (o.Y - ground) * scale.Y, o.Z * scale.Z)
			local offset = CFrame.new(scaledPos) * o.Rotation
			local cf
			if info.Kind == "Foot" then
				local phase = step + info.StepPhase
				local footLift = walking and math.max(0, math.sin(phase)) * (view.Heavy and 0.5 or 0.4) * s * effort or 0
				local reach = walking and math.cos(phase) * 0.35 * s * effort or 0
				if action and action.Kind == "ChargeCrouch" and info.Side > 0 then
					footLift += math.max(0, math.sin(now * 18)) * 0.3 * s -- pawing the ground
				end
				cf = rootCf * CFrame.new(0, footLift, -reach + view.Forward * 0.3) * offset
			elseif info.Kind == "Arm" then
				local armSwing = view.Swing
				if walking and not acting then
					armSwing += math.sin(step + info.StepPhase + math.pi) * 0.4 * effort
				elseif not acting and not aggro then
					armSwing += math.sin(t * 1.6 + info.Side) * 0.05
				end
				local pivot = Vector3.new(info.Pivot.X * scale.X, ground + (info.Pivot.Y - ground) * scale.Y, info.Pivot.Z * scale.Z)
				cf = body * CFrame.new(pivot) * CFrame.Angles(armSwing, 0, -info.Side * view.Spread) * CFrame.new(-pivot) * offset
			else
				cf = body * CFrame.new(0, view.Lift, 0) * offset
			end
			-- resize the mesh with the squash (skip tiny changes to save work)
			local partScale = Vector3.new(scale.X, scale.Y, scale.Z)
			if (partScale - info.LastScale).Magnitude > 0.004 then
				info.LastScale = partScale
				info.Part.Size = info.BaseSize * partScale
			end
			table.insert(moveParts, info.Part)
			table.insert(moveCFrames, cf)
		end
	end
	if #moveParts > 0 then
		Workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function EnemyViewController.Init()
	folder = Instance.new("Folder")
	folder.Name = "MyEnemies"
	folder.Parent = Workspace
	screen = UIKit.Screen("BossBar", 5)
end

function EnemyViewController.Start()
	for _, rig in CollectionService:GetTagged("Enemy") do
		if rig:IsA("Model") then
			task.spawn(build, rig)
		end
	end
	CollectionService:GetInstanceAddedSignal("Enemy"):Connect(function(rig)
		if rig:IsA("Model") then
			build(rig)
		end
	end)
	-- wind-up telegraphs come with the enemy's root part
	Net.Listen("EnemyFX", function(kind: string, a: any, b: any, c: any, d: any)
		-- red landing rings, charge lanes, slam circles, shockwaves, roars, spawn/death poofs
		if kind ~= "Windup" then
			CombatFX.EnemyFX(kind, a, b, c, d)
		end
		-- ...and the matching body animation
		if kind == "Windup" and typeof(a) == "Instance" then
			local view = viewsByRoot[a :: BasePart]
			if view then
				startAction(view, "Windup", math.min(b or 0.4, 1.2))
			end
		elseif kind == "SlamWarn" then
			local view = viewNear(a :: Vector3, 8, true)
			if view then
				startAction(view, "SlamRaise", c or 1)
			end
		elseif kind == "Roar" and typeof(a) == "Instance" then
			local view = viewsByRoot[a :: BasePart]
			if view then
				startAction(view, "Roar", 1.4)
			end
		elseif kind == "ChargeWarn" then
			local view = viewNear(a :: Vector3, 6)
			if view then
				startAction(view, "ChargeCrouch", d or 1)
			end
		elseif kind == "Knock" and typeof(a) == "Vector3" then
			-- get shoved by a gust / ram / gravity well (our character is client-owned)
			local character = player.Character
			local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hrp then
				hrp.AssemblyLinearVelocity = (hrp.AssemblyLinearVelocity * Vector3.new(0.3, 0, 0.3)) + (a :: Vector3)
			end
		elseif kind == "Pose" and typeof(a) == "Instance" then
			local view = viewsByRoot[a :: BasePart]
			if view then
				startAction(view, b :: string, c or 0.8)
			end
		elseif kind == "Lob" and typeof(a) == "table" then
			local view = viewNear((a :: any).Origin, 4 + 6)
			if view and not view.IsBoss and (not view.Action or view.Action.Kind == "Strike") then
				startAction(view, "Recoil", 0.25)
			end
		elseif kind == "Seed" then
			local view = viewNear(a :: Vector3, 6)
			if view and not view.IsBoss and (not view.Action or view.Action.Kind == "Strike") then
				startAction(view, "Recoil", 0.25)
			end
		end
	end)
	RunService.RenderStepped:Connect(animate)
end

return EnemyViewController
