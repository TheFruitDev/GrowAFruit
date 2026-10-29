--!strict
-- Witch Hazel on the client (Config/Witch):
--   * "Witch's Gift" window: pick the permanent perk when handing in her Venom quest (opened by
--     QuestController after her claim lines).
--   * Timers for the potions you're drinking, under the top bar. Potions themselves live in the
--     backpack/hotbar (HotbarController: select one, then Drink).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Witch = require(Shared.Config.Witch)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local DataController = require(script.Parent.DataController)
local HUDController = require(script.Parent.HUDController)

local WitchController = {}

local C = UIKit.Colors
local timers: Frame
local chips: { [string]: TextLabel } = {}

local function pick(perk: Witch.Perk)
	local bonus = math.round(Witch.PerkBonus * 100)
	UIKit.Confirm(`Take +{bonus}% {perk.Name} forever? You can't change it later!`, "Yes!", function()
		local ok, message = Net.Invoke("WitchAction", "ClaimPerk", perk.Id)
		HUDController.Toast(message, ok and C.Cash or C.Danger)
		if ok then
			UIKit.CloseWindow("WitchPerk")
		end
	end)
end

local function refreshTimers()
	local data = DataController.Data
	local times = data and data.PotionTime or {}
	for _, potion in Witch.Potions do
		local left = times[potion.Id] or 0
		local chip = chips[potion.Id]
		chip.Visible = left > 0
		if left > 0 then
			chip.Text = `{potion.Icon} +{math.round(potion.Boost * 100)}% {potion.Stat} {Format.Clock(left)}`
		end
	end
end

function WitchController.Init()
	local window = UIKit.Window("WitchPerk", "\u{2728} WITCH'S GIFT", Vector2.new(720, 400), Color3.fromHex("6BD13A"))
	local info = UIKit.Label({ Size = UDim2.new(1, 0, 0, 34), Text = `Pick one. It lasts forever!`, TextColor3 = C.Text, Parent = window.Content })
	info.LayoutOrder = 0
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Position = UDim2.fromOffset(0, 44)
	row.Size = UDim2.new(1, 0, 1, -44)
	row.Parent = window.Content
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.new(1 / 3, -12, 1, 0)
	layout.CellPadding = UDim2.fromOffset(12, 0)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row
	for i, perk in Witch.Perks do
		local card = UIKit.Card({ LayoutOrder = i }, Color3.fromHex(perk.Color))
		local icon = UIKit.Label({ Size = UDim2.new(1, 0, 0, 80), Position = UDim2.fromOffset(0, 14), Text = perk.Icon, Parent = card })
		icon.ZIndex = 3
		local name = UIKit.Label({ Size = UDim2.new(1, -12, 0, 40), Position = UDim2.fromOffset(6, 104), Text = `+{math.round(Witch.PerkBonus * 100)}% {perk.Name}`, ZIndex = 3, Parent = card })
		UIKit.TextStroke(name, 3)
		local button = UIKit.Button({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.new(1, -28, 0, 52), Text = "PICK", ZIndex = 4 }, C.Cash, function()
			pick(perk)
		end)
		button.Parent = card
		card.Parent = row
	end

	-- running potions, stacked under the 2x Cash potion timer
	local screen = UIKit.Screen("WitchPotions", 2)
	timers = Instance.new("Frame")
	timers.AnchorPoint = Vector2.new(0.5, 0)
	timers.Position = UDim2.new(0.5, 0, 0, 182)
	timers.Size = UDim2.fromOffset(300, 100)
	timers.BackgroundTransparency = 1
	timers.Parent = screen
	local list = Instance.new("UIListLayout")
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = timers
	for i, potion in Witch.Potions do
		local chip = UIKit.Label({ LayoutOrder = i, Size = UDim2.fromOffset(300, 28), TextColor3 = Color3.fromHex(potion.Color), Visible = false, Parent = timers })
		UIKit.TextStroke(chip, 2.5)
		chips[potion.Id] = chip
	end
end

function WitchController.Start()
	DataController.Observe("PotionTime", refreshTimers)
	refreshTimers()
end

return WitchController
