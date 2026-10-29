--!strict
-- Seed shop with a global, synchronized restock (Grow-a-Garden style).
--
-- Every ShopRestockSeconds a new "window" starts. The stock for a window is generated from
-- Random.new(window, SECRET_SALT), so EVERY server shows the exact same stock with no
-- cross-server messaging, and the countdown is identical everywhere. The salt lives only
-- on the server, so clients cannot predict future restocks.
--
-- Stock is per player: everyone can buy what's shown, up to its quantity. Purchases are
-- saved (ShopWindow/ShopBought) so rejoining can't reset your remaining stock.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Fruits = require(Shared.Config.Fruits)
local Rarities = require(Shared.Config.Rarities)
local GameSettings = require(Shared.Config.GameSettings)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local DataService = require(script.Parent.DataService)
local QuestService = require(script.Parent.QuestService)
local CashService = require(script.Parent.CashService)
local AnnouncementService = require(script.Parent.AnnouncementService)

local ShopService = {}

local SECRET_SALT = 7_340_219 -- change to reshuffle all future restocks
local RESTOCK = GameSettings.ShopRestockSeconds

export type ShopState = { Window: number, EndsAt: number, Stock: { [string]: number } }

local debugWindowOffset = 0 -- Studio testing only (DevHook ForceRestock)
local current: ShopState = { Window = -1, EndsAt = 0, Stock = {} }

local function windowNow(): number
	return math.floor(os.time() / RESTOCK) + debugWindowOffset
end

function ShopService.GenerateStock(window: number): { [string]: number }
	local rng = Random.new(window * 1_000_003 + SECRET_SALT)
	local stock = {}
	for _, fruit in Fruits.List do
		-- always draw both numbers so one fruit's result never shifts another's
		local roll = rng:NextNumber()
		local quantity = rng:NextInteger(fruit.StockMin, fruit.StockMax)
		if roll < fruit.StockChance then
			stock[fruit.Id] = quantity
		end
	end
	return stock
end

local function announceRareStock(stock: { [string]: number })
	for _, fruit in Fruits.List do
		local rarity = Rarities.Get(fruit.Rarity)
		if stock[fruit.Id] and rarity.Rank >= GameSettings.ShopAnnounceMinRank then
			AnnouncementService.Announce(`🌟 {fruit.DisplayName:upper()} SEEDS ARE IN STOCK! 🌟`, rarity.Color)
		end
	end
end

local function refresh(force: boolean?)
	local window = windowNow()
	if window == current.Window and not force then
		return
	end
	local first = current.Window == -1
	current = {
		Window = window,
		EndsAt = (window - debugWindowOffset + 1) * RESTOCK,
		Stock = ShopService.GenerateStock(window),
	}
	Net.FireAll("ShopSync", current)
	if not first then
		announceRareStock(current.Stock)
	end
end

function ShopService.GetState(): ShopState
	return current
end

local function onBuySeed(player: Player, fruitId: string): (boolean, string)
	local data = DataService.Get(player)
	local fruit = Fruits.Get(fruitId)
	if not data or not fruit then
		return false, "Unknown seed."
	end
	refresh()
	if data.ShopWindow ~= current.Window then
		DataService.Set(player, "ShopBought", {})
		DataService.Set(player, "ShopWindow", current.Window)
	end
	local inStock = current.Stock[fruitId] or 0
	local bought = data.ShopBought[fruitId] or 0
	if bought >= inStock then
		return false, `{fruit.DisplayName} is out of stock!`
	end
	if not CashService.Spend(player, fruit.SeedPrice, `BuySeed:{fruitId}`) then
		return false, `You need {Format.Cash(fruit.SeedPrice)} for that.`
	end
	DataService.Update(player, "ShopBought", function(map)
		map[fruitId] = bought + 1
		return nil
	end)
	DataService.Update(player, "Seeds", function(seeds)
		seeds[fruitId] = (seeds[fruitId] or 0) + 1
		return nil
	end)
	QuestService.Record(player, "BuySeed")
	return true, `Bought a {fruit.DisplayName} seed!`
end

-- Studio/test helper (DevHook only): jump to the next restock immediately.
function ShopService.DebugForceRestock()
	if RunService:IsStudio() then
		debugWindowOffset += 1
		refresh(true)
	end
end

-- HUD Shop button: drop the player in front of the stall; they open it with the prompt (E).
-- Using it also counts for the tutorial's "visit the seed shop" step.
local function teleportToShop(player: Player)
	QuestService.Record(player, "ShopVisit")
	local character = player.Character
	local hub = workspace:FindFirstChild("Hub")
	local stall = hub and hub:FindFirstChild("SeedShop") :: Model?
	if not character or not character:FindFirstChild("HumanoidRootPart") or not stall then
		return
	end
	local stallCf = stall:GetPivot() -- front of the stall faces LookVector
	local spot = stallCf.Position + stallCf.LookVector * 13 + Vector3.new(0, 3.5, 0)
	character:PivotTo(CFrame.lookAt(spot, Vector3.new(stallCf.Position.X, spot.Y, stallCf.Position.Z)))
end

function ShopService.Init()
	Net.On("GoToShop", teleportToShop)
	Net.OnInvoke("BuySeed", onBuySeed)
	Net.OnInvoke("GetShop", function()
		refresh()
		return current
	end)
end

function ShopService.Start()
	refresh()
	task.spawn(function()
		while true do
			task.wait(1)
			refresh()
		end
	end)
end

return ShopService
