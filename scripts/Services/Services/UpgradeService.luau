--!strict
-- Upgrades window purchases (Config/Upgrades). The client only says "buy N levels of X"; the
-- server checks the zone cap and the price (Economy.UpgradeAffordable) and charges once.
-- Also keeps the character's MaxHealth in sync with the Health upgrade.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Upgrades = require(Shared.Config.Upgrades)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local DataService = require(script.Parent.DataService)
local CashService = require(script.Parent.CashService)
local QuestService = require(script.Parent.QuestService)

local UpgradeService = {}

-- Max HP from the Health upgrade; keeps the same health fraction when it changes.
local function applyHealth(player: Player)
	local data = DataService.Get(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not data or not humanoid or humanoid.Health <= 0 then
		return
	end
	local fraction = humanoid.Health / math.max(humanoid.MaxHealth, 1)
	humanoid.MaxHealth = Economy.MaxHealth(data)
	humanoid.Health = humanoid.MaxHealth * math.clamp(fraction, 0, 1)
end

local function onBuy(player: Player, id: string, want: number): (boolean, string)
	local data = DataService.Get(player)
	local def = Upgrades.Get(id)
	if not def then
		return false, "Unknown upgrade."
	elseif not data then
		return false, "Still loading..."
	end
	want = math.clamp(want, 1, Upgrades.MaxBuy)
	local level = Economy.UpgradeLevel(data, id)
	if level >= Economy.UpgradeCap(data, id) then
		if def.Cap.Max and level >= def.Cap.Max then
			return false, `{def.Name} is maxed!`
		end
		return false, `Beat the next zone boss to raise the {def.Name} cap.`
	end
	local count, total = Economy.UpgradeAffordable(data, id, want)
	if count == 0 then
		return false, `You need {Format.Cash(Economy.UpgradeCost(id, level))}.`
	end
	if not CashService.Spend(player, total, "Upgrade:" .. id) then
		return false, "Not enough cash."
	end
	DataService.Update(player, "Upgrades", function(upgrades)
		upgrades[id] = level + count
		return nil
	end)
	if id == "Health" then
		applyHealth(player)
	end
	QuestService.Record(player, "Upgrade", nil, count)
	return true, `{def.Icon} {def.Name} {level + count}!`
end

-- Re-apply max HP (pets with Health buffs call this when you equip/unequip).
UpgradeService.ApplyHealth = applyHealth

function UpgradeService.Init()
	Net.OnInvoke("BuyUpgrade", onBuy)
end

function UpgradeService.Start()
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Humanoid", 10)
			DataService.WaitFor(player)
			applyHealth(player)
		end)
		if player.Character then
			task.spawn(applyHealth, player)
		end
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)
	DataService.ProfileLoaded:Connect(function(player)
		applyHealth(player)
	end)
end

return UpgradeService
