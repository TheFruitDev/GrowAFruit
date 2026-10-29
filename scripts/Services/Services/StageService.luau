--!strict
-- Linear stages, played in a private arena copy per player (so several players can be in
-- different stages at once without interfering). Flow:
--   StartStage(n) -> validate unlock -> clone arena into a free slot -> teleport in -> 3-2-1
--   -> waves -> win (rewards, unlock next) or fail (death / leave / walked out) -> back home.
-- data.Stages.Highest = highest stage number cleared. Stage n is playable if n <= Highest + 1.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local Stages = require(Shared.Config.Stages)
local Enemies = require(Shared.Config.Enemies)
local Fruits = require(Shared.Config.Fruits)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local DataService = require(script.Parent.DataService)
local CashService = require(script.Parent.CashService)
local BaseService = require(script.Parent.BaseService)
local EnemyService = require(script.Parent.EnemyService)
local AnnouncementService = require(script.Parent.AnnouncementService)

local StageService = {}

local SLOT_ORIGIN = Vector3.new(3000, 41, 0)
local SLOT_SPACING = 260
local MAX_SLOTS = 16
local COUNTDOWN = 3
local LEASH = 140 -- leaving the arena by more than this ends the run

local runs: { [Player]: any } = {}
local slots: { [number]: boolean } = {}
local arenasFolder: Folder

local function pushState(run: any)
	local def = run.Stage
	Net.Fire("StageState", run.Player, {
		Active = true,
		Stage = def.Number,
		Name = def.Name,
		Zone = def.Zone,
		Objective = def.Objective,
		Wave = run.Wave,
		Waves = #def.Waves,
		Kills = run.Kills,
		Total = run.Total,
		Alive = run.Alive,
		Status = run.Status,
		Countdown = run.Countdown,
		NextWaveAt = run.NextWaveAt,
	})
end

local function markers(run: any, name: string): { BasePart }
	local list = {}
	for _, marker in run.Arena.Markers:GetChildren() do
		if marker.Name == name then
			table.insert(list, marker)
		end
	end
	return list
end

local function spawnEnemy(run: any, enemyId: string)
	local def = Enemies.Get(enemyId)
	if not def then
		return
	end
	-- bosses scale per zone only; regular enemies also per stage inside the zone
	local scale = def.Kind == "Boss" and 3 ^ (run.Stage.Zone - 1) or Stages.Scale(run.Stage.Number)
	local cf: CFrame
	if def.Kind == "Boss" then
		cf = markers(run, "BossSpawn")[1].CFrame
	else
		local spawns = markers(run, "EnemySpawn")
		local marker = spawns[math.random(1, #spawns)]
		cf = marker.CFrame + Vector3.new(math.random(-6, 6), 0, math.random(-6, 6))
	end
	EnemyService.Spawn(enemyId, cf, scale, run)
end

local function spawnWave(run: any, index: number)
	if run.Status ~= "Active" then
		return
	end
	local wave = run.Stage.Waves[index]
	if not wave then
		return
	end
	run.Wave = index
	for enemyId, count in wave do
		for _ = 1, count do
			spawnEnemy(run, enemyId)
		end
	end
	if run.Stage.Objective == "Survive" and index < #run.Stage.Waves then
		run.NextWaveAt = os.time() + (run.Stage.WaveInterval or 25)
	else
		run.NextWaveAt = 0
	end
	pushState(run)
end

local function cleanup(run: any, sendHome: boolean)
	if runs[run.Player] ~= run then
		return
	end
	runs[run.Player] = nil
	run.Status = "Done"
	EnemyService.ClearRun(run)
	for _, connection in run.Connections do
		connection:Disconnect()
	end
	if run.Arena then
		run.Arena:Destroy()
	end
	slots[run.Slot] = nil
	Net.Fire("StageState", run.Player, { Active = false })
	if sendHome then
		BaseService.TeleportToBase(run.Player)
	end
end

local function fail(run: any, reason: string)
	if run.Status == "Done" or run.Status == "Ended" then
		return
	end
	run.Status = "Ended"
	Net.Fire("StageResult", run.Player, false, { Stage = run.Stage.Number, Reason = reason })
	local character = run.Player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local dead = not humanoid or humanoid.Health <= 0
	if reason == "Left" then
		cleanup(run, true)
	else
		task.delay(3, function()
			cleanup(run, not dead)
		end)
	end
end

local function win(run: any)
	if run.Status ~= "Active" then
		return
	end
	run.Status = "Ended"
	local player = run.Player
	local def = run.Stage
	local data = DataService.Get(player)
	if not data then
		cleanup(run, true)
		return
	end
	local firstClear = def.Number > data.Stages.Highest
	local cash = math.max(def.Reward, math.floor(Economy.TotalCashRate(data) * Stages.RewardSeconds))
	if firstClear then
		cash *= Stages.FirstClearMultiplier
	end
	cash += run.CashBonus
	CashService.Add(player, cash, `Stage{def.Number}`)

	local seeds = {}
	if firstClear and def.FirstClearSeeds then
		DataService.Update(player, "Seeds", function(map)
			for fruitId, count in def.FirstClearSeeds do
				if Fruits.Get(fruitId) then
					map[fruitId] = (map[fruitId] or 0) + count
					seeds[fruitId] = count
				end
			end
			return nil
		end)
	end
	DataService.Update(player, "Stages", function(stages)
		stages.Highest = math.max(stages.Highest, def.Number)
		return nil
	end)
	DataService.Update(player, "Stats", function(stats)
		stats.Kills += run.Kills
		if def.Objective == "Boss" then
			stats.BossKills += 1
		end
		return nil
	end)
	DataService.SaveNow(player)

	if firstClear and def.Objective == "Boss" then
		local zone = Stages.Zones[def.Zone]
		AnnouncementService.Announce(`\u{1F451} {player.DisplayName} conquered {zone and zone.Name or "a zone"}!`, Color3.fromHex("FFC21A"))
	end
	Net.Fire("StageResult", player, true, {
		Stage = def.Number,
		Name = def.Name,
		Cash = cash,
		FirstClear = firstClear,
		Seeds = seeds,
		Kills = run.Kills,
		Time = os.clock() - run.StartedAt,
	})
	task.delay(5, function()
		cleanup(run, true)
	end)
end

local function checkProgress(run: any)
	if run.Status ~= "Active" or run.Alive > 0 then
		return
	end
	if run.Wave < #run.Stage.Waves then
		task.delay(1.5, function()
			if run.Status == "Active" and run.Alive == 0 and run.Wave < #run.Stage.Waves then
				spawnWave(run, run.Wave + 1)
			end
		end)
	else
		win(run)
	end
end

local function onStart(player: Player, number: number): (boolean, string)
	local data = DataService.Get(player)
	local def = Stages.Get(number)
	if not data or not def then
		return false, "That stage doesn't exist."
	end
	if number > data.Stages.Highest + 1 then
		return false, "Clear the previous stage first!"
	end
	if runs[player] then
		return false, "You're already in a stage."
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return false, "You can't start a stage right now."
	end
	local slot: number? = nil
	for i = 1, MAX_SLOTS do
		if not slots[i] then
			slot = i
			break
		end
	end
	if not slot then
		return false, "All arenas are busy, try again in a moment."
	end
	slots[slot] = true

	local template = ServerStorage.Assets.Arenas:FindFirstChild(`Zone{def.Zone}`) :: Model?
	if not template then
		slots[slot] = nil
		return false, "This zone isn't built yet."
	end
	local arena = template:Clone()
	arena.Name = `Run_{player.UserId}`
	arena:PivotTo(CFrame.new(SLOT_ORIGIN + Vector3.new((slot - 1) * SLOT_SPACING, 0, 0)))
	local folder = Instance.new("Folder")
	folder.Name = "Enemies"
	folder.Parent = arena
	arena.Parent = arenasFolder

	local run = {
		Player = player,
		Stage = def,
		Slot = slot,
		Arena = arena,
		Folder = folder,
		Center = arena:GetPivot().Position,
		Wave = 0,
		Alive = 0,
		Kills = 0,
		Total = def.Objective == "Boss" and 1 or Stages.TotalEnemies(def),
		CashBonus = 0,
		Status = "Countdown",
		Countdown = COUNTDOWN,
		NextWaveAt = 0,
		StartedAt = os.clock(),
		Connections = {},
	}
	run.SpawnMinions = function(count: number)
		for _ = 1, count do
			spawnEnemy(run, "Sproutling")
		end
	end
	runs[player] = run

	local spawnCf = markers(run, "PlayerSpawn")[1].CFrame
	character:PivotTo(spawnCf + Vector3.new(0, 3.5, 0))
	humanoid.Health = humanoid.MaxHealth
	table.insert(run.Connections, humanoid.Died:Connect(function()
		fail(run, "Defeated")
	end))
	pushState(run)

	task.spawn(function()
		for i = COUNTDOWN, 1, -1 do
			run.Countdown = i
			pushState(run)
			task.wait(1)
		end
		if runs[player] ~= run then
			return
		end
		run.Countdown = 0
		run.Status = "Active"
		run.StartedAt = os.clock()
		spawnWave(run, 1)
	end)
	return true, `Stage {def.Number}: {def.Name}`
end

local function onLeave(player: Player): (boolean, string)
	local run = runs[player]
	if not run then
		return false, "You're not in a stage."
	end
	fail(run, "Left")
	return true, "You left the stage."
end

function StageService.IsInStage(player: Player): boolean
	return runs[player] ~= nil
end

function StageService.Init()
	arenasFolder = Instance.new("Folder")
	arenasFolder.Name = "Arenas"
	arenasFolder.Parent = workspace
	Net.OnInvoke("StartStage", onStart)
	Net.OnInvoke("LeaveStage", onLeave)
end

function StageService.Start()
	EnemyService.Died:Connect(function(_model, def, run)
		if runs[run.Player] ~= run then
			return
		end
		run.Kills += 1
		run.CashBonus += def.CashBonus or 0
		pushState(run)
		if def.Kind == "Boss" then
			-- boss down = win, even if minions are still around
			EnemyService.ClearRun(run)
			win(run)
		else
			checkProgress(run)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local run = runs[player]
		if run then
			cleanup(run, false)
		end
	end)
	-- Survive timers + leash (teleporting home / falling out ends the run)
	task.spawn(function()
		while true do
			task.wait(0.5)
			for player, run in runs do
				if run.Status == "Active" then
					local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if root and (root.Position - run.Center).Magnitude > LEASH then
						fail(run, "Left")
					elseif run.NextWaveAt > 0 and os.time() >= run.NextWaveAt and run.Wave < #run.Stage.Waves then
						spawnWave(run, run.Wave + 1)
					end
				end
			end
		end
	end)
end

return StageService
