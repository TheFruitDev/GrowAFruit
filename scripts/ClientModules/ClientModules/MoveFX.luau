--!strict
-- Client visuals for the 2026-10-28 move overhaul: everything the SERVER decides while a move
-- plays out (chain hops, lasting zones, summons and their attacks, marks, lingering lanes,
-- poison spreading, shatters, shields, the ultimate freeze) plus enemy status looks
-- (stunned, frozen, floating, silenced, taunted, marked, shattered) and the cast aura /
-- ultimate cinematic on players.
--
-- Nothing here affects gameplay. All of it is a THEMED PLACEHOLDER built from CombatFX.Kit so
-- every move is readable today. CODEX: replace any piece by registering an override:
--   MoveFX.Override("Zone", "FrostFrostFloor", function(data, theme, isMine) ... end)
--   MoveFX.Override("Zone", "*", fn)  -- every zone without a specific override
-- The event kinds, their data fields and the status attributes are listed in MOVES_HANDOFF.md
-- (and below at each handler). Server source: Services/CombatMechanics.luau (fx calls) and
-- CombatService.damage ("Shatter").

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local Abilities = require(ReplicatedStorage.Shared.Config.Abilities)
local Net = require(ReplicatedStorage.Shared.Net)
local CombatFX = require(script.Parent.CombatFX)
local Sounds = require(script.Parent.Sounds)

local Kit = CombatFX.Kit
local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne

local MoveFX = {}

type Handler = (data: any, theme: any, isMine: boolean) -> ()
local handlers: { [string]: Handler } = {}
local overrides: { [string]: Handler } = {}

-- CODEX hook: replace the placeholder for one event kind + effect id ("*" = any effect id).
function MoveFX.Override(kind: string, effectId: string, fn: Handler)
	overrides[kind .. ":" .. effectId] = fn
end

local function rootOfUser(userId: number?): BasePart?
	local who = userId and Players:GetPlayerByUserId(userId)
	local character = who and who.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function flatDisc(center: Vector3, radius: number, color: Color3, transparency: number): Part
	local ground = Kit.GroundAt(center)
	return Kit.Part({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.25, radius * 2, radius * 2),
		CFrame = CFrame.new(ground + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Transparency = transparency,
	})
end

-- Chain { Points = { origin, hop1, hop2, ... } }: a bolt jumps along the points one by one.
handlers.Chain = function(data, th, isMine)
	local points = data.Points or {}
	for i = 1, #points - 1 do
		task.delay((i - 1) * 0.07, function()
			local a, b = points[i], points[i + 1]
			Kit.Lightning(a, b, th, 0.5)
			Kit.Lightning(a, b, th, 0.3)
			Kit.ThemeBurst(b, th, 18, 1.4, 18)
			Kit.LightFlash(b, 3, 16, 0.25, th.Light)
			Sounds.Event(data.Theme, "Hit", b, 0.4)
		end)
	end
	if isMine then
		Kit.Shake(0.6, 0.15)
	end
end

-- Zone { Center, Radius, Duration, Follow }: a glowing area on the ground for Duration
-- (Follow = it rides along with the caster).
handlers.Zone = function(data, th, _isMine)
	local radius = data.Radius or 12
	local disc = flatDisc(data.Center, radius, th.A, 0.65)
	local edge = flatDisc(data.Center, radius + 0.6, th.B, 0.4)
	edge.Size = Vector3.new(0.18, edge.Size.Y, edge.Size.Z)
	local emitter = Kit.ThemeEmitter(disc, th, math.clamp(radius * 3, 20, 80), 1.2, 3, 10, 1.2)
	emitter.Shape = Enum.ParticleEmitterShape.Cylinder
	emitter.EmissionDirection = Enum.NormalId.Right
	local follow: RBXScriptConnection? = nil
	if data.Follow then
		follow = RunService.RenderStepped:Connect(function()
			local root = rootOfUser(data.UserId)
			if root then
				local ground = Kit.GroundAt(root.Position)
				local cf = CFrame.new(ground + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90))
				disc.CFrame = cf
				edge.CFrame = cf
			end
		end)
	end
	local duration = data.Duration or 4
	task.delay(duration, function()
		if follow then
			follow:Disconnect()
		end
		emitter.Enabled = false
		Kit.Tween(disc, 0.4, { Transparency = 1 })
		Kit.Tween(edge, 0.4, { Transparency = 1 })
	end)
	Kit.Cleanup(disc, duration + 0.5)
	Kit.Cleanup(edge, duration + 0.5)
end

-- Summon { Id, Count, Follow, Positions, Duration, Reach }: helpers (bees, clones, a decoy, a
-- hydra, guards...). Placeholder = a big floating theme piece with sparkles; Follow = they
-- orbit the caster.
local summons: { [string]: { Parts: { BasePart }, Conn: RBXScriptConnection? } } = {}
handlers.Summon = function(data, th, _isMine)
	local parts: { BasePart } = {}
	for _, position in data.Positions or {} do
		local body = Kit.MakeBit(th, position + Vector3.new(0, 3, 0), 3)
		body.Transparency = 0.1
		Kit.ThemeEmitter(body, th, 20, 0.8, 2, 180, 0.6)
		local light = Instance.new("PointLight")
		light.Color = th.Light
		light.Range = 10
		light.Parent = body
		Kit.ThemeBurst(position, th, 25, 1.5, 15)
		table.insert(parts, body)
	end
	local entry = { Parts = parts, Conn = nil :: RBXScriptConnection? }
	local start = os.clock()
	entry.Conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		local root = data.Follow and rootOfUser(data.UserId)
		for i, body in parts do
			local base = (data.Positions or {})[i] or body.Position
			if root then
				local angle = t * 1.5 + i * (math.pi * 2 / #parts)
				base = root.Position + Vector3.new(math.cos(angle) * 6, 0, math.sin(angle) * 6)
			end
			body.CFrame = CFrame.new(base + Vector3.new(0, 3 + math.sin(t * 3 + i) * 0.5, 0)) * CFrame.Angles(0, t * 2, 0)
		end
	end)
	summons[data.Id] = entry
	-- safety: never leak if SummonEnd is missed
	task.delay((data.Duration or 5) + 3, function()
		if summons[data.Id] == entry then
			handlers.SummonEnd({ Id = data.Id, Positions = {}, Burst = false }, th, false)
		end
	end)
end

-- SummonAttack { Id, Index, From, Targets = { enemy positions } }: one helper strikes.
handlers.SummonAttack = function(data, th, _isMine)
	local entry = summons[data.Id]
	local body = entry and entry.Parts[data.Index or 1]
	local from = body and body.Position or data.From
	for _, target in data.Targets or {} do
		if th.Lightning then
			Kit.Lightning(from, target, th, 0.35)
		else
			local bolt = Kit.MakeBit(th, from, 1.4)
			Kit.Tween(bolt, 0.15, { CFrame = CFrame.new(target) })
			Kit.Cleanup(bolt, 0.16)
		end
		task.delay(0.15, function()
			Kit.ThemeBurst(target, th, 10, 1.1, 12)
		end)
	end
end

-- SummonEnd { Id, Positions, Burst }: helpers vanish (Burst = they explode).
handlers.SummonEnd = function(data, th, isMine)
	local entry = summons[data.Id]
	summons[data.Id] = nil
	if entry then
		if entry.Conn then
			entry.Conn:Disconnect()
		end
		for _, body in entry.Parts do
			Kit.ThemeBurst(body.Position, th, 20, 1.3, 14)
			Kit.Tween(body, 0.25, { Size = body.Size * 0.1, Transparency = 1 })
			Kit.Cleanup(body, 0.3)
		end
	end
	if data.Burst then
		for _, position in data.Positions or {} do
			Kit.Shockwave(position, 12, th.A, 0.4, 0.4)
			Kit.ThemeBurst(position, th, 50, 2.2, 30)
			Kit.LightFlash(position, 4, 26, 0.4, th.Light)
			Sounds.Event(data.Theme, "Impact", position, 0.7)
		end
		if isMine then
			Kit.Shake(1, 0.25)
		end
	end
end

-- Mark { Origin, Positions, Delay }: a reticle drops on each target (the enemy's MarkedUntil
-- attribute also shows a badge). MarkBlast { Positions }: each mark explodes.
handlers.Mark = function(data, th, _isMine)
	for _, position in data.Positions or {} do
		Kit.Lightning(data.Origin + Vector3.new(0, 4, 0), position, th, 0.15)
		Kit.Ring(position, 4, th.C, data.Delay or 1, 0.3)
	end
end

handlers.MarkBlast = function(data, th, isMine)
	for i, position in data.Positions or {} do
		task.delay(i * 0.04, function()
			local beam = Kit.Part({ Size = Vector3.new(1.5, 60, 1.5), Position = position + Vector3.new(0, 30, 0), Color = th.C, Transparency = 0.2 })
			Kit.Tween(beam, 0.3, { Size = Vector3.new(0.1, 60, 0.1), Transparency = 1 })
			Kit.Cleanup(beam, 0.35)
			Kit.Shockwave(position, 9, th.A, 0.35, 0.4)
			Kit.ThemeBurst(position, th, 35, 2, 26)
			Sounds.Event(data.Theme, "Impact", position, 0.6)
		end)
	end
	if isMine then
		Kit.Shake(1.4, 0.3)
	end
end

-- Linger { Origin, Direction, Length, Width, Duration }: a burning / sticky lane left behind.
handlers.Linger = function(data, th, _isMine)
	local length = data.Length or 30
	local width = data.Width or 6
	local center = data.Origin + data.Direction * (length / 2)
	local ground = Kit.GroundAt(center)
	local strip = Kit.Part({
		Size = Vector3.new(width, 0.2, length),
		CFrame = CFrame.lookAt(ground + Vector3.new(0, 0.12, 0), ground + Vector3.new(0, 0.12, 0) + data.Direction),
		Color = th.A,
		Transparency = 0.5,
	})
	local emitter = Kit.ThemeEmitter(strip, th, length * 2, 1.3, 4, 15, 0.9)
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.EmissionDirection = Enum.NormalId.Top
	local duration = data.Duration or 3
	task.delay(duration, function()
		emitter.Enabled = false
		Kit.Tween(strip, 0.4, { Transparency = 1 })
	end)
	Kit.Cleanup(strip, duration + 0.5)
end

-- Spread { From, To, Kind }: poison / fire hops from one enemy to the next.
handlers.Spread = function(data, _th, _isMine)
	local color = data.Kind == "Poison" and Color3.fromHex("8CFF5A") or Color3.fromHex("FF7A1A")
	local blob = Kit.Part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.2, Position = data.From, Color = color })
	Kit.Tween(blob, 0.25, { Position = data.To })
	Kit.Cleanup(blob, 0.26)
end

-- BanishReturn { Position }: an enemy pops back out of the void.
handlers.BanishReturn = function(data, th, _isMine)
	Kit.Shockwave(data.Position, 8, th.B, 0.35, 0.4)
	Kit.ThemeBurst(data.Position, th, 40, 2, 24, Vector3.yAxis, 40)
	Sounds.Event(data.Theme, "Impact", data.Position, 0.6)
end

-- Shatter { Position }: a shatter-marked enemy took the big hit (ice cracks apart).
handlers.Shatter = function(data, _th, isMine)
	local ice = CombatFX.Theme("Frost")
	Kit.ScatterBits(data.Position, ice, 14, 14, 1.4)
	Kit.LightFlash(data.Position, 4, 18, 0.3, ice.Light)
	Sounds.Event("Frost", "Impact", data.Position, 0.7)
	if isMine then
		Kit.Shake(1, 0.2)
	end
end

-- BuffBurst { Center, Radius }: a buff ended with an explosion (Scrap Shield, Obsidian Armor...).
handlers.BuffBurst = function(data, th, isMine)
	Kit.Shockwave(data.Center, data.Radius or 14, th.A, 0.4, 0.5)
	Kit.ThemeBurst(data.Center, th, 60, 2.4, 34)
	Kit.ScatterBits(data.Center, th, 12, 14, 1.2)
	Sounds.Event(data.Theme, "Big", data.Center, 0.8)
	if isMine then
		Kit.Shake(1.4, 0.3)
	end
end

-- Ultimate cinematic (placeholder): letterbox bars, a tint in the fruit's colors, FOV pull and
-- the move's name. Runs on the caster's screen for the whole freeze.
local function cinematic(th: any, seconds: number, title: string)
	local gui = Instance.new("ScreenGui")
	gui.Name = "UltimateCinematic"
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 50
	gui.ResetOnSpawn = false
	local bars = {}
	for i = 0, 1 do
		local bar = Instance.new("Frame")
		bar.BackgroundColor3 = Color3.new(0, 0, 0)
		bar.BorderSizePixel = 0
		bar.AnchorPoint = Vector2.new(0, i)
		bar.Position = UDim2.fromScale(0, i)
		bar.Size = UDim2.fromScale(1, 0)
		bar.Parent = gui
		Kit.Tween(bar, 0.35, { Size = UDim2.fromScale(1, 0.12) })
		table.insert(bars, bar)
	end
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.82)
	label.Size = UDim2.fromScale(0.8, 0.08)
	label.Font = FONT
	label.TextScaled = true
	label.Text = string.upper(title)
	label.TextColor3 = th.C
	label.TextStrokeColor3 = th.B
	label.TextStrokeTransparency = 0
	label.TextTransparency = 1
	label.Parent = gui
	Kit.Tween(label, 0.4, { TextTransparency = 0 })
	gui.Parent = player:WaitForChild("PlayerGui")

	local tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "UltimateTint"
	tint.TintColor = Color3.new(1, 1, 1)
	tint.Parent = Lighting
	Kit.Tween(tint, 0.4, { TintColor = th.Light:Lerp(Color3.new(1, 1, 1), 0.45), Saturation = 0.25, Contrast = 0.15 })

	local camera = Workspace.CurrentCamera
	local fov = camera.FieldOfView
	Kit.Tween(camera, 0.5, { FieldOfView = fov + 12 })
	task.delay(math.max(seconds - 0.4, 0.2), function()
		Kit.Tween(camera, 0.4, { FieldOfView = fov })
		Kit.Tween(tint, 0.4, { TintColor = Color3.new(1, 1, 1), Saturation = 0, Contrast = 0 })
		Kit.Tween(label, 0.3, { TextTransparency = 1 })
		for _, bar in bars do
			Kit.Tween(bar, 0.35, { Size = UDim2.fromScale(1, 0) })
		end
		task.delay(0.45, function()
			gui:Destroy()
			tint:Destroy()
		end)
	end)
end

-- Freeze { Center, Radius, Seconds, Count }: the ultimate stops every nearby enemy (each frozen
-- enemy also gets the Frozen status look). The caster gets the cinematic.
handlers.Freeze = function(data, th, isMine)
	local radius = data.Radius or 80
	local dome = Kit.Part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 4, Position = data.Center, Color = th.A, Transparency = 0.6, Material = Enum.Material.ForceField })
	Kit.Tween(dome, 0.6, { Size = Vector3.one * radius * 2, Transparency = 0.85 })
	task.delay(data.Seconds or 4, function()
		Kit.Tween(dome, 0.4, { Transparency = 1 })
	end)
	Kit.Cleanup(dome, (data.Seconds or 4) + 0.5)
	Kit.Shockwave(data.Center, radius * 0.5, th.C, 0.6, 0.6)
	if isMine then
		local who = player
		local ability = Abilities.Get(who:GetAttribute("EquippedFruit") or "", "G")
		cinematic(th, data.Seconds or 4, ability and ability.Name or "Ultimate")
	end
end

local function dispatch(kind: string, data: any)
	if typeof(data) ~= "table" then
		return
	end
	local th = CombatFX.Theme(data.Theme)
	local isMine = data.UserId == player.UserId
	local fn = overrides[kind .. ":" .. tostring(data.Effect)] or overrides[kind .. ":*"] or handlers[kind]
	if fn then
		local ok, err = pcall(fn, data, th, isMine)
		if not ok then
			warn("[MoveFX]", kind, data.Effect, err)
		end
	end
end

-- Enemy statuses -------------------------------------------------------------------------------
-- Server attributes on the enemy model (EnemyService / CombatMechanics):
--   Stunned, Frozen, Floating, Banished, Silenced, Taunted (bool) + <Name>Until (server time)
--   MarkedUntil, ShatterUntil (server time)
-- Placeholder look = a small badge over the head + a tint. CODEX: MoveFX.StatusLook(name, fn) to
-- replace one: fn(model, head) -> cleanup function.

type StatusLook = (model: Model, head: BasePart) -> () -> ()
local statusLooks: { [string]: StatusLook } = {}

function MoveFX.StatusLook(name: string, fn: StatusLook)
	statusLooks[name] = fn
end

local function badge(model: Model, head: BasePart, text: string, color: Color3, fill: Color3?): () -> ()
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(120, 34)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 4.2, 0)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = 120
	bb.Adornee = head
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = FONT
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = color
	label.TextStrokeTransparency = 0
	label.Parent = bb
	bb.Parent = player:WaitForChild("PlayerGui")
	local highlight: Highlight? = nil
	if fill then
		highlight = Instance.new("Highlight")
		highlight.FillColor = fill
		highlight.FillTransparency = 0.5
		highlight.OutlineColor = color
		highlight.Parent = model
	end
	return function()
		bb:Destroy()
		if highlight then
			highlight:Destroy()
		end
	end
end

statusLooks.Stunned = function(model, head)
	return badge(model, head, "\u{2605} STUNNED \u{2605}", Color3.fromHex("FFE066"))
end
statusLooks.Frozen = function(model, head)
	return badge(model, head, "FROZEN", Color3.fromHex("BFEFFF"), Color3.fromHex("A8E6FF"))
end
statusLooks.Floating = function(model, head)
	return badge(model, head, "~ FLOATING ~", Color3.fromHex("7FD6FF"), Color3.fromHex("B9E8FF"))
end
statusLooks.Silenced = function(model, head)
	return badge(model, head, "SILENCED", Color3.fromHex("B98CFF"))
end
statusLooks.Taunted = function(model, head)
	return badge(model, head, "!", Color3.fromHex("FF5A3B"))
end
statusLooks.Marked = function(model, head)
	return badge(model, head, "\u{25CE}", Color3.fromHex("FFFFFF"), Color3.fromHex("FFFFFF"))
end
statusLooks.Shatter = function(model, head)
	return badge(model, head, "CRACKED", Color3.fromHex("5BE3FF"))
end

-- Statuses that are a boolean attribute vs. ones that only have an "...Until" time.
local BOOL_STATUSES = { "Stunned", "Frozen", "Floating", "Silenced", "Taunted" }
local TIMED_STATUSES = { Marked = "MarkedUntil", Shatter = "ShatterUntil" }

local watched: { [Model]: boolean } = {}
function MoveFX.WatchEnemy(model: Model)
	if watched[model] then
		return
	end
	watched[model] = true
	local function watchStatuses(head: BasePart)
		local active: { [string]: () -> () } = {}
		local function set(name: string, on: boolean)
			if on and not active[name] then
				local look = statusLooks[name]
				if look then
					active[name] = look(model, head)
				end
			elseif not on and active[name] then
				active[name]()
				active[name] = nil
			end
		end
		for _, name in BOOL_STATUSES do
			local function update()
				set(name, model:GetAttribute(name) == true)
			end
			model:GetAttributeChangedSignal(name):Connect(update)
			update()
		end
		for name, attr in TIMED_STATUSES do
			local function update()
				local untilTime = model:GetAttribute(attr)
				local left = typeof(untilTime) == "number" and untilTime - Workspace:GetServerTimeNow() or 0
				set(name, left > 0)
				if left > 0 then
					task.delay(left + 0.05, update)
				end
			end
			model:GetAttributeChangedSignal(attr):Connect(update)
			update()
		end
		model.Destroying:Connect(function()
			for _, stop in active do
				stop()
			end
			watched[model] = nil
		end)
	end

	-- Zone enemies are headless logic rigs. Use their root without waiting for a Head.
	local anchor = model:FindFirstChild("Head") or model:FindFirstChild("HumanoidRootPart")
	if anchor and anchor:IsA("BasePart") then
		task.spawn(watchStatuses, anchor)
		return
	end

	-- A streamed model may arrive before either anchor. Read current statuses once one arrives.
	local onAnchorAdded: RBXScriptConnection
	local onDestroyed: RBXScriptConnection
	onAnchorAdded = model.ChildAdded:Connect(function(child)
		if child:IsA("BasePart") and (child.Name == "Head" or child.Name == "HumanoidRootPart") then
			onAnchorAdded:Disconnect()
			onDestroyed:Disconnect()
			task.spawn(watchStatuses, child)
		end
	end)
	onDestroyed = model.Destroying:Once(function()
		onAnchorAdded:Disconnect()
		watched[model] = nil
	end)
end

-- Players: shield bubble (ShieldHits / ShieldUntil) and the cast aura while CastLockUntil runs
-- (mini-ultimates / ultimates: you hover in a glow and can't be hurt). -------------------------

local function watchPlayer(who: Player)
	local shield: BasePart? = nil
	local function updateShield()
		local character = who.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local on = (who:GetAttribute("ShieldHits") or 0) > 0 and (who:GetAttribute("ShieldUntil") or 0) > Workspace:GetServerTimeNow() and root ~= nil
		if on and not shield and root then
			local th = CombatFX.Theme(who:GetAttribute("ShieldTheme"))
			local bubble = Instance.new("Part")
			bubble.Name = "ShieldFX"
			bubble.Shape = Enum.PartType.Ball
			bubble.Size = Vector3.one * 8
			bubble.Material = Enum.Material.ForceField
			bubble.Color = th.A
			bubble.CanCollide = false
			bubble.CanQuery = false
			bubble.CanTouch = false
			bubble.Massless = true
			bubble.CFrame = root.CFrame
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = bubble
			weld.Part1 = root
			weld.Parent = bubble
			bubble.Parent = CombatFX.Folder()
			shield = bubble
			task.delay(math.max(0, (who:GetAttribute("ShieldUntil") or 0) - Workspace:GetServerTimeNow()) + 0.1, updateShield)
		elseif not on and shield then
			Kit.ThemeBurst(shield.Position, CombatFX.Theme(who:GetAttribute("ShieldTheme")), 20, 1.2, 16)
			shield:Destroy()
			shield = nil
		elseif on and shield then
			-- a hit got blocked: flash
			Kit.Tween(shield, 0.08, { Size = Vector3.one * 9 })
			task.delay(0.1, function()
				if shield then
					Kit.Tween(shield, 0.15, { Size = Vector3.one * 8 })
				end
			end)
		end
	end
	who:GetAttributeChangedSignal("ShieldHits"):Connect(updateShield)
	who:GetAttributeChangedSignal("ShieldUntil"):Connect(updateShield)

	who:GetAttributeChangedSignal("CastLockUntil"):Connect(function()
		local untilTime = who:GetAttribute("CastLockUntil")
		local left = typeof(untilTime) == "number" and untilTime - Workspace:GetServerTimeNow() or 0
		local slot = who:GetAttribute("CastSlot")
		local character = who.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if left < 0.6 or not root or not (slot == "F" or slot == "G") then
			return -- short signature locks don't get an aura
		end
		local th = CombatFX.Theme(who:GetAttribute("EquippedFruit"))
		local aura = Kit.ThemeEmitter(root, th, 60, 1.6, 4, 180, 0.7)
		aura.Shape = Enum.ParticleEmitterShape.Sphere
		local light = Instance.new("PointLight")
		light.Color = th.Light
		light.Brightness = 4
		light.Range = 22
		light.Parent = root
		task.delay(left, function()
			aura.Enabled = false
			light:Destroy()
			task.delay(1, function()
				aura:Destroy()
			end)
		end)
	end)
	who.CharacterAdded:Connect(function()
		if shield then
			shield:Destroy()
			shield = nil
		end
	end)
end

function MoveFX.Start()
	-- CODEX: real effects live in ClientModules/MoveEffects/<Fruit> modules that call
	-- CombatFX.Register / MoveFX.Override / MoveFX.StatusLook when required (MOVES_HANDOFF.md §3.4)
	local folder = script.Parent:FindFirstChild("MoveEffects")
	if folder then
		for _, module in folder:GetChildren() do
			if module:IsA("ModuleScript") then
				local ok, err = pcall(require, module)
				if not ok then
					warn("[MoveFX] effect module failed:", module.Name, err)
				end
			end
		end
	end
	Net.Listen("MoveFX", dispatch)
	for _, other in Players:GetPlayers() do
		watchPlayer(other)
	end
	Players.PlayerAdded:Connect(watchPlayer)
end

return MoveFX
