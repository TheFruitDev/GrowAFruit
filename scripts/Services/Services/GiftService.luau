--!strict
-- Playtime Gifts (Config/Gifts): the session clock starts when you join (player attribute
-- SessionStart, server os.time), and each gift can be claimed once per session after its time.
-- Claimed gifts are a bitmask in the GiftsClaimed attribute so the client can draw them.
-- Also: the Zone Teleport pass (top-bar Teleport button) and the old "Awards" teleport.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Gifts = require(Shared.Config.Gifts)
local Zones = require(Shared.Config.Zones)
local Quests = require(Shared.Config.Quests)
local Fruits = require(Shared.Config.Fruits)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local DataService = require(script.Parent.DataService)
local CashService = require(script.Parent.CashService)

local GiftService = {}

local function giveSeed(player: Player, fruitId: string)
	DataService.Update(player, "Seeds", function(seeds)
		seeds[fruitId] = (seeds[fruitId] or 0) + 1
		return nil
	end)
end

local function onClaim(player: Player, index: number): (boolean, string)
	local data = DataService.Get(player)
	local gift = Gifts.List[index]
	if not data or not gift then
		return false, "Still loading..."
	end
	local claimed = player:GetAttribute("GiftsClaimed") or 0
	local bit = 2 ^ (index - 1)
	if math.floor(claimed / bit) % 2 == 1 then
		return false, "Already claimed!"
	end
	local played = os.time() - (player:GetAttribute("SessionStart") or os.time())
	if played < gift.Minutes * 60 then
		return false, "Not ready yet. Keep playing!"
	end
	player:SetAttribute("GiftsClaimed", claimed + bit)
	local zone = Zones.Get(Quests.FrontierZone(data)) or Zones.Get(1)
	local parts = {}
	local reward = gift.Reward
	if reward.Kills and zone then
		local cash = math.floor(reward.Kills * zone.KillCash * Economy.IncomeBoost(data))
		CashService.Add(player, cash, "PlaytimeGift")
		table.insert(parts, Format.Cash(cash))
	end
	if reward.Seed and zone then
		local fruitId = zone.SeedDrop.Pool[math.random(1, #zone.SeedDrop.Pool)]
		giveSeed(player, fruitId)
		local fruit = Fruits.Get(fruitId)
		table.insert(parts, `{fruit and fruit.DisplayName or fruitId} Seed`)
	end
	if reward.BossSeed and zone then
		for _ = 1, reward.BossSeed do
			local fruitId = zone.BossSeedDrop.Pool[math.random(1, #zone.BossSeedDrop.Pool)]
			giveSeed(player, fruitId)
			local fruit = Fruits.Get(fruitId)
			table.insert(parts, `{fruit and fruit.DisplayName or fruitId} Seed`)
		end
	end
	if reward.PotionMinutes then
		DataService.Set(player, "PotionUntil", math.max(os.time(), data.PotionUntil or 0) + reward.PotionMinutes * 60)
		table.insert(parts, `2x Cash {reward.PotionMinutes}m`)
	end
	return true, `\u{1F381} {gift.Name}! +{table.concat(parts, " + ")}`
end

local function teleportToHall(player: Player)
	local character = player.Character
	local town = workspace:FindFirstChild("Hub") and workspace.Hub:FindFirstChild("Town")
	local hall = town and town:FindFirstChild("AchievementBoard") :: Model?
	if not character or not character:FindFirstChild("HumanoidRootPart") or not hall then
		return
	end
	local cf, size = hall:GetBoundingBox()
	local spot = cf.Position + cf.LookVector * (size.Z / 2 + 12)
	spot = Vector3.new(spot.X, cf.Position.Y - size.Y / 2 + 4, spot.Z)
	character:PivotTo(CFrame.lookAt(spot, Vector3.new(cf.X, spot.Y, cf.Z)))
end

-- Zone Teleport pass: jump to the start of any zone whose boss you've beaten (not mid boss fight).
local function teleportToZone(player: Player, zoneId: number): (boolean, string)
	local data = DataService.Get(player)
	local character = player.Character
	if not data or not character or not character:FindFirstChild("HumanoidRootPart") then
		return false, "Still loading..."
	end
	if not Economy.HasPass(data, "Teleport") then
		return false, "You need the Zone Teleport pass."
	end
	if not Zones.Get(zoneId) or ((data.Bosses and data.Bosses[tostring(zoneId)]) or 0) <= 0 then
		return false, "Beat that zone's boss first!"
	end
	if player:GetAttribute("BossFight") then
		return false, "You can't teleport during a boss fight!"
	end
	local spot = Quests.ZonePoint(zoneId, 0.04, 0)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local hit = workspace:Raycast(spot + Vector3.new(0, 40, 0), Vector3.new(0, -200, 0), params) -- below the Crystal Caverns arches
	local ground = hit and hit.Position or spot
	local ahead = Quests.ZonePoint(zoneId, 0.1, 0)
	character:PivotTo(CFrame.lookAt(ground + Vector3.new(0, 4, 0), Vector3.new(ahead.X, ground.Y + 4, ahead.Z)))
	return true, `\u{1F300} Teleported to Zone {zoneId}!`
end

function GiftService.Init()
	Net.OnInvoke("ClaimPlaytimeGift", onClaim)
	Net.OnInvoke("TeleportZone", teleportToZone)
	Net.On("GoToHall", teleportToHall)
end

function GiftService.Start()
	local function start(player: Player)
		player:SetAttribute("SessionStart", os.time())
		player:SetAttribute("GiftsClaimed", 0)
	end
	for _, player in Players:GetPlayers() do
		start(player)
	end
	Players.PlayerAdded:Connect(start)
end

return GiftService
