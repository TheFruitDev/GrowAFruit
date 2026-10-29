--!strict
-- Passive income from the 4 income capsules at the front of your plot.
--
--  * Capsule N unlocks once Zone N's boss is beaten; then you buy it with cash
--    (GameSettings.CapsulePrices, bought in order). data.CapsulesOwned = how many you own.
--  * Put ONE fruit from your backpack in a capsule (data.Capsules["N"] = { Id, Fruit, Mut, Kg }):
--    it earns Economy.CapsuleRate every second. Taking it out puts it back in the backpack and it
--    stops earning. Placing a fruit in a filled capsule swaps them.
--  * Cash is paid out every GameSettings.CapsulePayoutSeconds (no collecting).
--  * Offline: on join, time since LastOnline pays OfflineIncomeRate, capped by
--    Economy.OfflineCapSeconds. LastOnline is refreshed every 30 s while playing.
--  * Visuals: each plot's Capsules.CapsuleN shows its fruit (FruitSpot attachment), an Info
--    billboard and a ProximityPrompt whose text matches the owner's state.
-- Plants no longer earn (Collect stays as a no-op for old callers).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Fruits = require(Shared.Config.Fruits)
local Mutations = require(Shared.Config.Mutations)
local GameSettings = require(Shared.Config.GameSettings)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local DataService = require(script.Parent.DataService)
local QuestService = require(script.Parent.QuestService)
local CashService = require(script.Parent.CashService)
local BaseService = require(script.Parent.BaseService)

local IncomeService = {}

local HEARTBEAT_SECONDS = 30
local CAPSULE_DISTANCE = 16
local FRUIT_SIZE = 3

local ready: { [Player]: boolean } = {} -- offline income applied; safe to refresh LastOnline
local carry: { [Player]: number } = {} -- fractional cash between payouts
local plots: { [Player]: Model } = {}

local function fruitName(record: any): string
	local fruit = Fruits.Get(record.Fruit)
	local mutation = record.Mut ~= "" and Mutations.Get(record.Mut) or nil
	return (mutation and (mutation.DisplayName .. " ") or "") .. (fruit and fruit.DisplayName or "fruit")
end

-- Visuals -------------------------------------------------------------------------------------

local function capsuleModel(plot: Model, index: number): Model?
	local folder = plot:FindFirstChild("Capsules")
	return folder and folder:FindFirstChild(`Capsule{index}`) :: Model? or nil
end

local function placeFruit(capsule: Model, record: any?)
	local old = capsule:FindFirstChild("CapsuleFruit")
	if old then
		old:Destroy()
	end
	local spot = capsule:FindFirstChild("FruitSpot", true) :: Attachment?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local source = record and assets and assets:FindFirstChild("FruitModels") and assets.FruitModels:FindFirstChild(record.Fruit)
	if not spot or not record then
		return
	end
	if not source then
		-- no model yet (boss fruits): glowing placeholder orb in the fruit's colors
		local fruit = Fruits.Get(record.Fruit)
		local orb = Instance.new("Part")
		orb.Name = "CapsuleFruit"
		orb.Shape = Enum.PartType.Ball
		orb.Size = Vector3.one * 2.4
		orb.Material = Enum.Material.Neon
		orb.Color = fruit and fruit.Colors[1] or Color3.new(1, 1, 1)
		orb.CFrame = spot.WorldCFrame
		orb.Anchored = true
		orb.CanCollide = false
		orb.CanQuery = false
		orb.Parent = capsule
		return
	end
	local model = source:Clone()
	model.Name = "CapsuleFruit"
	if model:IsA("Model") then
		local _, box = model:GetBoundingBox()
		model:ScaleTo(model:GetScale() * FRUIT_SIZE / math.max(box.X, box.Y, box.Z))
		model:PivotTo(spot.WorldCFrame)
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			end
		end
	end
	model.Parent = capsule
end

local function refreshVisuals(player: Player)
	local plot = plots[player]
	local data = DataService.Get(player)
	if not plot or not data then
		return
	end
	for i = 1, GameSettings.CapsuleCount do
		local capsule = capsuleModel(plot, i)
		if capsule then
			local owned = i <= data.CapsulesOwned
			local record = data.Capsules[tostring(i)]
			capsule:SetAttribute("Owned", owned)
			placeFruit(capsule, owned and record or nil)
			local prompt = capsule:FindFirstChild("Prompt", true) :: ProximityPrompt?
			local info = capsule:FindFirstChild("InfoText", true) :: TextLabel?
			local glass = capsule:FindFirstChild("Glass") :: BasePart?
			local text, action
			-- only a capsule with a fruit in it shows a (small) label; the prompt explains the rest
			if owned and record then
				text = `{fruitName(record)}\n+{Format.Rate(Economy.CapsuleRate(record) * Economy.CashMultiplier(data))}`
				action = "Swap / Take out"
			elseif owned then
				text = ""
				action = "Place selected fruit"
			elseif i == data.CapsulesOwned + 1 and Economy.CapsuleUnlocked(data, i) then
				text = ""
				action = `Buy ({Format.Cash(GameSettings.CapsulePrices[i])})`
			else
				text = ""
				action = `Locked: beat the Zone {i} boss`
			end
			if info then
				info.Text = text
				local board = info:FindFirstAncestorOfClass("BillboardGui")
				if board then
					board.Enabled = text ~= ""
				end
			end
			if prompt then
				prompt.ActionText = action
				prompt.ObjectText = `Income Capsule {i}`
			end
			if glass then
				glass.Color = owned and Color3.fromHex("8FE8FF") or Color3.fromHex("7A7A88")
				glass.Transparency = owned and 0.55 or 0.35
			end
		end
	end
end

local function clearVisuals(plot: Model)
	for i = 1, GameSettings.CapsuleCount do
		local capsule = capsuleModel(plot, i)
		if capsule then
			placeFruit(capsule, nil)
			local info = capsule:FindFirstChild("InfoText", true) :: TextLabel?
			if info then
				info.Text = ""
			end
		end
	end
end

-- Inventory helpers (same rules as PowerService: hotbar / battle refs follow the backpack) -------

local function syncInventory(player: Player, data: any)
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
	for _, key in { "Storage", "Hotbar", "Battle", "Capsules" } do
		DataService.Update(player, key, function()
			return nil
		end)
	end
end

-- Actions ---------------------------------------------------------------------------------------

local function nearCapsule(player: Player, index: number): boolean
	local plot = plots[player]
	local capsule = plot and capsuleModel(plot, index)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return capsule ~= nil and root ~= nil and (root.Position - capsule:GetPivot().Position).Magnitude <= CAPSULE_DISTANCE
end

local function onCapsuleAction(player: Player, index: number, storageId: string): (boolean, string)
	local data = DataService.Get(player)
	if not data or index < 1 or index > GameSettings.CapsuleCount then
		return false, "That capsule doesn't exist."
	end
	if not nearCapsule(player, index) then
		return false, "Walk up to your capsule first."
	end
	local key = tostring(index)

	-- buy
	if index > data.CapsulesOwned then
		if index ~= data.CapsulesOwned + 1 then
			return false, `Unlock capsule {data.CapsulesOwned + 1} first.`
		end
		if not Economy.CapsuleUnlocked(data, index) then
			return false, `🔒 Beat the Zone {index} boss to unlock this capsule!`
		end
		local price = GameSettings.CapsulePrices[index]
		if not CashService.Spend(player, price, "Capsule") then
			return false, `You need {Format.Cash(price)} for this capsule.`
		end
		DataService.Set(player, "CapsulesOwned", index)
		DataService.SaveNow(player)
		refreshVisuals(player)
		return true, "💰 Capsule unlocked! Select a fruit in your hotbar and put it in."
	end

	local current = data.Capsules[key]
	-- place / swap
	if storageId ~= "" then
		local at
		for i, stored in data.Storage do
			if stored.Id == storageId then
				at = i
			end
		end
		if not at then
			return false, "That fruit isn't in your backpack."
		end
		local record = table.remove(data.Storage, at)
		if current then
			table.insert(data.Storage, { Id = HttpService:GenerateGUID(false):sub(1, 8), Fruit = current.Fruit, Mut = current.Mut, Kg = current.Kg })
		end
		data.Capsules[key] = { Id = record.Id, Fruit = record.Fruit, Mut = record.Mut, Kg = record.Kg }
		syncInventory(player, data)
		refreshVisuals(player)
		QuestService.Record(player, "Capsule")
		return true, `{fruitName(record)} now earns +{Format.Rate(Economy.CapsuleRate(record) * Economy.CashMultiplier(data))}!`
	end

	-- take out
	if not current then
		return false, "Select a fruit in your hotbar, then use the capsule."
	end
	if #data.Storage >= Economy.StorageCap(data) then
		return false, "Your backpack is full!"
	end
	table.insert(data.Storage, { Id = HttpService:GenerateGUID(false):sub(1, 8), Fruit = current.Fruit, Mut = current.Mut, Kg = current.Kg })
	data.Capsules[key] = nil
	syncInventory(player, data)
	refreshVisuals(player)
	return true, `Took out the {fruitName(current)}. It stopped earning.`
end

-- Payouts ---------------------------------------------------------------------------------------

-- Kept for old callers (GardenService): plants no longer hold cash.
function IncomeService.Collect(_player: Player, _uid: string): number
	return 0
end

-- Run once per session on join (GardenService calls this). Pays offline capsule income.
function IncomeService.ApplyOffline(player: Player): number
	local data = DataService.Get(player)
	if not data then
		return 0
	end
	local now = os.time()
	local lastOnline = data.LastOnline
	if lastOnline <= 0 or lastOnline > now then
		lastOnline = now
	end
	local seconds = math.clamp(now - lastOnline, 0, Economy.OfflineCapSeconds(data))
	local amount = math.floor(Economy.TotalCashRate(data) * seconds * GameSettings.OfflineIncomeRate)
	data.LastOnline = now
	ready[player] = true
	if amount >= 1 then
		CashService.Add(player, amount, "Offline")
		Net.Fire("OfflineEarnings", player, amount, seconds)
	end
	return amount
end

local function payout(dt: number)
	for player in ready do
		local data = DataService.Get(player)
		if data then
			local rate = Economy.TotalCashRate(data)
			if rate > 0 then
				local total = (carry[player] or 0) + rate * dt
				local whole = math.floor(total)
				carry[player] = total - whole
				if whole >= 1 then
					CashService.Add(player, whole, "Capsules")
				end
			end
		end
	end
end

function IncomeService.Init()
	Net.OnInvoke("CapsuleAction", onCapsuleAction)
end

function IncomeService.Start()
	BaseService.BaseAssigned:Connect(function(player: Player, plot: Model)
		plots[player] = plot
		local collector = plot:FindFirstChild("Collector")
		if collector then
			collector:Destroy() -- old plant-income collector (template is updated too)
		end
		refreshVisuals(player)
	end)
	BaseService.BaseReleased:Connect(function(player: Player)
		local plot = plots[player]
		if plot then
			clearVisuals(plot)
		end
		plots[player] = nil
	end)
	-- refresh capsule text when a boss is beaten (unlocks) or a pass changes the multiplier
	DataService.ProfileLoaded:Connect(function(player: Player)
		task.defer(refreshVisuals, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		ready[player] = nil
		carry[player] = nil
	end)
	task.spawn(function()
		local lastBosses: { [Player]: string } = {}
		while true do
			task.wait(GameSettings.CapsulePayoutSeconds)
			payout(GameSettings.CapsulePayoutSeconds)
			for player in ready do
				local data = DataService.Get(player)
				if data then
					local stamp = HttpService:JSONEncode(data.Bosses) .. HttpService:JSONEncode(data.Passes)
					if lastBosses[player] ~= stamp then
						lastBosses[player] = stamp
						refreshVisuals(player)
					end
				end
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(HEARTBEAT_SECONDS)
			local now = os.time()
			for player in ready do
				local data = DataService.Get(player)
				if data then
					data.LastOnline = now -- bookkeeping only
				end
			end
		end
	end)
end

return IncomeService
