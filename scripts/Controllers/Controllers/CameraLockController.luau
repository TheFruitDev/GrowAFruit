--!strict
-- Camera lock (Roblox-style "shift lock", but on Ctrl because Shift is sprint): Ctrl toggles it.
-- While on, the mouse is locked to the screen center, your character turns with the camera, the
-- camera sits a little over your right shoulder and a small crosshair shows. It lets go of the
-- mouse while a window is open or someone is talking, and comes back when they close.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local DialogueController = require(script.Parent.DialogueController)
local HUDController = require(script.Parent.HUDController)

local CameraLockController = {}

local player = Players.LocalPlayer
local OFFSET = Vector3.new(1.75, 0, 0) -- over the right shoulder
local locked = false
local crosshair: Frame

local function humanoidAndRoot(): (Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return humanoid, root
end

local function release()
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	local humanoid = humanoidAndRoot()
	if humanoid then
		humanoid.AutoRotate = true
		humanoid.CameraOffset = Vector3.zero
	end
	crosshair.Visible = false
end

local function step()
	if not locked then
		return
	end
	-- windows and chats need the mouse
	if UIKit.AnyOpen() or DialogueController.IsOpen() then
		release()
		return
	end
	local humanoid, root = humanoidAndRoot()
	if not humanoid or not root or humanoid.Health <= 0 then
		return
	end
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	humanoid.AutoRotate = false
	humanoid.CameraOffset = humanoid.CameraOffset:Lerp(OFFSET, 0.25)
	local look = Workspace.CurrentCamera.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude > 0.01 then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + flat.Unit)
	end
	crosshair.Visible = true
end

local function toggle()
	locked = not locked
	if not locked then
		release()
	end
	HUDController.Toast(locked and "\u{1F512} Camera locked (Ctrl to unlock)" or "\u{1F513} Camera unlocked", UIKit.Colors.Sky)
end

function CameraLockController.Init()
	local screen = Instance.new("ScreenGui")
	screen.Name = "CameraLock"
	screen.IgnoreGuiInset = true
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 2
	screen.Parent = player:WaitForChild("PlayerGui")
	crosshair = Instance.new("Frame")
	crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
	crosshair.Position = UDim2.fromScale(0.5, 0.5)
	crosshair.Size = UDim2.fromOffset(10, 10)
	crosshair.BackgroundColor3 = Color3.new(1, 1, 1)
	crosshair.Visible = false
	UIKit.Corner(crosshair, 5)
	UIKit.Stroke(crosshair, 2)
	crosshair.Parent = screen
end

function CameraLockController.Start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.RightControl then
			toggle()
		end
	end)
	-- right after the camera updates, so the character faces where the camera looks this frame
	RunService:BindToRenderStep("CameraLock", Enum.RenderPriority.Camera.Value + 1, step)
	player.CharacterAdded:Connect(function()
		if locked then
			task.wait(0.2)
			step()
		end
	end)
end

return CameraLockController
