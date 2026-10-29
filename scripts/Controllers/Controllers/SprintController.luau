--!strict
-- Sprinting: hold Shift (or toggle the run button on touch screens) to run faster. The camera
-- widens a little while sprinting so it feels fast. Also applies "slowed" (player attribute
-- SlowUntil = server time, set by frost attacks) and the Speed upgrade. The character is
-- client-owned, so WalkSpeed is set here every frame.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameSettings = require(ReplicatedStorage.Shared.Config.GameSettings)
local Trials = require(ReplicatedStorage.Shared.Config.Trials)
local Monetization = require(ReplicatedStorage.Shared.Config.Monetization)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local DataController = require(script.Parent.DataController)

local SprintController = {}

local player = Players.LocalPlayer
local C = UIKit.Colors
local BASE_FOV = 70
local SPRINT_FOV = 78

local held = false -- keyboard shift
local toggled = false -- touch button
local wasSprinting = false
local button: TextButton? = nil

function SprintController.IsSprinting(): boolean
	return held or toggled
end

local function speedFor(sprinting: boolean): number
	-- casting a mini-ultimate / ultimate / signature move: rooted for Cast.Lock seconds.
	-- CastLockUntil comes from the server; CastLockLocal is CombatController's instant copy.
	local serverNow = Workspace:GetServerTimeNow()
	if (player:GetAttribute("CastLockUntil") or 0) > serverNow or (player:GetAttribute("CastLockLocal") or 0) > serverNow then
		return 0
	end
	-- The precision trial uses a fixed movement budget, independent of upgrades and passes.
	local trial = Trials.ById[player:GetAttribute("InTrial") or ""]
	if trial and trial.Mode == "Obby" then
		return sprinting and Trials.ObbyCourse.SprintSpeed or Trials.ObbyCourse.WalkSpeed
	end
	local data = DataController.Data
	local level = data and data.Upgrades and data.Upgrades.Speed or 0
	local speed = (sprinting and GameSettings.SprintSpeed or GameSettings.WalkSpeed) + level * GameSettings.SpeedPerUpgrade
	if data and data.Passes and data.Passes.Speed then
		speed *= Monetization.SpeedMultiplier
	end
	-- hover travel (HoverController) sets its own speed
	local hover = player:GetAttribute("HoverWalkSpeed")
	if typeof(hover) == "number" and hover > 0 then
		speed = hover
	end
	local slowUntil = player:GetAttribute("SlowUntil") or 0
	if slowUntil > Workspace:GetServerTimeNow() then
		speed *= GameSettings.SlowFactor
	end
	-- Crystal Guard (Prism passive) slows you while you're crystal
	if player:GetAttribute("CrystalSlow") and (player:GetAttribute("CrystalUntil") or 0) > Workspace:GetServerTimeNow() then
		speed *= player:GetAttribute("CrystalSlow")
	end
	return speed
end

local function update()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local moving = humanoid.MoveDirection.Magnitude > 0.1
	local sprinting = SprintController.IsSprinting() and moving
	humanoid.WalkSpeed = speedFor(sprinting)
	if sprinting ~= wasSprinting then
		wasSprinting = sprinting
		local camera = Workspace.CurrentCamera
		if camera then
			TweenService:Create(camera, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { FieldOfView = sprinting and SPRINT_FOV or BASE_FOV }):Play()
		end
	end
end

function SprintController.Init()
	if UserInputService.TouchEnabled then
		local screen = UIKit.Screen("Sprint", 3)
		local b = UIKit.Button({
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -112, 1, -18), -- just left of the jump button
			Size = UDim2.fromOffset(84, 84),
			Text = "\u{1F3C3}",
			Parent = screen,
		}, C.Sky, function()
			toggled = not toggled
			if button then
				UIKit.SetButtonColor(button, toggled and C.Gold or C.Sky)
			end
		end)
		button = b
	end
end

function SprintController.Start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
			held = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
			held = false
		end
	end)
	RunService.RenderStepped:Connect(update)
end

return SprintController
