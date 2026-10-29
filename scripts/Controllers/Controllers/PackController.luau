--!strict
-- Gardening Pack opening on the client: a rolling strip of the pack's possible rewards (seed art /
-- fruit icons for seeds, the booster icon for boosters) that slows down and lands on what the
-- server rolled, with the odds of every reward shown under it. HotbarController calls Open().

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Packs = require(Shared.Config.Packs)
local Fruits = require(Shared.Config.Fruits)
local SeedImages = require(Shared.Config.SeedImages)
local Net = require(Shared.Net)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local Sounds = require(script.Parent.Parent.ClientModules.Sounds)
local HUDController = require(script.Parent.HUDController)

local PackController = {}

local C = UIKit.Colors
local screen: ScreenGui
local holder: Frame
local strip: Frame
local oddsLabel: TextLabel
local result: TextLabel
local busy = false

local function entryName(entry: any): string
	if entry.Kind == "Booster" then
		return Packs.BoosterById[entry.Id].Name
	end
	local fruit = Fruits.Get(entry.Id)
	return fruit and (fruit.DisplayName:gsub(" Fruit$", "")) .. " Seed" or entry.Id
end

local function entryColor(entry: any): Color3
	if entry.Kind == "Booster" then
		return Color3.fromHex(Packs.BoosterById[entry.Id].Color)
	end
	local fruit = Fruits.Get(entry.Id)
	return fruit and UIKit.RarityColor(fruit.Rarity) or C.Muted
end

local function entryIcon(entry: any, size: number): GuiObject
	if entry.Kind == "Booster" then
		return UIKit.Label({ Size = UDim2.fromOffset(size, size), Text = Packs.BoosterById[entry.Id].Icon })
	end
	local image = SeedImages[entry.Id]
	if image then
		local label = Instance.new("ImageLabel")
		label.BackgroundTransparency = 1
		label.Image = image
		label.ScaleType = Enum.ScaleType.Fit
		label.Size = UDim2.fromOffset(size, size)
		return label
	end
	return UIKit.FruitIcon(Fruits.Get(entry.Id), size) -- boss seeds: no seed art yet
end

local function card(entry: any, size: number, i: number): Frame
	local f = Instance.new("Frame")
	f.Name = tostring(i)
	f.Size = UDim2.fromOffset(size - 10, size - 10)
	f.Position = UDim2.fromOffset((i - 1) * size + 5, 5)
	f.BackgroundColor3 = entryColor(entry)
	UIKit.Corner(f, 12)
	UIKit.Stroke(f, 3)
	local icon = entryIcon(entry, size - 40)
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.new(0.5, 0, 0, 6)
	icon.Parent = f
	local label = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -3), Size = UDim2.new(1, -6, 0, 18), Text = entryName(entry), Parent = f })
	UIKit.TextStroke(label, 2)
	return f
end

-- Open one pack of zoneKey: ask the server, then roll to the result.
function PackController.Open(zoneKey: string)
	if busy then
		return
	end
	busy = true
	local ok, message, got = Net.Invoke("OpenPack", zoneKey)
	if not ok or type(got) ~= "table" then
		HUDController.Toast(message, C.Danger)
		busy = false
		return
	end
	local zoneId = tonumber(zoneKey) or 1
	local list = Packs.Table(zoneId)
	local odds = {}
	for _, entry in list do
		table.insert(odds, `{entryName(entry)} {math.round(entry.Chance * 1000) / 10}%`)
	end
	oddsLabel.Text = table.concat(odds, "  \u{2022}  ")
	for _, child in strip:GetChildren() do
		child:Destroy()
	end
	local CARD = 130
	local count = 40
	local landAt = count - 9
	local rng = Random.new()
	for i = 1, count do
		local entry = i == landAt and got or Packs.Roll(zoneId, rng)
		card(entry, CARD, i).Parent = strip
	end
	screen.Enabled = true
	UIKit.HideBars("pack", true)
	local width = screen.AbsoluteSize.X / math.max(UIKit.ScreenScale(), 0.01)
	strip.Position = UDim2.fromOffset(width / 2, 0)
	local tween = TweenService:Create(strip, TweenInfo.new(4, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(width / 2 - ((landAt - 1) * CARD + CARD / 2), 0) })
	tween:Play()
	tween.Completed:Wait()
	local winner = strip:FindFirstChild(tostring(landAt)) :: Frame?
	if winner then
		UIKit.Pop(winner, 1.25)
	end
	Sounds.UI("Coins", 0.5)
	result.Text = message
	result.TextColor3 = entryColor(got)
	result.Visible = true
	task.wait(2.2)
	result.Visible = false
	screen.Enabled = false
	UIKit.HideBars("pack", false)
	busy = false
end

function PackController.Init()
	screen = UIKit.Screen("PackRoll", 12)
	screen.Enabled = false
	local shade = Instance.new("Frame")
	shade.Size = UDim2.new(2, 0, 2, 0)
	shade.Position = UDim2.fromScale(-0.5, -0.5)
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BackgroundTransparency = 0.45
	shade.Parent = screen
	local title = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.5, -110), Size = UDim2.fromOffset(600, 50), Text = "\u{1F4E6} GARDENING PACK", Parent = screen })
	UIKit.TextStroke(title, 4)
	holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.new(1, 0, 0, 140)
	holder.BackgroundColor3 = UIKit.Colors.Dirt
	holder.BackgroundTransparency = 0.15
	holder.ClipsDescendants = true
	holder.Parent = screen
	strip = Instance.new("Frame")
	strip.BackgroundTransparency = 1
	strip.Size = UDim2.fromOffset(10, 140)
	strip.Parent = holder
	local pointer = Instance.new("Frame")
	pointer.AnchorPoint = Vector2.new(0.5, 0)
	pointer.Position = UDim2.fromScale(0.5, 0)
	pointer.Size = UDim2.new(0, 6, 1, 0)
	pointer.BackgroundColor3 = Color3.fromHex("FFF27A")
	pointer.ZIndex = 5
	pointer.Parent = holder
	oddsLabel = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 80), Size = UDim2.new(0.9, 0, 0, 24), Text = "", TextColor3 = Color3.fromHex("FFF4E0"), Parent = screen })
	UIKit.TextStroke(oddsLabel, 2)
	result = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.5, -76), Size = UDim2.fromOffset(700, 40), Text = "", Visible = false, Parent = screen })
	UIKit.TextStroke(result, 4)
end

function PackController.Start() end

return PackController
