--!strict
-- Witch Hazel (Config/Witch): handing in her Venom quest (W1) with a permanent perk choice, and
-- drinking potions. Her daily brews are tracked and paid by QuestService ("ClaimBrew").
-- Potion time is stored as seconds left (PotionTime) and only ticks while the player is online.
-- The bonuses themselves are read by Economy.WitchBonus (health, luck) and CombatService (damage).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Witch = require(Shared.Config.Witch)
local Quests = require(Shared.Config.Quests)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local DataService = require(script.Parent.DataService)
local QuestService = require(script.Parent.QuestService)
local UpgradeService = require(script.Parent.UpgradeService)
local AchievementService = require(script.Parent.AchievementService)

local WitchService = {}

-- W1 hand-in: she takes the Venom Seed and you pick a permanent +10% perk.
local function claimPerk(player: Player, perkId: string): (boolean, string)
	local data = DataService.Get(player)
	local perk = Witch.PerkById[perkId]
	if not data or not perk then
		return false, "Pick a gift!"
	end
	local def = Quests.Get("W1") :: Quests.QuestDef
	local progress = data.Quests.Active.W1
	if data.Quests.Done.W1 then
		return false, "You already picked your gift!"
	elseif progress == nil or progress < def.Goal.Count then
		return false, "Bring me a Venom Seed first!"
	elseif not QuestService.NearNpc(player, "Witch") then
		return false, "Talk to them in person!"
	end
	if (data.Seeds.Venom or 0) < 1 then
		-- planted or lost it since: the quest goes back to "get a Venom Seed"
		DataService.Update(player, "Quests", function(q)
			q.Active.W1 = 0
			return nil
		end)
		return false, "You need a Venom Seed! Don't plant it."
	end
	DataService.Update(player, "Seeds", function(seeds)
		seeds.Venom -= 1
		if seeds.Venom <= 0 then
			seeds.Venom = nil
		end
		return nil
	end)
	DataService.Update(player, "Quests", function(q)
		q.Active.W1 = nil
		q.Done.W1 = true
		local today = Quests.Today()
		q.Witch = { Day = today, Ids = Witch.DailyFor(player.UserId, today), Progress = {}, Claimed = {} }
		return nil
	end)
	DataService.Set(player, "WitchPerk", perk.Id)
	UpgradeService.ApplyHealth(player)
	AchievementService.Bump(player, "Quests")
	DataService.SaveNow(player)
	return true, `\u{2728} +{math.round(Witch.PerkBonus * 100)}% {perk.Name} forever! Witch Hazel has daily brews for you now.`
end

local function drink(player: Player, potionId: string): (boolean, string)
	local data = DataService.Get(player)
	local potion = Witch.PotionById[potionId]
	if not data or not potion then
		return false, "Unknown potion."
	end
	if (data.Potions[potion.Id] or 0) < 1 then
		return false, `You don't have a {potion.Name}.`
	end
	DataService.Update(player, "Potions", function(potions)
		potions[potion.Id] -= 1
		if potions[potion.Id] <= 0 then
			potions[potion.Id] = nil
		end
		return nil
	end)
	DataService.Update(player, "PotionTime", function(times)
		times[potion.Id] = (times[potion.Id] or 0) + potion.Minutes * 60 -- drinking another adds time
		return nil
	end)
	if potion.Stat == "Health" then
		UpgradeService.ApplyHealth(player)
	end
	local left = data.PotionTime[potion.Id]
	return true, `{potion.Icon} +{math.round(potion.Boost * 100)}% {potion.Stat} for {Format.Clock(left)}!`
end

local function onAction(player: Player, action: string, id: string): (boolean, string)
	if action == "ClaimPerk" then
		return claimPerk(player, id)
	elseif action == "Drink" then
		return drink(player, id)
	end
	return false, "Unknown action."
end

-- Once a second: running potions lose a second; expired ones end (max health refreshes).
local function tick()
	for _, player in Players:GetPlayers() do
		local data = DataService.Get(player)
		if not data or not data.PotionTime or next(data.PotionTime) == nil then
			continue
		end
		local ended = {}
		DataService.Update(player, "PotionTime", function(times)
			for potionId, left in times do
				if left <= 1 then
					times[potionId] = nil
					table.insert(ended, potionId)
				else
					times[potionId] = left - 1
				end
			end
			return nil
		end)
		for _, potionId in ended do
			local potion = Witch.PotionById[potionId]
			if potion then
				if potion.Stat == "Health" then
					UpgradeService.ApplyHealth(player)
				end
				Net.Fire("Notify", player, `{potion.Icon} Your {potion.Name} wore off.`, "B98CFF")
			end
		end
	end
end

function WitchService.Init()
	Net.OnInvoke("WitchAction", onAction)
end

function WitchService.Start()
	task.spawn(function()
		while true do
			task.wait(1)
			tick()
		end
	end)
end

return WitchService
