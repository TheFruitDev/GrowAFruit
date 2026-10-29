--!strict
-- Combat input + ability bar.
--  PC:      left click = basic attack (hold to keep attacking), Z X C V F G = skills, aim with the mouse
--  Mobile:  tap the ability buttons; auto-aims at the nearest enemy in front of you
--  Gamepad: R2 = attack, X / Y / B / L1 / L2 / R1 = skills; auto-aim
-- Move counts per rarity, tiers, cast locks and the ultimate meter: Config/Abilities + MOVES_HANDOFF.md.
--  Cast.Lock: you can't move or use other moves while casting (SprintController zeroes WalkSpeed).
--  G (Secret "Ultimate" tier) has no cooldown; it needs a full UltCharge meter (drawn on its button).
-- Dash moves (Kind "Dash") move your own character here; the server checks the hits.
-- The client plays effects instantly and tells the server; the server decides hits and damage.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Abilities = require(Shared.Config.Abilities)
local Trials = require(Shared.Config.Trials)
local Fruits = require(Shared.Config.Fruits)
local Mutations = require(Shared.Config.Mutations)
local Net = require(Shared.Net)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local CombatFX = require(script.Parent.Parent.ClientModules.CombatFX)
local MoveFX = require(script.Parent.Parent.ClientModules.MoveFX)
local Poses = require(script.Parent.Parent.ClientModules.Poses)
local HUDController = require(script.Parent.HUDController)

local CombatController = {}

local player = Players.LocalPlayer
local C = UIKit.Colors
local FIST_COLOR = Color3.fromHex("C9A063")

local KEYBOARD: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.Z] = "Z", [Enum.KeyCode.X] = "X", [Enum.KeyCode.C] = "C", [Enum.KeyCode.V] = "V",
	[Enum.KeyCode.F] = "F", [Enum.KeyCode.G] = "G",
}
local GAMEPAD: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.ButtonR2] = "M1",
	[Enum.KeyCode.ButtonX] = "Z",
	[Enum.KeyCode.ButtonY] = "X",
	[Enum.KeyCode.ButtonB] = "C",
	[Enum.KeyCode.ButtonL1] = "V",
	[Enum.KeyCode.ButtonL2] = "F",
	[Enum.KeyCode.ButtonR1] = "G",
}

-- outline color per move tier (Basic moves keep the plain look)
local TIER_COLORS: { [string]: Color3 } = {
	Signature = Color3.fromHex("7FD6FF"),
	MiniUlt = Color3.fromHex("FFC93C"),
	Ultimate = Color3.fromHex("FF4FD8"),
}

type Slot = { Button: TextButton, Shade: Frame, Timer: TextLabel, Meter: Frame? }

local screen: ScreenGui
local bar: Frame
local badge: Frame
local slots: { [string]: Slot } = {}
local readyAt: { [string]: number } = {}
local cooldownLength: { [string]: number } = {}
local mouseHeld = false
local lastInputWasMouse = true

local function equipped(): (string, string)
	return player:GetAttribute("EquippedFruit") or "", player:GetAttribute("EquippedMutation") or ""
end

local function colorsFor(fruitId: string): (Color3, Color3)
	local fruit = Fruits.Get(fruitId)
	if fruit then
		return fruit.Colors[1], fruit.Colors[2]
	end
	return Color3.new(1, 1, 1), FIST_COLOR
end

-- Aiming -----------------------------------------------------------------------------

local function nearestEnemy(origin: Vector3, look: Vector3, reach: number): Vector3?
	local best: Vector3? = nil
	local bestDistance = math.huge
	for _, model in CollectionService:GetTagged("Enemy") do
		local root = model:IsA("Model") and (model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart) :: BasePart?
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local owner = model:GetAttribute("OwnerUserId")
		if root and humanoid and humanoid.Health > 0 and (owner == nil or owner == player.UserId) then
			local offset = root.Position - origin
			local distance = offset.Magnitude
			local flat = offset * Vector3.new(1, 0, 1)
			if distance <= reach + 4 and distance < bestDistance and (flat.Magnitude < 4 or flat.Unit:Dot(look) > 0.35) then
				best, bestDistance = root.Position, distance
			end
		end
	end
	return best
end

local function aimPoint(root: BasePart, reach: number): Vector3
	local camera = Workspace.CurrentCamera
	if lastInputWasMouse and UserInputService.MouseEnabled then
		local mouse = UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { player.Character :: Instance, CombatFX.Folder() }
		local result = Workspace:Raycast(ray.Origin, ray.Direction * 500, params)
		return result and result.Position or (ray.Origin + ray.Direction * 200)
	end
	local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = look.Magnitude > 0.1 and look.Unit or root.CFrame.LookVector
	return nearestEnemy(root.Position, look, reach) or (root.Position + look * math.min(reach, 30))
end

-- Using abilities -----------------------------------------------------------------------

local function use(slot: string)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not humanoid or not root or humanoid.Health <= 0 then
		return
	end
	if player:GetAttribute("NoMoves") then
		return -- obby trials: no fruit moves (no warping past the planets)
	end
	local fruitId = equipped()
	local ability = Abilities.Get(fruitId, slot)
	if not ability then
		return
	end
	local now = os.clock()
	if (readyAt[slot] or 0) > now then
		return
	end
	local serverNow = Workspace:GetServerTimeNow()
	if (player:GetAttribute("CastLockUntil") or 0) > serverNow or (player:GetAttribute("CastLockLocal") or 0) > serverNow then
		return -- still casting
	end
	if ability.Tier == "Ultimate" and (player:GetAttribute("UltCharge") or 0) < 1 then
		return -- meter not full yet
	end
	if ability.Cast and (ability.Cast.Lock or 0) > 0 then
		-- instant local lock (the server's CastLockUntil arrives a moment later); not replicated
		player:SetAttribute("CastLockLocal", serverNow + ability.Cast.Lock)
		root.AssemblyLinearVelocity = Vector3.new(0, math.min(root.AssemblyLinearVelocity.Y, 0), 0)
	end
	local cooldown = ability.Cooldown
	if ability.Kind ~= "Buff" and (player:GetAttribute("BuffUntil") or 0) > Workspace:GetServerTimeNow() then
		cooldown *= player:GetAttribute("BuffCdMult") or 1
	end
	readyAt[slot] = now + cooldown
	cooldownLength[slot] = cooldown

	local reach = ability.Range or ability.Radius or 10
	local target = aimPoint(root, reach)
	local flat = Vector3.new(target.X, root.Position.Y, target.Z)
	if (flat - root.Position).Magnitude > 0.5 and not humanoid.Sit then
		root.CFrame = CFrame.lookAt(root.Position, flat)
	end
	local origin = root.Position + Vector3.new(0, 1.2, 0)
	local offset = target - origin
	if offset.Magnitude > reach then
		target = origin + offset.Unit * reach
	end

	if ability.Kind == "Dash" then
		-- dash along the ground toward the aim, Range studs (walls stop you)
		local flatAim = (target - origin) * Vector3.new(1, 0, 1)
		local direction = flatAim.Magnitude > 0.1 and flatAim.Unit or root.CFrame.LookVector
		local length = ability.Range or 30
		-- stop short of walls / terrain (enemies and players don't block, the dash goes through them)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local ignore: { Instance } = { CombatFX.Folder() }
		for _, other in Players:GetPlayers() do
			if other.Character then
				table.insert(ignore, other.Character)
			end
		end
		for _, model in CollectionService:GetTagged("Enemy") do
			table.insert(ignore, model)
		end
		params.FilterDescendantsInstances = ignore
		local wall = Workspace:Raycast(root.Position, direction * (length + 2), params)
		if wall then
			length = math.max(0, wall.Distance - 2.5)
		end
		target = origin + direction * length
		-- can't be tripped while dashing
		humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
		task.delay(0.8, function()
			humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
		end)
		local attachment = Instance.new("Attachment")
		attachment.Parent = root
		local mover = Instance.new("LinearVelocity")
		mover.Attachment0 = attachment
		mover.RelativeTo = Enum.ActuatorRelativeTo.World
		mover.MaxForce = math.huge
		mover.VectorVelocity = direction * (length / 0.26) + Vector3.new(0, -4, 0)
		mover.Parent = root
		task.delay(0.26, function()
			mover:Destroy()
			attachment:Destroy()
			root.AssemblyLinearVelocity = direction * 12
		end)
	end

	local primary, secondary = colorsFor(fruitId)
	CombatFX.Play(ability, origin, target, primary, secondary, true, character)
	Net.Send("UseAbility", slot, target.X, target.Y, target.Z)
end

-- Ability bar -------------------------------------------------------------------------

local function buildSlot(slotId: string, ability: any, color: Color3, order: number)
	local isAttack = slotId == "M1"
	local button = UIKit.Button({
		Name = slotId,
		LayoutOrder = order,
		Size = UDim2.fromOffset(isAttack and 104 or 96, isAttack and 104 or 96),
		Text = "",
	}, color, function()
		lastInputWasMouse = false
		use(slotId)
	end)
	local padding = button:FindFirstChildOfClass("UIPadding")
	if padding then
		padding:Destroy()
	end
	local name = UIKit.Label({ Size = UDim2.new(1, -10, 0.42, 0), Position = UDim2.new(0, 5, 0.32, 0), Text = ability.Name, TextWrapped = true, ZIndex = 2, Parent = button })
	UIKit.TextStroke(name, 2.5)
	-- key chip in the corner
	local chip = Instance.new("Frame")
	chip.Size = UDim2.fromOffset(isAttack and 52 or 30, 26)
	chip.Position = UDim2.fromOffset(-6, -8)
	chip.BackgroundColor3 = C.Cream
	chip.ZIndex = 3
	UIKit.Corner(chip, 8)
	UIKit.Stroke(chip, 2.5)
	chip.Parent = button
	UIKit.Label({ Size = UDim2.fromScale(1, 1), Text = Abilities.SlotKeys[slotId], TextColor3 = C.Text, ZIndex = 4, Parent = chip })
	-- cooldown shade (shrinks from full to empty) + seconds left
	local shade = Instance.new("Frame")
	shade.AnchorPoint = Vector2.new(0, 1)
	shade.Position = UDim2.fromScale(0, 1)
	shade.Size = UDim2.fromScale(1, 0)
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BackgroundTransparency = 0.45
	shade.ZIndex = 5
	UIKit.Corner(shade, 12)
	shade.Parent = button
	local timer = UIKit.Label({ Size = UDim2.fromScale(0.7, 0.4), Position = UDim2.fromScale(0.15, 0.3), Text = "", ZIndex = 6, Parent = button })
	UIKit.TextStroke(timer, 3)
	-- tier outline: Signature (blue), mini-ultimate (gold), ultimate (pink)
	local tierColor = TIER_COLORS[ability.Tier or ""]
	if tierColor then
		local outline = Instance.new("UIStroke")
		outline.Name = "TierStroke"
		outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		outline.Color = tierColor
		outline.Thickness = 4
		outline.Parent = button
	end
	-- ultimate meter: fills up from the bottom as UltCharge goes 0 -> 1 (glows when ready)
	local meter: Frame? = nil
	if ability.Tier == "Ultimate" then
		local back = Instance.new("Frame")
		back.Name = "UltMeter"
		back.AnchorPoint = Vector2.new(0.5, 0)
		back.Position = UDim2.new(0.5, 0, 1, 6)
		back.Size = UDim2.new(1, -8, 0, 12)
		back.BackgroundColor3 = C.WoodDark
		back.ZIndex = 6
		UIKit.Corner(back, 6)
		UIKit.Stroke(back, 2)
		back.Parent = button
		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.Size = UDim2.fromScale(0, 1)
		fill.BackgroundColor3 = tierColor or Color3.new(1, 1, 1)
		fill.ZIndex = 7
		UIKit.Corner(fill, 6)
		fill.Parent = back
		meter = fill
	end
	button.Parent = bar
	slots[slotId] = { Button = button, Shade = shade, Timer = timer, Meter = meter }
end

local function rebuild()
	for _, child in bar:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for _, child in badge:GetChildren() do
		if not child:IsA("UICorner") and not child:IsA("UIStroke") and not child:IsA("UIGradient") then
			child:Destroy()
		end
	end
	slots = {}
	readyAt = {}

	local fruitId, mutationId = equipped()
	local fruit = Fruits.Get(fruitId)
	local kit = Abilities.ForFruit(fruitId)
	local color = fruit and UIKit.RarityColor(fruit.Rarity) or FIST_COLOR
	for i, slotId in Abilities.SlotOrder do
		local ability = slotId == "M1" and kit.M1 or kit.Skills[slotId]
		if ability then
			buildSlot(slotId, ability, color, i)
		end
	end

	-- equipped fruit badge
	UIKit.SetButtonColor(badge, fruit and color or C.WoodDark)
	if fruit then
		local tile = Instance.new("Frame")
		tile.Position = UDim2.fromOffset(8, 8)
		tile.Size = UDim2.fromOffset(64, 64)
		tile.BackgroundColor3 = C.Cream
		UIKit.Corner(tile, 12)
		UIKit.Stroke(tile, 3)
		tile.Parent = badge
		local icon = UIKit.FruitIcon(fruit, 60)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Parent = tile
		local mutation = Mutations.Get(mutationId)
		local title = UIKit.Label({ Size = UDim2.new(1, -90, 0, 28), Position = UDim2.fromOffset(80, 6), Text = (mutation and (mutation.DisplayName .. " ") or "") .. fruit.DisplayName, TextXAlignment = Enum.TextXAlignment.Left, Parent = badge })
		UIKit.TextStroke(title, 2.5)
		local sub = UIKit.Label({ Size = UDim2.new(1, -90, 0, 18), Position = UDim2.fromOffset(80, 34), Text = kit.Placeholder and "Placeholder moves (real kit coming)" or `{fruit.Rarity} power`, TextXAlignment = Enum.TextXAlignment.Left, Parent = badge })
		UIKit.TextStroke(sub, 2)
	else
		local hint = UIKit.Label({ Size = UDim2.new(1, -20, 1, -16), Position = UDim2.fromOffset(10, 8), Text = "\u{1F44A} Fists\nEat a ripe fruit in your garden to get its powers!", TextWrapped = true, Parent = badge })
		UIKit.TextStroke(hint, 2.5)
	end
end

local function updateCooldowns()
	local now = os.clock()
	for slotId, slot in slots do
		local left = (readyAt[slotId] or 0) - now
		local total = cooldownLength[slotId] or 1
		if slot.Meter then
			-- the ultimate: the shade shows the empty part of the meter instead of a cooldown
			local charge = math.clamp(player:GetAttribute("UltCharge") or 0, 0, 1)
			slot.Meter.Size = UDim2.fromScale(charge, 1)
			slot.Shade.Size = UDim2.fromScale(1, 1 - charge)
			slot.Timer.Text = charge >= 1 and "READY" or `{math.floor(charge * 100)}%`
			continue
		end
		if left > 0 then
			slot.Shade.Size = UDim2.fromScale(1, math.clamp(left / total, 0, 1))
			slot.Timer.Text = left >= 1 and tostring(math.ceil(left)) or ""
		else
			slot.Shade.Size = UDim2.fromScale(1, 0)
			slot.Timer.Text = ""
		end
	end
end

-- Enemy health bars --------------------------------------------------------------------

local function attachHealthBar(model: Instance)
	if not model:IsA("Model") or model:GetAttribute("OwnerUserId") then
		return -- zone enemies get their bar from EnemyViewController (only the owner sees them)
	end
	-- with StreamingEnabled the model can arrive before its parts, so wait for them
	local humanoid = model:WaitForChild("Humanoid", 30) :: Humanoid?
	local head = model:WaitForChild("Head", 30) :: BasePart?
	if not humanoid or not head or model:GetAttribute("HasHealthBar") then
		return
	end
	model:SetAttribute("HasHealthBar", true)
	local bb = Instance.new("BillboardGui")
	bb.Adornee = head
	bb.Size = UDim2.fromOffset(150, 40)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0)
	bb.MaxDistance = 80
	bb.LightInfluence = 0
	local name = UIKit.Label({ Size = UDim2.new(1, 0, 0, 18), Text = model.Name, Parent = bb })
	UIKit.TextStroke(name, 2)
	local back = Instance.new("Frame")
	back.Position = UDim2.fromOffset(0, 20)
	back.Size = UDim2.new(1, 0, 0, 16)
	back.BackgroundColor3 = C.WoodDark
	UIKit.Corner(back, 8)
	UIKit.Stroke(back, 2.5)
	back.Parent = bb
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	UIKit.Corner(fill, 8)
	UIKit.Glossy(fill, C.Grass)
	fill.Parent = back
	local function update()
		fill.Size = UDim2.fromScale(math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1), 1)
	end
	humanoid.HealthChanged:Connect(update)
	update()
	bb.Parent = player:WaitForChild("PlayerGui")
	model.Destroying:Connect(function()
		bb:Destroy()
	end)
end

-- Lifecycle ---------------------------------------------------------------------------

function CombatController.Init()
	screen = UIKit.Screen("Combat", 2)
	bar = Instance.new("Frame")
	bar.Name = "AbilityBar"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -18)
	bar.Size = UDim2.fromOffset(900, 110)
	bar.BackgroundTransparency = 1
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.Padding = UDim.new(0, 12)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = bar
	bar.Parent = screen

	badge = UIKit.Card({ Name = "Equipped", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -140), Size = UDim2.fromOffset(380, 80) }, C.WoodDark)
	badge.Parent = screen
end

function CombatController.Start()
	rebuild()
	-- the move bar only shows in combat areas; the seed hotbar (HotbarController) takes its place elsewhere
	local function applyVisibility()
		local combat = player:GetAttribute("CombatArea") == true
		bar.Visible = combat and not player:GetAttribute("NoMoves") -- obby trials: no moves
		badge.Visible = false -- the absorbed fruit already shows bottom right (FruitsController)
	end
	applyVisibility()
	player:GetAttributeChangedSignal("CombatArea"):Connect(applyVisibility)
	player:GetAttributeChangedSignal("NoMoves"):Connect(applyVisibility)
	player:GetAttributeChangedSignal("EquippedFruit"):Connect(rebuild)
	player:GetAttributeChangedSignal("EquippedMutation"):Connect(rebuild)

	UserInputService.InputBegan:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			lastInputWasMouse = true
			if not processed and not player:GetAttribute("Placing") then
				mouseHeld = true
				use("M1")
			end
		elseif input.UserInputType == Enum.UserInputType.Keyboard then
			lastInputWasMouse = true
			local slot = KEYBOARD[input.KeyCode]
			if slot and not processed then
				use(slot)
			end
		elseif input.UserInputType == Enum.UserInputType.Gamepad1 then
			lastInputWasMouse = false
			local slot = GAMEPAD[input.KeyCode]
			if slot and not processed then
				use(slot)
			end
		elseif input.UserInputType == Enum.UserInputType.Touch then
			lastInputWasMouse = false
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			mouseHeld = false
		end
	end)

	Net.Listen("AbilityFX", function(userId: number, fruitId: string, slot: string, origin: Vector3, target: Vector3)
		local ability = slot == "FireWave" and Trials.FireWave or Abilities.Get(fruitId, slot) -- trial passive
		if ability then
			local primary, secondary = colorsFor(fruitId)
			local caster = Players:GetPlayerByUserId(userId)
			CombatFX.Play(ability, origin, target, primary, secondary, false, caster and caster.Character)
		end
	end)
	Net.Listen("DamageNumber", function(position: Vector3, amount: number, colorHex: string, text: string?)
		CombatFX.DamageNumber(position, amount, Color3.fromHex(colorHex), text)
	end)
	Net.Listen("PowerFX", function(userId: number, kind: string, fruitId: string)
		local who = Players:GetPlayerByUserId(userId)
		if kind == "Eat" and who and who.Character then
			local primary = colorsFor(fruitId)
			CombatFX.Eat(who.Character, fruitId, primary)
			-- instant absorbs get the end of the Absorb clip (pull in + power-up flex); a channelled
			-- absorb is already playing the full clip
			if not Poses.IsActive(who.Character) then
				Poses.Named(who.Character, "Absorb", 2.4)
			end
		end
	end)

	for _, model in CollectionService:GetTagged("Enemy") do
		task.spawn(attachHealthBar, model)
		CombatFX.WatchBurn(model)
		CombatFX.WatchSlow(model)
		MoveFX.WatchEnemy(model)
	end
	CollectionService:GetInstanceAddedSignal("Enemy"):Connect(function(model)
		attachHealthBar(model)
		if model:IsA("Model") then
			CombatFX.WatchBurn(model)
			CombatFX.WatchSlow(model)
			MoveFX.WatchEnemy(model)
		end
	end)
	-- zones, summons, chains, marks, shields, the ultimate freeze (server-decided visuals)
	MoveFX.Start()
	-- Mythic buff auras on every player
	for _, other in Players:GetPlayers() do
		CombatFX.WatchBuff(other)
	end
	Players.PlayerAdded:Connect(CombatFX.WatchBuff)

	task.spawn(function()
		while true do
			if mouseHeld then
				use("M1")
			end
			updateCooldowns()
			task.wait(0.05)
		end
	end)
end

return CombatController
