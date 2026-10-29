--!strict
-- Achievements window (Achievements board) and Medal Shop window (Curator Goldie). Both open
-- from their prompts on the back plaza behind the seed shop (QuestController routes them).
-- Also: a toast when a new achievement becomes claimable, a "!" over the board while something
-- is waiting, and a 2x Cash potion timer chip while a potion is active.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Achievements = require(Shared.Config.Achievements)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local Sounds = require(script.Parent.Parent.ClientModules.Sounds)
local DataController = require(script.Parent.DataController)
local HUDController = require(script.Parent.HUDController)

local AchievementsController = {}

local C = UIKit.Colors
local MEDAL = "\u{1F3C5}"
local player = Players.LocalPlayer
local achievementsWindow: UIKit.Window
local shopWindow: UIKit.Window
local achievementsList: ScrollingFrame
local shopList: ScrollingFrame
local medalLabels: { TextLabel } = {}
local lastClaimable = -1
local potionChip: TextLabel

local function act(action: string, id: string)
	local ok, message = Net.Invoke("AchievementAction", action, id)
	HUDController.Toast(message, ok and C.Gold or C.Danger)
	if ok and action == "Buy" then
		Sounds.UI("Register")
	end
end

local function clear(list: Instance)
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function goalText(def: any, goal: number): string
	if goal == 1 and def.TextOne then
		return def.TextOne
	end
	local value = goal >= 10000 and Format.Abbreviate(goal) or Format.Commas(goal)
	return (def.Text:gsub("%%s", value))
end

-- Achievements -----------------------------------------------------------------------------

local function achievementRow(order: number, def: any, data: any)
	local claimed = Achievements.Claimed(def, data)
	local claimable = Achievements.Claimable(def, data)
	local maxed = claimed >= #def.Goals
	local hidden = def.Secret and claimed == 0 and not claimable
	local tier = math.min(claimed + 1, #def.Goals)
	local goal = def.Goals[tier]
	local value = Achievements.Value(def, data)
	local tierColor = Color3.fromHex(Achievements.TierColors[maxed and #def.Goals or tier] or "FFC21A")

	local frame = UIKit.Card({ LayoutOrder = order, Size = UDim2.new(1, 0, 0, 96) }, claimable and C.GrassBottom or C.Cream)
	local tile = Instance.new("Frame")
	tile.Position = UDim2.fromOffset(10, 10)
	tile.Size = UDim2.fromOffset(76, 76)
	tile.BackgroundColor3 = Color3.new(1, 1, 1)
	UIKit.Corner(tile, 14)
	UIKit.Stroke(tile, 3)
	UIKit.Glossy(tile, hidden and C.Muted or tierColor)
	tile.Parent = frame
	UIKit.Label({ Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), Text = hidden and "?" or def.Icon, Parent = tile })

	local tierText = #def.Goals > 1 and `  {Achievements.TierNames[maxed and #def.Goals or tier]}` or ""
	local name = UIKit.Label({ Size = UDim2.new(1, -300, 0, 28), Position = UDim2.fromOffset(98, 8), Text = hidden and "??? (secret)" or def.Name .. tierText, TextXAlignment = Enum.TextXAlignment.Left, Parent = frame })
	UIKit.TextStroke(name, 2.5)
	UIKit.Label({ Size = UDim2.new(1, -300, 0, 22), Position = UDim2.fromOffset(98, 38), Text = hidden and "Keep playing to discover it!" or (maxed and "Completed! \u{2B50}" or goalText(def, goal)), TextColor3 = C.TextSoft, TextXAlignment = Enum.TextXAlignment.Left, Parent = frame })
	if not hidden then
		local bar = Instance.new("Frame")
		bar.Position = UDim2.fromOffset(98, 66)
		bar.Size = UDim2.new(1, -420, 0, 16)
		bar.BackgroundColor3 = C.CreamDark
		UIKit.Corner(bar, 8)
		UIKit.Stroke(bar, 2)
		bar.Parent = frame
		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(maxed and 1 or math.clamp(value / goal, 0, 1), 1)
		fill.BackgroundColor3 = tierColor
		fill.BorderSizePixel = 0
		UIKit.Corner(fill, 8)
		fill.Parent = bar
		local shown = goal >= 10000 and `{Format.Abbreviate(math.min(value, goal))}/{Format.Abbreviate(goal)}` or `{math.min(value, goal)}/{goal}`
		UIKit.Label({ Size = UDim2.new(0, 110, 0, 18), Position = UDim2.new(1, -316, 0, 65), Text = maxed and "MAX" or shown, TextColor3 = C.Text, Parent = frame })
	end
	local button
	if claimable then
		button = UIKit.Button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(180, 58), Text = `CLAIM {MEDAL}{def.Medals[claimable]}` }, C.Gold, function()
			act("Claim", def.Id)
		end)
	elseif maxed then
		button = UIKit.Button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(180, 58), Text = "DONE" }, C.Muted)
	else
		button = UIKit.Label({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(180, 40), Text = hidden and "" or `{MEDAL} {def.Medals[tier]}`, TextColor3 = C.Text })
	end
	button.Parent = frame
	frame.Parent = achievementsList
end

local function refreshAchievements()
	if not achievementsWindow or not UIKit.IsOpen("Achievements") then
		return
	end
	clear(achievementsList)
	local data = DataController.Data
	if not data then
		return
	end
	-- claimable first, then in progress, then finished
	local rows = {}
	for i, def in Achievements.List do
		local rank = Achievements.Claimable(def, data) and 0 or (Achievements.Claimed(def, data) >= #def.Goals and 2 or 1)
		table.insert(rows, { Def = def, Rank = rank, Index = i })
	end
	table.sort(rows, function(a, b)
		if a.Rank ~= b.Rank then
			return a.Rank < b.Rank
		end
		return a.Index < b.Index
	end)
	for i, row in rows do
		achievementRow(i, row.Def, data)
	end
end

-- Medal Shop -------------------------------------------------------------------------------

local function shopRow(order: number, item: any, data: any)
	local owned = Achievements.Owned(data, item.Id)
	local locked = false
	local note = item.Text
	if item.Requires then
		local def = Achievements.Get(item.Requires.Id)
		if def and Achievements.Claimed(def, data) < item.Requires.Tier then
			locked = true
			local tierText = #def.Goals > 1 and ` {Achievements.TierNames[item.Requires.Tier]}` or ""
			note = `\u{1F512} Needs the {def.Name}{tierText} achievement`
		end
	end
	local passOwned = item.Kind == "BattleSlot" and Economy.HasPass(data, "BattleSlot2")
	local soldOut = (item.Max ~= nil and owned >= item.Max) or passOwned
	local frame = UIKit.Card({ LayoutOrder = order, Size = UDim2.new(1, 0, 0, 90) }, C.Cream)
	local tile = Instance.new("Frame")
	tile.Position = UDim2.fromOffset(10, 9)
	tile.Size = UDim2.fromOffset(72, 72)
	tile.BackgroundColor3 = Color3.new(1, 1, 1)
	UIKit.Corner(tile, 14)
	UIKit.Stroke(tile, 3)
	UIKit.Glossy(tile, item.Kind == "Title" and Color3.fromHex("A259FF") or C.Gold)
	tile.Parent = frame
	UIKit.Label({ Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), Text = item.Icon, Parent = tile })
	local maxText = item.Max and item.Max > 1 and `  ({owned}/{item.Max})` or ""
	local name = UIKit.Label({ Size = UDim2.new(1, -310, 0, 28), Position = UDim2.fromOffset(94, 12), Text = item.Name .. maxText, TextXAlignment = Enum.TextXAlignment.Left, Parent = frame })
	UIKit.TextStroke(name, 2.5)
	UIKit.Label({ Size = UDim2.new(1, -310, 0, 22), Position = UDim2.fromOffset(94, 46), Text = passOwned and "You own this from the Robux pass." or note, TextColor3 = C.TextSoft, TextXAlignment = Enum.TextXAlignment.Left, Parent = frame })
	local button
	if item.Kind == "Title" and owned > 0 then
		local wearing = data.Title == item.Title
		button = UIKit.Button({ Text = wearing and "UNEQUIP" or "EQUIP" }, wearing and C.Muted or C.Sky, function()
			act("Title", wearing and "" or item.Id)
		end)
	elseif soldOut then
		button = UIKit.Button({ Text = "OWNED" }, C.Muted)
	elseif locked then
		button = UIKit.Button({ Text = `\u{1F512} {item.Price}` }, C.Muted)
	else
		local affordable = (data.Medals or 0) >= item.Price
		button = UIKit.Button({ Text = `{MEDAL} {item.Price}` }, affordable and C.Gold or C.Muted, function()
			act("Buy", item.Id)
		end)
	end
	button.AnchorPoint = Vector2.new(1, 0.5)
	button.Position = UDim2.new(1, -12, 0.5, 0)
	button.Size = UDim2.fromOffset(170, 56)
	button.Parent = frame
	frame.Parent = shopList
end

local function refreshShop()
	if not shopWindow or not UIKit.IsOpen("MedalShop") then
		return
	end
	clear(shopList)
	local data = DataController.Data
	if not data then
		return
	end
	for i, item in Achievements.Shop do
		shopRow(i, item, data)
	end
end

-- Medal counters, toast, board marker, potion chip ------------------------------------------

local function refreshCounters()
	local data = DataController.Data
	local medals = data and data.Medals or 0
	for _, label in medalLabels do
		label.Text = `{MEDAL} {Format.Commas(medals)} Medals`
	end
	if not data then
		return
	end
	local claimable = Achievements.ClaimableCount(data)
	if lastClaimable >= 0 and claimable > lastClaimable then
		HUDController.Toast(`{MEDAL} Achievement unlocked! Claim it at the Achievements board behind the seed shop.`, C.Gold)
	elseif lastClaimable < 0 and claimable > 0 then
		task.delay(8, function()
			HUDController.Toast(`{MEDAL} You have {claimable} achievement{claimable == 1 and "" or "s"} to claim at the Achievements board!`, C.Gold)
		end)
	end
	lastClaimable = claimable
	-- "!" over the achievements board while something is waiting
	local town = Workspace:FindFirstChild("Hub") and Workspace.Hub:FindFirstChild("Town")
	local boardModel = town and town:FindFirstChild("AchievementBoard") :: Model?
	local board = boardModel and boardModel.PrimaryPart
	if board then
		local marker = board:FindFirstChild("ClaimMarker") :: BillboardGui?
		if not marker then
			local b = Instance.new("BillboardGui")
			b.Name = "ClaimMarker"
			b.Size = UDim2.fromOffset(60, 70)
			b.StudsOffset = Vector3.new(0, 10, 0)
			b.AlwaysOnTop = true
			b.MaxDistance = 400
			b.LightInfluence = 0
			local label = UIKit.Label({ Size = UDim2.fromScale(1, 1), Text = "!", TextColor3 = C.Gold, Parent = b })
			UIKit.TextStroke(label, 4)
			b.Parent = board
			marker = b
		end
		(marker :: BillboardGui).Enabled = claimable > 0
	end
end

local function refreshPotion()
	local data = DataController.Data
	local left = data and (data.PotionUntil or 0) - Workspace:GetServerTimeNow() or 0
	potionChip.Visible = left > 0
	if left > 0 then
		potionChip.Text = `\u{1F9EA} 2x Cash {Format.Clock(left)}`
	end
end

local function header(window: UIKit.Window): TextLabel
	local label = UIKit.Label({ Size = UDim2.new(1, 0, 0, 34), TextColor3 = C.Text, Parent = window.Content })
	table.insert(medalLabels, label)
	return label
end

-- Lifecycle -----------------------------------------------------------------------------------

function AchievementsController.Init()
	achievementsWindow = UIKit.Window("Achievements", "\u{1F3C5} ACHIEVEMENTS", Vector2.new(860, 580), Color3.fromHex("FFC21A"))
	header(achievementsWindow)
	achievementsList = UIKit.ScrollList(achievementsWindow.Content, 10)
	achievementsList.Position = UDim2.fromOffset(0, 40)
	achievementsList.Size = UDim2.new(1, 0, 1, -40)
	achievementsWindow.OnOpen = function()
		refreshCounters()
		refreshAchievements()
	end

	shopWindow = UIKit.Window("MedalShop", "\u{1F3C5} MEDAL SHOP", Vector2.new(820, 560), Color3.fromHex("FFC21A"))
	header(shopWindow)
	shopList = UIKit.ScrollList(shopWindow.Content, 10)
	shopList.Position = UDim2.fromOffset(0, 40)
	shopList.Size = UDim2.new(1, 0, 1, -76)
	UIKit.Label({ Size = UDim2.new(1, 0, 0, 30), Position = UDim2.new(0, 0, 1, -32), Text = "Medals come only from achievements. Claim them at the board!", TextColor3 = C.TextSoft, Parent = shopWindow.Content })
	shopWindow.OnOpen = function()
		refreshCounters()
		refreshShop()
	end

	local screen = UIKit.Screen("PotionTimer", 2)
	potionChip = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 150), Size = UDim2.fromOffset(220, 30), TextColor3 = C.Gold, Visible = false, Parent = screen })
	UIKit.TextStroke(potionChip, 2.5)
end

function AchievementsController.Start()
	local function refreshAll()
		refreshCounters()
		refreshAchievements()
		refreshShop()
	end
	for _, key in { "Stats", "Achievements", "Medals", "MedalShop", "Title", "Bosses", "Index", "Chests", "Absorbed", "Upgrades", "Passes" } do
		DataController.Observe(key, refreshAll)
	end
	task.spawn(function()
		while true do
			task.wait(1)
			refreshPotion()
		end
	end)
end

return AchievementsController
