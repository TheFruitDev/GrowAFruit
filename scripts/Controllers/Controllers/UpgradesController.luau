--!strict
-- Upgrades window (HUD "Upgrades" button). One row per upgrade in Config/Upgrades: level / cap,
-- what the next level does, and Buy / Max buttons. Prices and caps come from Shared.Economy,
-- the same math the server (UpgradeService) charges with. The Hover Speed row's bar doubles as
-- the hover speed control (pick any level you own).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Upgrades = require(Shared.Config.Upgrades)
local GameSettings = require(Shared.Config.GameSettings)
local Zones = require(Shared.Config.Zones)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local Sounds = require(script.Parent.Parent.ClientModules.Sounds)
local DataController = require(script.Parent.DataController)
local HUDController = require(script.Parent.HUDController)

local UpgradesController = {}

local C = UIKit.Colors
local window: UIKit.Window
local cashLabel: TextLabel
local rows: { [string]: any } = {}

local function short(n: number): string
	if n >= 1000 then
		return Format.Abbreviate(n)
	end
	return tostring(math.floor(n * 100 + 0.5) / 100)
end

-- What an upgrade does at a given level, e.g. "x4.33 damage".
local function effect(id: string, level: number): string
	if id == "Strength" then
		return `x{short(Economy.StatMultiplier(level))} damage`
	elseif id == "Health" then
		return `{Format.Abbreviate(Upgrades.HealthBase * Economy.StatMultiplier(level))} HP`
	elseif id == "Cash" then
		return `+{math.floor(level * Upgrades.CashPerLevel * 100 + 0.5)}% cash`
	elseif id == "Luck" then
		return `x{short(1 + level * Upgrades.LuckPerLevel)} mutation chance`
	elseif id == "PlantCap" then
		return `{GameSettings.StartingPlantCap + level * GameSettings.PlantCapPerExpansion} plants`
	elseif id == "Speed" then
		return `+{short(level * GameSettings.SpeedPerUpgrade)} speed`
	elseif id == "HoverSpeed" then
		return `{GameSettings.HoverFastSpeed + level * GameSettings.HoverSpeedPerUpgrade} hover speed`
	end
	return ""
end

local function buy(id: string, levels: number)
	local ok, message = Net.Invoke("BuyUpgrade", id, levels)
	HUDController.Toast(message, ok and C.Cash or C.Danger)
	if ok then
		Sounds.UI("Register")
	end
	if ok and rows[id] then
		UIKit.Pop(rows[id].Frame, 1.04)
	end
end

-- Hover Speed: its bar is also the hover speed control. The light part = levels you own, the
-- solid part + knob = the level you hover at (drag it, or -/+). Saved as data.HoverLevelPick.
local hoverPick = -1 -- local copy of data.HoverLevelPick (-1 = highest owned), updated instantly
local hoverSendToken = 0

local function hoverOwned(): number
	local data = DataController.Data
	return data and Economy.UpgradeLevel(data, "HoverSpeed") or 0
end

local function hoverLevel(): number
	local owned = hoverOwned()
	return hoverPick < 0 and owned or math.clamp(hoverPick, 0, owned)
end

local refreshHover: () -> () = function() end

local function setHoverLevel(level: number)
	local owned = hoverOwned()
	level = math.clamp(math.floor(level + 0.5), 0, owned)
	hoverPick = level >= owned and -1 or level
	refreshHover()
	hoverSendToken += 1
	local token = hoverSendToken
	task.delay(0.4, function()
		if token == hoverSendToken then
			Net.Send("SetHoverLevel", hoverPick)
		end
	end)
end

local function buildHoverControl(frame: Frame, bar: Frame, fill: Frame, color: Color3)
	-- owned levels: a lighter fill under the solid "using" fill
	fill.BackgroundColor3 = color:Lerp(Color3.new(1, 1, 1), 0.55)
	local using = Instance.new("Frame")
	using.Name = "Using"
	using.BackgroundColor3 = color
	using.BorderSizePixel = 0
	UIKit.Corner(using, 7)
	using.Parent = bar
	local knob = Instance.new("Frame")
	knob.Name = "Knob"
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Size = UDim2.fromOffset(22, 22)
	knob.BackgroundColor3 = Color3.fromHex("FFE066")
	knob.ZIndex = 3
	UIKit.Corner(knob, 11)
	UIKit.Stroke(knob, 2)
	knob.Parent = bar
	-- a taller invisible hit area so the thin bar is easy to grab
	local hit = Instance.new("TextButton")
	hit.Name = "Drag"
	hit.Text = ""
	hit.BackgroundTransparency = 1
	hit.AnchorPoint = Vector2.new(0, 0.5)
	hit.Position = UDim2.new(0, -8, 0.5, 0)
	hit.Size = UDim2.new(1, 16, 0, 34)
	hit.ZIndex = 4
	hit.Parent = bar
	local dragging = false
	local function fromX(x: number)
		local data = DataController.Data
		local cap = data and Economy.UpgradeCap(data, "HoverSpeed") or 1
		local alpha = math.clamp((x - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
		setHoverLevel(alpha * cap) -- clamped to what you own
	end
	hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			fromX(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			fromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	-- "Hovering at  [-] Lv 12 [+]  = 230 speed" under the bar
	local line = Instance.new("Frame")
	line.BackgroundTransparency = 1
	line.Position = UDim2.fromOffset(106, 116)
	line.Size = UDim2.new(1, -380, 0, 28)
	line.Parent = frame
	local label = UIKit.Label({ Size = UDim2.fromOffset(110, 28), Text = "Hovering at", TextColor3 = C.TextSoft, TextXAlignment = Enum.TextXAlignment.Left, Parent = line })
	label.TextScaled = false
	label.TextSize = 18
	local minus = UIKit.Button({ Position = UDim2.fromOffset(112, 0), Size = UDim2.fromOffset(30, 28), Text = "\u{2212}" }, color, function()
		setHoverLevel(hoverLevel() - 1)
	end)
	minus.Parent = line
	local value = UIKit.Label({ Position = UDim2.fromOffset(146, 0), Size = UDim2.fromOffset(70, 28), Text = "", Parent = line })
	UIKit.TextStroke(value, 2)
	local plus = UIKit.Button({ Position = UDim2.fromOffset(220, 0), Size = UDim2.fromOffset(30, 28), Text = "+" }, color, function()
		setHoverLevel(hoverLevel() + 1)
	end)
	plus.Parent = line
	local speed = UIKit.Label({ Position = UDim2.fromOffset(258, 0), Size = UDim2.new(1, -258, 0, 28), Text = "", TextColor3 = C.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = line })
	speed.TextScaled = false
	speed.TextSize = 18

	refreshHover = function()
		local data = DataController.Data
		if not data then
			return
		end
		local owned = hoverOwned()
		local cap = math.max(Economy.UpgradeCap(data, "HoverSpeed"), 1)
		local lv = hoverLevel()
		using.Size = UDim2.fromScale(math.clamp(lv / cap, 0, 1), 1)
		knob.Position = UDim2.fromScale(math.clamp(lv / cap, 0, 1), 0.5)
		value.Text = `Lv {lv}`
		speed.Text = `= {Economy.HoverSpeedAt(lv, true)} speed{lv < owned and `  (you own Lv {owned})` or ""}`
		UIKit.SetButtonColor(minus, lv > 0 and color or C.Muted)
		UIKit.SetButtonColor(plus, lv < owned and color or C.Muted)
	end
end

local function buildRow(order: number, def: any)
	local color = Color3.fromHex(def.Color)
	local isHover = def.Id == "HoverSpeed"
	local frame = UIKit.Card({ LayoutOrder = order, Size = UDim2.new(1, 0, 0, isHover and 150 or 112) }, C.Cream)

	local tile = Instance.new("Frame")
	tile.Position = UDim2.fromOffset(10, 14)
	tile.Size = UDim2.fromOffset(84, 84)
	tile.BackgroundColor3 = Color3.new(1, 1, 1)
	UIKit.Corner(tile, 14)
	UIKit.Stroke(tile, 3)
	UIKit.Glossy(tile, color)
	tile.Parent = frame
	UIKit.Label({ Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), Text = def.Icon, Parent = tile })

	local name = UIKit.Label({ Size = UDim2.new(1, -520, 0, 30), Position = UDim2.fromOffset(106, 8), Text = def.Name, TextXAlignment = Enum.TextXAlignment.Left, Parent = frame })
	UIKit.TextStroke(name, 2.5)
	local level = UIKit.Label({ Size = UDim2.new(0, 130, 0, 24), Position = UDim2.new(1, -404, 0, 11), TextXAlignment = Enum.TextXAlignment.Right, Parent = frame })
	UIKit.TextStroke(level, 2)
	local info = UIKit.Label({ Size = UDim2.new(1, -380, 0, 22), Position = UDim2.fromOffset(106, 40), TextColor3 = C.TextSoft, TextXAlignment = Enum.TextXAlignment.Left, Text = def.Description, Parent = frame })
	local change = UIKit.Label({ Size = UDim2.new(1, -380, 0, 24), Position = UDim2.fromOffset(106, 64), TextColor3 = C.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = frame })

	-- level / cap bar along the bottom
	local bar = Instance.new("Frame")
	bar.Position = UDim2.fromOffset(106, 94)
	bar.Size = UDim2.new(1, -380, 0, 10)
	bar.BackgroundColor3 = C.CreamDark
	UIKit.Corner(bar, 7)
	UIKit.Stroke(bar, 2)
	bar.Parent = frame
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	UIKit.Corner(fill, 7)
	fill.Parent = bar
	if isHover then
		bar.Size = UDim2.new(1, -380, 0, 14)
		buildHoverControl(frame, bar, fill, color)
	end

	local buyButton = UIKit.Button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -112, 0.5, 0), Size = UDim2.fromOffset(150, 62) }, C.Cash, function()
		buy(def.Id, 1)
	end)
	buyButton.Parent = frame
	local maxButton = UIKit.Button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(92, 62), Text = "MAX" }, C.Gold, function()
		buy(def.Id, Upgrades.MaxBuy)
	end)
	maxButton.Parent = frame

	frame.Parent = window.Content:FindFirstChild("List")
	rows[def.Id] = { Frame = frame, Level = level, Change = change, Fill = fill, Buy = buyButton, Max = maxButton, Info = info }
end

local function refresh()
	local data = DataController.Data
	if not data or not window then
		return
	end
	cashLabel.Text = `\u{1F4B5} {Format.Cash(data.Cash or 0)}`
	for _, def in Upgrades.List do
		local row = rows[def.Id]
		local lv = Economy.UpgradeLevel(data, def.Id)
		local cap = Economy.UpgradeCap(data, def.Id)
		local maxed = def.Cap.Max ~= nil and lv >= def.Cap.Max
		row.Level.Text = `Lv {lv}/{cap}`
		row.Fill.Size = UDim2.fromScale(math.clamp(lv / math.max(cap, 1), 0, 1), 1)
		if maxed then
			row.Change.Text = `{effect(def.Id, lv)}  \u{2022}  MAXED`
			row.Buy.Text = "MAXED"
			UIKit.SetButtonColor(row.Buy, C.Muted)
			row.Max.Visible = false
		elseif lv >= cap then
			row.Change.Text = `{effect(def.Id, lv)}  \u{2022}  \u{1F512} Zone {Zones.Cleared(data) + 1} boss raises the cap`
			row.Buy.Text = "\u{1F512} CAP"
			UIKit.SetButtonColor(row.Buy, C.Muted)
			row.Max.Visible = false
		else
			local price = Economy.UpgradeCost(def.Id, lv)
			row.Change.Text = `{effect(def.Id, lv)}  \u{27A1}  {effect(def.Id, lv + 1)}`
			row.Buy.Text = Format.Cash(price)
			UIKit.SetButtonColor(row.Buy, (data.Cash or 0) >= price and C.Cash or C.Muted)
			row.Max.Visible = true
		end
	end
	refreshHover()
end

function UpgradesController.Init()
	window = UIKit.Window("Upgrades", "\u{1F4AA} UPGRADES", Vector2.new(820, 560), Color3.fromHex("FF7A4D")) -- same golden arm as the HUD button
	cashLabel = UIKit.Label({ Size = UDim2.new(1, 0, 0, 34), TextColor3 = C.CashDark, Parent = window.Content })
	UIKit.TextStroke(cashLabel, 0)
	local list = UIKit.ScrollList(window.Content, 10)
	list.Name = "List"
	list.Position = UDim2.fromOffset(0, 40)
	list.Size = UDim2.new(1, 0, 1, -76)
	UIKit.Label({
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.new(0, 0, 1, -32),
		Text = "Beat zone bosses to raise the Strength, Health, Cash and Garden caps.",
		TextColor3 = C.TextSoft,
		Parent = window.Content,
	})
	for i, def in Upgrades.List do
		buildRow(i, def)
	end
	window.OnOpen = refresh
end

function UpgradesController.Start()
	DataController.Observe("HoverLevelPick", function(value)
		if typeof(value) == "number" and hoverSendToken == 0 then
			hoverPick = value -- the saved pick (until the player changes it here)
			refreshHover()
		end
	end)
	for _, key in { "Cash", "Upgrades", "Bosses", "Passes" } do
		DataController.Observe(key, function()
			if UIKit.IsOpen("Upgrades") then
				refresh()
			end
		end)
	end
end

return UpgradesController
