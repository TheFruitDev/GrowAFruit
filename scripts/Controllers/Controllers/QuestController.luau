--!strict
-- Quests on the client:
--   * Quests window (click a quest in the tracker / the Quest Board): today's 3 dailies + bonus,
--     and every active main quest.
--   * Talking to NPCs (server fires QuestDialog): their lines in the chat box, then quests are
--     accepted or rewards claimed automatically. Shop NPCs open their window after talking.
--   * Quest tracker on the right (bounty-list style: ALL / MAIN / DAILY tabs, sections with
--     diamond bullets) that slides away with the arrow tab on the screen edge.
--   * "!" (new quest) / "?" (reward waiting) markers over NPCs, and per-player chest looks
--     (open + no prompt while a chest is on cooldown for you).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Quests = require(Shared.Config.Quests)
local Fruits = require(Shared.Config.Fruits)
local Witch = require(Shared.Config.Witch)
local Trials = require(Shared.Config.Trials)
local World = require(Shared.Config.World)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local Poses = require(script.Parent.Parent.ClientModules.Poses)
local DataController = require(script.Parent.DataController)
local HUDController = require(script.Parent.HUDController)
local DialogueController = require(script.Parent.DialogueController)

local QuestController = {}

local C = UIKit.Colors
local player = Players.LocalPlayer
local window: UIKit.Window
local list: ScrollingFrame
local tracker: Frame
local trackerList: ScrollingFrame
local trackerToggle: TextButton
local trackerCount: TextLabel
local trackerTabs: { [string]: TextButton } = {}
local trackerFilter = "ALL"
local trackerOpen = true
local markers: { [Model]: BillboardGui } = {}

-- Helpers ------------------------------------------------------------------------------------

local function questData(): any
	local data = DataController.Data
	local q = data and data.Quests
	if not q or not q.Active then
		return nil
	end
	return q
end

local function dailyToday(q: any): boolean
	return q.Daily ~= nil and q.Daily.Day == Quests.Today()
end

-- Witch Hazel's brews for today (nil before her Venom quest is done).
local function witchToday(q: any): any?
	local brews = q.Witch
	return (brews ~= nil and brews.Day == Quests.Today()) and brews or nil
end

local function brewReady(brews: any, id: string): boolean
	local def = Witch.DailyById[id]
	return def ~= nil and not brews.Claimed[id] and (brews.Progress[id] or 0) >= def.Goal.Count
end

local function nextInChain(q: any, npcId: string): string?
	for _, id in Quests.Chains[npcId] or {} do
		if not q.Done[id] then
			return id
		end
	end
	return nil
end

local function rewardText(reward: any, zoneId: number): string
	local parts = {}
	local cash = Quests.RewardCash(reward, zoneId)
	if cash > 0 then
		table.insert(parts, Format.Cash(cash))
	end
	for fruitId, count in reward.Seeds or {} do
		local fruit = Fruits.Get(fruitId)
		table.insert(parts, `{count} {fruit and fruit.DisplayName or fruitId} Seed`)
	end
	if reward.BossSeed then
		table.insert(parts, `{reward.BossSeed} rare seed`)
	end
	if reward.Pack then
		table.insert(parts, `{reward.Pack} Gardening Pack`)
	end
	local trial = reward.Trial and Trials.ById[reward.Trial]
	if trial then
		table.insert(parts, `\u{1F525} {trial.Passive.Name} passive forever`)
	end
	return table.concat(parts, " + ")
end

local function npcZone(npcId: string): number
	local npc = Quests.Npcs[npcId]
	return npc and math.max(npc.Zone, 1) or 1
end

-- NPC state for markers: "claim" (reward waiting), "offer" (new quest), or nil
local function npcState(q: any, npcId: string): string?
	if npcId == "Smith" then
		return nil
	end
	for id, progress in q.Active do
		local def = Quests.ById[id]
		if def and def.Npc == npcId and progress >= def.Goal.Count then
			return "claim"
		end
	end
	local brews = npcId == "Witch" and witchToday(q)
	if brews then
		for _, id in brews.Ids do
			if brewReady(brews, id) then
				return "claim"
			end
		end
	end
	local nextId = nextInChain(q, npcId)
	if nextId and q.Active[nextId] == nil then
		return "offer"
	end
	return nil
end

-- UI pieces ----------------------------------------------------------------------------------

local function progressBar(parent: Instance, fraction: number, color: Color3, position: UDim2, size: UDim2)
	local bar = Instance.new("Frame")
	bar.Position = position
	bar.Size = size
	bar.BackgroundColor3 = C.CreamDark
	UIKit.Corner(bar, 8)
	UIKit.Stroke(bar, 2)
	bar.Parent = parent
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	UIKit.Corner(fill, 8)
	fill.Parent = bar
	return bar
end

-- One quest card: title, text, progress, reward and an optional action button.
local function questCard(parent: Instance, order: number, def: any, progress: number, reward: string, button: { Text: string, Color: Color3, OnClick: (() -> ())? }?, note: string?)
	local frame = UIKit.Card({ LayoutOrder = order, Size = UDim2.new(1, 0, 0, 108) }, C.Cream)
	if def.Id then
		frame.Name = def.Id -- the tracker opens the window scrolled to this card
	end
	local done = progress >= def.Goal.Count
	local title = UIKit.Label({ Size = UDim2.new(1, -200, 0, 28), Position = UDim2.fromOffset(14, 8), Text = (done and "\u{2705} " or "") .. def.Title, TextXAlignment = Enum.TextXAlignment.Left, Parent = frame })
	UIKit.TextStroke(title, 2.5)
	UIKit.Label({ Size = UDim2.new(1, -200, 0, 22), Position = UDim2.fromOffset(14, 38), Text = note or def.Text, TextColor3 = C.TextSoft, TextXAlignment = Enum.TextXAlignment.Left, Parent = frame })
	progressBar(frame, progress / def.Goal.Count, done and C.Cash or C.Gold, UDim2.fromOffset(14, 68), UDim2.new(1, -330, 0, 18))
	UIKit.Label({ Size = UDim2.new(0, 110, 0, 20), Position = UDim2.new(1, -308, 0, 67), Text = `{math.min(progress, def.Goal.Count)}/{def.Goal.Count}`, TextColor3 = C.Text, Parent = frame })
	UIKit.Label({ Size = UDim2.new(1, -200, 0, 18), Position = UDim2.fromOffset(14, 88), Text = `\u{1F381} {reward}`, TextColor3 = C.CashDark, TextXAlignment = Enum.TextXAlignment.Left, Parent = frame })
	if button then
		local b = UIKit.Button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(170, 58), Text = button.Text }, button.Color, button.OnClick and function()
			(button.OnClick :: () -> ())()
		end or nil)
		b.Parent = frame
	end
	frame.Parent = parent
	return frame
end

local function header(parent: Instance, order: number, text: string)
	local label = UIKit.Label({ LayoutOrder = order, Size = UDim2.new(1, 0, 0, 34), Text = text, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.Text })
	label.Parent = parent
	return label
end

local function act(action: string, id: string)
	local ok, message = Net.Invoke("QuestAction", action, id)
	HUDController.Toast(message, ok and C.Cash or C.Danger)
end

-- Quests window ------------------------------------------------------------------------------

local function refreshWindow()
	if not window or not UIKit.IsOpen("Quests") then
		return
	end
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local data = DataController.Data
	local q = questData()
	if not q then
		return
	end
	local order = 0
	local function nextOrder()
		order += 1
		return order
	end
	local frontier = Quests.FrontierZone(data)
	local resetIn = Quests.NextReset(Workspace:GetServerTimeNow()) - Workspace:GetServerTimeNow()
	header(list, nextOrder(), `\u{1F4C5} Daily Quests  \u{2022}  new ones in {Format.Clock(resetIn)}`)
	if dailyToday(q) then
		local allClaimed = true
		for _, id in q.Daily.Ids do
			local def = Quests.DailyById[id]
			if def then
				local progress = q.Daily.Progress[id] or 0
				local claimed = q.Daily.Claimed[id] == true
				allClaimed = allClaimed and claimed
				local button
				if claimed then
					button = { Text = "DONE", Color = C.Muted }
				elseif progress >= def.Goal.Count then
					button = { Text = "CLAIM", Color = C.Cash, OnClick = function()
						act("ClaimDaily", id)
					end }
				end
				questCard(list, nextOrder(), def, claimed and def.Goal.Count or progress, rewardText(def.Reward, frontier), button)
			end
		end
		local bonusDef = { Title = "\u{2B50} Daily Bonus", Text = "Claim all three daily quests.", Goal = { Count = #q.Daily.Ids } }
		local claimedCount = 0
		for _, id in q.Daily.Ids do
			if q.Daily.Claimed[id] then
				claimedCount += 1
			end
		end
		local bonusButton
		if q.Daily.Bonus then
			bonusButton = { Text = "DONE", Color = C.Muted }
		elseif allClaimed then
			bonusButton = { Text = "CLAIM", Color = C.Gold, OnClick = function()
				act("ClaimBonus", "")
			end }
		end
		questCard(list, nextOrder(), bonusDef, q.Daily.Bonus and bonusDef.Goal.Count or claimedCount, rewardText(Quests.DailyBonus, frontier), bonusButton)
	else
		header(list, nextOrder(), "Loading today's quests...")
	end
	local brews = witchToday(q)
	if brews then
		header(list, nextOrder(), "\u{1F9EA} Witch Hazel's Brews")
		for _, id in brews.Ids do
			local def = Witch.DailyById[id]
			if def then
				local claimed = brews.Claimed[id] == true
				local progress = claimed and def.Goal.Count or (brews.Progress[id] or 0)
				local note = claimed and "Done for today!" or progress >= def.Goal.Count and "Done! Visit Witch Hazel for your potion." or nil
				local card = questCard(list, nextOrder(), { Id = id, Title = def.Title, Text = def.Text, Goal = def.Goal }, progress, "1 random potion", claimed and { Text = "DONE", Color = C.Muted } or nil, note)
				card.Name = id
			end
		end
	end

	header(list, nextOrder(), "\u{1F4DC} Main Quests")
	local any = false
	for _, npc in Quests.NpcList do
		for _, id in Quests.Chains[npc.Id] or {} do
			local progress = q.Active[id]
			local def = Quests.ById[id]
			if progress ~= nil and def then
				any = true
				local note = progress >= def.Goal.Count and `Done! Return to {npc.Name} for your reward.` or `{def.Text}  ({npc.Name})`
				questCard(list, nextOrder(), def, progress, rewardText(def.Reward, npcZone(npc.Id)), nil, note)
			end
		end
	end
	-- point to NPCs who have something new (only in zones you can reach)
	for _, npc in Quests.NpcList do
		if npcState(q, npc.Id) == "offer" and (npc.Zone <= frontier) then
			any = true
			local zoneInfo = World.Zones[npc.Zone]
			local where = npc.Where or (npc.Zone == 0 and "in Fruit Town" or `at the camp in {zoneInfo and zoneInfo.Name or `Zone {npc.Zone}`}`)
			header(list, nextOrder(), `   \u{2757} {npc.Name} has a job for you ({where})`).TextColor3 = C.TextSoft
		end
	end
	if not any then
		header(list, nextOrder(), "   No main quests right now. Come back after your next boss!").TextColor3 = C.TextSoft
	end
end

-- NPCs idle in a loop (each starts at a random point so they aren't in sync) and play their
-- talk clip when you speak to them, then go back to idling.
local function npcModel(npcId: string): Model?
	for _, model in CollectionService:GetTagged("QuestNpc") do
		if model:IsA("Model") and model:GetAttribute("Npc") == npcId then
			return model
		end
	end
	return nil
end

local function idle(model: Model)
	Poses.Named(model, "NPCIdle", math.random() * 4)
end

local function talk(npcId: string)
	local model = npcModel(npcId)
	if not model then
		return
	end
	Poses.Named(model, "NPCTalk")
	task.delay(2.6, function()
		if model.Parent then
			idle(model)
		end
	end)
end

-- Talking to an NPC: their lines in the chat box (DialogueController). Quests are accepted and
-- rewards handed over automatically after they finish talking (no player replies).
-- Witch Hazel after her Venom quest: hands out potions for finished brews, else lists them.
local function witchLines(q: any): ({ string }, (() -> ())?)
	local brews = witchToday(q)
	if not brews then
		return { "Hee hee! My cauldron is bubbling...", "Come back in a moment!" }, nil
	end
	local ready = {}
	for _, id in brews.Ids do
		if brewReady(brews, id) then
			table.insert(ready, id)
		end
	end
	if #ready > 0 then
		return { "Ooh, you did my chores!", "Here's a potion. Hee hee!" }, function()
			for _, id in ready do
				act("ClaimBrew", id)
			end
		end
	end
	local lines = { "My chores for today:" }
	for _, id in brews.Ids do
		local def = Witch.DailyById[id]
		if def and not brews.Claimed[id] then
			table.insert(lines, `{def.Title}: {def.Text}`)
		end
	end
	if #lines == 1 then
		return { Quests.Npcs.Witch.Done }, nil
	end
	table.insert(lines, "Each one gets you a potion!")
	return lines, nil
end

-- Trial keepers: "I am ready" starts the trial (TrialService checks the fruit etc.).
local function readyPrompt(npc: any)
	UIKit.Confirm(`Start the {npc.Title}?`, "I am ready!", function()
		local ok, message = Net.Invoke("TrialAction", "Start")
		HUDController.Toast(message, ok and C.Cash or C.Danger)
	end)
end

local function questLines(npcId: string, q: any): ({ string }, (() -> ())?)
	local npc = Quests.Npcs[npcId]
	local nextId = nextInChain(q, npcId)
	if not nextId then
		if npcId == "Witch" then
			return witchLines(q)
		elseif npcId == "PetKeeper" then
			return { npc.Done }, function()
				UIKit.OpenWindow("PetUpgrades") -- PetController: storage + equip slot for tokens
			end
		elseif npc.Trial then
			return { npc.Done, "Want to test yourself again?" }, function()
				readyPrompt(npc)
			end
		end
		return { npc.Done }, nil
	end
	local def = Quests.ById[nextId]
	local progress = q.Active[nextId]
	if progress == nil then
		if nextId == "GS" then
			return { npc.Hello, "I'll guide you. Just follow the arrows!" }, function()
				act("Accept", nextId)
			end
		end
		return def.OfferLines or { "Next challenge:", `{def.Title}!`, def.Text }, function()
			act("Accept", nextId)
		end
	elseif progress >= def.Goal.Count then
		if nextId == "W1" then
			return def.ClaimLines or {}, function()
				UIKit.OpenWindow("WitchPerk") -- WitchController: pick the permanent perk
			end
		end
		return def.ClaimLines or { "You did it! Here's your reward." }, function()
			act("Claim", nextId)
		end
	elseif nextId == "GS" then
		local step = Quests.Tutorial[progress + 1]
		return step and step.Lines or { npc.Hello }, nil
	elseif npc.Trial then
		return { "Show me what you've got!" }, function()
			readyPrompt(npc)
		end
	end
	return { `{def.Title}!`, def.Text }, nil
end

local SHOP_WINDOWS = { Smith = "Upgrades", Curator = "MedalShop", Poppy = "Shop" }

local function openDialog(npcId: string)
	-- boards open their windows straight away
	if npcId == "Board" then
		UIKit.OpenWindow("Quests")
		return
	elseif npcId == "Achievements" then
		UIKit.OpenWindow("Achievements")
		return
	end
	local npc = Quests.Npcs[npcId]
	local q = questData()
	if not npc or not q then
		return
	end
	talk(npcId)
	local window = SHOP_WINDOWS[npcId]
	if window then
		DialogueController.Say(npcId, { npc.Hello }, function()
			UIKit.OpenWindow(window)
		end)
		return
	end
	local lines, after = questLines(npcId, q)
	DialogueController.Say(npcId, lines, after)
end

-- Tracker ------------------------------------------------------------------------------------
-- Bounty-list look: no box, outlined text over the world with a soft fade behind it.
local GOLD = Color3.fromHex("FFC93C")
local LINE_GOLD = Color3.fromHex("C9A35A")
local TRACKER_X = -64 -- open position (clear of the arrow tab on the screen edge)
local TRACKER_Y = 120 -- top of the tracker (the top-right offer buttons are gone; keeps it clear of the battle slots)

local function diamond(parent: Instance, size: number, filled: Color3?): Frame
	local d = Instance.new("Frame")
	d.AnchorPoint = Vector2.new(0.5, 0.5)
	d.Size = UDim2.fromOffset(size, size)
	d.Rotation = 45
	d.BackgroundColor3 = filled or Color3.fromHex("1E1430")
	d.BackgroundTransparency = filled and 0 or 0.35
	d.BorderSizePixel = 0
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Color = LINE_GOLD
	stroke.Parent = d
	d.Parent = parent
	return d
end

local function trackerSection(order: number, title: string)
	local head = Instance.new("Frame")
	head.LayoutOrder = order
	head.Size = UDim2.new(1, 0, 0, 40)
	head.BackgroundTransparency = 1
	local titleLabel = UIKit.Label({ Size = UDim2.new(1, -12, 0, 28), Position = UDim2.fromOffset(6, 2), Text = title, TextXAlignment = Enum.TextXAlignment.Left, Parent = head })
	UIKit.TextStroke(titleLabel, 3)
	-- gold divider fading out, with a little diamond at its start
	local line = Instance.new("Frame")
	line.Position = UDim2.fromOffset(6, 35)
	line.Size = UDim2.new(1, -10, 0, 2)
	line.BackgroundColor3 = LINE_GOLD
	line.BorderSizePixel = 0
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0.3), NumberSequenceKeypoint.new(1, 1) })
	fade.Parent = line
	line.Parent = head
	local tip = diamond(head, 7, LINE_GOLD)
	tip.Position = UDim2.fromOffset(6, 36)
	head.Parent = trackerList
end

-- Opens the Quests window scrolled to one quest's card, with a quick flash on it.
local function showQuest(id: string)
	UIKit.OpenWindow("Quests")
	task.defer(function()
		local card = list:FindFirstChild(id) :: GuiObject?
		if not card then
			return
		end
		local y = card.AbsolutePosition.Y - list.AbsolutePosition.Y + list.CanvasPosition.Y - 8
		list.CanvasPosition = Vector2.new(0, math.max(0, y))
		UIKit.Pop(card, 1.05)
		local stroke = card:FindFirstChildOfClass("UIStroke")
		if stroke then
			local old = stroke.Color
			stroke.Color = GOLD
			stroke.Thickness += 2
			task.delay(1.2, function()
				stroke.Color = old
				stroke.Thickness -= 2
			end)
		end
	end)
end

local function trackerLine(order: number, text: string, done: boolean, questId: string)
	local row = Instance.new("Frame")
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, 26)
	row.BackgroundTransparency = 1
	local bullet = diamond(row, 13, done and Color3.fromHex("5CE65C") or nil)
	bullet.Position = UDim2.fromOffset(22, 13)
	local label = UIKit.Label({ Size = UDim2.new(1, -40, 0, 22), Position = UDim2.fromOffset(38, 2), Text = text, RichText = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromHex("E8E2D6"), Parent = row })
	UIKit.TextStroke(label, 2.5)
	-- click the quest to open it in the Quests window (rewards + requirements)
	local hit = Instance.new("TextButton")
	hit.BackgroundTransparency = 1
	hit.Text = ""
	hit.Size = UDim2.fromScale(1, 1)
	hit.ZIndex = 3
	hit.MouseEnter:Connect(function()
		label.TextColor3 = GOLD
	end)
	hit.MouseLeave:Connect(function()
		label.TextColor3 = Color3.fromHex("E8E2D6")
	end)
	hit.Activated:Connect(function()
		showQuest(questId)
	end)
	hit.Parent = row
	row.Parent = trackerList
end

local function progressText(title: string, progress: number, count: number): string
	return `{title}: <font color="#{GOLD:ToHex()}">{math.min(progress, count)}</font>/{count}`
end

local function setTrackerOpen(open: boolean)
	trackerOpen = open
	TweenService:Create(tracker, TweenInfo.new(0.3, Enum.EasingStyle.Quad), { Position = UDim2.new(1, open and TRACKER_X or 380, 0, TRACKER_Y) }):Play()
	trackerToggle.Text = open and "\u{203A}" or "\u{2039}"
	trackerCount.Visible = not open
end

local function refreshTracker()
	if not tracker then
		return
	end
	for _, child in trackerList:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	for name, tab in trackerTabs do
		tab.TextColor3 = name == trackerFilter and GOLD or Color3.fromHex("D8CFC0")
	end
	local q = questData()
	if not q then
		return
	end
	local order, count = 0, 0
	local function nextOrder()
		order += 1
		return order
	end
	if trackerFilter ~= "DAILY" then
		local any = false
		for _, npc in Quests.NpcList do
			for _, id in Quests.Chains[npc.Id] or {} do
				local progress = q.Active[id]
				local def = Quests.ById[id]
				if progress ~= nil and def then
					if not any then
						trackerSection(nextOrder(), "Main Quests")
						any = true
					end
					count += 1
					local done = progress >= def.Goal.Count
					local text = done and `<font color="#7CFF6B">{def.Title}</font> \u{2192} see {npc.Name}` or progressText(def.Title, progress, def.Goal.Count)
					local step = id == "GS" and Quests.Tutorial[progress + 1]
					if step and not done then
						text = `{def.Title}: <font color="#{GOLD:ToHex()}">{step.Label}</font>`
					end
					trackerLine(nextOrder(), text, done, id)
				end
			end
		end
	end
	if trackerFilter ~= "MAIN" and dailyToday(q) then
		trackerSection(nextOrder(), "Daily Quests")
		for _, id in q.Daily.Ids do
			local def = Quests.DailyById[id]
			if def then
				local claimed = q.Daily.Claimed[id] == true
				local progress = claimed and def.Goal.Count or (q.Daily.Progress[id] or 0)
				local done = progress >= def.Goal.Count
				if not claimed then
					count += 1
				end
				local text = claimed and `<font color="#9AA0A6">{def.Title}: done</font>`
					or done and `<font color="#7CFF6B">{def.Title}</font> \u{2192} claim in Quests`
					or progressText(def.Title, progress, def.Goal.Count)
				trackerLine(nextOrder(), text, done, id)
			end
		end
	end
	local brews = trackerFilter ~= "MAIN" and witchToday(q)
	if brews then
		trackerSection(nextOrder(), "Witch's Brews")
		for _, id in brews.Ids do
			local def = Witch.DailyById[id]
			if def then
				local claimed = brews.Claimed[id] == true
				local progress = claimed and def.Goal.Count or (brews.Progress[id] or 0)
				local done = progress >= def.Goal.Count
				if not claimed then
					count += 1
				end
				local text = claimed and `<font color="#9AA0A6">{def.Title}: done</font>`
					or done and `<font color="#7CFF6B">{def.Title}</font> \u{2192} see Witch Hazel`
					or progressText(def.Title, progress, def.Goal.Count)
				trackerLine(nextOrder(), text, done, id)
			end
		end
	end
	trackerCount.Text = tostring(count)
end

-- NPC markers & chests --------------------------------------------------------------------------

local function marker(model: Model): BillboardGui?
	local head = model:FindFirstChild("Head") :: BasePart?
	if not head then
		return nil
	end
	local board = Instance.new("BillboardGui")
	board.Name = "QuestMarker"
	board.Size = UDim2.fromOffset(46, 56)
	board.StudsOffset = Vector3.new(0, 5.6, 0)
	board.AlwaysOnTop = true
	board.MaxDistance = 400
	board.LightInfluence = 0
	local label = UIKit.Label({ Size = UDim2.fromScale(1, 1), Text = "!", TextColor3 = C.Gold, Parent = board })
	UIKit.TextStroke(label, 4)
	board.Parent = head
	-- gentle bob
	task.spawn(function()
		while board.Parent do
			TweenService:Create(board, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { StudsOffset = Vector3.new(0, 6.2, 0) }):Play()
			task.wait(0.8)
			TweenService:Create(board, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { StudsOffset = Vector3.new(0, 5.6, 0) }):Play()
			task.wait(0.8)
		end
	end)
	return board
end

local function refreshMarkers()
	local q = questData()
	local claimAny = false
	for _, model in CollectionService:GetTagged("QuestNpc") do
		if model:IsA("Model") then
			local board = markers[model]
			if not board or not board.Parent then
				board = marker(model)
				markers[model] = board :: BillboardGui
			end
			if board then
				local state = q and npcState(q, model:GetAttribute("Npc") or "")
				board.Enabled = state ~= nil
				local label = board:FindFirstChildOfClass("TextLabel")
				if label then
					label.Text = state == "claim" and "?" or "!"
					label.TextColor3 = state == "claim" and C.Cash or C.Gold
				end
				claimAny = claimAny or state == "claim"
			end
		end
	end
	-- red dot on the Quests button when anything can be claimed
	if q and dailyToday(q) then
		for _, id in q.Daily.Ids do
			local def = Quests.DailyById[id]
			if def and not q.Daily.Claimed[id] and (q.Daily.Progress[id] or 0) >= def.Goal.Count then
				claimAny = true
			end
		end
	end
	local slot = trackerToggle -- red ! on the tracker's arrow tab when a reward is waiting
	if slot then
		local badge = slot:FindFirstChild("QuestBadge") :: Frame?
		if not badge then
			local b = Instance.new("Frame")
			b.Name = "QuestBadge"
			b.AnchorPoint = Vector2.new(0.5, 0.5)
			b.Size = UDim2.fromOffset(24, 24)
			b.Position = UDim2.fromScale(0, 0)
			b.BackgroundColor3 = C.Danger
			b.ZIndex = 6
			UIKit.Corner(b, 13)
			UIKit.Stroke(b, 2)
			UIKit.Label({ Size = UDim2.fromScale(1, 1), Text = "!", ZIndex = 7, Parent = b })
			b.Parent = slot
			badge = b
		end
		(badge :: Frame).Visible = claimAny
	end
end

local function setChestLook(model: Model, open: boolean)
	local lid = model:FindFirstChild("Lid") :: BasePart?
	local body = model:FindFirstChild("Body") :: BasePart?
	local glow = model:FindFirstChild("Glow")
	if not lid or not body then
		return
	end
	local closed = lid:GetAttribute("ClosedCFrame")
	if closed == nil then
		lid:SetAttribute("ClosedCFrame", lid.CFrame)
		closed = lid.CFrame
	end
	local hinge = (closed :: CFrame) * CFrame.new(0, -0.6, body.Size.Z / 2)
	local target = open and hinge * CFrame.Angles(math.rad(-75), 0, 0) * CFrame.new(0, 0.6, -body.Size.Z / 2) or closed :: CFrame
	if lid.CFrame ~= target then
		TweenService:Create(lid, TweenInfo.new(0.35, Enum.EasingStyle.Back), { CFrame = target }):Play()
	end
	if glow then
		local light = glow:FindFirstChildOfClass("PointLight")
		local sparkle = glow:FindFirstChildOfClass("ParticleEmitter")
		if light then
			light.Enabled = not open
		end
		if sparkle then
			sparkle.Enabled = not open
		end
	end
	local prompt = body:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Enabled = not open
	end
end

local function refreshChests()
	local data = DataController.Data
	local chests = data and data.Chests or {}
	local now = Workspace:GetServerTimeNow()
	for _, model in CollectionService:GetTagged("QuestChest") do
		if model:IsA("Model") then
			local last = chests[model:GetAttribute("ChestId") or ""]
			setChestLook(model, last ~= nil and now - last < Quests.ChestCooldown)
		end
	end
end

-- Lifecycle ----------------------------------------------------------------------------------

function QuestController.Init()
	window = UIKit.Window("Quests", "\u{1F4DC} QUESTS", Vector2.new(820, 560), Color3.fromHex("FF9A3D"))
	list = UIKit.ScrollList(window.Content, 10)
	window.OnOpen = refreshWindow


	local screen = UIKit.Screen("QuestTracker", 2)
	tracker = Instance.new("Frame")
	tracker.Name = "Tracker"
	tracker.AnchorPoint = Vector2.new(1, 0)
	tracker.Position = UDim2.new(1, TRACKER_X, 0, TRACKER_Y)
	tracker.Size = UDim2.fromOffset(330, 420)
	tracker.BackgroundTransparency = 1
	tracker.Parent = screen
	-- soft dark fade so the text reads over bright scenery
	local shade = Instance.new("Frame")
	shade.Name = "Shade"
	shade.Size = UDim2.new(1, 8, 0, 0)
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BorderSizePixel = 0
	shade.ZIndex = 0
	local shadeFade = Instance.new("UIGradient")
	shadeFade.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 0.82), NumberSequenceKeypoint.new(1, 0.72) })
	shadeFade.Parent = shade
	shade.Parent = tracker
	-- filter tabs
	local tabs = Instance.new("Frame")
	tabs.Size = UDim2.new(1, 0, 0, 30)
	tabs.BackgroundTransparency = 1
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 8)
	tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	tabLayout.Parent = tabs
	tabs.Parent = tracker
	for i, name in { "ALL", "MAIN", "DAILY" } do
		local tab = Instance.new("TextButton")
		tab.LayoutOrder = i
		tab.Size = UDim2.fromOffset(78, 28)
		tab.BackgroundColor3 = Color3.fromHex("2B1B12")
		tab.BackgroundTransparency = 0.35
		tab.AutoButtonColor = false
		tab.Font = UIKit.Font
		tab.TextScaled = true
		tab.Text = name
		UIKit.Corner(tab, 4)
		local border = Instance.new("UIStroke")
		border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		border.Thickness = 1.5
		border.Color = LINE_GOLD
		border.Parent = tab
		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0.18, 0)
		pad.PaddingBottom = UDim.new(0.18, 0)
		pad.Parent = tab
		tab.Activated:Connect(function()
			trackerFilter = name
			refreshTracker()
		end)
		tab.Parent = tabs
		trackerTabs[name] = tab
	end
	trackerList = Instance.new("ScrollingFrame")
	trackerList.Position = UDim2.fromOffset(0, 40)
	trackerList.Size = UDim2.new(1, 0, 1, -40)
	trackerList.BackgroundTransparency = 1
	trackerList.BorderSizePixel = 0
	trackerList.ScrollBarThickness = 3
	trackerList.ScrollBarImageColor3 = LINE_GOLD
	trackerList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	trackerList.CanvasSize = UDim2.new()
	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 4)
	listLayout.Parent = trackerList
	-- the fade only covers what's listed (no big empty box)
	listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		local scale = tracker.AbsoluteSize.Y > 0 and tracker.AbsoluteSize.Y / 420 or 1
		shade.Size = UDim2.new(1, 8, 0, math.min(420, 48 + listLayout.AbsoluteContentSize.Y / scale))
	end)
	UIKit.Corner(shade, 12)
	trackerList.Parent = tracker
	-- arrow tab against the screen edge: slides the tracker away / back (shows the count when hidden)
	trackerToggle = Instance.new("TextButton")
	trackerToggle.Name = "TrackerToggle"
	trackerToggle.AnchorPoint = Vector2.new(1, 0)
	trackerToggle.Position = UDim2.new(1, -6, 0, TRACKER_Y + 125)
	trackerToggle.Size = UDim2.fromOffset(32, 74)
	trackerToggle.BackgroundColor3 = Color3.fromHex("2B1B12")
	trackerToggle.BackgroundTransparency = 0.35
	trackerToggle.AutoButtonColor = false
	trackerToggle.Font = UIKit.Font
	trackerToggle.TextSize = 34
	trackerToggle.TextColor3 = GOLD
	trackerToggle.TextYAlignment = Enum.TextYAlignment.Top
	trackerToggle.Text = "\u{203A}"
	UIKit.Corner(trackerToggle, 4)
	local toggleBorder = Instance.new("UIStroke")
	toggleBorder.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	toggleBorder.Thickness = 1.5
	toggleBorder.Color = LINE_GOLD
	toggleBorder.Parent = trackerToggle
	trackerCount = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -6), Size = UDim2.fromOffset(28, 24), Text = "0", TextColor3 = Color3.fromHex("D8CFC0"), Visible = false, Parent = trackerToggle })
	trackerToggle.Activated:Connect(function()
		setTrackerOpen(not trackerOpen)
	end)
	trackerToggle.Parent = screen
	if UIKit.IsCompact() then
		trackerOpen = false
		tracker.Position = UDim2.new(1, 380, 0, TRACKER_Y)
		trackerToggle.Text = "\u{2039}"
		trackerCount.Visible = true
	end
end

function QuestController.Start()
	Net.Listen("QuestDialog", openDialog)
	Net.Listen("ChestOpened", function(_chestId: string, cash: number, seed: string)
		local fruit = seed ~= "" and Fruits.Get(seed)
		HUDController.Toast(`\u{1F4B0} Treasure! +{Format.Cash(cash)}{fruit and ` + 1 {fruit.DisplayName} Seed` or ""}`, C.Gold)
	end)
	local function refreshAll()
		refreshWindow()
		refreshTracker()
		refreshMarkers()
	end
	DataController.Observe("Quests", refreshAll)
	DataController.Observe("Bosses", refreshAll)
	DataController.Observe("Chests", refreshChests)
	CollectionService:GetInstanceAddedSignal("QuestNpc"):Connect(function(model)
		task.defer(refreshMarkers)
		if model:IsA("Model") then
			task.defer(idle, model)
		end
	end)
	for _, model in CollectionService:GetTagged("QuestNpc") do
		if model:IsA("Model") then
			idle(model)
		end
	end
	CollectionService:GetInstanceAddedSignal("QuestChest"):Connect(function()
		task.defer(refreshChests)
	end)
	-- chests reopen when their cooldown runs out; the window's reset timer ticks
	task.spawn(function()
		while true do
			task.wait(5)
			refreshChests()
			if UIKit.IsOpen("Quests") then
				refreshWindow()
			end
		end
	end)
	-- a first hint for brand-new players
	task.delay(6, function()
		local q = questData()
		if q and q.Active[Quests.Chains.Elder[1]] ~= nil then
			HUDController.Toast("\u{1F4DC} Your quests are on the right! Elder Bloom waits at her QUESTS stand in Fruit Town.", C.Gold)
		end
	end)
end

return QuestController
