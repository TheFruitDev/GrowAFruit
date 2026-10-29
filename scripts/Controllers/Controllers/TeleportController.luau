--!strict
-- Teleport window (top-bar "Teleport" button), powered by the Zone Teleport game pass. Lists every
-- zone: cleared zones teleport you to their start, uncleared ones are locked. Without the pass,
-- the window shows what it does and a buy button.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local World = require(Shared.Config.World)
local Monetization = require(Shared.Config.Monetization)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local DataController = require(script.Parent.DataController)
local HUDController = require(script.Parent.HUDController)

local TeleportController = {}

local C = UIKit.Colors
local window: UIKit.Window
local grid: Frame
local passBar: Frame

local function clear()
	for _, child in grid:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function refresh()
	if not window or not UIKit.IsOpen("Teleport") then
		return
	end
	clear()
	local data = DataController.Data
	if not data then
		return
	end
	local owned = Economy.HasPass(data, "Teleport")
	passBar.Visible = not owned
	grid.Position = UDim2.fromOffset(0, owned and 0 or 84)
	grid.Size = UDim2.new(1, 0, 1, owned and 0 or -84)
	for i, zone in World.Zones do
		local cleared = data.Bosses and (data.Bosses[tostring(zone.Id)] or 0) > 0
		local card = UIKit.Card({ LayoutOrder = i }, cleared and zone.Color or C.Muted)
		card.Parent = grid
		local num = UIKit.Label({ Size = UDim2.new(1, -12, 0, 22), Position = UDim2.fromOffset(6, 8), Text = `ZONE {zone.Id}`, ZIndex = 3, Parent = card })
		UIKit.TextStroke(num, 2.5)
		local name = UIKit.Label({ Size = UDim2.new(1, -12, 0, 40), Position = UDim2.fromOffset(6, 32), Text = zone.Name, TextWrapped = true, ZIndex = 3, Parent = card })
		UIKit.TextStroke(name, 3)
		local text, color = "\u{1F512} Beat the boss", C.Muted
		if cleared then
			text, color = owned and "GO" or "\u{1F512} Pass", owned and C.Cash or C.Muted
		end
		UIKit.Button({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(1, -16, 0, 42), Text = text, ZIndex = 4, Parent = card }, color, function()
			if not cleared then
				HUDController.Toast(`Beat the {zone.Name} boss to unlock its teleport.`, C.Danger)
				return
			end
			if not owned then
				UIKit.OpenWindow("Store")
				return
			end
			local ok, message = Net.Invoke("TeleportZone", zone.Id)
			HUDController.Toast(message, ok and C.Sky or C.Danger)
			if ok then
				UIKit.CloseWindow("Teleport")
			end
		end)
	end
end

function TeleportController.Init()
	window = UIKit.Window("Teleport", "\u{1F300} TELEPORT", Vector2.new(820, 520), Color3.fromHex("A97CFF"))
	-- "get the pass" bar (hidden once owned)
	local pass = Monetization.Pass("Teleport")
	passBar = UIKit.Card({ Size = UDim2.new(1, 0, 0, 74) }, Color3.fromHex("3FA7FF"))
	passBar.Parent = window.Content
	local info = UIKit.Label({ Size = UDim2.new(1, -210, 1, -16), Position = UDim2.fromOffset(14, 8), Text = "Zone Teleport pass: jump straight to any zone whose boss you've beaten!", TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3, Parent = passBar })
	UIKit.TextStroke(info, 2.5)
	UIKit.Button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(180, 52), Text = `R$ {pass and pass.Price or 0}`, ZIndex = 4, Parent = passBar }, C.Cash, function()
		local ok, message = Net.Invoke("BuyItem", "Pass", "Teleport")
		if message and message ~= "" then
			HUDController.Toast(message, ok and C.Cash or C.Gold)
		end
	end)
	grid = Instance.new("Frame")
	grid.BackgroundTransparency = 1
	grid.Parent = window.Content
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.new(0.25, -12, 0.5, -10)
	layout.CellPadding = UDim2.fromOffset(12, 12)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = grid
	window.OnOpen = refresh
end

function TeleportController.Start()
	DataController.Observe("Passes", refresh)
	DataController.Observe("Bosses", refresh)
end

return TeleportController
