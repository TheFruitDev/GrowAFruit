--!strict
-- Hover travel + dodge roll.
--   * Q (PC) / right stick click (console): TAP = dodge roll, HOLD for GameSettings.HoverHoldSeconds
--     = toggle hover (a little bar fills while you hold). Touch: the 🛸 button toggles hover and
--     the 💨 button rolls.
--   * Hover floats you a little above the ground to get around faster: fast in the hub and in
--     zones whose boss you've beaten, slower in zones you haven't cleared. The Hover Speed upgrade
--     raises both; its bar in the Upgrades window picks which owned level you hover at
--     (UpgradesController, saved as data.HoverLevelPick). Not allowed against a boss
--     you haven't beaten yet (the server turns it off); rematches are fine. Enemies can still hit you.
--   * Dodge roll: a quick dash in the direction you're moving (or facing). The server gives a
--     moment of invulnerability (DodgeUntil) and owns the cooldown.
-- Server keeps the "Hovering" player attribute; every client draws hover looks from it
-- (CombatFX.Hover, themed by the player's absorbed fruit).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local GameSettings = require(Shared.Config.GameSettings)
local World = require(Shared.Config.World)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local CombatFX = require(script.Parent.Parent.ClientModules.CombatFX)
local Poses = require(script.Parent.Parent.ClientModules.Poses)
local DodgeFX = require(script.Parent.Parent.ClientModules.VFX.VFXDodge)
local DataController = require(script.Parent.DataController)
local HUDController = require(script.Parent.HUDController)

local HoverController = {}

local player = Players.LocalPlayer
local C = UIKit.Colors
local looks: { [Player]: () -> () } = {}
local baseHipHeight: number? = nil
local button: TextButton? = nil

-- hold-to-hover state (keyboard Q / gamepad R3)
local holdKey: Enum.KeyCode? = nil
local holdStart = 0
local holdDone = false
local holdBar: Frame? = nil
local holdFill: Frame? = nil

-- dodge state
local dodgeReadyAt = 0
local dodgeEndsAt = 0
local dodgeDir = Vector3.zero

local function isHovering(who: Player): boolean
	return who:GetAttribute("Hovering") == true
end

local function cleared(position: Vector3): boolean
	local zone = World.ZoneAt(position)
	if zone == 0 then
		return true
	end
	local data = DataController.Data
	return data ~= nil and data.Bosses ~= nil and (data.Bosses[tostring(zone)] or 0) > 0
end

-- Speed right now: the Hover Speed level picked in the Upgrades window, for where you are.
local function currentSpeed(isCleared: boolean): number
	local data = DataController.Data
	if not data then
		return isCleared and GameSettings.HoverFastSpeed or GameSettings.HoverSpeed
	end
	return Economy.HoverSpeed(data, isCleared)
end

-- Hover --------------------------------------------------------------------------------------

-- Visuals for any player (the local player also gets the lift + pose + speed).
local function refresh(who: Player)
	local stop = looks[who]
	if stop then
		stop()
		looks[who] = nil
	end
	local character = who.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local on = isHovering(who) and character ~= nil and humanoid ~= nil and humanoid.Health > 0
	if who == player and humanoid then
		if on and not baseHipHeight then
			baseHipHeight = humanoid.HipHeight
			humanoid.HipHeight = baseHipHeight + GameSettings.HoverHeight
		elseif not on and baseHipHeight then
			humanoid.HipHeight = baseHipHeight
			baseHipHeight = nil
			player:SetAttribute("HoverWalkSpeed", nil)
			if character then
				Poses.Stop(character)
			end
		end
		if button then
			UIKit.SetButtonColor(button, on and C.Gold or Color3.fromHex("8C5CFF"))
		end
	end
	if on and character then
		looks[who] = CombatFX.Hover(character, who:GetAttribute("EquippedFruit") or "", GameSettings.HoverHeight)
	end
end

local function toggle()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local want = not isHovering(player)
	if want and (player:GetAttribute("EquippedFruit") or "") == "" then
		HUDController.Toast("Absorb a fruit first! Hovering uses your fruit's power.", C.Danger)
		return
	end
	local here = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if want and player:GetAttribute("BossFight") and not (here and cleared(here.Position)) then
		HUDController.Toast("You can't hover during a boss fight!", C.Danger)
		return
	end
	Net.Send("SetHover", want)
	if want then
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local fast = root and cleared(root.Position)
		HUDController.Toast(fast and "🛸 Hovering! (fast travel: zone cleared)" or "🛸 Hovering! Beat this zone's boss to hover faster here.", C.Sky)
	end
end

-- Dodge roll ---------------------------------------------------------------------------------

local function dodge()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not humanoid or not root or humanoid.Health <= 0 then
		return
	end
	if player:GetAttribute("NoMoves") or player:GetAttribute("Placing") then
		return
	end
	local now = os.clock()
	if now < dodgeReadyAt then
		return
	end
	dodgeReadyAt = now + GameSettings.DodgeCooldown
	local move = humanoid.MoveDirection * Vector3.new(1, 0, 1)
	local facing = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	dodgeDir = (move.Magnitude > 0.1 and move or facing).Unit
	dodgeEndsAt = now + GameSettings.DodgeSeconds
	Net.Send("Dodge")
	DodgeFX.Play(character, dodgeDir, true)
	-- A small camera kick follows the dodge.
	local camera = Workspace.CurrentCamera
	if camera then
		local fov = camera.FieldOfView
		camera.FieldOfView = fov + 6
		TweenService:Create(camera, TweenInfo.new(0.3, Enum.EasingStyle.Quad), { FieldOfView = fov }):Play()
	end
end

-- Hold-to-hover ------------------------------------------------------------------------------

local function buildHoldBar()
	local screen = UIKit.Screen("HoverHold", 12) -- above dialogue and windows
	local bar = Instance.new("Frame")
	bar.Name = "Hold"
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Position = UDim2.fromScale(0.5, 0.4) -- over the character's head, clear of the dialogue box
	bar.Size = UDim2.fromOffset(180, 16)
	bar.BackgroundColor3 = Color3.fromHex("1A1424")
	bar.Visible = false
	UIKit.Corner(bar, 8)
	UIKit.Stroke(bar, 2)
	bar.Parent = screen
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Color3.fromHex("8C5CFF")
	UIKit.Corner(fill, 8)
	fill.Parent = bar
	local label = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -4), Size = UDim2.fromOffset(220, 22), Text = "Hold to hover \u{1F6F8}", Parent = bar })
	UIKit.TextStroke(label, 2)
	holdBar, holdFill = bar, fill
end

local function holdBegin(key: Enum.KeyCode)
	holdKey = key
	holdStart = os.clock()
	holdDone = false
end

local function holdEnd(key: Enum.KeyCode)
	if holdKey ~= key then
		return
	end
	holdKey = nil
	if holdBar then
		holdBar.Visible = false
	end
	if not holdDone then
		dodge() -- a quick tap rolls
	end
end

local function watch(who: Player)
	if who ~= player then
		who:GetAttributeChangedSignal("DodgeUntil"):Connect(function()
			local untilTime = who:GetAttribute("DodgeUntil")
			local character = who.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if typeof(untilTime) == "number" and character and root then
				local elapsed = Workspace:GetServerTimeNow() - (untilTime - GameSettings.DodgeInvulnerable)
				DodgeFX.Play(character, root.AssemblyLinearVelocity, false, elapsed)
			end
		end)
	end
	who:GetAttributeChangedSignal("Hovering"):Connect(function()
		refresh(who)
	end)
	who:GetAttributeChangedSignal("EquippedFruit"):Connect(function()
		if isHovering(who) then
			refresh(who)
		end
	end)
	who.CharacterAdded:Connect(function()
		if who == player then
			baseHipHeight = nil
			if isHovering(who) then
				Net.Send("SetHover", false) -- respawn = back on your feet
			end
		end
		task.defer(refresh, who)
	end)
	refresh(who)
end

function HoverController.Init()
	if UserInputService.TouchEnabled then
		local screen = UIKit.Screen("Hover", 3)
		button = UIKit.Button({
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -112, 1, -110),
			Size = UDim2.fromOffset(84, 84),
			Text = "🛸",
			Parent = screen,
		}, Color3.fromHex("8C5CFF"), toggle)
		UIKit.Button({
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -204, 1, -110),
			Size = UDim2.fromOffset(72, 72),
			Text = "\u{1F4A8}",
			Parent = screen,
		}, C.Sky, dodge)
	end
	buildHoldBar()
end

function HoverController.Start()
	for _, who in Players:GetPlayers() do
		watch(who)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(who)
		local stop = looks[who]
		if stop then
			stop()
		end
		looks[who] = nil
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Q and not player:GetAttribute("Placing") then
			holdBegin(Enum.KeyCode.Q)
		elseif input.KeyCode == Enum.KeyCode.ButtonR3 then
			holdBegin(Enum.KeyCode.ButtonR3)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonR3 then
			holdEnd(input.KeyCode)
		end
	end)
	RunService.RenderStepped:Connect(function()
		-- hold progress: the bar shows after a short moment so quick taps don't flash it
		if holdKey and not holdDone then
			local held = os.clock() - holdStart
			if held >= GameSettings.HoverHoldSeconds then
				holdDone = true
				if holdBar then
					holdBar.Visible = false
				end
				toggle()
			elseif holdBar and holdFill then
				holdBar.Visible = held > 0.2
				holdFill.Size = UDim2.fromScale(held / GameSettings.HoverHoldSeconds, 1)
			end
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not character or not root then
			return
		end
		-- dodge dash: keep pushing the root along the dash direction (keeps vertical velocity)
		if os.clock() < dodgeEndsAt then
			local v = root.AssemblyLinearVelocity
			local push = dodgeDir * GameSettings.DodgeSpeed
			root.AssemblyLinearVelocity = Vector3.new(push.X, v.Y, push.Z)
		end
		-- hover: speed by zone + pick, and keep the hover pose playing between attacks
		if not isHovering(player) or not baseHipHeight then
			return
		end
		player:SetAttribute("HoverWalkSpeed", currentSpeed(cleared(root.Position)))
		if not Poses.IsActive(character) then
			Poses.Named(character, "Hover")
		end
	end)
end

return HoverController
