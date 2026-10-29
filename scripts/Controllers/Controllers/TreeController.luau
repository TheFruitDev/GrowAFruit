--!strict
-- Tree panel: opened from the "View Fruits" prompt on one of your trees. Shows the tree's income,
-- best mutation and heaviest fruit, and its fruit slots: each ripe fruit with its mutation and
-- weight with Eat / Pick (into storage) / Sell buttons, or the regrow timer for an empty slot.
-- TreeController.Inspect(model) shows someone else's tree read-only (from the model's attributes).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Fruits = require(Shared.Config.Fruits)
local Mutations = require(Shared.Config.Mutations)
local Weights = require(Shared.Config.Weights)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Players = game:GetService("Players")
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local Sounds = require(script.Parent.Parent.ClientModules.Sounds)
local DataController = require(script.Parent.DataController)
local HUDController = require(script.Parent.HUDController)

local TreeController = {}

local C = UIKit.Colors
local window: UIKit.Window
local header: TextLabel
local subheader: TextLabel
local sellButton: TextButton
local row: Frame
local currentUid: string? = nil
local inspected: Model? = nil -- another player's tree (read-only)
local timerLabels: { [number]: TextLabel } = {}
local busy = false

-- Run a tree action remote; close the panel if the fruit left the tree.
local function act(remote: string, index: number)
	if busy or not currentUid then
		return
	end
	busy = true
	local ok, message = Net.Invoke(remote, currentUid, index)
	busy = false
	HUDController.Toast(message, ok and C.Grass or C.Danger)
	if ok and remote == "SellHanging" then
		Sounds.UI("Coins")
	end
end

-- Absorbing puts your current fruit back in the backpack (the server refuses when it's full).
local function eat(index: number)
	act("EatFruit", index)
end

local function mutationText(mutationId: string): (string, Color3)
	local mutation = mutationId ~= "" and Mutations.Get(mutationId) or nil
	if mutation then
		return `✨ {mutation.DisplayName}`, mutation.Color
	end
	return "Normal", C.White
end

local function render()
	for _, child in row:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	timerLabels = {}
	local data = DataController.Data
	local plant = data and currentUid and data.Plants[currentUid]
	local readOnly = inspected ~= nil
	if inspected then
		plant = nil
		if inspected.Parent then
			-- rebuild a plant record from what the server put on the model
			local slots = {}
			for i = 1, 3 do
				local holder = inspected:FindFirstChild(`Fruit{i}`)
				slots[i] = holder and { Ripe = true, Mut = holder:GetAttribute("Mutation") or "", Kg = holder:GetAttribute("Kg") or 0 }
					or { Ripe = false, Mut = "", Kg = 0 }
			end
			plant = {
				Fruit = inspected:GetAttribute("Fruit") or "",
				BestMut = inspected:GetAttribute("BestMutation") or "",
				BestKg = inspected:GetAttribute("BestKg") or 0,
				Grown = inspected:GetAttribute("Grown") or false,
				Slots = slots,
			}
		end
	end
	local fruit = plant and Fruits.Get(plant.Fruit)
	if not plant or not fruit then
		UIKit.CloseWindow("Tree")
		return
	end
	if inspected then
		local owner = Players:GetPlayerByUserId(inspected:GetAttribute("OwnerUserId") or 0)
		window.Title.Text = `\u{1F50D} {owner and owner.DisplayName or "Someone"}'s {fruit.DisplayName} Tree`
	else
		window.Title.Text = `\u{1F333} {fruit.DisplayName} Tree`
	end
	-- your own tree: sell the whole plant from here (the Plants menu is gone)
	sellButton.Visible = not readOnly
	if not readOnly then
		sellButton.Text = `Sell Tree {Format.Cash(Economy.SellValue(plant))}`
	end
	local bestText = plant.BestMut ~= "" and (Mutations.Get(plant.BestMut) :: any).DisplayName or "none yet"
	header.Text = `Best mutation: {bestText}`
	subheader.Text = `Heaviest fruit: {plant.BestKg > 0 and Format.Kg(plant.BestKg) or "-"}  •  Put fruits in an income capsule to earn cash`

	for index, slot in plant.Slots or {} do
		local card = UIKit.Card({ LayoutOrder = index, Size = UDim2.fromOffset(196, 290) }, slot.Ripe and UIKit.RarityColor(fruit.Rarity) or C.Muted)
		local icon = UIKit.FruitIcon(fruit, 92, not slot.Ripe)
		icon.AnchorPoint = Vector2.new(0.5, 0)
		icon.Position = UDim2.new(0.5, 0, 0, 10)
		icon.Parent = card
		if slot.Ripe then
			local text, color = mutationText(slot.Mut)
			local mut = UIKit.Label({ Size = UDim2.new(1, -12, 0, 28), Position = UDim2.fromOffset(6, 106), Text = text, TextColor3 = color, Parent = card })
			UIKit.TextStroke(mut, 2.5)
			local tier = Weights.TierFor(Economy.WeightMultiplier(plant.Fruit, slot.Kg))
			local weightText = (tier and `{tier.DisplayName} ` or "") .. Format.Kg(slot.Kg)
			local kg = UIKit.Label({ Size = UDim2.new(1, -12, 0, 24), Position = UDim2.fromOffset(6, 136), Text = weightText, TextColor3 = tier and tier.Color or C.White, Parent = card })
			UIKit.TextStroke(kg, 2)
			local value = Economy.FruitValue(plant.Fruit, slot.Mut, slot.Kg)
			if readOnly then
				local worth = UIKit.Label({ Size = UDim2.new(1, -12, 0, 24), Position = UDim2.fromOffset(6, 170), Text = `Worth {Format.Cash(value)}`, TextColor3 = C.Gold, Parent = card })
				UIKit.TextStroke(worth, 2)
				card.Parent = row
				continue
			end
			UIKit.Button({ Size = UDim2.new(1, -24, 0, 44), Position = UDim2.new(0, 12, 1, -108), Text = "\u{2728} Absorb", Parent = card }, C.Grass, function()
				eat(index)
			end)
			UIKit.Button({ Size = UDim2.new(0.5, -16, 0, 44), Position = UDim2.new(0, 12, 1, -56), Text = "Pick", Parent = card }, C.Sky, function()
				act("PluckFruit", index)
			end)
			UIKit.Button({ Size = UDim2.new(0.5, -16, 0, 44), Position = UDim2.new(0.5, 4, 1, -56), Text = Format.Cash(value), Parent = card }, C.Gold, function()
				act("SellHanging", index)
			end)
		else
			local waiting = UIKit.Label({ Size = UDim2.new(1, -12, 0, 28), Position = UDim2.fromOffset(6, 110), Text = "Regrowing", TextColor3 = C.White, Parent = card })
			UIKit.TextStroke(waiting, 2.5)
			if readOnly then
				card.Parent = row
				continue
			end
			local timer = UIKit.Label({ Size = UDim2.new(1, -12, 0, 30), Position = UDim2.fromOffset(6, 142), Text = "", TextColor3 = C.Cash, Parent = card })
			UIKit.TextStroke(timer, 2.5)
			timer:SetAttribute("ReadyAt", slot.ReadyAt)
			timerLabels[index] = timer
		end
		card.Parent = row
	end
end

local function updateTimers()
	local now = Workspace:GetServerTimeNow()
	for _, label in timerLabels do
		local readyAt = label:GetAttribute("ReadyAt") or 0
		label.Text = `⏳ {Format.Clock(math.max(0, readyAt - now))}`
	end
end

function TreeController.Open(uid: string)
	inspected = nil
	currentUid = uid
	UIKit.OpenWindow("Tree")
	render()
	updateTimers()
end

function TreeController.Inspect(model: Model)
	currentUid = nil
	inspected = model
	UIKit.OpenWindow("Tree")
	render()
end

function TreeController.Init()
	window = UIKit.Window("Tree", "\u{1F333} Tree", Vector2.new(660, 450), C.Grass)
	local content = window.Content
	header = UIKit.Label({ Size = UDim2.new(1, -200, 0, 30), Text = "", TextColor3 = C.Cash, TextXAlignment = Enum.TextXAlignment.Left, Parent = content })
	UIKit.TextStroke(header, 2.5)
	subheader = UIKit.Label({ Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 32), Text = "", TextColor3 = C.TextSoft, Parent = content })
	sellButton = UIKit.Button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, -4), Size = UDim2.fromOffset(190, 36), Text = "Sell Tree", Parent = content }, C.Danger, function()
		local uid = currentUid
		local data = DataController.Data
		local plant = data and uid and data.Plants[uid]
		if not uid or not plant then
			return
		end
		UIKit.Confirm(`Sell this tree for {Format.Cash(Economy.SellValue(plant))}? Its fruits go with it.`, "SELL", function()
			local ok, message = Net.Invoke("SellPlant", uid)
			HUDController.Toast(message, ok and C.Gold or C.Danger)
			if ok then
				Sounds.UI("Coins")
			end
			if ok then
				UIKit.CloseWindow("Tree")
			end
		end)
	end)
	row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Position = UDim2.fromOffset(0, 64)
	row.Size = UDim2.new(1, 0, 1, -64)
	row.Parent = content
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 14)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row
	window.OnClose = function()
		currentUid = nil
		inspected = nil
	end
end

function TreeController.Start()
	local function refresh()
		if currentUid and UIKit.IsOpen("Tree") then
			render()
			updateTimers()
		end
	end
	DataController.Observe("Storage", refresh)
	DataController.Observe("Plants", function()
		if currentUid and UIKit.IsOpen("Tree") then
			render()
			updateTimers()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			if currentUid and UIKit.IsOpen("Tree") then
				updateTimers()
			end
		end
	end)
end

return TreeController
