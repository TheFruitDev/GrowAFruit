--!strict
-- Quests (Config/Quests): NPC story chains, the Elder's tutorial and the daily Quest Board.
--
-- Other services report what players do with QuestService.Record(player, kind, info, amount);
-- every matching active quest moves forward. Story quests are accepted and handed in by talking
-- to their NPC (the dialog sends QuestAction "Accept"/"Claim"); daily quests are claimed from the
-- Quests window anywhere. All rewards are paid here, server-side.
--
-- NPCs are spawned at runtime on the invisible "NpcSpot" parts that TownGen builds (attribute
-- Npc = id), with a "Talk" prompt. The Quest Board model (Hub.Town.QuestBoard) gets one too.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Quests = require(Shared.Config.Quests)
local Zones = require(Shared.Config.Zones)
local Fruits = require(Shared.Config.Fruits)
local Witch = require(Shared.Config.Witch)
local Trials = require(Shared.Config.Trials)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local DataService = require(script.Parent.DataService)
local CashService = require(script.Parent.CashService)
local NpcOutfits = require(script.Parent.Parent.Modules.NpcOutfits)
local BaseService = require(script.Parent.BaseService)
local AchievementService = require(script.Parent.AchievementService)
local AnnouncementService = require(script.Parent.AnnouncementService)

local QuestService = {}

local NPC_TAG = "QuestNpc"
local TALK_DISTANCE = 16
local IDLE_ANIMATION = "rbxassetid://507766666" -- default R15 idle

-- Data helpers ---------------------------------------------------------------------------

-- Fill in missing fields (older profiles) and roll over the daily quests at UTC midnight.
local function prepare(player: Player, q: any)
	q.Active = q.Active or {}
	q.Done = q.Done or {}
	q.TutorialSub = q.TutorialSub or 0
	-- quests that no longer exist (old camp NPC chains, the old tutorial) are dropped
	for id in q.Active do
		if not Quests.ById[id] then
			q.Active[id] = nil
		end
	end
	local today = Quests.Today()
	if type(q.Daily) ~= "table" or q.Daily.Day ~= today then
		q.Daily = { Day = today, Ids = Quests.DailyFor(player.UserId, today), Progress = {}, Claimed = {}, Bonus = false }
	end
	-- Witch Hazel's daily brews, once her Venom quest is done (Config/Witch)
	if q.Done.W1 and (type(q.Witch) ~= "table" or q.Witch.Day ~= today) then
		q.Witch = { Day = today, Ids = Witch.DailyFor(player.UserId, today), Progress = {}, Claimed = {} }
	end
end

local function giveSeeds(player: Player, seeds: { [string]: number })
	DataService.Update(player, "Seeds", function(owned)
		for fruitId, count in seeds do
			owned[fruitId] = (owned[fruitId] or 0) + count
		end
		return nil
	end)
end

-- Pays a reward; returns a short description ("$1.2K + 1 Volt Seed").
local function payReward(player: Player, reward: any, zoneId: number): string
	local parts = {}
	local cash = Quests.RewardCash(reward, zoneId)
	if cash > 0 then
		CashService.Add(player, cash, "Quest")
		table.insert(parts, Format.Cash(cash))
	end
	local seeds: { [string]: number } = {}
	for fruitId, count in reward.Seeds or {} do
		seeds[fruitId] = (seeds[fruitId] or 0) + count
	end
	local zone = Zones.Get(reward.Zone or zoneId)
	if reward.BossSeed and zone then
		local pool = zone.BossSeedDrop.Pool
		for _ = 1, reward.BossSeed do
			local fruitId = pool[math.random(1, #pool)]
			seeds[fruitId] = (seeds[fruitId] or 0) + 1
		end
	end
	if next(seeds) then
		giveSeeds(player, seeds)
		for fruitId, count in seeds do
			local fruit = Fruits.Get(fruitId)
			table.insert(parts, `{count} {fruit and fruit.DisplayName or fruitId} Seed`)
		end
	end
	if reward.Pack then
		-- Gardening Pack of that zone (opened from the backpack, Config/Packs)
		local key = tostring(reward.Zone or zoneId)
		DataService.Update(player, "Packs", function(packs)
			packs = packs or {}
			packs[key] = (packs[key] or 0) + reward.Pack
			return packs
		end)
		table.insert(parts, `{reward.Pack} Gardening Pack`)
	end
	local trial = reward.Trial and Trials.ById[reward.Trial]
	if trial then
		-- awakening trial passive, forever (CombatService reads data.Trials)
		DataService.Update(player, "Trials", function(trials)
			trials[trial.Id] = true
			return nil
		end)
		AnnouncementService.Announce(`\u{1F525} {player.DisplayName} completed the {trial.Name}!`, Color3.fromHex(trial.Color))
		table.insert(parts, `{trial.Passive.Name} passive`)
	end
	return table.concat(parts, " + ")
end

-- Public: progress ----------------------------------------------------------------------------

-- Something happened that quests may count (see the kinds in Config/Quests).
function QuestService.Record(player: Player, kind: string, info: any?, amount: number?)
	if not DataService.IsLoaded(player) then
		return
	end
	local step = amount or 1
	local finished = {}
	local tutorialMoved = false
	DataService.Update(player, "Quests", function(q)
		prepare(player, q)
		-- Getting Started: the current tutorial step moves on when its action happens
		local stepsDone = q.Active.GS
		local tutorial = stepsDone and Quests.Tutorial[stepsDone + 1]
		if tutorial and Quests.Matches(tutorial :: any, kind, info) then
			q.TutorialSub += step
			if q.TutorialSub >= (tutorial.Count or 1) then
				q.TutorialSub = 0
				q.Active.GS = stepsDone + 1
				tutorialMoved = true
			end
		end
		for id, progress in q.Active do
			local def = Quests.ById[id]
			-- "bring me N tokens" quests show the tokens you're holding (handed in on claim)
			if def and def.Goal.Kind == "Token" then
				local data = DataService.Get(player)
				local held = math.min(def.Goal.Count, data and data.PetTokens or 0)
				if held >= def.Goal.Count and progress < def.Goal.Count then
					table.insert(finished, def)
				end
				q.Active[id] = held
				continue
			end
			if def and id ~= "GS" and progress < def.Goal.Count and Quests.Matches(def.Goal, kind, info) then
				q.Active[id] = math.min(def.Goal.Count, progress + step)
				if q.Active[id] >= def.Goal.Count then
					table.insert(finished, def)
				end
			end
		end
		for _, id in q.Daily.Ids do
			local def = Quests.DailyById[id]
			local progress = q.Daily.Progress[id] or 0
			if def and not q.Daily.Claimed[id] and progress < def.Goal.Count and Quests.Matches(def.Goal, kind, info) then
				q.Daily.Progress[id] = math.min(def.Goal.Count, progress + step)
				if q.Daily.Progress[id] >= def.Goal.Count then
					table.insert(finished, def)
				end
			end
		end
		for _, id in q.Witch and q.Witch.Ids or {} do
			local def = Witch.DailyById[id]
			local progress = q.Witch.Progress[id] or 0
			if def and not q.Witch.Claimed[id] and progress < def.Goal.Count and Quests.Matches(def.Goal, kind, info) then
				q.Witch.Progress[id] = math.min(def.Goal.Count, progress + step)
				if q.Witch.Progress[id] >= def.Goal.Count then
					table.insert(finished, { Title = def.Title, Npc = "Witch" })
				end
			end
		end
		return nil
	end)
	if tutorialMoved then
		Net.Fire("TutorialStep", player) -- Elder Bloom says what's next (TutorialController)
	end
	for _, def in finished do
		local npc = Quests.Npcs[def.Npc]
		local where = npc and `Talk to {npc.Name} for your reward!` or "Claim it in the Quests menu!"
		Net.Fire("Notify", player, `\u{2705} Quest complete: {def.Title}! {where}`, "5CE65C")
	end
end

-- Remotes -----------------------------------------------------------------------------------

-- The next quest an NPC offers this player (nil = chain finished or locked).
local function nextInChain(q: any, npcId: string): string?
	for _, id in Quests.Chains[npcId] or {} do
		if not q.Done[id] then
			return id
		end
	end
	return nil
end

local function nearNpc(player: Player, npcId: string): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	-- trial keepers exist once per trial instance, so check every copy
	for _, model in CollectionService:GetTagged(NPC_TAG) do
		if model:GetAttribute("Npc") == npcId and model:IsA("Model") and (model:GetPivot().Position - root.Position).Magnitude <= TALK_DISTANCE + 6 then
			return true
		end
	end
	return false
end

local function onAction(player: Player, action: string, id: string): (boolean, string)
	local data = DataService.Get(player)
	if not data then
		return false, "Still loading..."
	end
	local result, message = false, "Can't do that right now."
	if action == "Accept" or action == "Claim" then
		local def = Quests.ById[id]
		if not def then
			return false, "Unknown quest."
		end
		if not nearNpc(player, def.Npc) then
			return false, "Talk to them in person!"
		end
		DataService.Update(player, "Quests", function(q)
			prepare(player, q)
			if action == "Accept" then
				if q.Done[id] or q.Active[id] then
					message = "You already have this quest."
				elseif nextInChain(q, def.Npc) ~= id then
					message = "Finish my other jobs first!"
				else
					-- "bring a boss seed" quests count a seed you already hold
					local held = def.Goal.Kind == "BossSeed" and def.Goal.Fruit and (data.Seeds[def.Goal.Fruit] or 0) > 0
					q.Active[id] = held and def.Goal.Count or 0
					if def.Goal.Kind == "Token" then
						q.Active[id] = math.min(def.Goal.Count, data.PetTokens or 0)
					end
					result, message = true, `\u{1F4DC} New quest: {def.Title}`
				end
			elseif id == "W1" then
				message = "Pick your gift first!" -- handed in through WitchService (perk choice)
			else
				local progress = q.Active[id]
				if def.Goal.Kind == "Token" and progress ~= nil then
					progress = math.min(def.Goal.Count, data.PetTokens or 0) -- what you hold right now
				end
				if progress == nil or progress < def.Goal.Count then
					message = "That quest isn't finished yet."
				else
					q.Active[id] = nil
					q.Done[id] = true
					result = true
				end
			end
			return nil
		end)
		if result and action == "Claim" then
			AchievementService.Bump(player, "Quests")
			local npc = Quests.Npcs[def.Npc]
			local paid = payReward(player, def.Reward, npc and math.max(npc.Zone, 1) or 1)
			message = paid ~= "" and `\u{1F381} {def.Title} done! +{paid}` or `\u{2705} {def.Title} done!`
			if def.Goal.Kind == "Token" then
				-- the tokens are handed in
				DataService.Update(player, "PetTokens", function(tokens)
					return math.max(0, tokens - def.Goal.Count)
				end)
			end
			if def.Id == "PK1" then
				message = "\u{1F95A} Pets unlocked! Open eggs with pet tokens."
			end
			DataService.SaveNow(player)
		end
	elseif action == "ClaimDaily" then
		local def = Quests.DailyById[id]
		if not def then
			return false, "Unknown quest."
		end
		DataService.Update(player, "Quests", function(q)
			prepare(player, q)
			if q.Daily.Claimed[id] then
				message = "You already claimed that one today!"
			elseif table.find(q.Daily.Ids, id) and (q.Daily.Progress[id] or 0) >= def.Goal.Count then
				q.Daily.Claimed[id] = true
				result = true
			else
				message = "That quest isn't finished yet."
			end
			return nil
		end)
		if result then
			AchievementService.Bump(player, "Quests")
			message = `\u{1F381} {def.Title} done! +{payReward(player, def.Reward, Quests.FrontierZone(data))}`
		end
	elseif action == "ClaimBrew" then
		-- a finished Witch Hazel brew: talk to her, get a random potion
		local def = Witch.DailyById[id]
		if not def then
			return false, "Unknown quest."
		end
		if not nearNpc(player, "Witch") then
			return false, "Talk to them in person!"
		end
		DataService.Update(player, "Quests", function(q)
			prepare(player, q)
			local brews = q.Witch
			if not brews or not table.find(brews.Ids, id) then
				message = "That's not one of today's brews."
			elseif brews.Claimed[id] then
				message = "You already claimed that one today!"
			elseif (brews.Progress[id] or 0) < def.Goal.Count then
				message = "That brew isn't finished yet."
			else
				brews.Claimed[id] = true
				result = true
			end
			return nil
		end)
		if result then
			AchievementService.Bump(player, "Quests")
			local potion = Witch.Potions[math.random(1, #Witch.Potions)]
			DataService.Update(player, "Potions", function(potions)
				potions[potion.Id] = (potions[potion.Id] or 0) + 1
				return nil
			end)
			message = `\u{1F9EA} You got a {potion.Name}! It's in your backpack.`
			DataService.SaveNow(player)
		end
	elseif action == "ClaimBonus" then
		DataService.Update(player, "Quests", function(q)
			prepare(player, q)
			local all = #q.Daily.Ids > 0
			for _, dailyId in q.Daily.Ids do
				if not q.Daily.Claimed[dailyId] then
					all = false
				end
			end
			if q.Daily.Bonus then
				message = "You already claimed today's bonus!"
			elseif all then
				q.Daily.Bonus = true
				result = true
			else
				message = "Claim all of today's quests first!"
			end
			return nil
		end)
		if result then
			AchievementService.Bump(player, "DailyBonus")
			message = `\u{2B50} Daily bonus! +{payReward(player, Quests.DailyBonus, Quests.FrontierZone(data))}`
			DataService.SaveNow(player)
		end
	end
	return result, message
end

QuestService.NearNpc = nearNpc

-- NPCs ------------------------------------------------------------------------------------------

local function bodyColors(description: HumanoidDescription, npc: any)
	local skin, shirt, pants = Color3.fromHex(npc.Skin), Color3.fromHex(npc.Shirt), Color3.fromHex(npc.Pants)
	description.HeadColor = skin
	description.LeftArmColor = skin
	description.RightArmColor = skin
	description.TorsoColor = shirt
	description.LeftLegColor = pants
	description.RightLegColor = pants
end

local function nameTag(parent: BasePart, npc: any)
	local board = Instance.new("BillboardGui")
	board.Name = "NameTag"
	board.Size = UDim2.fromOffset(220, 54)
	board.StudsOffset = Vector3.new(0, 4, 0) -- above tall hats
	board.AlwaysOnTop = true -- stall signs sit at the same height
	board.MaxDistance = 70
	board.LightInfluence = 0
	local function line(text: string, y: number, height: number, color: Color3)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.new(1, 0, 0, height)
		label.Position = UDim2.fromOffset(0, y)
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextColor3 = color
		label.Text = text
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2.5
		stroke.Color = Color3.fromHex("2E1A0C")
		stroke.Parent = label
		label.Parent = board
	end
	line(npc.Name, 0, 30, Color3.new(1, 1, 1))
	line(npc.Title, 30, 22, Color3.fromHex("FFC21A"))
	board.Parent = parent
end

local function addPrompt(parent: Instance, npcId: string, objectText: string, actionText: string)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TalkPrompt"
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = TALK_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = parent
	prompt.Triggered:Connect(function(player)
		if npcId ~= "Board" then
			QuestService.Record(player, "Talk", { Npc = npcId })
		end
		if npcId == "Poppy" then
			QuestService.Record(player, "ShopVisit")
		end
		Net.Fire("QuestDialog", player, npcId)
	end)
end

local function spawnNpc(spot: BasePart, npc: any, folder: Folder)
	local description = Instance.new("HumanoidDescription")
	bodyColors(description, npc)
	local ok, rig = pcall(function()
		return Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
	end)
	if not ok or not rig then
		warn(`QuestService: couldn't build NPC {npc.Id}: {rig}`)
		return
	end
	local model = rig :: Model
	model.Name = npc.Name
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.MaxHealth = math.huge
	humanoid.Health = math.huge
	root.Anchored = true
	model:PivotTo(spot.CFrame + Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2 - 0.5, 0))
	-- clothes, hair and a hat (Modules/NpcOutfits), then the name tag
	NpcOutfits.Dress(model, npc.Id, Color3.fromHex(npc.Skin), Color3.fromHex(npc.Shirt))
	local head = model:FindFirstChild("Head") :: BasePart?
	if head then
		nameTag(head, npc)
	end
	model:SetAttribute("Npc", npc.Id)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	CollectionService:AddTag(model, NPC_TAG)
	addPrompt(root, npc.Id, npc.Name, "Talk")
	model.Parent = folder
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)
	local animation = Instance.new("Animation")
	animation.AnimationId = IDLE_ANIMATION
	local ok2, track = pcall(function()
		return (animator :: Animator):LoadAnimation(animation)
	end)
	if ok2 and track then
		track.Looped = true
		track:Play()
	end
end

-- Spawn an NPC on a spot part (TrialService uses this for the keepers in trial instances).
function QuestService.SpawnNpc(spot: BasePart, npcId: string, folder: Instance)
	local npc = Quests.Npcs[npcId]
	if npc then
		spawnNpc(spot, npc, folder :: Folder)
	end
end

local function spawnNpcs()
	local folder = Instance.new("Folder")
	folder.Name = "NPCs"
	folder.Parent = workspace
	for _, spot in workspace:GetDescendants() do
		if spot:IsA("BasePart") and spot.Name == "NpcSpot" then
			local npc = Quests.Npcs[spot:GetAttribute("Npc") or ""]
			if npc then
				task.spawn(spawnNpc, spot, npc, folder)
			end
		end
	end
	local town = workspace:FindFirstChild("Hub") and workspace.Hub:FindFirstChild("Town")
	local board = town and town:FindFirstChild("QuestBoard") :: Model?
	if board and board.PrimaryPart then
		board.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		addPrompt(board.PrimaryPart, "Board", "Quest Board", "Daily Quests")
	end
	-- achievements board (leaderboard style); Curator Goldie is a normal NPC spot
	local achievementBoard = town and town:FindFirstChild("AchievementBoard") :: Model?
	if achievementBoard and achievementBoard.PrimaryPart then
		achievementBoard.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		addPrompt(achievementBoard.PrimaryPart, "Achievements", "Achievements", "View")
	end
end

-- Lifecycle -------------------------------------------------------------------------------------

function QuestService.Init()
	Net.OnInvoke("QuestAction", onAction)
end

-- Where the tutorial arrows point (Workspace attributes, so far-away targets that haven't
-- streamed in still work). Your own garden is the PlotPosition player attribute.
local function publishTargets()
	local hub = workspace:FindFirstChild("Hub")
	for _, d in workspace:GetDescendants() do
		if d.Name == "NpcSpot" and d:GetAttribute("Npc") == "Elder" then
			workspace:SetAttribute("Target_Elder", (d :: BasePart).Position)
		end
	end
	local shop = hub and hub:FindFirstChild("SeedShop") :: Model?
	if shop then
		workspace:SetAttribute("Target_Shop", shop:GetPivot().Position)
	end
	local town = hub and hub:FindFirstChild("Town")
	local board = town and town:FindFirstChild("AchievementBoard") :: Model?
	if board then
		workspace:SetAttribute("Target_Achievements", board:GetPivot().Position)
	end
	workspace:SetAttribute("Target_Gate", Quests.ZonePoint(1, 0.22, 0)) -- where Zone 1's first monsters roam
end

function QuestService.Start()
	spawnNpcs()
	publishTargets()
	BaseService.BaseAssigned:Connect(function(player: Player, plot: Model)
		player:SetAttribute("PlotPosition", plot:GetPivot().Position)
	end)
	DataService.ProfileLoaded:Connect(function(player: Player)
		-- roll today's dailies and tidy old data (no quest is given out automatically: the
		-- client's Elder Bloom intro sends new players to her stand to start Getting Started)
		DataService.Update(player, "Quests", function(q)
			prepare(player, q)
			return nil
		end)
	end)
	-- the seed shop counter counts as visiting the shop
	game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt, player)
		if prompt.Name == "OpenShop" then
			QuestService.Record(player, "ShopVisit")
		end
	end)
	-- tutorial "go to your garden" step: checked by distance once a second
	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in Players:GetPlayers() do
				local data = DataService.Get(player)
				local done = data and data.Quests and data.Quests.Active and data.Quests.Active.GS
				local step = done and Quests.Tutorial[done + 1]
				if step and step.Kind == "Visit" then
					local plot = BaseService.GetBase(player)
					local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if plot and root and (plot:GetPivot().Position - root.Position).Magnitude < 45 then
						QuestService.Record(player, "Visit")
					end
				end
			end
		end
	end)
end

return QuestService
