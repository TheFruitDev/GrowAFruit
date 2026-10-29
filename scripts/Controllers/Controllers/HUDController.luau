--!strict
-- Main HUD (bright, simple style): cash bar bottom-left (+ cash/sec, "+" for cash packs), a grid
-- of flat icon buttons on the left (Store / Index / Pets / Upgrades / Gifts with its countdown;
-- quests open from the tracker), a studded teleport bar top center (Shop with restock timer + NEW
-- badge / Garden / Teleport = Zone Teleport pass), toasts, server-wide announcement banners and
-- the offline earnings popup. No pop-up offer buttons: Robux items live in the Store.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Economy = require(Shared.Economy)
local Fruits = require(Shared.Config.Fruits)
local Gifts = require(Shared.Config.Gifts)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local DataController = require(script.Parent.DataController)

local HUDController = {}

local C = UIKit.Colors

-- Side buttons (left, 2 per row) and the top teleport bar. Icons are plain bright pictures.
local SIDE_BUTTONS = {
	{ Id = "Store", Icon = "\u{1F48E}", Label = "Store" },
	{ Id = "Index", Icon = "\u{1F4D6}", Label = "Index" },
	{ Id = "Pets", Icon = "\u{1F43E}", Label = "Pets" },
	{ Id = "Upgrades", Icon = "\u{1F4AA}", Label = "Upgrades" },
	{ Id = "Gifts", Icon = "\u{1F381}", Label = "Gifts" }, -- label shows the next playtime gift's countdown
}
local TOP_BUTTONS = {
	{ Id = "Shop", Label = "Shop", Color = "FFC93C" },
	{ Id = "Garden", Label = "Garden", Color = "3FC8E8", Main = true },
	{ Id = "Teleport", Label = "Teleport", Color = "A97CFF" },
}
local SIDE_ICON = 74
local SIDE_SLOT = Vector2.new(92, 102)

local screen: ScreenGui
local toastHolder: Frame
local bannerHolder: Frame
local bannerQueue: { { text: string, color: Color3 } } = {}
local bannerBusy = false
local shopTimer: TextLabel? = nil
local shopBadge: Frame? = nil
local shopEndsAt = 0
local shopSeenWindow = -1

-- Toasts -------------------------------------------------------------------------

function HUDController.Toast(message: string, color: Color3?)
	local toast = UIKit.Card({ Size = UDim2.fromOffset(440, 48) }, color or C.Grass)
	local text = UIKit.Label({ Size = UDim2.new(1, -20, 1, -12), Position = UDim2.fromOffset(10, 6), Text = message, Parent = toast })
	UIKit.TextStroke(text, 2.5)
	toast.Parent = toastHolder
	UIKit.Pop(toast)
	task.delay(2.8, function()
		local fade = TweenInfo.new(0.3)
		TweenService:Create(toast :: Frame, fade, { BackgroundTransparency = 1 }):Play()
		for _, d in toast:GetDescendants() do
			if d:IsA("TextLabel") then
				TweenService:Create(d, fade, { TextTransparency = 1 }):Play()
			elseif d:IsA("UIStroke") then
				TweenService:Create(d, fade, { Transparency = 1 }):Play()
			end
		end
		task.wait(0.3)
		toast:Destroy()
	end)
end

-- Big server-wide banner (rare restock, rare grow). Queued so they never overlap.
local function showNextBanner()
	if bannerBusy or #bannerQueue == 0 then
		return
	end
	bannerBusy = true
	local item = table.remove(bannerQueue, 1)
	assert(item)
	local banner = UIKit.Card({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -90), Size = UDim2.fromOffset(780, 74) }, item.color)
	local stroke = banner:FindFirstChildOfClass("UIStroke") :: UIStroke
	stroke.Thickness = 5
	local label = UIKit.Label({ Size = UDim2.new(1, -30, 1, -14), Position = UDim2.fromOffset(15, 7), Text = item.text })
	UIKit.TextStroke(label, 3.5)
	label.Parent = banner
	banner.Parent = bannerHolder
	TweenService:Create(banner, TweenInfo.new(0.45, Enum.EasingStyle.Back), { Position = UDim2.new(0.5, 0, 0, 0) }):Play()
	-- pulse the outline
	local pulse = TweenService:Create(stroke, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Thickness = 7 })
	pulse:Play()
	task.delay(4.5, function()
		pulse:Cancel()
		TweenService:Create(banner, TweenInfo.new(0.35), { Position = UDim2.new(0.5, 0, 0, -100) }):Play()
		task.wait(0.4)
		banner:Destroy()
		bannerBusy = false
		showNextBanner()
	end)
end

function HUDController.Banner(text: string, color: Color3)
	table.insert(bannerQueue, { text = text, color = color })
	showNextBanner()
end

-- Cash counter ---------------------------------------------------------------------

local function buildCash()
	-- wide glossy bar, top center, with a big shiny coin and a "+" (cash packs) button
	local bar = Instance.new("Frame")
	bar.Name = "Cash"
	UIKit.WatchCompact(function(compact)
		if compact then
			bar.AnchorPoint = Vector2.new(0.5, 0)
			bar.Position = UDim2.new(0.5, 0, 0, 92) -- phones: under the top bar (the thumbstick owns the bottom-left)
		else
			bar.AnchorPoint = Vector2.new(0, 1)
			bar.Position = UDim2.new(0, 52, 1, -18)
		end
	end)
	bar.Size = UDim2.fromOffset(340, 64)
	bar.BackgroundColor3 = Color3.new(1, 1, 1)
	UIKit.Corner(bar, 32)
	UIKit.Stroke(bar, 4)
	UIKit.Gradient(bar, Color3.fromHex("2C2238"), Color3.fromHex("140F1C"))
	bar.Parent = screen
	UIKit.Shadow(bar, 5, 32)
	local rim = Instance.new("UIStroke")
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Color = Color3.fromHex("FFD34D")
	rim.Thickness = 2
	rim.Transparency = 0.2
	local rimHolder = Instance.new("Frame")
	rimHolder.Size = UDim2.new(1, -8, 1, -8)
	rimHolder.Position = UDim2.fromOffset(4, 4)
	rimHolder.BackgroundTransparency = 1
	UIKit.Corner(rimHolder, 28)
	rim.Parent = rimHolder
	rimHolder.Parent = bar

	local coin = Instance.new("Frame")
	coin.AnchorPoint = Vector2.new(0.5, 0.5)
	coin.Size = UDim2.fromOffset(78, 78)
	coin.Position = UDim2.new(0, 10, 0.5, 0)
	coin.BackgroundColor3 = Color3.new(1, 1, 1)
	coin.ZIndex = 3
	UIKit.Corner(coin, 39)
	UIKit.Stroke(coin, 4)
	UIKit.Gradient(coin, Color3.fromHex("FFE680"), Color3.fromHex("F2A000"))
	local inner = Instance.new("Frame")
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.Position = UDim2.fromScale(0.5, 0.5)
	inner.Size = UDim2.fromScale(0.72, 0.72)
	inner.BackgroundColor3 = Color3.new(1, 1, 1)
	inner.ZIndex = 3
	UIKit.Corner(inner, 30)
	UIKit.Gradient(inner, Color3.fromHex("F7B500"), Color3.fromHex("FFE066"))
	local innerStroke = Instance.new("UIStroke")
	innerStroke.Color = Color3.fromHex("C77800")
	innerStroke.Thickness = 2
	innerStroke.Parent = inner
	inner.Parent = coin
	local sign = UIKit.Label({ Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.08), Text = "$", ZIndex = 4, Parent = inner })
	UIKit.TextStroke(sign, 3)
	coin.Parent = bar
	UIKit.Shine(coin, 2.8)

	local amount = UIKit.Label({
		Name = "Amount",
		Size = UDim2.new(1, -110, 0, 38),
		Position = UDim2.fromOffset(56, 5),
		TextColor3 = Color3.fromHex("7CFF6B"),
		Text = "$0",
		ZIndex = 2,
	})
	UIKit.TextStroke(amount, 3)
	amount.Parent = bar

	local rate = UIKit.Label({
		Name = "Rate",
		Size = UDim2.new(1, -110, 0, 18),
		Position = UDim2.fromOffset(56, 42),
		TextColor3 = Color3.fromHex("FFE9A8"),
		Text = "+$0/s",
		ZIndex = 2,
	})
	UIKit.TextStroke(rate, 2)
	rate.Parent = bar

	local plus = UIKit.Button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -15, 0.5, 0), Size = UDim2.fromOffset(34, 34), Text = "+", ZIndex = 3, Parent = bar }, C.Cash, function()
		if not UIKit.IsOpen("Store") then
			UIKit.OpenWindow("Store")
		end
	end)
	UIKit.Corner(plus, 17)
	UIKit.Shine(bar, 4.5)

	local shown = Instance.new("NumberValue")
	shown.Changed:Connect(function(v)
		amount.Text = Format.Cash(v)
	end)
	local last: number? = nil
	DataController.Observe("Cash", function(cash: number)
		cash = cash or 0
		if last == nil then
			shown.Value = cash
		else
			TweenService:Create(shown, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { Value = cash }):Play()
			if cash > last then
				UIKit.Pop(coin, 1.25)
				UIKit.Pop(amount, 1.1)
			end
		end
		last = cash
	end)
	local function updateRate()
		local data = DataController.Data
		if data then
			rate.Text = `+{Format.Rate(Economy.TotalCashRate(data))}`
		end
	end
	DataController.Observe("Plants", updateRate)
	DataController.Observe("Passes", updateRate) -- 2x Cash
	DataController.Observe("Capsules", updateRate)
end

-- Menu buttons ---------------------------------------------------------------------------
-- Side buttons: big flat icons with an outlined label (no tiles), 2 per row on the left.
-- Top bar: bright studded teleport buttons (Shop / Garden / Hall).

local function onMenu(id: string)
	if id == "Garden" then
		Net.Send("GoToBase")
	elseif id == "Hall" then
		Net.Send("GoToHall")
		HUDController.Toast("\u{1F3C5} Press E at the board to claim achievements. Curator Goldie runs the Medal Shop!", UIKit.Colors.Gold)
	elseif id == "Shop" then
		shopSeenWindow = shopEndsAt
		if shopBadge then
			shopBadge.Visible = false
		end
		Net.Send("GoToShop") -- teleport to the stall; press E there to open it
		HUDController.Toast("\u{1F331} Press E at the counter to browse seeds!", UIKit.Colors.Gold)
	elseif id == "Index" or id == "Store" or id == "Upgrades" or id == "Quests" or id == "Gifts" or id == "Teleport" or id == "Pets" then
		UIKit.ToggleWindow(id)
	else
		HUDController.Toast(`{id} is coming soon!`)
	end
end

local function hoverScale(target: GuiObject, scale: UIScale, amount: number)
	target.MouseEnter:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Back), { Scale = amount }):Play()
	end)
	target.MouseLeave:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.15), { Scale = 1 }):Play()
	end)
end

local function sideButton(def: any, order: number, parent: Instance): (Frame, TextLabel)
	local slot = Instance.new("Frame")
	slot.Name = def.Id
	slot.LayoutOrder = order
	slot.Size = UDim2.fromOffset(SIDE_SLOT.X, SIDE_SLOT.Y)
	slot.BackgroundTransparency = 1
	slot.Parent = parent
	local button = Instance.new("TextButton")
	button.Name = "Button"
	button.AnchorPoint = Vector2.new(0.5, 0)
	button.Position = UDim2.fromScale(0.5, 0)
	button.Size = UDim2.fromOffset(SIDE_ICON, SIDE_ICON)
	button.BackgroundTransparency = 1
	button.Font = UIKit.Font
	button.TextScaled = true
	button.Text = def.Icon
	button.ZIndex = 2
	button.Parent = slot
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.fromHex("1E1430")
	stroke.Parent = button
	local label = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, SIDE_ICON - 4), Size = UDim2.new(1, 8, 0, 26), Text = def.Label, ZIndex = 3, Parent = slot })
	UIKit.TextStroke(label, 3.5)
	local scale = Instance.new("UIScale")
	scale.Parent = slot
	hoverScale(button, scale, 1.12)
	button.Activated:Connect(function()
		UIKit.Pop(slot, 0.85)
		onMenu(def.Id)
	end)
	return slot, label
end

-- Gifts side button: its label counts down to the next playtime gift, says CLAIM! (green, with a
-- "!" badge) when one is ready, and goes back to "Gifts" once they're all claimed.
local function watchGifts(slot: Frame, label: TextLabel)
	local badge = Instance.new("Frame")
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.new(1, -14, 0, 10)
	badge.Size = UDim2.fromOffset(28, 28)
	badge.BackgroundColor3 = Color3.new(1, 1, 1)
	badge.ZIndex = 6
	badge.Visible = false
	UIKit.Corner(badge, 14)
	UIKit.Stroke(badge, 2.5)
	UIKit.Glossy(badge, C.Danger)
	UIKit.Label({ Size = UDim2.fromScale(1, 1), Text = "!", ZIndex = 7, Parent = badge })
	badge.Parent = slot
	task.spawn(function()
		local player = Players.LocalPlayer
		while slot.Parent do
			-- time until the next unclaimed gift this session (SessionStart / GiftsClaimed from GiftService)
			local start = player:GetAttribute("SessionStart") or Workspace:GetServerTimeNow()
			local claimed = player:GetAttribute("GiftsClaimed") or 0
			local left: number? = nil
			for i, g in Gifts.List do
				if math.floor(claimed / 2 ^ (i - 1)) % 2 == 0 then
					local wait = start + g.Minutes * 60 - Workspace:GetServerTimeNow()
					left = left and math.min(left, wait) or wait
				end
			end
			local ready = left ~= nil and left <= 0
			label.Text = left == nil and "Gifts" or (ready and "CLAIM!" or Format.Clock(left :: number))
			label.TextColor3 = ready and Color3.fromHex("7CFF6B") or Color3.new(1, 1, 1)
			if ready and not badge.Visible then
				UIKit.Pop(slot, 1.2)
			end
			badge.Visible = ready
			task.wait(0.5)
		end
	end)
end

-- LEGO-style studs over a top-bar button.
local function studs(parent: GuiObject)
	local holder = Instance.new("Frame")
	holder.Name = "Studs"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.new(1, -8, 1, -12)
	holder.Position = UDim2.fromOffset(4, 3)
	holder.ClipsDescendants = true
	holder.ZIndex = 2
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(8, 8)
	grid.CellPadding = UDim2.fromOffset(5, 5)
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	grid.Parent = holder
	for _ = 1, 60 do
		local dot = Instance.new("Frame")
		dot.BackgroundColor3 = Color3.new(1, 1, 1)
		dot.BackgroundTransparency = 0.8
		dot.BorderSizePixel = 0
		dot.ZIndex = 2
		UIKit.Corner(dot, 4)
		dot.Parent = holder
	end
	holder.Parent = parent
end

local topSlots: { [string]: Frame } = {}

-- A top-bar button's slot frame (TutorialController hangs its pointer arrow under it).
function HUDController.TopButton(id: string): Frame?
	return topSlots[id]
end

local function topButton(def: any, order: number, parent: Instance)
	local color = Color3.fromHex(def.Color)
	local dark = color:Lerp(Color3.new(0, 0, 0), 0.45)
	local w, h = def.Main and 176 or 142, def.Main and 56 or 48
	local slot = Instance.new("Frame")
	slot.Name = def.Id
	slot.LayoutOrder = order
	slot.Size = UDim2.fromOffset(w, h + 26)
	slot.BackgroundTransparency = 1
	slot.Parent = parent
	topSlots[def.Id] = slot
	local button = Instance.new("TextButton")
	button.Name = "Button"
	button.Size = UDim2.fromOffset(w, h)
	button.BackgroundColor3 = color
	button.AutoButtonColor = false
	button.Text = ""
	button.Parent = slot
	UIKit.Corner(button, 8)
	local outline = Instance.new("UIStroke")
	outline.Thickness = 4
	outline.Color = dark
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Parent = button
	-- darker bottom lip for a chunky 3D look
	local lip = Instance.new("Frame")
	lip.AnchorPoint = Vector2.new(0, 1)
	lip.Position = UDim2.fromScale(0, 1)
	lip.Size = UDim2.new(1, 0, 0, 7)
	lip.BackgroundColor3 = color:Lerp(Color3.new(0, 0, 0), 0.22)
	lip.BorderSizePixel = 0
	lip.ZIndex = 2
	UIKit.Corner(lip, 6)
	lip.Parent = button
	studs(button)
	local label = UIKit.Label({ Size = UDim2.new(1, -16, 1, -14), Position = UDim2.fromOffset(8, 4), Text = def.Label, ZIndex = 4, Parent = button })
	UIKit.TextStroke(label, 3.5)
	local scale = Instance.new("UIScale")
	scale.Parent = slot
	hoverScale(button, scale, 1.07)
	button.Activated:Connect(function()
		UIKit.Pop(slot, 0.88)
		onMenu(def.Id)
	end)
	if def.Id == "Shop" then
		local timer = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, h + 2), Size = UDim2.fromOffset(110, 22), Text = "", ZIndex = 5, Parent = slot })
		UIKit.TextStroke(timer, 2.5)
		shopTimer = timer
		local badge = Instance.new("Frame")
		badge.AnchorPoint = Vector2.new(0.5, 0.5)
		badge.Position = UDim2.new(1, -4, 0, 2)
		badge.Size = UDim2.fromOffset(46, 24)
		badge.BackgroundColor3 = C.Danger
		badge.ZIndex = 6
		badge.Rotation = 12
		badge.Visible = false
		UIKit.Corner(badge, 12)
		UIKit.Stroke(badge, 2.5)
		UIKit.Label({ Size = UDim2.fromScale(1, 1), Text = "NEW", ZIndex = 7, Parent = badge })
		badge.Parent = slot
		shopBadge = badge
	end
end

local function buildSide()
	local grid = Instance.new("Frame")
	grid.Name = "LeftMenu"
	grid.AnchorPoint = Vector2.new(0, 0.5)
	UIKit.WatchCompact(function(compact)
		grid.Position = UDim2.new(0, 14, compact and 0.42 or 0.45, 0)
	end)
	grid.Size = UDim2.fromOffset(SIDE_SLOT.X * 2 + 10, math.ceil(#SIDE_BUTTONS / 2) * (SIDE_SLOT.Y + 8))
	grid.BackgroundTransparency = 1
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(SIDE_SLOT.X, SIDE_SLOT.Y)
	layout.CellPadding = UDim2.fromOffset(10, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid
	grid.Parent = screen
	for i, def in SIDE_BUTTONS do
		local slot, label = sideButton(def, i, grid)
		if def.Id == "Gifts" then
			watchGifts(slot, label)
		end
	end
end

local function buildTop()
	local bar = Instance.new("Frame")
	bar.Name = "TopBar"
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 0, 10)
	bar.Size = UDim2.fromOffset(520, 86)
	bar.BackgroundTransparency = 1
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 14)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = bar
	bar.Parent = screen
	for i, def in TOP_BUTTONS do
		topButton(def, i, bar)
	end
end


local function buildMenu()
	buildSide()
	buildTop()
	-- shop timer + NEW badge on every restock
	local function applyShop(state: any)
		if type(state) ~= "table" then
			return
		end
		local isNew = shopEndsAt ~= 0 and state.EndsAt ~= shopEndsAt
		shopEndsAt = state.EndsAt or 0
		if isNew and shopBadge and shopSeenWindow ~= shopEndsAt then
			shopBadge.Visible = true
			UIKit.Pop(shopBadge, 1.6)
		end
	end
	Net.Listen("ShopSync", applyShop)
	task.spawn(function()
		local ok, state = pcall(Net.Invoke, "GetShop")
		if ok then
			applyShop(state)
		end
	end)
	task.spawn(function()
		while true do
			if shopTimer then
				local left = math.max(0, shopEndsAt - Workspace:GetServerTimeNow())
				shopTimer.Text = shopEndsAt > 0 and Format.Clock(left) or "..."
			end
			task.wait(0.5)
		end
	end)
end

local function formatDuration(seconds: number): string
	local h = math.floor(seconds / 3600)
	local m = math.floor(seconds % 3600 / 60)
	if h > 0 then
		return `{h}h {m}m`
	end
	return `{math.max(m, 1)}m`
end

function HUDController.Init()
	screen = UIKit.Screen("HUD", 1)

	toastHolder = Instance.new("Frame")
	toastHolder.Name = "Toasts"
	toastHolder.AnchorPoint = Vector2.new(0.5, 1)
	toastHolder.Position = UDim2.new(0.5, 0, 1, -240) -- above the ability bar + equipped badge
	toastHolder.Size = UDim2.fromOffset(420, 300)
	toastHolder.BackgroundTransparency = 1
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.Parent = toastHolder
	toastHolder.Parent = screen

	bannerHolder = Instance.new("Frame")
	bannerHolder.Name = "Banners"
	bannerHolder.Size = UDim2.new(1, 0, 0, 100)
	UIKit.WatchCompact(function(compact)
		bannerHolder.Position = UDim2.fromOffset(0, compact and 164 or 96) -- under the top bar (phones: under the cash bar too)
	end)
	bannerHolder.BackgroundTransparency = 1
	bannerHolder.Parent = screen
end

function HUDController.Start()
	buildCash()
	buildMenu()
	Net.Listen("Notify", function(message: string, colorHex: string?)
		HUDController.Toast(message, colorHex and Color3.fromHex(colorHex) or nil)
	end)
	Net.Listen("Announce", function(message: string, colorHex: string)
		HUDController.Banner(message, Color3.fromHex(colorHex))
		-- also post it in chat so it isn't missed
		pcall(function()
			local channels = game:GetService("TextChatService"):FindFirstChild("TextChannels")
			local system = channels and channels:FindFirstChild("RBXSystem") :: TextChannel?
			if system then
				local safe = message:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
				system:DisplaySystemMessage(`<font color="#{colorHex}"><b>{safe}</b></font>`)
			end
		end)
	end)
	Net.Listen("OfflineEarnings", function(amount: number, seconds: number)
		UIKit.Alert("Welcome back!", `While you were away ({formatDuration(seconds)}) your income capsules earned {Format.Cash(amount)}. It's already in your cash!`, C.Cash)
	end)
end

return HUDController
