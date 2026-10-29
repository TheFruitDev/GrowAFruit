--!strict
-- Achievements + Medals (Config/Achievements). Players claim tiers at the Achievements board and
-- spend Medals with Curator Goldie (the Medal Shop). Everything is checked and paid here.
--
-- Other services report stats with AchievementService.Bump(player, stat, amount) and
-- AchievementService.Mark(player, "Absorbed", fruitId); most other progress (cash earned, fruits
-- grown, bosses, the Index, chests) is read straight from the player's data.
-- Also: the equipped title tag over each player's head, and the knock-out counter.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Achievements = require(Shared.Config.Achievements)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local AnnouncementService = require(script.Parent.AnnouncementService)

local AchievementService = {}

-- Stats ------------------------------------------------------------------------------------

function AchievementService.Bump(player: Player, stat: string, amount: number?)
	if not DataService.IsLoaded(player) then
		return
	end
	DataService.Update(player, "Stats", function(stats)
		stats[stat] = (stats[stat] or 0) + (amount or 1)
		return nil
	end)
end

function AchievementService.Mark(player: Player, key: string, id: string)
	local data = DataService.Get(player)
	if not data or (data[key] and data[key][id]) then
		return
	end
	DataService.Update(player, key, function(set)
		set[id] = true
		return nil
	end)
end

-- Titles ------------------------------------------------------------------------------------

local function applyTitle(player: Player)
	local data = DataService.Get(player)
	local head = player.Character and player.Character:FindFirstChild("Head")
	if not data or not head then
		return
	end
	local old = head:FindFirstChild("TitleTag")
	if old then
		old:Destroy()
	end
	player:SetAttribute("Title", data.Title ~= "" and data.Title or nil)
	if data.Title == "" then
		return
	end
	local board = Instance.new("BillboardGui")
	board.Name = "TitleTag"
	board.Size = UDim2.fromOffset(200, 26)
	board.StudsOffset = Vector3.new(0, 2.6, 0)
	board.MaxDistance = 70
	board.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.fromHex("FFC21A")
	label.Text = `[{data.Title}]`
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Color3.fromHex("2E1A0C")
	stroke.Parent = label
	label.Parent = board
	board.Parent = head
end

-- Remotes -----------------------------------------------------------------------------------

local function claim(player: Player, data: any, id: string): (boolean, string)
	local def = Achievements.Get(id)
	if not def then
		return false, "Unknown achievement."
	end
	local tier = Achievements.Claimable(def, data)
	if not tier then
		return false, "Not there yet. Keep going!"
	end
	local medals = def.Medals[tier] or 0
	DataService.Update(player, "Achievements", function(claimed)
		claimed[id] = tier
		return nil
	end)
	DataService.Update(player, "Medals", function(current)
		return current + medals
	end)
	local tierName = #def.Goals > 1 and ` {Achievements.TierNames[tier]}` or ""
	if def.Announce and tier >= def.Announce then
		AnnouncementService.Announce(`\u{1F3C6} {player.DisplayName} earned {def.Name}{tierName}!`, Color3.fromHex(Achievements.TierColors[tier] or "FFC21A"))
	end
	DataService.SaveNow(player)
	return true, `\u{1F3C5} {def.Name}{tierName}! +{medals} Medals`
end

local function buy(player: Player, data: any, id: string): (boolean, string)
	local item = Achievements.ShopItem(id)
	if not item then
		return false, "Unknown item."
	end
	local owned = Achievements.Owned(data, id)
	if item.Max and owned >= item.Max then
		return false, "You already own this!"
	end
	if item.Kind == "BattleSlot" and Economy.HasPass(data, "BattleSlot2") then
		return false, "You already own Battle Slot 2 (pass)."
	end
	if item.Requires then
		local def = Achievements.Get(item.Requires.Id)
		if not def or Achievements.Claimed(def, data) < item.Requires.Tier then
			return false, "Claim the required achievement first!"
		end
	end
	if (data.Medals or 0) < item.Price then
		return false, `You need {item.Price} Medals.`
	end
	DataService.Update(player, "Medals", function(current)
		return current - item.Price
	end)
	DataService.Update(player, "MedalShop", function(bought)
		bought[id] = (bought[id] or 0) + 1
		return nil
	end)
	if item.Kind == "Potion" then
		local now = os.time()
		DataService.Set(player, "PotionUntil", math.max(now, data.PotionUntil or 0) + Achievements.PotionMinutes * 60)
	elseif item.Kind == "Title" then
		DataService.Set(player, "Title", item.Title)
		applyTitle(player)
	end
	-- plant slots, backpack, offline hours and the battle slot are read from MedalShop by Economy
	DataService.SaveNow(player)
	return true, `{item.Icon} {item.Name}!`
end

local function equipTitle(player: Player, data: any, id: string): (boolean, string)
	if id == "" then
		DataService.Set(player, "Title", "")
		applyTitle(player)
		return true, "Title removed."
	end
	local item = Achievements.ShopItem(id)
	if not item or item.Kind ~= "Title" or Achievements.Owned(data, id) == 0 then
		return false, "You don't own that title."
	end
	DataService.Set(player, "Title", item.Title)
	applyTitle(player)
	return true, `Now showing [{item.Title}]`
end

local function onAction(player: Player, action: string, id: string): (boolean, string)
	local data = DataService.Get(player)
	if not data then
		return false, "Still loading..."
	end
	if action == "Claim" then
		return claim(player, data, id)
	elseif action == "Buy" then
		return buy(player, data, id)
	elseif action == "Title" then
		return equipTitle(player, data, id)
	end
	return false, "Unknown action."
end

-- Lifecycle -------------------------------------------------------------------------------------

function AchievementService.Init()
	Net.OnInvoke("AchievementAction", onAction)
end

function AchievementService.Start()
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
			if humanoid then
				humanoid.Died:Connect(function()
					AchievementService.Bump(player, "Deaths")
				end)
			end
			character:WaitForChild("Head", 10)
			DataService.WaitFor(player)
			applyTitle(player)
		end)
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)
	DataService.ProfileLoaded:Connect(function(player)
		applyTitle(player)
	end)
end

return AchievementService
