--!strict
-- Your absorbed fruit and battle swaps (the backpack itself lives in HotbarController):
--  * Absorbed card (bottom right): the fruit whose powers you have, with an Un-absorb button.
--  * Battle column (combat areas only): your battle-slot fruits, click to absorb (timed, damage
--    cancels it, server-side). You're locked to these fruits while fighting.
--  * Absorb progress bar for that timed swap.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Fruits = require(Shared.Config.Fruits)
local Mutations = require(Shared.Config.Mutations)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local Poses = require(script.Parent.Parent.ClientModules.Poses)
local DataController = require(script.Parent.DataController)
local HUDController = require(script.Parent.HUDController)

local FruitsController = {}

local player = Players.LocalPlayer
local C = UIKit.Colors
local BATTLE_SLOTS = 3

local absorbedCard: Frame
local column: Frame
local progress: Frame
local progressFill: Frame
local progressText: TextLabel
local busy = false

local function title(record: any): (string, Color3)
	local fruit = Fruits.Get(record.Fruit)
	local mutation = record.Mut ~= "" and Mutations.Get(record.Mut) or nil
	local name = (mutation and `{mutation.DisplayName} ` or "") .. (fruit and fruit.DisplayName or "?")
	return name, mutation and mutation.Color or (fruit and UIKit.RarityColor(fruit.Rarity) or C.White)
end

local function absorbStored(id: string)
	if busy then
		return
	end
	busy = true
	local ok, message = Net.Invoke("EatStored", id)
	busy = false
	if not ok and message then
		HUDController.Toast(message, C.Danger)
	end
end

-- Absorbed card --------------------------------------------------------------------------------

local function renderAbsorbed()
	for _, child in absorbedCard:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local data = DataController.Data
	local power = data and data.Power
	absorbedCard.Visible = power ~= nil and power.Fruit ~= ""
	if not absorbedCard.Visible or not power then
		return
	end
	local fruit = Fruits.Get(power.Fruit) :: any
	local icon = UIKit.FruitIcon(fruit, 64)
	icon.Position = UDim2.fromOffset(6, 6)
	icon.ZIndex = 3
	icon.Parent = absorbedCard
	UIKit.Spin(icon, 0.6)
	local caption = UIKit.Label({ Position = UDim2.fromOffset(76, 4), Size = UDim2.new(1, -82, 0, 16), Text = "ABSORBED", TextColor3 = Color3.fromHex("FFE9A8"), TextXAlignment = Enum.TextXAlignment.Left, Parent = absorbedCard })
	UIKit.TextStroke(caption, 1.5)
	local text, color = title(power)
	local name = UIKit.Label({ Position = UDim2.fromOffset(76, 20), Size = UDim2.new(1, -82, 0, 24), Text = text, TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Left, Parent = absorbedCard })
	UIKit.TextStroke(name, 2)
	local combat = player:GetAttribute("CombatArea") == true
	if not combat then
		UIKit.Button({ Position = UDim2.fromOffset(76, 46), Size = UDim2.new(1, -84, 0, 26), Text = "Un-absorb", Parent = absorbedCard }, C.Sky, function()
			local ok, message = Net.Invoke("Unequip")
			HUDController.Toast(message, ok and C.Grass or C.Danger)
		end)
	else
		local kg = UIKit.Label({ Position = UDim2.fromOffset(76, 48), Size = UDim2.new(1, -82, 0, 20), Text = Format.Kg(power.Kg), TextXAlignment = Enum.TextXAlignment.Left, Parent = absorbedCard })
		UIKit.TextStroke(kg, 1.5)
	end
end

-- Battle column ---------------------------------------------------------------------------------

local function renderColumn()
	for _, child in column:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local data = DataController.Data
	local combat = player:GetAttribute("CombatArea") == true
	column.Visible = combat and data ~= nil and #data.Battle > 0
	if not column.Visible or not data then
		return
	end
	for i, id in data.Battle do
		local record
		for _, stored in data.Storage do
			if stored.Id == id then
				record = stored
			end
		end
		local fruit = record and Fruits.Get(record.Fruit)
		if fruit and i <= BATTLE_SLOTS then
			local _, color = title(record)
			local slot = UIKit.Card({ LayoutOrder = i, Size = UDim2.fromOffset(64, 64) }, UIKit.RarityColor(fruit.Rarity))
			local stroke = slot:FindFirstChildOfClass("UIStroke")
			if stroke and record.Mut ~= "" then
				stroke.Color = color
			end
			local icon = UIKit.FruitIcon(fruit, 50)
			icon.AnchorPoint = Vector2.new(0.5, 0.5)
			icon.Position = UDim2.fromScale(0.5, 0.5)
			icon.Parent = slot
			local key = UIKit.Label({ Size = UDim2.fromOffset(18, 16), Position = UDim2.fromOffset(3, 2), Text = "⚔️", Parent = slot })
			key.TextScaled = true
			local button = Instance.new("TextButton")
			button.BackgroundTransparency = 1
			button.Size = UDim2.fromScale(1, 1)
			button.Text = ""
			button.ZIndex = 5
			button.Activated:Connect(function()
				absorbStored(id)
			end)
			button.Parent = slot
			slot.Parent = column
		end
	end
end

-- Absorb progress ------------------------------------------------------------------------------

local function onEatProgress(state: string, seconds: number?, info: string?)
	local character = Players.LocalPlayer.Character
	if state == "start" then
		Poses.Named(character, "Absorb") -- 4 s clip = the absorb channel
		local fruit = info and Fruits.Get(info)
		progressText.Text = `✨ Absorbing {fruit and fruit.DisplayName or "fruit"}... don't get hit!`
		progress.Visible = true
		progressFill.Size = UDim2.fromScale(0, 1)
		TweenService:Create(progressFill, TweenInfo.new(seconds or 4, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) }):Play()
	else
		progress.Visible = false
		if state == "cancel" and character then
			Poses.Stop(character)
		end
		if info and info ~= "" then
			HUDController.Toast(info, state == "done" and C.Grass or C.Danger)
		end
	end
end

function FruitsController.Init()
	local screen = UIKit.Screen("FruitSwap", 4)

	absorbedCard = UIKit.Card({ Name = "Absorbed", AnchorPoint = Vector2.new(1, 1), Size = UDim2.fromOffset(220, 78), Visible = false }, Color3.fromHex("3A2E44"))
	-- phones: sit above the jump / sprint buttons
	UIKit.WatchCompact(function(compact)
		absorbedCard.Position = compact and UDim2.new(1, -16, 1, -150) or UDim2.new(1, -16, 1, -16)
	end)
	absorbedCard.Parent = screen

	column = Instance.new("Frame")
	column.Name = "BattleFruits"
	-- a row right above the absorbed-fruit card (bottom right), slot 1 on the left
	column.AnchorPoint = Vector2.new(1, 1)
	column.Position = absorbedCard.Position - UDim2.fromOffset(0, 78 + 10)
	column.Size = UDim2.fromOffset(220, 64)
	column.BackgroundTransparency = 1
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	layout.Padding = UDim.new(0, 8)
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = column
	column.Parent = screen

	progress = UIKit.Card({ Name = "EatProgress", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.62), Size = UDim2.fromOffset(380, 70), Visible = false }, C.WoodDark)
	progressText = UIKit.Label({ Size = UDim2.new(1, -20, 0, 28), Position = UDim2.fromOffset(10, 6), Text = "", Parent = progress })
	UIKit.TextStroke(progressText, 2.5)
	local track = Instance.new("Frame")
	track.Position = UDim2.fromOffset(14, 40)
	track.Size = UDim2.new(1, -28, 0, 18)
	track.BackgroundColor3 = C.Outline
	UIKit.Corner(track, 9)
	track.Parent = progress
	progressFill = Instance.new("Frame")
	progressFill.BackgroundColor3 = C.Grass
	progressFill.Size = UDim2.fromScale(0, 1)
	UIKit.Corner(progressFill, 9)
	progressFill.Parent = track
	progress.Parent = screen
end

function FruitsController.Start()
	for _, key in { "Storage", "Power", "Battle" } do
		DataController.Observe(key, function()
			renderAbsorbed()
			renderColumn()
		end)
	end
	player:GetAttributeChangedSignal("CombatArea"):Connect(function()
		renderAbsorbed()
		renderColumn()
	end)
	Net.Listen("EatProgress", onEatProgress)
end

return FruitsController
