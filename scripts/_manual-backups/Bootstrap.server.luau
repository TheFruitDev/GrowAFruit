--!strict
-- Server entry point. Starts every service in a fixed order:
--   1. Net.Init (creates remotes)
--   2. Service.Init for all services (set up state, register remote handlers)
--   3. Service.Start for all services (connect to players / other services)
-- DataService starts LAST so every other service is already listening to ProfileLoaded.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Services = script.Parent.Services

local ORDER = {
	"AnnouncementService",
	"CashService",
	"BaseService",
	"IncomeService",
	"GardenService",
	"PowerService",
	"CombatService",
	"EnemyService",
	"ZoneService",
	"UpgradeService",
	"QuestService",
	"AchievementService",
	"GiftService",
	"PetService",
	"WitchService",
	"TrialService",
	"PackService",
	"ChestService",
	"ShopService",
	"LeaderboardService",
	"MonetizationService",
	"DataService",
}

Net.Init()

local loaded = {}
for _, name in ORDER do
	loaded[name] = require(Services:WaitForChild(name)) :: any
end
for _, name in ORDER do
	loaded[name].Init()
end
for _, name in ORDER do
	loaded[name].Start()
end

print(`[Bootstrap] {#ORDER} services started`)

-- Studio-only test hook so playtests can drive services from the command bar / tooling.
-- Lives in ServerStorage (never replicated) and is not created on live servers.
if game:GetService("RunService"):IsStudio() then
	local HttpService = game:GetService("HttpService")
	local Players = game:GetService("Players")
	local hook = Instance.new("BindableFunction")
	hook.Name = "DevHook"
	hook.OnInvoke = function(command: string, userId: number?, value: any)
		local player = userId and Players:GetPlayerByUserId(userId) or Players:GetPlayers()[1]
		if command == "AddCash" then
			return loaded.CashService.Add(player, value, "DevHook")
		elseif command == "SpendCash" then
			return loaded.CashService.Spend(player, value, "DevHook")
		elseif command == "GetData" then
			local data = loaded.DataService.Get(player)
			return data and HttpService:JSONEncode(data)
		elseif command == "SetPlantCap" then -- value = number of plant-cap expansions
			loaded.DataService.Update(player, "Upgrades", function(upgrades)
				upgrades.PlantCap = value
				return nil
			end)
			return true
		elseif command == "SetUpgrade" then -- value = { id = "Strength", level = n }
			loaded.DataService.Update(player, "Upgrades", function(upgrades)
				upgrades[value.id] = value.level
				return nil
			end)
			return true
		elseif command == "AddMedals" then -- value = number of Medals
			loaded.DataService.Update(player, "Medals", function(m)
				return m + value
			end)
			return true
		elseif command == "BossTokens" then -- value = zoneId (one boss kill's worth of pet tokens)
			return loaded.PetService.BossTokens(player, value)
		elseif command == "AcceptQuest" then -- value = questId (marks it accepted, progress 0)
			loaded.DataService.Update(player, "Quests", function(q)
				q.Active[value] = 0
				return nil
			end)
			return true
		elseif command == "QuestRecord" then -- value = { kind, info, amount } (fake quest progress)
			loaded.QuestService.Record(player, value[1], value[2], value[3])
			return true
		elseif command == "SetPotionTime" then -- value = { potionId, seconds left }
			loaded.DataService.Update(player, "PotionTime", function(times)
				times[value[1]] = value[2]
				return nil
			end)
			return true
		elseif command == "GivePack" then -- value = { zone, count } Gardening Packs; or { booster = id }
			if value.booster then
				loaded.DataService.Update(player, "Boosters", function(b)
					b = b or {}
					b[value.booster] = (b[value.booster] or 0) + 1
					return b
				end)
			else
				loaded.DataService.Update(player, "Packs", function(packs)
					packs = packs or {}
					packs[tostring(value.zone)] = (packs[tostring(value.zone)] or 0) + (value.count or 1)
					return packs
				end)
			end
			return true
		elseif command == "GivePet" then -- value = petId (gives 1)
			local uid = HttpService:GenerateGUID(false):sub(1, 8)
			loaded.DataService.Update(player, "Pets", function(pets)
				pets[uid] = value
				return nil
			end)
			return uid
		elseif command == "GiveSeed" then -- value = fruitId (gives 1)
			loaded.DataService.Update(player, "Seeds", function(seeds)
				seeds[value] = (seeds[value] or 0) + 1
				return nil
			end)
			return true
		elseif command == "FinishGrowing" then
			loaded.GardenService.DebugFinishGrowing(player)
			return true
		elseif command == "NextMutation" then -- value = mutationId (next ripening fruit)
			loaded.GardenService.DebugSetNextMutation(player, value)
			return true
		elseif command == "NextWeight" then -- value = weight multiplier (next ripening fruit), e.g. 4 = HUGE
			loaded.GardenService.DebugSetNextWeight(player, value)
			return true
		elseif command == "ForceRestock" then
			loaded.ShopService.DebugForceRestock()
			return HttpService:JSONEncode(loaded.ShopService.GetState())
		elseif command == "SetBossKills" then -- value = { zone = n, kills = k }
			loaded.DataService.Update(player, "Bosses", function(bosses)
				bosses[tostring(value.zone)] = value.kills
				return nil
			end)
			return true
		elseif command == "ResetBossTimer" then
			loaded.ZoneService.DebugResetBoss(player)
			return true
		elseif command == "GrantPass" then -- value = pass key (Config.Monetization)
			loaded.MonetizationService.Grant(player, value)
			return true
		elseif command == "GrantProduct" then -- value = product key, gives its contents
			return loaded.MonetizationService.DebugGrantProduct(player, value)
		elseif command == "ClearPasses" then
			loaded.DataService.Set(player, "Passes", {})
			player:SetAttribute("VIP", false)
			return true
		elseif command == "GiveBossFruit" then -- value = zone id (1-8)
			return loaded.ZoneService.DebugGiveBossFruit(player, value)
		elseif command == "SimulateOffline" then -- value = seconds the player was "away"
			local data = loaded.DataService.Get(player)
			local now = os.time()
			data.LastOnline = now - value
			for _, plant in data.Plants do
				if plant.Grown then
					plant.IncomeSince = math.min(plant.IncomeSince, data.LastOnline)
				end
			end
			return loaded.IncomeService.ApplyOffline(player)
		end
		return nil
	end
	hook.Parent = game:GetService("ServerStorage")
end
