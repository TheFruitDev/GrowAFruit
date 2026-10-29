--!strict
-- Garden likes and the global leaderboards shown on the boards in the hub.
--
-- Likes: other players press "Like Garden" at your plot's gate (once per garden per day). Your
-- total is saved in data.Likes, shown on your plot sign and on the Most Liked board.
--
-- Leaderboards use OrderedDataStores (one per fruit for "heaviest fruit ever grown", one for likes).
-- Scores only go up, so a player's score is written when it improves (batched every
-- LeaderboardFlushSeconds) and the boards re-read the top entries every LeaderboardRefreshSeconds.
-- Weights are stored as grams (integers). If DataStores are unavailable the boards just say so.
--
-- Board parts: Workspace.Hub.Leaderboards.<Heaviest|Likes>.Screen.Board (SurfaceGui) with a
-- "Rows" frame the rows are written into.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Fruits = require(Shared.Config.Fruits)
local Rarities = require(Shared.Config.Rarities)
local GameSettings = require(Shared.Config.GameSettings)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local DataService = require(script.Parent.DataService)
local BaseService = require(script.Parent.BaseService)
local GardenService = require(script.Parent.GardenService)
local AnnouncementService = require(script.Parent.AnnouncementService)

local LeaderboardService = {}

local LIKES_SHOWN = 10
local ROW_HEIGHT = 34

local heaviestStores: { [string]: OrderedDataStore } = {}
local likesStore: OrderedDataStore? = nil
local dirtyRecords: { [number]: { [string]: number } } = {} -- [userId][fruitId] = kg
local dirtyLikes: { [number]: number } = {} -- [userId] = total
local names: { [number]: string } = {}
local serverBest: { [string]: { Kg: number, Name: string } } = {} -- this server's best, shown when DataStores fail

local function today(): number
	return os.time() // 86400
end

local function nameOf(userId: number): string
	if names[userId] then
		return names[userId]
	end
	local player = Players:GetPlayerByUserId(userId)
	if player then
		names[userId] = player.DisplayName
		return player.DisplayName
	end
	local ok, name = pcall(Players.GetNameFromUserIdAsync, Players, userId)
	names[userId] = ok and name or "???"
	return names[userId]
end

-- Likes -----------------------------------------------------------------------------------

local function onLike(player: Player, baseId: number): (boolean, string)
	local owner = BaseService.GetOwner(baseId)
	if not owner then
		return false, "Nobody owns that garden right now."
	end
	if owner == player then
		return false, "You can't like your own garden!"
	end
	local data = DataService.Get(player)
	local ownerData = DataService.Get(owner)
	if not data or not ownerData then
		return false, "Try again in a moment."
	end
	local key = tostring(owner.UserId)
	local day = today()
	if data.LikesGiven[key] == day then
		return false, `You already liked {owner.DisplayName}'s garden today. Come back tomorrow!`
	end
	DataService.Update(player, "LikesGiven", function(given)
		for k, d in given do
			if d < day then
				given[k] = nil -- keep the table small
			end
		end
		given[key] = day
		return nil
	end)
	DataService.Update(owner, "Likes", function(likes)
		return likes + 1
	end)
	dirtyLikes[owner.UserId] = ownerData.Likes
	BaseService.RefreshSign(owner)
	Net.Fire("Notify", owner, `\u{2764} {player.DisplayName} liked your garden! ({ownerData.Likes} likes)`, "FF6B9A")
	return true, `\u{2764} You liked {owner.DisplayName}'s garden!`
end

-- Records -----------------------------------------------------------------------------------

local function noteRecord(player: Player, fruitId: string, kg: number)
	dirtyRecords[player.UserId] = dirtyRecords[player.UserId] or {}
	dirtyRecords[player.UserId][fruitId] = kg
	local best = serverBest[fruitId]
	if not best or kg > best.Kg then
		local beaten = best ~= nil
		serverBest[fruitId] = { Kg = kg, Name = player.DisplayName }
		local fruit = Fruits.Get(fruitId)
		if beaten and fruit then
			AnnouncementService.Announce(`\u{1F3C6} {player.DisplayName} set a new server record: {Format.Kg(kg)} {fruit.DisplayName}!`, Color3.fromHex("FFC21A"))
		end
	end
end

local function flush()
	local records = dirtyRecords
	local likes = dirtyLikes
	dirtyRecords = {}
	dirtyLikes = {}
	for userId, perFruit in records do
		for fruitId, kg in perFruit do
			local store = heaviestStores[fruitId]
			if store then
				local grams = math.floor(kg * 1000)
				pcall(function()
					store:UpdateAsync(tostring(userId), function(old)
						return math.max(old or 0, grams)
					end)
				end)
			end
		end
	end
	for userId, total in likes do
		if likesStore then
			pcall(function()
				(likesStore :: OrderedDataStore):SetAsync(tostring(userId), total)
			end)
		end
	end
end

-- Boards ------------------------------------------------------------------------------------

local function boardRows(boardName: string): Frame?
	local hub = workspace:FindFirstChild("Hub")
	local boards = hub and hub:FindFirstChild("Leaderboards")
	local board = boards and boards:FindFirstChild(boardName)
	local screen = board and board:FindFirstChild("Screen")
	local gui = screen and screen:FindFirstChild("Board")
	return gui and gui:FindFirstChild("Rows") :: Frame? or nil
end

local function writeRows(rows: Frame, lines: { any })
	for _, child in rows:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	for i, line in lines do
		for col, text in { line[1], line[2] } do
			local label = Instance.new("TextLabel")
			label.Name = `Row{i}_{col}`
			label.LayoutOrder = i * 2 + col
			label.BackgroundTransparency = 1
			label.Size = UDim2.new(col == 1 and 0.55 or 0.45, 0, 0, ROW_HEIGHT)
			label.Font = Enum.Font.FredokaOne
			label.TextScaled = true
			label.TextXAlignment = col == 1 and Enum.TextXAlignment.Left or Enum.TextXAlignment.Right
			label.TextColor3 = col == 1 and (line[3] or Color3.new(1, 1, 1)) or Color3.fromHex("FFE9A8")
			label.Text = text
			local stroke = Instance.new("UIStroke")
			stroke.Thickness = 2
			stroke.Color = Color3.fromHex("2E1A0C")
			stroke.Parent = label
			label.Parent = rows
		end
	end
end

local function rarityColor(fruit: any): Color3
	return Rarities.Get(fruit.Rarity).Color
end

local function refreshBoards()
	local heavy = boardRows("Heaviest")
	if heavy then
		local lines = {}
		for _, fruit in Fruits.List do
			local text = "-"
			local store = heaviestStores[fruit.Id]
			local ok, pages = false, nil
			if store then
				ok, pages = pcall(function()
					return (store :: OrderedDataStore):GetSortedAsync(false, 1)
				end)
			end
			local entry = ok and pages and pages:GetCurrentPage()[1]
			if entry then
				text = `{Format.Kg(entry.value / 1000)}  {nameOf(tonumber(entry.key) or 0)}`
			elseif serverBest[fruit.Id] then
				text = `{Format.Kg(serverBest[fruit.Id].Kg)}  {serverBest[fruit.Id].Name}`
			end
			table.insert(lines, { fruit.DisplayName, text, rarityColor(fruit) })
		end
		writeRows(heavy, lines)
	end
	local liked = boardRows("Likes")
	if liked then
		local lines = {}
		local ok, pages = false, nil
		if likesStore then
			ok, pages = pcall(function()
				return (likesStore :: OrderedDataStore):GetSortedAsync(false, LIKES_SHOWN)
			end)
		end
		if ok and pages then
			for rank, entry in pages:GetCurrentPage() do
				table.insert(lines, { `#{rank}  {nameOf(tonumber(entry.key) or 0)}`, `\u{2764} {Format.Commas(entry.value)}` })
			end
		end
		if #lines == 0 then
			lines = { { "No likes yet!", "Be the first \u{2764}" } }
		end
		writeRows(liked, lines)
	end
end

-- Lifecycle --------------------------------------------------------------------------------

local function onProfileLoaded(player: Player, data: any)
	names[player.UserId] = player.DisplayName
	-- backfill records from trees grown before records existed
	for _, plant in data.Plants do
		if (plant.BestKg or 0) > (data.Records[plant.Fruit] or 0) then
			data.Records[plant.Fruit] = plant.BestKg
		end
	end
	for fruitId, kg in data.Records do
		noteRecord(player, fruitId, kg)
	end
	if data.Likes > 0 then
		dirtyLikes[player.UserId] = data.Likes
	end
end

function LeaderboardService.Init()
	local version = GameSettings.LeaderboardVersion
	local ok = pcall(function()
		for _, fruit in Fruits.List do
			heaviestStores[fruit.Id] = DataStoreService:GetOrderedDataStore(`Heaviest_{fruit.Id}_{version}`)
		end
		likesStore = DataStoreService:GetOrderedDataStore(`GardenLikes_{version}`)
	end)
	if not ok then
		warn("LeaderboardService: DataStores unavailable; boards show this server only")
	end
	Net.OnInvoke("LikePlot", onLike)
end

function LeaderboardService.Start()
	DataService.ProfileLoaded:Connect(onProfileLoaded)
	GardenService.RecordBeaten:Connect(noteRecord)
	Players.PlayerRemoving:Connect(function(player)
		task.defer(flush)
	end)
	task.spawn(function()
		task.wait(8)
		while true do
			pcall(flush)
			pcall(refreshBoards)
			task.wait(GameSettings.LeaderboardRefreshSeconds)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(GameSettings.LeaderboardFlushSeconds)
			pcall(flush)
		end
	end)
	game:BindToClose(flush)
end

return LeaderboardService
