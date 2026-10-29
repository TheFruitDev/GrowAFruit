--!strict
-- Income capsules at the front of your plot (server: IncomeService).
-- Press E at a capsule: buy it (when unlocked), put the fruit selected in your hotbar in it
-- (swaps if one is already inside), or take the fruit out when nothing is selected.
-- Prompts on other players' plots are hidden. Fruits inside capsules slowly spin.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local HUDController = require(script.Parent.HUDController)
local GardenController = require(script.Parent.GardenController)
local HotbarController = require(script.Parent.HotbarController)

local CapsuleController = {}

local C = UIKit.Colors
local SPIN_SPEED = 0.8
local busy = false

local function capsuleOf(prompt: ProximityPrompt): Model?
	local node: Instance? = prompt
	while node and not (node:IsA("Model") and node:GetAttribute("Index")) do
		node = node.Parent
	end
	return node :: Model?
end

local function isMine(prompt: ProximityPrompt): boolean
	local plot = GardenController.MyPlot()
	return plot ~= nil and prompt:IsDescendantOf(plot)
end

function CapsuleController.Init() end

function CapsuleController.Start()
	ProximityPromptService.PromptShown:Connect(function(prompt)
		if prompt.Name == "Prompt" and capsuleOf(prompt) and not isMine(prompt) then
			prompt.Enabled = false -- someone else's capsule
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		local capsule = prompt.Name == "Prompt" and capsuleOf(prompt)
		if not capsule or not isMine(prompt) or busy then
			return
		end
		busy = true
		local ok, message = Net.Invoke("CapsuleAction", capsule:GetAttribute("Index"), HotbarController.SelectedFruit() or "")
		busy = false
		if message then
			HUDController.Toast(message, ok and C.Cash or C.Danger)
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		local bases = Workspace:FindFirstChild("Bases")
		if not bases then
			return
		end
		for _, plot in bases:GetChildren() do
			local folder = plot:FindFirstChild("Capsules")
			if folder then
				for _, capsule in folder:GetChildren() do
					local fruit = capsule:FindFirstChild("CapsuleFruit")
					if fruit and fruit:IsA("Model") then
						fruit:PivotTo(fruit:GetPivot() * CFrame.Angles(0, SPIN_SPEED * dt, 0))
					end
				end
			end
		end
	end)
end

return CapsuleController
