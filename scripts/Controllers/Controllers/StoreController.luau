--!strict
-- Robux store window. Grass banner (red basket + STORE, flowers and a little tree), then on the
-- dirt, top to bottom: Bundles (full-width packs, one under another: the Starter Pack for now),
-- Passes, Currency (cash packs, then pet tokens) and a Codes box.
-- Opened from the HUD Store button, the "+" next to cash, and the offer buttons.
-- Restricted items (cash packs, token packs, 2x Luck, Starter Pack) are hidden for players whose
-- PolicyService restricts paid random items (server sets PaidRandomRestricted).
-- Also adds the gold [VIP] chat tag for VIP pass owners.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage.Shared
local Monetization = require(Shared.Config.Monetization)
local Fruits = require(Shared.Config.Fruits)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local Sounds = require(script.Parent.Parent.ClientModules.Sounds)
local DataController = require(script.Parent.DataController)
local HUDController = require(script.Parent.HUDController)

local StoreController = {}

local C = UIKit.Colors
local player = Players.LocalPlayer
local GOLD = Color3.fromHex("FFC21A")
local OWNED = Color3.fromHex("39D353")

local window: UIKit.Window
local list: ScrollingFrame
local cashLabels: { [string]: TextLabel } = {}
local livePrices: { [string]: number } = {}

local function restricted(): boolean
	return player:GetAttribute("PaidRandomRestricted") ~= false
end

local function owns(key: string): boolean
	local data = DataController.Data
	return data ~= nil and Economy.HasPass(data, key)
end

local function priceText(item: any): string
	return `R$ {livePrices[item.Key] or item.Price}`
end

-- Ask Roblox for the real price once the item has an Id.
local function fetchPrice(item: any, infoType: Enum.InfoType, label: TextLabel)
	if item.Id == 0 or livePrices[item.Key] then
		return
	end
	task.spawn(function()
		local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, item.Id, infoType)
		if ok and info and info.PriceInRobux then
			livePrices[item.Key] = info.PriceInRobux
			if label.Parent then
				label.Text = priceText(item)
			end
		end
	end)
end

local function buy(kind: string, key: string)
	local ok, message = Net.Invoke("BuyItem", kind, key)
	if not ok and message and message ~= "" then
		HUDController.Toast(message, GOLD)
	end
end

-- Static icons everywhere; only featured packs (the Starter banner) animate.
-- def.Icon3D = model in Assets.Icons, def.Fruit = spinning fruit (featured only), else emoji.
local function icon(def: any, size: number, parent: Instance): GuiObject
	local fruit = def.Fruit and Fruits.Get(def.Fruit)
	local model = def.Icon3D and UIKit.ModelIcon(def.Icon3D, size)
	local obj: GuiObject
	if model then
		obj = model
	elseif fruit then
		obj = UIKit.FruitIcon(fruit, size)
		UIKit.Spin(obj, 0.8)
	else
		obj = UIKit.Label({ Size = UDim2.fromOffset(size, size), Text = def.Icon })
	end
	obj.AnchorPoint = Vector2.new(0.5, 0.5)
	obj.ZIndex = 3
	obj.Parent = parent
	return obj
end

local function priceButton(parent: Instance, item: any, kind: string, ownedNow: boolean): TextButton
	local button = UIKit.Button({
		Name = "Buy",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.new(1, -24, 0, 46),
		Text = ownedNow and "OWNED ✓" or priceText(item),
		ZIndex = 4,
		Parent = parent,
	}, ownedNow and OWNED or GOLD, function()
		if not ownedNow then
			buy(kind, item.Key)
		end
	end)
	if not ownedNow then
		UIKit.Shine(button, 3)
		fetchPrice(item, kind == "Pass" and Enum.InfoType.GamePass or Enum.InfoType.Product, button)
	end
	return button
end

local function header(text: string, order: number)
	local label = UIKit.Label({ LayoutOrder = order, Size = UDim2.new(1, 0, 0, 40), Text = text, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.Text })
	UIKit.TextStroke(label, 3)
	label.Parent = list
end

local function grid(order: number, cell: Vector2, rows: number): Frame
	local frame = Instance.new("Frame")
	frame.LayoutOrder = order
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, rows * (cell.Y + 12))
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(cell.X, cell.Y)
	layout.CellPadding = UDim2.fromOffset(12, 12)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = frame
	frame.Parent = list
	return frame
end

local function starterBanner(order: number)
	local product = Monetization.Product("Starter")
	if not product or restricted() or owns("Starter") then
		return
	end
	local banner = UIKit.Card({ LayoutOrder = order, Size = UDim2.new(1, 0, 0, 176) }, Color3.fromHex("FF4FA3"))
	UIKit.Rainbow(banner, 0.45)
	banner.Parent = list
	local dark = Instance.new("Frame")
	dark.Size = UDim2.new(1, -16, 1, -16)
	dark.Position = UDim2.fromOffset(8, 8)
	dark.BackgroundColor3 = Color3.new(1, 1, 1)
	dark.ZIndex = 2
	UIKit.Corner(dark, 10)
	UIKit.Gradient(dark, Color3.fromHex("5B1E6E"), Color3.fromHex("2A0E38"))
	dark.Parent = banner
	UIKit.Shine(dark, 3.5)

	local title = UIKit.Label({ Position = UDim2.fromOffset(18, 10), Size = UDim2.new(0.5, 0, 0, 48), Text = "🎁 STARTER PACK", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromHex("FFE066"), ZIndex = 3, Parent = dark })
	UIKit.TextStroke(title, 3)
	local sub = UIKit.Label({ Position = UDim2.fromOffset(20, 56), Size = UDim2.new(0.5, 0, 0, 22), Text = "One time only! The best way to start growing.", TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3, Parent = dark })
	UIKit.TextStroke(sub, 1.5)

	-- contents: 3 spinning seed fruits + cash
	local row = Instance.new("Frame")
	row.Position = UDim2.fromOffset(18, 84)
	row.Size = UDim2.new(0.62, 0, 0, 70)
	row.BackgroundTransparency = 1
	row.ZIndex = 3
	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.Padding = UDim.new(0, 10)
	rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rowLayout.Parent = row
	row.Parent = dark
	local function chip(text: string, fruitId: string?)
		local f = UIKit.Card({ Size = UDim2.fromOffset(84, 70), ZIndex = 3 }, fruitId and UIKit.RarityColor((Fruits.Get(fruitId) :: any).Rarity) or OWNED)
		f.Parent = row
		if fruitId then
			local i = icon({ Fruit = fruitId, Icon = "🌱" }, 56, f)
			i.Position = UDim2.new(0.5, 0, 0.42, 0)
		end
		local l = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -2), Size = UDim2.new(1, -6, 0, fruitId and 20 or 40), Text = text, ZIndex = 4, Parent = f })
		UIKit.TextStroke(l, 2)
	end
	chip(Format.Cash(Monetization.Starter.Cash))
	for fruitId, count in Monetization.Starter.Seeds do
		chip(`{count}x {(Fruits.Get(fruitId) :: any).DisplayName}`, fruitId)
	end

	local was = UIKit.Label({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -20, 0, 18), Size = UDim2.fromOffset(170, 30), RichText = true, Text = `<s>R$ {Monetization.Starter.WasPrice}</s>`, TextColor3 = Color3.fromHex("FF8080"), ZIndex = 3, Parent = dark })
	UIKit.TextStroke(was, 2)
	local sale = UIKit.Label({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -20, 0, 50), Size = UDim2.fromOffset(170, 26), Text = "75% OFF!", TextColor3 = Color3.fromHex("7CFF6B"), ZIndex = 3, Parent = dark })
	UIKit.TextStroke(sale, 2)
	local button = priceButton(dark, product, "Product", false)
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position = UDim2.new(1, -16, 1, -14)
	button.Size = UDim2.fromOffset(180, 60)

	local ribbon = UIKit.Card({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -40, 0, 6), Size = UDim2.fromOffset(120, 30), Rotation = 12, ZIndex = 6 }, C.Danger)
	UIKit.Label({ Size = UDim2.fromScale(1, 1), Text = "LIMITED", ZIndex = 7, Parent = ribbon })
	ribbon.Parent = banner
end

local function passCard(pass: Monetization.Pass, order: number, parent: Instance)
	local ownedNow = owns(pass.Key)
	local card = UIKit.Card({ LayoutOrder = order }, Color3.fromHex(pass.Color))
	card.Parent = parent
	UIKit.Shine(card, 5)
	local i = icon(pass, 100, card)
	i.Position = UDim2.new(0.5, 0, 0, 58)
	local name = UIKit.Label({ Position = UDim2.fromOffset(8, 104), Size = UDim2.new(1, -16, 0, 32), Text = pass.Name, ZIndex = 3, Parent = card })
	UIKit.TextStroke(name, 3)
	local desc = UIKit.Label({ Position = UDim2.fromOffset(10, 136), Size = UDim2.new(1, -20, 0, 44), Text = pass.Desc, TextWrapped = true, ZIndex = 3, Parent = card })
	UIKit.TextStroke(desc, 1.5)
	priceButton(card, pass, "Pass", ownedNow)
end

local function cashCard(product: Monetization.Product, order: number, parent: Instance)
	local card = UIKit.Card({ LayoutOrder = order }, Color3.fromHex(product.Color))
	card.Parent = parent
	UIKit.Shine(card, 5)
	local i = icon(product, 76, card)
	i.Position = UDim2.new(0.5, 0, 0, 48)
	local name = UIKit.Label({ Position = UDim2.fromOffset(6, 86), Size = UDim2.new(1, -12, 0, 24), Text = product.Name, ZIndex = 3, Parent = card })
	UIKit.TextStroke(name, 2.5)
	local amount = UIKit.Label({ Position = UDim2.fromOffset(6, 112), Size = UDim2.new(1, -12, 0, 34), Text = "", TextColor3 = Color3.fromHex("FFF27A"), ZIndex = 3, Parent = card })
	UIKit.TextStroke(amount, 3)
	if product.Kind == "Tokens" then
		amount.Text = `{product.Amount} tokens`
	else
		cashLabels[product.Key] = amount
	end
	priceButton(card, product, "Product", false)
end

local function refreshCash()
	local data = DataController.Data
	local rate = data and Economy.TotalCashRate(data) or 0
	for key, label in cashLabels do
		local product = Monetization.Product(key)
		if product and label.Parent then
			label.Text = Format.Cash(Monetization.PackCash(product, rate))
		end
	end
end

-- Codes box (codes live in Config/Monetization.Codes; added before launch).
local function codesBox(order: number)
	local card = UIKit.Card({ LayoutOrder = order, Size = UDim2.new(1, 0, 0, 84) }, C.Cream)
	card.Parent = list
	local holder = Instance.new("Frame")
	holder.Position = UDim2.fromOffset(14, 16)
	holder.Size = UDim2.new(1, -230, 0, 52)
	holder.BackgroundColor3 = C.CreamDark
	holder.ZIndex = 3
	UIKit.Corner(holder, 10)
	UIKit.Stroke(holder, 2.5)
	holder.Parent = card
	local box = Instance.new("TextBox")
	box.BackgroundTransparency = 1
	box.Position = UDim2.fromOffset(14, 6)
	box.Size = UDim2.new(1, -28, 1, -12)
	box.Font = UIKit.Font
	box.TextScaled = true
	box.TextColor3 = C.White
	box.PlaceholderText = "Enter a code..."
	box.PlaceholderColor3 = C.TextSoft
	box.Text = ""
	box.ClearTextOnFocus = false
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.ZIndex = 4
	box.Parent = holder
	UIKit.Button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(190, 56), Text = "REDEEM", ZIndex = 4, Parent = card }, C.Cash, function()
		if box.Text == "" then
			return
		end
		local ok, message = Net.Invoke("RedeemCode", box.Text)
		HUDController.Toast(message, ok and C.Cash or C.Danger)
		if ok then
			box.Text = ""
		end
	end)
end

local function rebuild()
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	table.clear(cashLabels)
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end
	-- Bundles: one full-width banner per pack (only the Starter Pack for now)
	if not restricted() and not owns("Starter") then
		header("\u{1F381} BUNDLES", nextOrder())
		starterBanner(nextOrder())
	end

	header("\u{2B50} PASSES", nextOrder())
	local passes = {}
	for _, pass in Monetization.Passes do
		if not (pass.Restricted and restricted()) then
			table.insert(passes, pass)
		end
	end
	local passGrid = grid(nextOrder(), Vector2.new(248, 246), math.ceil(#passes / 3))
	for i, pass in passes do
		passCard(pass, i, passGrid)
	end

	if not restricted() then
		header("\u{1F4B0} CURRENCY", nextOrder())
		for _, kind in { "Cash", "Tokens" } do
			local packs = {}
			for _, product in Monetization.Products do
				if product.Kind == kind then
					table.insert(packs, product)
				end
			end
			local packGrid = grid(nextOrder(), Vector2.new(184, 206), math.ceil(#packs / 4))
			for i, product in packs do
				cashCard(product, i, packGrid)
			end
		end
		refreshCash()
	end

	header("\u{1F3F7}\u{FE0F} CODES", nextOrder())
	codesBox(nextOrder())
end

-- Little red shopping basket for the banner.
local function basket(parent: Instance, x: number)
	local holder = Instance.new("Frame")
	holder.Position = UDim2.fromOffset(x, 8)
	holder.Size = UDim2.fromOffset(46, 46)
	holder.BackgroundTransparency = 1
	holder.ZIndex = 4
	holder.Parent = parent
	local handle = Instance.new("Frame")
	handle.AnchorPoint = Vector2.new(0.5, 0)
	handle.Position = UDim2.new(0.5, 0, 0, 2)
	handle.Size = UDim2.fromOffset(28, 30)
	handle.BackgroundTransparency = 1
	handle.ZIndex = 4
	UIKit.Corner(handle, 14)
	UIKit.Stroke(handle, 4, Color3.fromHex("8C8C8C"))
	handle.Parent = holder
	local body = Instance.new("Frame")
	body.AnchorPoint = Vector2.new(0.5, 1)
	body.Position = UDim2.new(0.5, 0, 1, -2)
	body.Size = UDim2.fromOffset(42, 24)
	body.BackgroundColor3 = Color3.fromHex("E8342E")
	body.ZIndex = 5
	UIKit.Corner(body, 6)
	UIKit.Stroke(body, 2.5)
	body.Parent = holder
	for i = 1, 3 do
		local slat = Instance.new("Frame")
		slat.Position = UDim2.new(i / 4, -1, 0, 4)
		slat.Size = UDim2.new(0, 3, 1, -8)
		slat.BackgroundColor3 = Color3.fromHex("A3201C")
		slat.BorderSizePixel = 0
		slat.ZIndex = 6
		slat.Parent = body
	end
end

function StoreController.Open()
	if not UIKit.IsOpen("Store") then
		UIKit.OpenWindow("Store")
	end
end

function StoreController.Init()
	window = UIKit.Window("Store", "STORE", Vector2.new(860, 560))
	-- banner: basket + STORE on the left, flowers and a tree across the grass
	basket(window.Header, 14)
	window.Title.Position = UDim2.fromOffset(68, 10)
	window.Title.Size = UDim2.fromOffset(160, 40)
	UIKit.Meadow(window.Header, 0.28, 7)
	list = UIKit.ScrollList(window.Content, 12)
	window.OnOpen = function()
		Sounds.UI("ShopBell", 0.45) -- the shop door bell
	end
	-- VIP chat tag
	TextChatService.OnIncomingMessage = function(message: TextChatMessage)
		local source = message.TextSource
		local sender = source and Players:GetPlayerByUserId(source.UserId)
		if sender and sender:GetAttribute("VIP") then
			local props = Instance.new("TextChatMessageProperties")
			props.PrefixText = `<font color="#FFC21A">[VIP]</font> {message.PrefixText}`
			return props
		end
		return nil
	end
end

function StoreController.Start()
	DataController.Observe("Passes", rebuild)
	DataController.Observe("Plants", refreshCash)
	player:GetAttributeChangedSignal("PaidRandomRestricted"):Connect(rebuild)
	rebuild()
end

return StoreController
