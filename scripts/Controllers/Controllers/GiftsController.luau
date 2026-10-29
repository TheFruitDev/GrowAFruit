--!strict
-- Playtime Gifts window (GIFTS button, top right): 8 cards in two rows. Each shows its reward and
-- a CLAIM button once you've played long enough this session, a countdown until then, or CLAIMED.
-- The server (GiftService) checks the time and pays; claims reset when you rejoin.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Gifts = require(Shared.Config.Gifts)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local HUDController = require(script.Parent.HUDController)

local GiftsController = {}

local C = UIKit.Colors
local player = Players.LocalPlayer
local window: UIKit.Window
local cards: { { Button: TextButton, State: string } } = {}

local function isClaimed(index: number): boolean
	local claimed = player:GetAttribute("GiftsClaimed") or 0
	return math.floor(claimed / 2 ^ (index - 1)) % 2 == 1
end

local function secondsLeft(index: number): number
	local start = player:GetAttribute("SessionStart") or Workspace:GetServerTimeNow()
	return start + Gifts.List[index].Minutes * 60 - Workspace:GetServerTimeNow()
end

local function refresh()
	for i, card in cards do
		local state, text, color
		if isClaimed(i) then
			state, text, color = "claimed", "CLAIMED", C.Muted
		else
			local left = secondsLeft(i)
			if left <= 0 then
				state, text, color = "ready", "CLAIM", C.Cash
			else
				state, text, color = "wait", Format.Clock(left), C.Muted
			end
		end
		card.Button.Text = text
		if card.State ~= state then
			card.State = state
			UIKit.SetButtonColor(card.Button, color)
		end
	end
end

local function build()
	local grid = Instance.new("Frame")
	grid.BackgroundTransparency = 1
	grid.Size = UDim2.fromScale(1, 1)
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.new(0.25, -12, 0.5, -10)
	layout.CellPadding = UDim2.fromOffset(12, 12)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = grid
	grid.Parent = window.Content
	for i, gift in Gifts.List do
		local card = UIKit.Card({ LayoutOrder = i }, gift.Rainbow and Color3.new(1, 1, 1) or C.Cream)
		if gift.Rainbow then
			UIKit.Rainbow(card, 0.55)
		end
		card.Parent = grid
		local title = UIKit.Label({ Size = UDim2.new(1, -12, 0, 30), Position = UDim2.fromOffset(6, 8), Text = gift.Name:upper(), ZIndex = 3, Parent = card })
		UIKit.TextStroke(title, 3)
		local icon = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.48), Size = UDim2.fromScale(0.6, 0.42), Text = gift.Icon, ZIndex = 3, Parent = card })
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 3
		stroke.Color = Color3.fromHex("1E1430")
		stroke.Parent = icon
		local timeLabel = UIKit.Label({ Size = UDim2.new(1, -12, 0, 18), Position = UDim2.new(0, 6, 1, -74), Text = `{gift.Minutes} min`, TextColor3 = C.TextSoft, ZIndex = 3, Parent = card })
		timeLabel.TextTransparency = 0.2
		local button = UIKit.Button({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(1, -20, 0, 46), Text = "", ZIndex = 4, Parent = card }, C.Muted, function()
			if isClaimed(i) or secondsLeft(i) > 0 then
				return
			end
			local ok, message = Net.Invoke("ClaimPlaytimeGift", i)
			HUDController.Toast(message, ok and C.Gold or C.Danger)
			if ok then
				UIKit.Pop(card, 1.1)
			end
			refresh()
		end)
		table.insert(cards, { Button = button, State = "" })
	end
end

function GiftsController.Init()
	window = UIKit.Window("Gifts", "\u{23F0} PLAYTIME GIFTS", Vector2.new(860, 560), Color3.fromHex("FF5A7A"))
	build()
	window.OnOpen = refresh
end

function GiftsController.Start()
	player:GetAttributeChangedSignal("GiftsClaimed"):Connect(refresh)
	task.spawn(function()
		while true do
			task.wait(1)
			if UIKit.IsOpen("Gifts") then
				refresh()
			end
		end
	end)
end

return GiftsController
