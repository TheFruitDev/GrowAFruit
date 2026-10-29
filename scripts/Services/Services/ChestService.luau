--!strict
-- Treasure chests: three in every zone (Config/Quests ChestSpots). Each player can open each
-- chest once every Quests.ChestCooldown seconds; it pays Quests.ChestKills of that zone's kill
-- cash (x Cash Boost) and maybe a seed. Chests are shared models; whether one looks open is
-- drawn per player by QuestController from data.Chests.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage.Shared
local Quests = require(Shared.Config.Quests)
local Zones = require(Shared.Config.Zones)
local World = require(Shared.Config.World)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local Structures = require(ServerScriptService.Modules.Structures)
local DataService = require(script.Parent.DataService)
local CashService = require(script.Parent.CashService)
local QuestService = require(script.Parent.QuestService)
local AchievementService = require(script.Parent.AchievementService)

local ChestService = {}

local CHEST_TAG = "QuestChest"
local OPEN_DISTANCE = 14

local spots: { [string]: { Zone: number, Position: Vector3 } } = {}

local function groundAt(pos: Vector3, ignore: Instance): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { ignore, workspace:FindFirstChild("ZoneEnemies") :: Instance }
	local hit = workspace:Raycast(pos + Vector3.new(0, 40, 0), Vector3.new(0, -200, 0), params) -- below the Crystal Caverns arches
	return hit and hit.Position or pos
end

local function open(player: Player, chestId: string)
	local data = DataService.Get(player)
	local spot = spots[chestId]
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not data or not spot or not root or (root.Position - spot.Position).Magnitude > OPEN_DISTANCE + 4 then
		return
	end
	local now = os.time()
	local last = data.Chests[chestId] or 0
	if now - last < Quests.ChestCooldown then
		return
	end
	DataService.Update(player, "Chests", function(chests)
		chests[chestId] = now
		return nil
	end)
	local zone = Zones.Get(spot.Zone)
	local cash = zone and math.floor(Quests.ChestKills * zone.KillCash * Economy.IncomeBoost(data)) or 0
	if cash > 0 then
		CashService.Add(player, cash, "Chest")
	end
	local seed = ""
	if zone and math.random() < Quests.ChestSeedChance then
		local pool = zone.SeedDrop.Pool
		seed = pool[math.random(1, #pool)]
		DataService.Update(player, "Seeds", function(seeds)
			seeds[seed] = (seeds[seed] or 0) + 1
			return nil
		end)
	end
	Net.Fire("ChestOpened", player, chestId, cash, seed)
	QuestService.Record(player, "Chest", { Zone = spot.Zone })
	AchievementService.Bump(player, "Chests")
end

function ChestService.Init() end

function ChestService.Start()
	local folder = Instance.new("Folder")
	folder.Name = "Chests"
	folder.Parent = workspace
	for _, def in Quests.ChestSpots do
		local flat = Quests.ZonePoint(def.Zone, def.At, def.Side)
		local pos = groundAt(flat, folder)
		local center = Vector3.new(World.CenterX(flat.Z), pos.Y, flat.Z)
		local chest = Structures.Chest(CFrame.lookAt(pos, center), def.Zone)
		chest.Name = def.Id
		chest:SetAttribute("ChestId", def.Id)
		chest:SetAttribute("Zone", def.Zone)
		chest.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Open"
		prompt.ObjectText = "Treasure Chest"
		prompt.HoldDuration = 0.5
		prompt.MaxActivationDistance = OPEN_DISTANCE
		prompt.RequiresLineOfSight = false
		prompt.Parent = chest.PrimaryPart
		prompt.Triggered:Connect(function(player)
			open(player, def.Id)
		end)
		CollectionService:AddTag(chest, CHEST_TAG)
		chest.Parent = folder
		spots[def.Id] = { Zone = def.Zone, Position = pos }
	end
end

return ChestService
