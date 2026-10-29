--!strict
-- Fruit you hold: your ABSORBED fruit (data.Power = { Fruit, Mut, Kg }, its power is yours) and the
-- fruits in your backpack (data.Storage = { { Id, Fruit, Mut, Kg } }, size Economy.StorageCap).
-- Fruits are never destroyed by absorbing: un-absorbing puts the fruit back in the backpack.
-- (Remote names still say "Eat" from the old design.)
--
--  * EatFruit(plantUid, slot)   absorb a ripe fruit straight off your tree. Your old fruit goes back
--                               to the backpack (refused when the backpack is full).
--  * PluckFruit(plantUid, slot) put a ripe fruit from your tree into the backpack.
--  * SellHanging(plantUid, slot) / SellStored(id)  sell a fruit for Economy.FruitValue.
--  * EatStored(id)              absorb a backpack fruit; your old one takes its place (same hotbar /
--                               battle slot). Instant outside combat areas. In a combat area only
--                               battle-slot fruits (data.Battle) are allowed, it takes
--                               GameSettings.EatSeconds and damage cancels it. Not during boss fights.
--  * Unequip()                  un-absorb: your fruit goes back to the backpack.
--  * SetHotbar(slot, key)       put a backpack item on hotbar slot 1-9 ("S:<fruitId>" / "F:<id>" / "P:<potionId>").
--  * SetBattle(slot, id)        choose the fruit in a battle slot (outside combat areas).
--  * BuyBattleSlot()            buy battle slot 1 for GameSettings.BattleSlotPrice.
-- Player attributes EquippedFruit / EquippedMutation / EquippedKg mirror the power for every client.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Fruits = require(Shared.Config.Fruits)
local Witch = require(Shared.Config.Witch)
local Packs = require(Shared.Config.Packs)
local Trials = require(Shared.Config.Trials)
local Mutations = require(Shared.Config.Mutations)
local GameSettings = require(Shared.Config.GameSettings)
local World = require(Shared.Config.World)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local DataService = require(script.Parent.DataService)
local QuestService = require(script.Parent.QuestService)
local AchievementService = require(script.Parent.AchievementService)
local BaseService = require(script.Parent.BaseService)
local CashService = require(script.Parent.CashService)
local GardenService = require(script.Parent.GardenService)

local PowerService = {}

local TREE_DISTANCE = 22 -- studs from the plant's base (big trees are wide)
local NO_POWER = { Fruit = "", Mut = "", Kg = 0 }

type Channel = { Token: number, Connection: RBXScriptConnection? }
local channels: { [Player]: Channel } = {}
local nextToken = 0

-- Helpers ------------------------------------------------------------------------------

local function setAttributes(player: Player, power: any)
	player:SetAttribute("EquippedFruit", power.Fruit)
	player:SetAttribute("EquippedMutation", power.Mut)
	player:SetAttribute("EquippedKg", power.Kg)
end

local function fruitName(record: any): string
	local fruit = Fruits.Get(record.Fruit)
	local mutation = record.Mut ~= "" and Mutations.Get(record.Mut) or nil
	return (mutation and (mutation.DisplayName .. " ") or "") .. (fruit and fruit.DisplayName or "fruit")
end

-- Drop hotbar / battle references to fruits that left the backpack.
local function prune(data: any)
	local ids = {}
	for _, stored in data.Storage do
		ids[stored.Id] = true
	end
	for slot, key in data.Hotbar do
		if key:sub(1, 2) == "F:" and not ids[key:sub(3)] then
			data.Hotbar[slot] = nil
		end
	end
	for i = #data.Battle, 1, -1 do
		if not ids[data.Battle[i]] then
			table.remove(data.Battle, i)
		end
	end
end

local function replicate(player: Player, data: any)
	prune(data)
	DataService.Set(player, "Power", data.Power)
	DataService.Update(player, "Storage", function()
		return nil
	end)
	DataService.Update(player, "Hotbar", function()
		return nil
	end)
	DataService.Update(player, "Battle", function()
		return nil
	end)
	setAttributes(player, data.Power)
end

-- A fruit changed storage id (absorb swap): keep it on the same hotbar / battle slot.
local function remap(data: any, oldId: string, newId: string)
	for slot, key in data.Hotbar do
		if key == "F:" .. oldId then
			data.Hotbar[slot] = "F:" .. newId
		end
	end
	for i, id in data.Battle do
		if id == oldId then
			data.Battle[i] = newId
		end
	end
end

local function newStored(record: any): any
	return { Id = HttpService:GenerateGUID(false):sub(1, 8), Fruit = record.Fruit, Mut = record.Mut, Kg = record.Kg }
end

local function storageIndex(data: any, id: string): number?
	for i, stored in data.Storage do
		if stored.Id == id then
			return i
		end
	end
	return nil
end

local function hasRoom(data: any): boolean
	return #data.Storage < Economy.StorageCap(data)
end

local function nearTree(player: Player, uid: string): boolean
	local at = GardenService.GetPlantPosition(player, uid)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return at ~= nil and root ~= nil and (root.Position - at).Magnitude <= TREE_DISTANCE
end

local function ripeSlot(data: any, uid: string, index: number): any?
	local plant = data.Plants[uid]
	local slot = plant and plant.Grown and plant.Slots and plant.Slots[index]
	return slot and slot.Ripe and slot or nil
end

-- Combat areas (same rule as the client's ZoneController): biome zones, private stage arenas and
-- the training dummies. Eating there takes time.
local function inCombatArea(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	local position = root.Position
	return World.ZoneAt(position) > 0
		or (position.X > 2500 and not Trials.InStartArea(position)) -- trial start areas are safe
		or (position - World.TrainingArea.Center).Magnitude < World.TrainingArea.Radius
end

-- Your absorbed fruit goes back to the backpack (callers check hasRoom first). Returns "stored"/"none".
local function shelveCurrent(data: any): string
	if data.Power.Fruit == "" then
		return "none"
	end
	table.insert(data.Storage, newStored(data.Power))
	data.Power = table.clone(NO_POWER)
	return "stored"
end

local function eatFX(player: Player, record: any)
	Net.FireAll("PowerFX", player.UserId, "Eat", record.Fruit, record.Mut)
end

-- Tree actions ----------------------------------------------------------------------------

local function onEat(player: Player, uid: string, index: number): (boolean, string)
	local data = DataService.Get(player)
	if not data or not ripeSlot(data, uid, index) then
		return false, "That fruit isn't ripe yet!"
	end
	if not nearTree(player, uid) then
		return false, "Walk up to the tree to absorb its fruit."
	end
	if data.Power.Fruit ~= "" and not hasRoom(data) then
		return false, "Your backpack is full! Sell a fruit first."
	end
	local taken = GardenService.TakeFruit(player, uid, index)
	if not taken or not Fruits.Get(taken.Fruit) then
		return false, "That fruit isn't ripe yet!"
	end
	local previous = data.Power.Fruit ~= "" and fruitName(data.Power) or nil
	local shelved = shelveCurrent(data)
	data.Power = taken
	replicate(player, data)
	eatFX(player, taken)
	local extra = shelved == "stored" and ` Your {previous} went back to your backpack.` or ""
	QuestService.Record(player, "Absorb")
	AchievementService.Mark(player, "Absorbed", taken.Fruit)
	return true, `You absorbed the {fruitName(taken)} ({Format.Kg(taken.Kg)})!{extra}`
end

local function onPluck(player: Player, uid: string, index: number): (boolean, string)
	local data = DataService.Get(player)
	if not data or not ripeSlot(data, uid, index) then
		return false, "That fruit isn't ripe yet!"
	end
	if not hasRoom(data) then
		return false, `Your backpack is full ({Economy.StorageCap(data)} fruits). Sell one first.`
	end
	if not nearTree(player, uid) then
		return false, "Walk up to the tree to pick its fruit."
	end
	local taken = GardenService.TakeFruit(player, uid, index)
	if not taken then
		return false, "That fruit isn't ripe yet!"
	end
	table.insert(data.Storage, newStored(taken))
	replicate(player, data)
	return true, `Picked the {fruitName(taken)} ({Format.Kg(taken.Kg)}) into your backpack.`
end

local function onSellHanging(player: Player, uid: string, index: number): (boolean, string)
	local data = DataService.Get(player)
	local slot = data and ripeSlot(data, uid, index)
	if not data or not slot then
		return false, "That fruit isn't ripe yet!"
	end
	if not nearTree(player, uid) then
		return false, "Walk up to the tree to sell its fruit."
	end
	local taken = GardenService.TakeFruit(player, uid, index)
	if not taken then
		return false, "That fruit isn't ripe yet!"
	end
	local value = math.floor(Economy.FruitValue(taken.Fruit, taken.Mut, taken.Kg) * Economy.CashMultiplier(data))
	CashService.Add(player, value, "SellFruit")
	QuestService.Record(player, "Sell")
	return true, `Sold the {fruitName(taken)} for {Format.Cash(value)}!`
end

-- Storage actions -------------------------------------------------------------------------

local function onSellStored(player: Player, id: string): (boolean, string)
	local data = DataService.Get(player)
	local index = data and storageIndex(data, id)
	if not data or not index then
		return false, "That fruit isn't in your backpack."
	end
	if channels[player] then
		return false, "You're busy absorbing!"
	end
	local stored = table.remove(data.Storage, index)
	local value = math.floor(Economy.FruitValue(stored.Fruit, stored.Mut, stored.Kg) * Economy.CashMultiplier(data))
	replicate(player, data)
	CashService.Add(player, value, "SellFruit")
	QuestService.Record(player, "Sell")
	return true, `Sold the {fruitName(stored)} for {Format.Cash(value)}!`
end

-- Swap the stored fruit in: it becomes your power, your old fruit takes its storage slot.
local function swapIn(player: Player, data: any, id: string): (boolean, string)
	local index = storageIndex(data, id)
	if not index then
		return false, "That fruit isn't in your backpack any more."
	end
	local stored = data.Storage[index]
	if data.Power.Fruit ~= "" then
		local previous = newStored(data.Power)
		data.Storage[index] = previous
		remap(data, stored.Id, previous.Id) -- your old fruit takes the same hotbar / battle slot
	else
		table.remove(data.Storage, index)
	end
	data.Power = { Fruit = stored.Fruit, Mut = stored.Mut, Kg = stored.Kg }
	replicate(player, data)
	eatFX(player, data.Power)
	QuestService.Record(player, "Absorb")
	AchievementService.Mark(player, "Absorbed", data.Power.Fruit)
	return true, `You absorbed the {fruitName(data.Power)}! Its powers are yours.`
end

local function endChannel(player: Player)
	local channel = channels[player]
	if channel and channel.Connection then
		channel.Connection:Disconnect()
	end
	channels[player] = nil
end

local function cancelEat(player: Player, reason: string)
	if channels[player] then
		endChannel(player)
		Net.Fire("EatProgress", player, "cancel", 0, reason)
	end
end

local function onEatStored(player: Player, id: string): (boolean, string, number?)
	local data = DataService.Get(player)
	if not data or not storageIndex(data, id) then
		return false, "That fruit isn't in your backpack."
	end
	if channels[player] then
		return false, "You're already absorbing!"
	end
	if player:GetAttribute("BossFight") then
		return false, "You can't switch fruits during a boss fight!"
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false, "You can't absorb right now."
	end
	if not inCombatArea(player) then
		return swapIn(player, data, id)
	end
	if not table.find(data.Battle, id) then
		return false, "In battle you can only swap to fruits in your battle slots!"
	end

	-- combat area: channel, cancelled by any damage
	nextToken += 1
	local token = nextToken
	local lastHealth = humanoid.Health
	local channel: Channel = { Token = token }
	channel.Connection = humanoid.HealthChanged:Connect(function(health)
		if health < lastHealth - 0.01 then
			cancelEat(player, "You took damage!")
		end
		lastHealth = health
	end)
	channels[player] = channel
	local seconds = GameSettings.EatSeconds
	Net.Fire("EatProgress", player, "start", seconds, data.Storage[storageIndex(data, id) :: number].Fruit)
	task.delay(seconds, function()
		local current = channels[player]
		if not current or current.Token ~= token then
			return
		end
		endChannel(player)
		local live = DataService.Get(player)
		if not live or player:GetAttribute("BossFight") then
			Net.Fire("EatProgress", player, "cancel", 0, "You can't switch fruits right now.")
			return
		end
		local ok, message = swapIn(player, live, id)
		Net.Fire("EatProgress", player, ok and "done" or "cancel", 0, message)
	end)
	return true, "Absorbing...", seconds
end

local function onUnequip(player: Player): (boolean, string)
	local data = DataService.Get(player)
	if not data or data.Power.Fruit == "" then
		return false, "You haven't absorbed a fruit."
	end
	if not hasRoom(data) then
		return false, "Your backpack is full."
	end
	if inCombatArea(player) then
		return false, "You can't un-absorb in a combat area."
	end
	local name = fruitName(data.Power)
	shelveCurrent(data)
	replicate(player, data)
	Net.FireAll("PowerFX", player.UserId, "Unequip", "", "")
	return true, `Your {name} went back to your backpack.`
end

-- Hotbar / battle slots ---------------------------------------------------------------------

local function validItem(data: any, key: string): boolean
	local kind, ref = key:sub(1, 2), key:sub(3)
	if kind == "S:" then
		return Fruits.Get(ref) ~= nil
	elseif kind == "F:" then
		return storageIndex(data, ref) ~= nil
	elseif kind == "P:" then
		return Witch.PotionById[ref] ~= nil
	elseif kind == "K:" then
		return tonumber(ref) ~= nil
	elseif kind == "B:" then
		return Packs.BoosterById[ref] ~= nil
	end
	return false
end

local function onSetHotbar(player: Player, slot: number, key: string)
	local data = DataService.Get(player)
	if not data or slot < 1 or slot > GameSettings.HotbarSlots then
		return
	end
	if key ~= "" and not validItem(data, key) then
		return
	end
	-- an item lives on one slot only: moving it clears its old slot
	for other, existing in data.Hotbar do
		if existing == key then
			data.Hotbar[other] = nil
		end
	end
	data.Hotbar[tostring(slot)] = key ~= "" and key or nil
	DataService.Update(player, "Hotbar", function()
		return nil
	end)
end

local function onSetBattle(player: Player, slot: number, id: string): (boolean, string)
	local data = DataService.Get(player)
	if not data then
		return false, "Still loading..."
	end
	local count = Economy.BattleSlotCount(data)
	if slot < 1 or slot > count then
		return false, count == 0 and "Buy a battle slot first!" or "You don't have that battle slot."
	end
	if inCombatArea(player) then
		return false, "Change battle slots outside combat areas."
	end
	if id ~= "" and not storageIndex(data, id) then
		return false, "That fruit isn't in your backpack."
	end
	local list = {}
	for i = 1, count do
		local current = data.Battle[i]
		if current and current ~= id then
			list[i] = current
		end
	end
	list[slot] = id ~= "" and id or nil
	local packed = {}
	for i = 1, count do
		if list[i] then
			table.insert(packed, list[i])
		end
	end
	data.Battle = packed
	DataService.Update(player, "Battle", function()
		return nil
	end)
	return true, id ~= "" and "Added to your battle slots!" or "Removed from your battle slots."
end

local function onBuyBattleSlot(player: Player): (boolean, string)
	local data = DataService.Get(player)
	if not data then
		return false, "Still loading..."
	end
	if (data.BattleSlots or 0) >= 1 then
		return false, "You already own this battle slot! More are in the Store."
	end
	if not CashService.Spend(player, GameSettings.BattleSlotPrice, "BattleSlot") then
		return false, `You need {Format.Cash(GameSettings.BattleSlotPrice)} for a battle slot.`
	end
	DataService.Set(player, "BattleSlots", 1)
	DataService.SaveNow(player)
	return true, "⚔️ Battle slot unlocked! Put a fruit in it from your backpack."
end

-- Public API ------------------------------------------------------------------------------

function PowerService.GetEquipped(player: Player): (string, string)
	return player:GetAttribute("EquippedFruit") or "", player:GetAttribute("EquippedMutation") or ""
end

function PowerService.Init()
	Net.OnInvoke("EatFruit", onEat)
	Net.OnInvoke("PluckFruit", onPluck)
	Net.OnInvoke("SellHanging", onSellHanging)
	Net.OnInvoke("SellStored", onSellStored)
	Net.OnInvoke("EatStored", onEatStored)
	Net.OnInvoke("Unequip", onUnequip)
	Net.On("SetHotbar", onSetHotbar)
	Net.OnInvoke("SetBattle", onSetBattle)
	Net.OnInvoke("BuyBattleSlot", onBuyBattleSlot)
	Net.On("CancelEat", function(player)
		cancelEat(player, "Stopped absorbing.")
	end)
end

function PowerService.Start()
	-- restore the eaten fruit's power on join
	BaseService.BaseAssigned:Connect(function(player: Player)
		local data = DataService.Get(player)
		if not data then
			return
		end
		if data.Power.Fruit ~= "" and not Fruits.Get(data.Power.Fruit) then
			DataService.Set(player, "Power", table.clone(NO_POWER)) -- fruit removed from the game
		end
		setAttributes(player, data.Power)
	end)
	Players.PlayerRemoving:Connect(endChannel)
	local function onCharacter(player: Player)
		player.CharacterRemoving:Connect(function()
			cancelEat(player, "")
		end)
	end
	Players.PlayerAdded:Connect(onCharacter)
	for _, player in Players:GetPlayers() do
		onCharacter(player)
	end
end

return PowerService
