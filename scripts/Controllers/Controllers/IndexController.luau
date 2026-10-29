--!strict
-- Fruit Index: every fruit in the game. Shop fruits are never a mystery (you can see them in the
-- shop), but undiscovered ones show as a dark silhouette until you've grown one. Each card
-- tracks which of the 6 mutations you've found for that fruit. Secret fruits (bosses/events)
-- will appear as ??? cards once they exist.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Fruits = require(Shared.Config.Fruits)
local Mutations = require(Shared.Config.Mutations)
local RNG = require(Shared.RNG)
local Format = require(Shared.Util.Format)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local DataController = require(script.Parent.DataController)

local IndexController = {}

local C = UIKit.Colors
local UNDISCOVERED = Color3.fromHex("8F7F6E")
local window: UIKit.Window
local grid: ScrollingFrame
local progressText: TextLabel
local progressFill: Frame
local mutationText: TextLabel

local function clear()
	for _, child in grid:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
end

local function card(order: number, fruit: any, index: any)
	local discovered = index.Discovered[fruit.Id] ~= nil
	local found = index.Mutations[fruit.Id] or {}
	local color = discovered and UIKit.RarityColor(fruit.Rarity) or UNDISCOVERED
	local frame = UIKit.Card({ LayoutOrder = order }, color)

	local tile = Instance.new("Frame")
	tile.AnchorPoint = Vector2.new(0.5, 0)
	tile.Position = UDim2.new(0.5, 0, 0, 8)
	tile.Size = UDim2.fromOffset(88, 88)
	tile.BackgroundColor3 = discovered and C.DirtLight or C.DirtDark
	UIKit.Corner(tile, 14)
	UIKit.Stroke(tile, 3)
	tile.Parent = frame
	local icon = UIKit.FruitIcon(fruit, 84, not discovered)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Parent = tile
	if not discovered then
		local q = UIKit.Label({ Size = UDim2.fromScale(0.5, 0.5), Position = UDim2.fromScale(0.25, 0.25), Text = "?", ZIndex = 3, Parent = tile })
		UIKit.TextStroke(q, 3)
	end

	local name = UIKit.Label({ Size = UDim2.new(1, -10, 0, 24), Position = UDim2.fromOffset(5, 100), Text = fruit.DisplayName:gsub(" Fruit", "") })
	UIKit.TextStroke(name, 2.5)
	name.Parent = frame
	local rarity = UIKit.Label({ Size = UDim2.new(1, -10, 0, 16), Position = UDim2.fromOffset(5, 124), Text = fruit.Rarity:upper() })
	UIKit.TextStroke(rarity, 2)
	rarity.Parent = frame
	local odds = UIKit.Label({ Size = UDim2.new(1, -10, 0, 14), Position = UDim2.fromOffset(5, 141), Text = fruit.StockChance >= 1 and "Always in stock" or `In stock {RNG.OneIn(fruit.StockChance)} restocks` })
	UIKit.TextStroke(odds, 1.5)
	odds.Parent = frame

	-- mutation collection dots
	local dots = Instance.new("Frame")
	dots.AnchorPoint = Vector2.new(0.5, 1)
	dots.Position = UDim2.new(0.5, 0, 1, -8)
	dots.Size = UDim2.new(1, -16, 0, 16)
	dots.BackgroundTransparency = 1
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 5)
	layout.Parent = dots
	for _, mutation in Mutations.List do
		local dot = Instance.new("Frame")
		dot.Size = UDim2.fromOffset(14, 14)
		dot.BackgroundColor3 = found[mutation.Id] and mutation.Color or Color3.fromHex("3B2A1C")
		dot.BackgroundTransparency = found[mutation.Id] and 0 or 0.45
		UIKit.Corner(dot, 7)
		UIKit.Stroke(dot, 2)
		dot.Parent = dots
	end
	dots.Parent = frame
	frame.Parent = grid
end

local function secretCard(order: number)
	local frame = UIKit.Card({ LayoutOrder = order }, Color3.fromHex("2B2B35"))
	local q = UIKit.Label({ Size = UDim2.new(1, 0, 0, 70), Position = UDim2.fromOffset(0, 18), Text = "???" })
	UIKit.TextStroke(q, 3)
	q.Parent = frame
	local label = UIKit.Label({ Size = UDim2.new(1, -12, 0, 22), Position = UDim2.fromOffset(6, 100), Text = "SECRET" })
	UIKit.TextStroke(label, 2.5)
	label.Parent = frame
	local hint = UIKit.Label({ Size = UDim2.new(1, -12, 0, 36), Position = UDim2.fromOffset(6, 124), Text = "Late-game bosses & server events...", TextWrapped = true })
	UIKit.TextStroke(hint, 1.5)
	hint.Parent = frame
	frame.Parent = grid
end

local function render()
	local data = DataController.Data
	if not data or not grid then
		return
	end
	clear()
	local index = data.Index
	local discoveredCount = 0
	local mutationsFound = 0
	local all = table.clone(Fruits.List)
	for _, fruit in Fruits.BossList do
		table.insert(all, fruit) -- boss drops (silhouettes until you get one)
	end
	for i, fruit in all do
		if index.Discovered[fruit.Id] then
			discoveredCount += 1
		end
		for _ in index.Mutations[fruit.Id] or {} do
			mutationsFound += 1
		end
		card(i, fruit, index)
	end
	progressText.Text = `\u{1F4D6} {discoveredCount} / {#all} Fruits Discovered`
	progressFill.Size = UDim2.fromScale(math.max(0.02, discoveredCount / #all), 1)
	mutationText.Text = `\u{2728} {mutationsFound} / {#all * #Mutations.List} mutations found`
end

function IndexController.Init()
	window = UIKit.Window("Index", "\u{1F4D6} Fruit Index", Vector2.new(800, 640), Color3.fromHex("A259FF"))
	local content = window.Content

	local bar = UIKit.Card({ Size = UDim2.new(1, 0, 0, 52) }, C.WoodDark)
	bar.Parent = content
	progressFill = Instance.new("Frame")
	progressFill.Size = UDim2.fromScale(0.02, 1)
	progressFill.BackgroundColor3 = Color3.new(1, 1, 1)
	UIKit.Corner(progressFill, 14)
	UIKit.Glossy(progressFill, C.Grass)
	progressFill.Parent = bar
	progressText = UIKit.Label({ Size = UDim2.new(1, -20, 1, -12), Position = UDim2.fromOffset(10, 6), Text = "", ZIndex = 2 })
	UIKit.TextStroke(progressText, 3)
	progressText.Parent = bar
	mutationText = UIKit.Label({ Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, 58), Text = "", TextColor3 = C.TextSoft, Parent = content })

	local holder = Instance.new("Frame")
	holder.Position = UDim2.fromOffset(0, 88)
	holder.Size = UDim2.new(1, 0, 1, -88)
	holder.BackgroundTransparency = 1
	holder.Parent = content
	grid = UIKit.ScrollList(holder, 10)
	grid:FindFirstChildOfClass("UIListLayout"):Destroy()
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(136, 196)
	layout.CellPadding = UDim2.fromOffset(10, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = grid
	window.OnOpen = render
end

function IndexController.Start()
	DataController.Observe("Index", function()
		if UIKit.IsOpen("Index") then
			render()
		end
	end)
end

return IndexController
