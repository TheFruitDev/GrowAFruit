--!strict
-- Single entry point for all client <-> server networking.
--
-- Every remote is declared in DEFINITIONS. Client -> server remotes declare their argument
-- types; the server rejects calls with wrong types, NaN/inf numbers, oversized strings, or
-- that exceed the per-player rate limit. Handlers never see unvalidated input.
--
-- Server: Net.On(name, fn(player, ...)), Net.OnInvoke(name, fn(player, ...) -> ...),
--         Net.Fire(name, player, ...), Net.FireAll(name, ...)
-- Client: Net.Listen(name, fn(...)), Net.Send(name, ...), Net.Invoke(name, ...)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local GameSettings = require(script.Parent.Config.GameSettings)

type ArgType = "number" | "integer" | "string" | "boolean"
type Definition = {
	Kind: "Event" | "Function",
	Direction: "ToServer" | "ToClient",
	Args: { ArgType }?,
	Rate: { PerSecond: number, Burst: number }?,
}

local MAX_STRING_LENGTH = 100

local DEFINITIONS: { [string]: Definition } = {
	-- client -> server
	ClientReady = { Kind = "Event", Direction = "ToServer", Args = {}, Rate = { PerSecond = 0.2, Burst = 2 } },
	GoToBase = { Kind = "Event", Direction = "ToServer", Args = {}, Rate = { PerSecond = 0.5, Burst = 2 } },
	GoToShop = { Kind = "Event", Direction = "ToServer", Args = {}, Rate = { PerSecond = 0.5, Burst = 2 } },
	OpenEgg = { Kind = "Function", Direction = "ToServer", Args = { "string", "integer" }, Rate = { PerSecond = 2, Burst = 3 } }, -- (eggId, count) -> ok, message, { petIds }
	PetAction = { Kind = "Function", Direction = "ToServer", Args = { "string", "string" }, Rate = { PerSecond = 4, Burst = 6 } }, -- ("Equip"|"Unequip"|"Sell"|"BuySlot"|"BuyStorage"|"BuyMulti"|"BuyAuto", petUid) -> ok, message
	WitchAction = { Kind = "Function", Direction = "ToServer", Args = { "string", "string" }, Rate = { PerSecond = 4, Burst = 6 } }, -- ("ClaimPerk", perkId) | ("Drink", potionId) -> ok, message
	TrialAction = { Kind = "Function", Direction = "ToServer", Args = { "string" }, Rate = { PerSecond = 2, Burst = 4 } }, -- ("Start"|"Leave") -> ok, message
	RedeemCode = { Kind = "Function", Direction = "ToServer", Args = { "string" }, Rate = { PerSecond = 1, Burst = 3 } }, -- (code) -> ok, message
	OpenPack = { Kind = "Function", Direction = "ToServer", Args = { "string" }, Rate = { PerSecond = 2, Burst = 3 } }, -- (zoneId as string) -> ok, message, { Kind, Id }
	UseBooster = { Kind = "Function", Direction = "ToServer", Args = { "string" }, Rate = { PerSecond = 2, Burst = 3 } }, -- (boosterId) -> ok, message
	TeleportZone = { Kind = "Function", Direction = "ToServer", Args = { "integer" }, Rate = { PerSecond = 1, Burst = 3 } }, -- (zoneId) Zone Teleport pass -> ok, message
	GoToHall = { Kind = "Event", Direction = "ToServer", Args = {}, Rate = { PerSecond = 0.5, Burst = 2 } },
	ClaimPlaytimeGift = { Kind = "Function", Direction = "ToServer", Args = { "integer" }, Rate = { PerSecond = 3, Burst = 5 } }, -- (giftIndex 1-8) -> ok, message
	BuySeed = { Kind = "Function", Direction = "ToServer", Args = { "string" }, Rate = { PerSecond = 4, Burst = 8 } }, -- (fruitId) -> ok, message
	PlantSeed = { Kind = "Function", Direction = "ToServer", Args = { "string", "number", "number" }, Rate = { PerSecond = 4, Burst = 8 } }, -- (fruitId, plotX, plotZ) -> ok, message
	SellPlant = { Kind = "Function", Direction = "ToServer", Args = { "string" }, Rate = { PerSecond = 2, Burst = 4 } }, -- (plantUid) -> ok, message
	GetShop = { Kind = "Function", Direction = "ToServer", Args = {}, Rate = { PerSecond = 1, Burst = 3 } }, -- () -> shopState
	EatFruit = { Kind = "Function", Direction = "ToServer", Args = { "string", "integer" }, Rate = { PerSecond = 2, Burst = 3 } }, -- (plantUid, slot) -> ok, message
	Unequip = { Kind = "Function", Direction = "ToServer", Args = {}, Rate = { PerSecond = 2, Burst = 3 } }, -- () -> ok, message (puts your power into storage)
	PluckFruit = { Kind = "Function", Direction = "ToServer", Args = { "string", "integer" }, Rate = { PerSecond = 3, Burst = 5 } }, -- (plantUid, slot) -> ok, message
	SellHanging = { Kind = "Function", Direction = "ToServer", Args = { "string", "integer" }, Rate = { PerSecond = 3, Burst = 5 } }, -- (plantUid, slot) -> ok, message
	SellStored = { Kind = "Function", Direction = "ToServer", Args = { "string" }, Rate = { PerSecond = 3, Burst = 5 } }, -- (storageId) -> ok, message
	EatStored = { Kind = "Function", Direction = "ToServer", Args = { "string" }, Rate = { PerSecond = 2, Burst = 3 } }, -- (storageId) -> ok, message, channelSeconds
	CancelEat = { Kind = "Event", Direction = "ToServer", Args = {}, Rate = { PerSecond = 2, Burst = 3 } },
	SetHotbar = { Kind = "Event", Direction = "ToServer", Args = { "integer", "string" }, Rate = { PerSecond = 20, Burst = 20 } }, -- (slot 1-9, itemKey or "")
	SetBattle = { Kind = "Function", Direction = "ToServer", Args = { "integer", "string" }, Rate = { PerSecond = 4, Burst = 6 } }, -- (battleSlot, storageId or "") -> ok, message
	CapsuleAction = { Kind = "Function", Direction = "ToServer", Args = { "integer", "string" }, Rate = { PerSecond = 3, Burst = 5 } }, -- (capsule 1-4, storageId or "") -> ok, message: buy / place / swap / take out
	SetHover = { Kind = "Event", Direction = "ToServer", Args = { "boolean" }, Rate = { PerSecond = 4, Burst = 6 } }, -- (on) hover travel on/off
	Dodge = { Kind = "Event", Direction = "ToServer", Args = {}, Rate = { PerSecond = 2, Burst = 3 } }, -- () quick roll: a moment of invulnerability (cooldown on the server)
	SetHoverLevel = { Kind = "Event", Direction = "ToServer", Args = { "integer" }, Rate = { PerSecond = 3, Burst = 6 } }, -- (level, -1 = highest) Hover Speed level to hover at (saved)
	BuyBattleSlot = { Kind = "Function", Direction = "ToServer", Args = {}, Rate = { PerSecond = 1, Burst = 2 } }, -- () -> ok, message
	AchievementAction = { Kind = "Function", Direction = "ToServer", Args = { "string", "string" }, Rate = { PerSecond = 4, Burst = 6 } }, -- ("Claim"|"Buy"|"Title", id) -> ok, message
	QuestAction = { Kind = "Function", Direction = "ToServer", Args = { "string", "string" }, Rate = { PerSecond = 4, Burst = 6 } }, -- ("Accept"|"Claim"|"ClaimDaily"|"ClaimBonus"|"ClaimBrew", questId) -> ok, message
	BuyUpgrade = { Kind = "Function", Direction = "ToServer", Args = { "string", "integer" }, Rate = { PerSecond = 5, Burst = 8 } }, -- (upgradeId, levels 1-MaxBuy) -> ok, message
	LikePlot = { Kind = "Function", Direction = "ToServer", Args = { "integer" }, Rate = { PerSecond = 1, Burst = 3 } }, -- (baseId) -> ok, message
	StartStage = { Kind = "Function", Direction = "ToServer", Args = { "integer" }, Rate = { PerSecond = 1, Burst = 3 } }, -- (stageNumber) -> ok, message
	LeaveStage = { Kind = "Function", Direction = "ToServer", Args = {}, Rate = { PerSecond = 1, Burst = 3 } },
	UseAbility = { Kind = "Event", Direction = "ToServer", Args = { "string", "number", "number", "number" }, Rate = { PerSecond = 12, Burst = 16 } }, -- (slot, aimX, aimY, aimZ)

	BuyItem = { Kind = "Function", Direction = "ToServer", Args = { "string", "string" }, Rate = { PerSecond = 1, Burst = 3 } }, -- (kind "Pass"|"Product", key) -> ok, message
	ClaimGift = { Kind = "Function", Direction = "ToServer", Args = {}, Rate = { PerSecond = 1, Burst = 2 } }, -- () -> ok, message, nextGiftAt

	-- server -> client
	DataSync = { Kind = "Event", Direction = "ToClient" }, -- (key, value) or ("*", fullSnapshot)
	Notify = { Kind = "Event", Direction = "ToClient" }, -- (message, colorHex?)
	Announce = { Kind = "Event", Direction = "ToClient" }, -- (message, colorHex) big server-wide banner
	ShopSync = { Kind = "Event", Direction = "ToClient" }, -- (shopState) on every restock
	QuestDialog = { Kind = "Event", Direction = "ToClient" }, -- (npcId) talked to an NPC / the Quest Board
	PetAttack = { Kind = "Event", Direction = "ToClient" }, -- (ownerUserId, petSlot, targetPosition) a fighting pet hit something
	TutorialStep = { Kind = "Event", Direction = "ToClient" }, -- () Getting Started moved to its next step
	ChestOpened = { Kind = "Event", Direction = "ToClient" }, -- (chestId, cash, seedId or "")
	PlantGrown = { Kind = "Event", Direction = "ToClient" }, -- (plantUid, fruitId, bestMutationId)
	FruitRipened = { Kind = "Event", Direction = "ToClient" }, -- (plantUid, slot, fruitId, mutationId, kg, weightTierId, bestUpgraded)
	Collected = { Kind = "Event", Direction = "ToClient" }, -- (amount) collected at the plot collector
	OfflineEarnings = { Kind = "Event", Direction = "ToClient" }, -- (amount, seconds)
	AbilityFX = { Kind = "Event", Direction = "ToClient" }, -- (userId, fruitId, slot, origin, target) for other players' visuals
	MoveFX = { Kind = "Event", Direction = "ToClient" }, -- (kind, data) server-decided move visuals: chain hops, marks, summons, zones, freezes (ClientModules.MoveFX)
	DamageNumber = { Kind = "Event", Direction = "ToClient" }, -- (position, amount, colorHex, text?)
	PowerFX = { Kind = "Event", Direction = "ToClient" }, -- (userId, kind "Eat"/"Unequip", fruitId, mutationId)
	EatProgress = { Kind = "Event", Direction = "ToClient" }, -- (state "start"/"cancel"/"done", seconds?, fruitId?)
	ZoneEntered = { Kind = "Event", Direction = "ToClient" }, -- (zoneId, unlocked, recommendedRarity)
	BossDefeated = { Kind = "Event", Direction = "ToClient" }, -- (zoneId, bossName, cash, firstClear, seedsText)
	StageState = { Kind = "Event", Direction = "ToClient" }, -- (state) objective tracker
	StageResult = { Kind = "Event", Direction = "ToClient" }, -- (won, info)
	TrialState = { Kind = "Event", Direction = "ToClient" }, -- ({ Active, Name, Color, Wave, Waves, Left, Status }) trial HUD
	TrialResult = { Kind = "Event", Direction = "ToClient" }, -- (won, trialName)
	EnemyFX = { Kind = "Event", Direction = "ToClient" }, -- (kind, ...) telegraphs/projectiles
}

local IS_SERVER = RunService:IsServer()
local Net = {}

local remotesFolder: Folder

local function getRemote(name: string): Instance
	assert(DEFINITIONS[name], `Net: unknown remote '{name}'`)
	if IS_SERVER then
		return remotesFolder:FindFirstChild(name) :: Instance
	end
	return remotesFolder:WaitForChild(name)
end

-- Validation ----------------------------------------------------------------

local function validArg(value: any, expected: ArgType): boolean
	if expected == "number" or expected == "integer" then
		if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
			return false
		end
		return expected == "number" or value == math.floor(value)
	elseif expected == "string" then
		return type(value) == "string" and #value <= MAX_STRING_LENGTH and utf8.len(value) ~= nil
	elseif expected == "boolean" then
		return type(value) == "boolean"
	end
	return false
end

local function validArgs(def: Definition, ...: any): boolean
	local expected = def.Args or {}
	if select("#", ...) > #expected then
		return false
	end
	for i, argType in expected do
		if not validArg((select(i, ...)), argType) then
			return false
		end
	end
	return true
end

-- Rate limiting (token bucket per player per remote) --------------------------

local buckets: { [Player]: { [string]: { tokens: number, last: number } } } = {}

local function allow(player: Player, name: string, def: Definition): boolean
	local rate = def.Rate or GameSettings.DefaultRateLimit
	local perPlayer = buckets[player]
	if not perPlayer then
		perPlayer = {}
		buckets[player] = perPlayer
	end
	local now = os.clock()
	local bucket = perPlayer[name]
	if not bucket then
		bucket = { tokens = rate.Burst, last = now }
		perPlayer[name] = bucket
	end
	bucket.tokens = math.min(rate.Burst, bucket.tokens + (now - bucket.last) * rate.PerSecond)
	bucket.last = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

local function guard(name: string, player: Player, ...: any): boolean
	local def = DEFINITIONS[name]
	if def.Direction ~= "ToServer" then
		return false
	end
	if not allow(player, name, def) then
		return false
	end
	if not validArgs(def, ...) then
		warn(`Net: rejected {name} from {player.Name} (bad arguments)`)
		return false
	end
	return true
end

-- Server API -------------------------------------------------------------------

function Net.Init()
	if IS_SERVER then
		local existing = script.Parent:FindFirstChild("Remotes")
		if existing then
			existing:Destroy()
		end
		remotesFolder = Instance.new("Folder")
		remotesFolder.Name = "Remotes"
		for name, def in DEFINITIONS do
			local remote = Instance.new(def.Kind == "Event" and "RemoteEvent" or "RemoteFunction")
			remote.Name = name
			remote.Parent = remotesFolder
		end
		remotesFolder.Parent = script.Parent
		Players.PlayerRemoving:Connect(function(player)
			buckets[player] = nil
		end)
	else
		remotesFolder = script.Parent:WaitForChild("Remotes") :: Folder
	end
end

function Net.On(name: string, handler: (Player, ...any) -> ())
	assert(IS_SERVER, "Net.On is server-only")
	local remote = getRemote(name) :: RemoteEvent
	remote.OnServerEvent:Connect(function(player, ...)
		if guard(name, player, ...) then
			handler(player, ...)
		end
	end)
end

function Net.OnInvoke(name: string, handler: (Player, ...any) -> ...any)
	assert(IS_SERVER, "Net.OnInvoke is server-only")
	local remote = getRemote(name) :: RemoteFunction
	remote.OnServerInvoke = function(player, ...)
		if not guard(name, player, ...) then
			return false, "Rejected"
		end
		return handler(player, ...)
	end
end

function Net.Fire(name: string, player: Player, ...: any)
	assert(IS_SERVER, "Net.Fire is server-only")
	local remote = getRemote(name) :: RemoteEvent
	remote:FireClient(player, ...)
end

function Net.FireAll(name: string, ...: any)
	assert(IS_SERVER, "Net.FireAll is server-only")
	local remote = getRemote(name) :: RemoteEvent
	remote:FireAllClients(...)
end

-- Client API -------------------------------------------------------------------

function Net.Listen(name: string, handler: (...any) -> ())
	assert(not IS_SERVER, "Net.Listen is client-only")
	local remote = getRemote(name) :: RemoteEvent
	remote.OnClientEvent:Connect(handler)
end

function Net.Send(name: string, ...: any)
	assert(not IS_SERVER, "Net.Send is client-only")
	local remote = getRemote(name) :: RemoteEvent
	remote:FireServer(...)
end

function Net.Invoke(name: string, ...: any): ...any
	assert(not IS_SERVER, "Net.Invoke is client-only")
	local remote = getRemote(name) :: RemoteFunction
	return remote:InvokeServer(...)
end

return Net
