--!strict
-- Pets (Config/Pets): pet tokens from bosses, egg stands in Zones 2/4/6/8, opening eggs,
-- equipping / selling pets, pet slots, and pet effects (buffs are read by Economy/CombatService;
-- this service runs the Heal ticks and the fighting rarest pets).
-- Equipped pets are shown to everyone through the "PetsShown" player attribute (comma list of
-- pet ids); PetController draws them following their owner.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage.Shared
local Pets = require(Shared.Config.Pets)
local Quests = require(Shared.Config.Quests)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local Structures = require(ServerScriptService.Modules.Structures)
local DataService = require(script.Parent.DataService)
local QuestService = require(script.Parent.QuestService)
local CombatService = require(script.Parent.CombatService)
local UpgradeService = require(script.Parent.UpgradeService)

local PetService = {}

local EGG_TAG = "PetEgg"
local OPEN_DISTANCE = 18
local eggPositions: { [string]: Vector3 } = {}
local fightReady: { [Player]: number } = {}

-- Data helpers ------------------------------------------------------------------------------------

local function showPets(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local ids = {}
	for _, uid in data.PetEquipped do
		local petId = data.Pets[uid]
		if petId then
			table.insert(ids, petId)
		end
	end
	player:SetAttribute("PetsShown", table.concat(ids, ","))
end

local function setEquipped(player: Player, list: { string })
	DataService.Set(player, "PetEquipped", list)
	showPets(player)
	UpgradeService.ApplyHealth(player) -- Health pets change max HP
end

-- Tokens --------------------------------------------------------------------------------------

-- Boss kill in zoneId: drop pet tokens (ZoneService calls this).
function PetService.BossTokens(player: Player, zoneId: number): number
	local low, high = Pets.TokenRange(zoneId)
	if high <= 0 or not DataService.IsLoaded(player) then
		return 0
	end
	local amount = math.random(low, high)
	DataService.Update(player, "PetTokens", function(tokens)
		return tokens + amount
	end)
	QuestService.Record(player, "Token", nil, amount)
	Net.Fire("Notify", player, `\u{1F43E} +{amount} pet tokens!`, "FF9A3D")
	return amount
end

-- Remotes -------------------------------------------------------------------------------------

-- Opens `count` eggs at once (up to Economy.EggsPerOpen). Returns the hatched pet ids in order.
local function onOpenEgg(player: Player, eggId: string, count: number): (boolean, string, { string }?)
	local data = DataService.Get(player)
	local egg = Pets.EggById[eggId]
	if not data or not egg then
		return false, "Unknown egg."
	end
	if not Economy.PetsUnlocked(data) then
		return false, "Talk to Pet Keeper Pip in Zone 2 first!"
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local at = eggPositions[eggId]
	if not root or not at or (root.Position - at).Magnitude > OPEN_DISTANCE + 6 then
		return false, "Walk up to the egg!"
	end
	count = math.clamp(math.floor(count), 1, Economy.EggsPerOpen(data))
	if (data.PetTokens or 0) < egg.Price * count then
		return false, `You need {egg.Price * count} pet tokens.`
	end
	if Economy.PetCount(data) + count > Economy.PetStorage(data) then
		return false, "Your pet storage is full! Sell a pet or get more room."
	end
	local hatched = {}
	for _ = 1, count do
		local petId = Pets.Roll(eggId)
		if petId then
			table.insert(hatched, petId)
		end
	end
	if #hatched == 0 then
		return false, "Something went wrong."
	end
	DataService.Update(player, "PetTokens", function(tokens)
		return tokens - egg.Price * #hatched
	end)
	local uids = {}
	DataService.Update(player, "Pets", function(pets)
		for _, petId in hatched do
			local uid = HttpService:GenerateGUID(false):sub(1, 8)
			pets[uid] = petId
			table.insert(uids, uid)
		end
		return nil
	end)
	DataService.Update(player, "PetIndex", function(index)
		index = index or {}
		for _, petId in hatched do
			index[petId] = true
		end
		return index
	end)
	-- auto-equip into free slots
	local list = table.clone(data.PetEquipped)
	for _, uid in uids do
		if #list < Economy.PetSlots(data) then
			table.insert(list, uid)
		end
	end
	if #list ~= #data.PetEquipped then
		setEquipped(player, list)
	end
	local names = {}
	for _, petId in hatched do
		local pet = Pets.Get(petId) :: Pets.PetDef
		table.insert(names, pet.Name)
		if pet.Rarity == "Mythic" or pet.Rarity == "Legendary" then
			Net.FireAll("Announce", `\u{1F95A} {player.DisplayName} hatched a {pet.Rarity} {pet.Name}!`, Pets.RarityColors[pet.Rarity])
		end
	end
	return true, `You hatched {table.concat(names, ", ")}!`, hatched
end

local function onPetAction(player: Player, action: string, uid: string): (boolean, string)
	local data = DataService.Get(player)
	if not data then
		return false, "Still loading..."
	end
	-- Pet Keeper Pip's upgrades (talk to him after his quest)
	if action == "BuySlot" or action == "BuyStorage" or action == "BuyMulti" or action == "BuyAuto" then
		if not Economy.PetsUnlocked(data) then
			return false, "Finish Pip's quest first!"
		end
		if not QuestService.NearNpc(player, "PetKeeper") then
			return false, "Talk to Pet Keeper Pip in Zone 2!"
		end
	end
	if action == "BuyMulti" then
		local bought = data.PetMultiOpen or 0
		if bought >= Pets.MultiOpenMax then
			return false, "You can already open the most eggs!"
		end
		local price = Pets.MultiOpenPrice(bought)
		if (data.PetTokens or 0) < price then
			return false, `You need {price} pet tokens.`
		end
		DataService.Update(player, "PetTokens", function(tokens)
			return tokens - price
		end)
		DataService.Set(player, "PetMultiOpen", bought + 1)
		return true, `\u{1F95A} You can open {bought + 2} eggs at once!`
	elseif action == "BuyAuto" then
		if data.PetAutoOpen then
			return false, "You already have Auto-Open!"
		end
		if (data.PetTokens or 0) < Pets.AutoOpenPrice then
			return false, `You need {Pets.AutoOpenPrice} pet tokens.`
		end
		DataService.Update(player, "PetTokens", function(tokens)
			return tokens - Pets.AutoOpenPrice
		end)
		DataService.Set(player, "PetAutoOpen", true)
		return true, "\u{1F501} Auto-Open unlocked! Switch it on in the egg window."
	end
	if action == "BuyStorage" then
		local bought = data.PetStorage or 0
		if bought >= Pets.StorageUpgrades then
			return false, "Pip can't make it any bigger!"
		end
		local price = Pets.StoragePrice(bought)
		if (data.PetTokens or 0) < price then
			return false, `You need {price} pet tokens.`
		end
		DataService.Update(player, "PetTokens", function(tokens)
			return tokens - price
		end)
		DataService.Set(player, "PetStorage", bought + 1)
		return true, `\u{1F392} +{Pets.StorageStep} pet storage!`
	end
	if action == "BuySlot" then
		if (data.PetSlots or 0) >= 1 then
			return false, "You already bought this slot!"
		end
		if (data.PetTokens or 0) < Pets.Slot2Price then
			return false, `You need {Pets.Slot2Price} pet tokens.`
		end
		DataService.Update(player, "PetTokens", function(tokens)
			return tokens - Pets.Slot2Price
		end)
		DataService.Set(player, "PetSlots", 1)
		return true, "\u{1F43E} +1 pet slot!"
	end
	local petId = data.Pets[uid]
	local pet = petId and Pets.Get(petId)
	if not pet then
		return false, "You don't have that pet."
	end
	local index = table.find(data.PetEquipped, uid)
	if action == "Equip" then
		if index then
			return false, "Already equipped."
		end
		if #data.PetEquipped >= Economy.PetSlots(data) then
			return false, "All pet slots are full. Unequip one first!"
		end
		local list = table.clone(data.PetEquipped)
		table.insert(list, uid)
		setEquipped(player, list)
		return true, `{pet.Name} equipped!`
	elseif action == "Unequip" then
		if not index then
			return false, "Not equipped."
		end
		local list = table.clone(data.PetEquipped)
		table.remove(list, index)
		setEquipped(player, list)
		return true, `{pet.Name} unequipped.`
	elseif action == "Sell" then
		local egg = Pets.EggById[pet.Egg]
		local refund = math.max(1, math.floor((egg and egg.Price or 0) * Pets.SellShare))
		if index then
			local list = table.clone(data.PetEquipped)
			table.remove(list, index)
			setEquipped(player, list)
		end
		DataService.Update(player, "Pets", function(pets)
			pets[uid] = nil
			return nil
		end)
		DataService.Update(player, "PetTokens", function(tokens)
			return tokens + refund
		end)
		return true, `Sold {pet.Name} for {refund} tokens.`
	end
	return false, "Unknown action."
end

-- Egg stands ------------------------------------------------------------------------------------

local function buildEggs()
	local folder = Instance.new("Folder")
	folder.Name = "PetEggs"
	folder.Parent = workspace
	for _, egg in Pets.Eggs do
		local side = egg.Zone % 2 == 1 and -1 or 1 -- same side as the zone's camp hut
		local flat = Quests.ZonePoint(egg.Zone, Quests.CampAt + 0.035, side * 34)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { workspace.Terrain } -- the ground, not crystals/rocks
		-- start just above the zone floor: zone 6 is a cavern whose ceiling is terrain too
		local hit = workspace:Raycast(flat + Vector3.new(0, 25, 0), Vector3.new(0, -80, 0), params)
		local pos = hit and hit.Position or flat
		local center = Quests.ZonePoint(egg.Zone, Quests.CampAt + 0.035, 0)
		local model, prompt = Structures.EggStand(CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z)), egg.Name, egg.Price, Color3.fromHex(egg.Color))
		model.Name = egg.Id
		model:SetAttribute("EggId", egg.Id)
		model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		prompt.Name = "OpenEgg"
		prompt:SetAttribute("EggId", egg.Id)
		CollectionService:AddTag(model, EGG_TAG)
		model.Parent = folder
		eggPositions[egg.Id] = pos
	end
end

-- Pet effects -------------------------------------------------------------------------------------

local function healTick()
	for _, player in Players:GetPlayers() do
		local data = DataService.Get(player)
		local heal = data and Economy.PetBonus(data, "Heal") or 0
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if heal > 0 and humanoid and humanoid.Health > 0 and humanoid.Health < humanoid.MaxHealth then
			humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + humanoid.MaxHealth * heal)
		end
	end
end

-- The rarest pet of each egg fights the enemies chasing you while your fruit's class matches.
local function fightTick()
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local data = DataService.Get(player)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not data or not root or (fightReady[player] or 0) > now then
			continue
		end
		local class = Pets.FruitClass[player:GetAttribute("EquippedFruit") or ""]
		for slot, uid in data.PetEquipped do
			local pet = Pets.Get(data.Pets[uid] or "")
			if pet and pet.Class and pet.Class == class then
				local best, bestDistance = nil, Pets.FightRange
				for _, model in CollectionService:GetTagged("Enemy") do
					if model:IsA("Model") and model:GetAttribute("OwnerUserId") == player.UserId and model:GetAttribute("Aggro") then
						local humanoid = model:FindFirstChildOfClass("Humanoid")
						local enemyRoot = (model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart) :: BasePart?
						if humanoid and humanoid.Health > 0 and enemyRoot then
							local distance = (enemyRoot.Position - root.Position).Magnitude
							if distance < bestDistance then
								best, bestDistance = model, distance
							end
						end
					end
				end
				if best then
					local amount = Pets.FightDamage * Pets.Tier(pet) * CombatService.DamageMultiplier(player)
					local target = (best:FindFirstChild("HumanoidRootPart") or best.PrimaryPart) :: BasePart
					if CombatService.DamageEnemy(best, amount, player, Color3.fromHex(pet.Color)) then
						Net.FireAll("PetAttack", player.UserId, slot, target.Position)
					end
					fightReady[player] = now + Pets.FightEvery
				end
			end
		end
	end
end

-- Lifecycle -------------------------------------------------------------------------------------

function PetService.Init()
	Net.OnInvoke("OpenEgg", onOpenEgg)
	Net.OnInvoke("PetAction", onPetAction)
end

function PetService.Start()
	buildEggs()
	DataService.ProfileLoaded:Connect(function(player: Player)
		showPets(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		fightReady[player] = nil
	end)
	task.spawn(function()
		local healTimer = 0
		while true do
			task.wait(0.35)
			healTimer += 0.35
			if healTimer >= Pets.HealEvery then
				healTimer = 0
				healTick()
			end
			fightTick()
		end
	end)
end

return PetService
