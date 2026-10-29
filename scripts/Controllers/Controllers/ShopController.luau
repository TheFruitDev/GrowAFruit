--!strict
-- Seed shop window + the restock timer above the shop stall.
-- Shows ALL fruits: out-of-stock ones are greyed out with NO STOCK so players see what could
-- appear. Mutation odds are listed in the footer (paid-random-items transparency).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Fruits = require(Shared.Config.Fruits)
local SeedImages = require(Shared.Config.SeedImages)
local Mutations = require(Shared.Config.Mutations)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local RNG = require(Shared.RNG)
local Economy = require(Shared.Economy)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local Sounds = require(script.Parent.Parent.ClientModules.Sounds)
local DataController = require(script.Parent.DataController)
local HUDController = require(script.Parent.HUDController)

local ShopController = {}

local C = UIKit.Colors
local SOLD_OUT = Color3.fromHex("9C8F80")
local state = { Window = -1, EndsAt = 0, Stock = {} :: { [string]: number } }
local window: UIKit.Window
local timerLabel: TextLabel
local cards: { [string]: any } = {}

local function remaining(fruitId: string): number
	local data = DataController.Data
	local inStock = state.Stock[fruitId] or 0
	local bought = 0
	if data and data.ShopWindow == state.Window then
		bought = data.ShopBought[fruitId] or 0
	end
	return math.max(0, inStock - bought)
end

local function percent(chance: number): string
	local pct = chance * 100
	if pct >= 1 then
		return string.format("%g%%", math.floor(pct * 100 + 0.5) / 100)
	end
	return string.format("%g%%", math.floor(pct * 1000 + 0.5) / 1000)
end

local function refreshCards()
	local cash = DataController.Get("Cash") or 0
	for index, fruit in Fruits.List do
		local card = cards[fruit.Id]
		if card then
			local left = remaining(fruit.Id)
			local inStock = left > 0
			card.Stock.Text = inStock and `x{left} Stock` or ""
			card.Cover.Visible = not inStock
			card.CoverText.Text = (state.Stock[fruit.Id] or 0) > 0 and "SOLD OUT" or "NO STOCK"
			UIKit.SetButtonColor(card.Buy, (inStock and cash >= fruit.SeedPrice) and C.Cash or SOLD_OUT)
			card.Frame.LayoutOrder = (inStock and 0 or 100) + index
		end
	end
end

-- Seed artwork: the uploaded image, or a rarity-tinted mystery seed drawn with UI.
local function seedArt(fruit: any, size: number, parent: Instance): GuiObject
	local image = SeedImages[fruit.Id]
	if image then
		local art = Instance.new("ImageLabel")
		art.BackgroundTransparency = 1
		art.Image = image
		art.ScaleType = Enum.ScaleType.Fit
		art.Size = UDim2.fromOffset(size, size)
		art.AnchorPoint = Vector2.new(0.5, 0.5)
		art.ZIndex = 3
		art.Parent = parent
		return art
	end
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(size, size)
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.ZIndex = 3
	holder.Parent = parent
	local seed = Instance.new("Frame")
	seed.AnchorPoint = Vector2.new(0.5, 0.5)
	seed.Position = UDim2.fromScale(0.5, 0.55)
	seed.Size = UDim2.fromScale(0.5, 0.68)
	seed.Rotation = 18
	seed.BackgroundColor3 = Color3.new(1, 1, 1)
	seed.ZIndex = 3
	UIKit.Corner(seed, size)
	UIKit.Stroke(seed, 4)
	UIKit.Glossy(seed, UIKit.RarityColor(fruit.Rarity))
	seed.Parent = holder
	local shine = Instance.new("Frame")
	shine.Position = UDim2.fromScale(0.2, 0.12)
	shine.Size = UDim2.fromScale(0.22, 0.3)
	shine.BackgroundColor3 = Color3.new(1, 1, 1)
	shine.BackgroundTransparency = 0.35
	shine.ZIndex = 4
	UIKit.Corner(shine, size)
	shine.Parent = seed
	local mark = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.58), Size = UDim2.fromScale(0.7, 0.4), Rotation = -18, Text = "?", ZIndex = 4, Parent = seed })
	UIKit.TextStroke(mark, 3)
	local sprout = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.58, 0.3), Size = UDim2.fromScale(0.34, 0.34), Text = "🌱", ZIndex = 5, Parent = holder })
	sprout.Rotation = 12
	return holder
end

local function buildCard(list: Instance, fruit: any)
	local rarityColor = UIKit.RarityColor(fruit.Rarity)
	local card = UIKit.Card({ Name = fruit.Id }, rarityColor)

	-- light "spotlight" behind the seed
	local glow = Instance.new("Frame")
	glow.AnchorPoint = Vector2.new(0.5, 0)
	glow.Position = UDim2.new(0.5, 0, 0, 34)
	glow.Size = UDim2.new(1, -20, 0, 150)
	glow.BackgroundColor3 = Color3.new(1, 1, 1)
	glow.BackgroundTransparency = 0.55
	glow.ZIndex = 2
	UIKit.Corner(glow, 14)
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0.85) })
	fade.Rotation = 90
	fade.Parent = glow
	glow.Parent = card

	local art = seedArt(fruit, 140, card)
	art.Position = UDim2.new(0.5, 0, 0, 108)

	-- rarity ribbon on top
	local ribbon = UIKit.Card({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 2), Size = UDim2.fromOffset(140, 28), ZIndex = 5 }, rarityColor)
	local ribbonText = UIKit.Label({ Size = UDim2.new(1, -10, 1, -4), Position = UDim2.fromOffset(5, 2), Text = fruit.Rarity:upper(), ZIndex = 6, Parent = ribbon })
	UIKit.TextStroke(ribbonText, 2.5)
	ribbon.Parent = card

	local stock = UIKit.Label({ Position = UDim2.fromOffset(10, 30), Size = UDim2.fromOffset(96, 24), Text = "", TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5 })
	UIKit.TextStroke(stock, 2.5)
	stock.Parent = card

	local name = UIKit.Label({ Position = UDim2.fromOffset(8, 186), Size = UDim2.new(1, -16, 0, 32), Text = `{(fruit.DisplayName:gsub(" Fruit$", ""))} Seed`, ZIndex = 3 })
	UIKit.TextStroke(name, 3)
	name.Parent = card
	local stats = UIKit.Label({ Position = UDim2.fromOffset(8, 218), Size = UDim2.new(1, -16, 0, 20), Text = `+{Format.Cash(fruit.CashPerSecond)}/s  \u{2022}  \u{23F3} {Format.Clock(fruit.GrowTime)}`, TextColor3 = Color3.fromHex("FFF6D8"), ZIndex = 3 })
	UIKit.TextStroke(stats, 2)
	stats.Parent = card

	local buy = UIKit.Button({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.new(1, -24, 0, 50), Text = Format.Cash(fruit.SeedPrice), ZIndex = 4 }, C.Cash, function()
		local ok, message = Net.Invoke("BuySeed", fruit.Id)
		HUDController.Toast(message, ok and C.Cash or C.Danger)
		if ok then
			Sounds.UI("Register")
		end
	end)
	buy.Parent = card

	-- greyed-out cover when there's no stock
	local cover = Instance.new("Frame")
	cover.Size = UDim2.fromScale(1, 1)
	cover.BackgroundColor3 = Color3.fromHex("2A2420")
	cover.BackgroundTransparency = 0.45
	cover.ZIndex = 7
	cover.Visible = false
	UIKit.Corner(cover, 14)
	local coverText = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.new(0.9, 0, 0, 40), Rotation = -10, Text = "NO STOCK", TextColor3 = C.Danger, ZIndex = 8, Parent = cover })
	UIKit.TextStroke(coverText, 3)
	cover.Parent = card

	local hover = Instance.new("UIScale")
	hover.Parent = card
	card.MouseEnter:Connect(function()
		TweenService:Create(hover, TweenInfo.new(0.12), { Scale = 1.03 }):Play()
	end)
	card.MouseLeave:Connect(function()
		TweenService:Create(hover, TweenInfo.new(0.12), { Scale = 1 }):Play()
	end)

	if UIKit.IsCompact() then
		-- phones: wide row card (seed on the left, info + price on the right), 2 per row
		glow.AnchorPoint = Vector2.new(0, 0.5)
		glow.Position = UDim2.new(0, 8, 0.5, 0)
		glow.Size = UDim2.fromOffset(116, 112)
		art.Size = UDim2.fromOffset(100, 100)
		art.Position = UDim2.new(0, 66, 0.5, 4)
		ribbon.Position = UDim2.new(0, 66, 0, 2)
		ribbon.Size = UDim2.fromOffset(108, 24)
		name.Position = UDim2.fromOffset(134, 12)
		name.Size = UDim2.new(1, -144, 0, 30)
		name.TextXAlignment = Enum.TextXAlignment.Left
		stats.Position = UDim2.fromOffset(134, 44)
		stats.Size = UDim2.new(1, -144, 0, 22)
		stats.TextXAlignment = Enum.TextXAlignment.Left
		stock.Position = UDim2.fromOffset(134, 84)
		buy.AnchorPoint = Vector2.new(1, 1)
		buy.Position = UDim2.new(1, -10, 1, -10)
		buy.Size = UDim2.fromOffset(130, 48)
	end

	card.Parent = list
	cards[fruit.Id] = { Frame = card, Stock = stock, Buy = buy, Icon = art, Cover = cover, CoverText = coverText }
end

local function buildWindow()
	window = UIKit.Window("Shop", "SEED SHOP", Vector2.new(860, 600))
	UIKit.Meadow(window.Header, 0.3, 11)
	local content = window.Content

	-- restock timer banner
	local timerBar = UIKit.Card({ Size = UDim2.new(1, 0, 0, 46) }, C.Gold)
	timerBar.Parent = content
	timerLabel = UIKit.Label({ Size = UDim2.new(1, -20, 1, -10), Position = UDim2.fromOffset(10, 5), Text = "New seeds in --:--" })
	UIKit.TextStroke(timerLabel, 3)
	timerLabel.Parent = timerBar
	local note = UIKit.Label({ Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 52), Text = "Same stock in every server \u{2022} rare seeds get announced when they appear!", TextColor3 = C.TextSoft, Parent = content })

	local listHolder = Instance.new("Frame")
	listHolder.Position = UDim2.fromOffset(0, 78)
	if UIKit.IsCompact() then
		note.Visible = false -- phones: more room for the list
		listHolder.Position = UDim2.fromOffset(0, 54)
	end
	listHolder.Size = UDim2.new(1, 0, 1, -52 - listHolder.Position.Y.Offset)
	listHolder.BackgroundTransparency = 1
	listHolder.Parent = content
	local list = UIKit.ScrollList(listHolder, 10)
	list:FindFirstChildOfClass("UIListLayout"):Destroy()
	local gridLayout = Instance.new("UIGridLayout")
	local compact = UIKit.IsCompact()
	gridLayout.CellSize = compact and UDim2.fromOffset(390, 124) or UDim2.fromOffset(250, 300)
	gridLayout.CellPadding = compact and UDim2.fromOffset(14, 16) or UDim2.fromOffset(14, 18)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	gridLayout.Parent = list
	local pad = list:FindFirstChildOfClass("UIPadding")
	if pad then
		pad.PaddingTop = UDim.new(0, 18) -- room for the rarity ribbons
	end
	for _, fruit in Fruits.List do
		buildCard(list, fruit)
	end

	local oddsLabel = UIKit.Label({
		Size = UDim2.new(1, 0, 0, 44),
		Position = UDim2.new(0, 0, 1, -46),
		TextWrapped = true,
		TextColor3 = C.TextSoft,
		Parent = content,
	})
	-- your real odds: base odds x Luck upgrade x 2x Luck pass (disclosed, as Roblox requires)
	local function refreshOdds()
		local data = DataController.Data
		local allowed = Players.LocalPlayer:GetAttribute("PaidRandomRestricted") == false
		local luck = data and Economy.LuckMultiplier(data, allowed) or 1
		local all = RNG.MutationOdds(luck)
		local odds = {}
		for _, entry in all do
			if entry.Id ~= "" then
				local def = Mutations.Get(entry.Id)
				table.insert(odds, `{def and def.DisplayName or entry.Id} {percent(entry.Chance)}`)
			end
		end
		local luckText = luck > 1 and ` (your luck x{math.floor(luck * 100 + 0.5) / 100})` or ""
		oddsLabel.Text = `\u{2728} Mutation chance when fruit ripens{luckText}: {table.concat(odds, " \u{2022} ")} \u{2022} None {percent(all[1].Chance)}`
	end
	refreshOdds()
	window.OnOpen = function()
		Sounds.UI("ShopBell", 0.45)
		refreshCards()
		refreshOdds()
	end
end

local function updateTimers()
	local left = state.EndsAt - Workspace:GetServerTimeNow()
	local clock = state.EndsAt > 0 and Format.Clock(left) or "--:--"
	if timerLabel then
		timerLabel.Text = `\u{23F0} New seeds in {clock}`
	end
	local hub = Workspace:FindFirstChild("Hub")
	local stall = hub and hub:FindFirstChild("SeedShop")
	local billboard = stall and stall:FindFirstChild("RestockTimer", true)
	local label = billboard and billboard:FindFirstChild("Text")
	if label and label:IsA("TextLabel") then
		label.Text = `New seeds in {clock}`
	end
end

local function applyState(newState: any, announce: boolean)
	local changed = newState.Window ~= state.Window
	state = newState
	refreshCards()
	updateTimers()
	if announce and changed then
		HUDController.Toast("\u{1F331} The Seed Shop restocked!", C.Gold)
	end
end

function ShopController.Open()
	UIKit.OpenWindow("Shop")
end

function ShopController.Init()
	buildWindow()
end

function ShopController.Start()
	Net.Listen("ShopSync", function(newState)
		applyState(newState, true)
	end)
	for _, key in { "Cash", "ShopBought", "ShopWindow" } do
		DataController.Observe(key, function()
			if UIKit.IsOpen("Shop") then
				refreshCards()
			end
		end)
	end
	task.spawn(function()
		local initial = Net.Invoke("GetShop")
		if type(initial) == "table" then
			applyState(initial, false)
		end
	end)
	-- Listen through ProximityPromptService so it works no matter when the stall streams in.
	game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt)
		if prompt.Name == "OpenShop" then
			ShopController.Open()
		end
	end)
	task.spawn(function()
		local player = game:GetService("Players").LocalPlayer
		while true do
			updateTimers()
			-- the shop only works at the stall: close it if the player walks away
			if UIKit.IsOpen("Shop") then
				local stall = Workspace:FindFirstChild("Hub") and Workspace.Hub:FindFirstChild("SeedShop") :: Model?
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if stall and root and (root.Position - stall:GetPivot().Position).Magnitude > 30 then
					UIKit.CloseWindow("Shop")
				end
			end
			task.wait(0.5)
		end
	end)
end

return ShopController
