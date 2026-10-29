--!strict
-- The only place Cash is ever added or removed. Amounts always come from server code,
-- never from the client. Also maintains the leaderstats "Cash" display.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Format = require(ReplicatedStorage.Shared.Util.Format)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local DataService = require(script.Parent.DataService)

local CashService = {}

CashService.Changed = Signal.new() -- (player, newCash, delta, reason)

local function validAmount(amount: number): boolean
	return type(amount) == "number" and amount == amount and amount > 0 and amount < math.huge
end

local function updateLeaderstats(player: Player, cash: number)
	local stats = player:FindFirstChild("leaderstats")
	local value = stats and stats:FindFirstChild("Cash")
	if value and value:IsA("StringValue") then
		value.Value = Format.Cash(cash)
	end
end

function CashService.Get(player: Player): number
	local data = DataService.Get(player)
	return data and data.Cash or 0
end

function CashService.Add(player: Player, amount: number, reason: string): boolean
	if not validAmount(amount) or not DataService.IsLoaded(player) then
		return false
	end
	local newCash = 0
	DataService.Update(player, "Cash", function(cash)
		newCash = cash + amount
		return newCash
	end)
	DataService.Update(player, "Stats", function(stats)
		stats.CashEarned += amount
		return nil
	end)
	updateLeaderstats(player, newCash)
	CashService.Changed:Fire(player, newCash, amount, reason)
	return true
end

-- Returns false (and changes nothing) if the player can't afford it.
function CashService.Spend(player: Player, amount: number, reason: string): boolean
	if not validAmount(amount) or CashService.Get(player) < amount then
		return false
	end
	local newCash = 0
	DataService.Update(player, "Cash", function(cash)
		newCash = cash - amount
		return newCash
	end)
	updateLeaderstats(player, newCash)
	CashService.Changed:Fire(player, newCash, -amount, reason)
	return true
end

function CashService.Init() end

function CashService.Start()
	DataService.ProfileLoaded:Connect(function(player: Player, data)
		local stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		local cash = Instance.new("StringValue")
		cash.Name = "Cash"
		cash.Value = Format.Cash(data.Cash)
		cash.Parent = stats
		stats.Parent = player
	end)
end

return CashService
