--!strict
-- Stage select (at the portal), the in-stage objective tracker, boss health bar, countdown,
-- and the win/lose results popup.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Stages = require(Shared.Config.Stages)
local Enemies = require(Shared.Config.Enemies)
local Fruits = require(Shared.Config.Fruits)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local CombatFX = require(script.Parent.Parent.ClientModules.CombatFX)
local DataController = require(script.Parent.DataController)
local HUDController = require(script.Parent.HUDController)

local StageController = {}

local player = Players.LocalPlayer
local C = UIKit.Colors

local window: UIKit.Window
local list: ScrollingFrame
local screen: ScreenGui
local tracker: Frame
local trackerTitle: TextLabel
local trackerLine: TextLabel
local trackerFill: Frame
local countdown: TextLabel
local bossBar: Frame
local bossFill: Frame
local bossName: TextLabel
local current: any = { Active = false }

local function objectiveText(def: any): string
	if def.Objective == "Boss" then
		for id in def.Waves[1] do
			local enemy = Enemies.Get(id)
			if enemy and enemy.Kind == "Boss" then
				return `\u{1F451} Defeat the {enemy.DisplayName}`
			end
		end
		return "\u{1F451} Defeat the boss"
	elseif def.Objective == "Survive" then
		return `\u{23F1} Survive {#def.Waves} waves`
	end
	return `\u{2694} Defeat {Stages.TotalEnemies(def)} enemies`
end

-- Stage select ----------------------------------------------------------------------

local function render()
	for _, child in list:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local data = DataController.Data
	if not data then
		return
	end
	local highest = data.Stages.Highest
	local rate = Economy.TotalCashRate(data)
	for _, def in Stages.List do
		local cleared = def.Number <= highest
		local unlocked = def.Number <= highest + 1
		local color = cleared and C.Grass or (unlocked and C.Gold or C.Muted)
		if def.Objective == "Boss" and unlocked then
			color = Color3.fromHex("FF7A4D")
		end
		local card = UIKit.Card({ LayoutOrder = def.Number, Size = UDim2.new(1, 0, 0, 96) }, color)
		local badge = Instance.new("Frame")
		badge.Position = UDim2.fromOffset(10, 12)
		badge.Size = UDim2.fromOffset(72, 72)
		badge.BackgroundColor3 = C.Cream
		UIKit.Corner(badge, 36)
		UIKit.Stroke(badge, 3)
		badge.Parent = card
		UIKit.Label({ Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), Text = def.Objective == "Boss" and "\u{1F451}" or tostring(def.Number), TextColor3 = C.Text, Parent = badge })
		local title = UIKit.Label({ Size = UDim2.new(0.5, 0, 0, 30), Position = UDim2.fromOffset(94, 8), Text = `Stage {def.Number}: {def.Name}`, TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
		UIKit.TextStroke(title, 3)
		local objective = UIKit.Label({ Size = UDim2.new(0.5, 0, 0, 22), Position = UDim2.fromOffset(94, 40), Text = objectiveText(def), TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
		UIKit.TextStroke(objective, 2)
		local reward = math.max(def.Reward, math.floor(rate * Stages.RewardSeconds))
		local rewardText = `Reward {Format.Cash(reward)}`
		if not cleared then
			rewardText = `First clear: {Format.Cash(reward * Stages.FirstClearMultiplier)}`
			if def.FirstClearSeeds then
				local parts = {}
				for fruitId, count in def.FirstClearSeeds do
					local fruit = Fruits.Get(fruitId)
					table.insert(parts, `{count}x {fruit and fruit.DisplayName:gsub(" Fruit", "") or fruitId}`)
				end
				rewardText ..= ` + {table.concat(parts, ", ")} seeds`
			end
		end
		local rewardLabel = UIKit.Label({ Size = UDim2.new(0.6, 0, 0, 20), Position = UDim2.fromOffset(94, 66), Text = rewardText, TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
		UIKit.TextStroke(rewardLabel, 2)
		local buttonText = cleared and "REPLAY" or (unlocked and "PLAY" or "\u{1F512}")
		UIKit.Button({ Size = UDim2.fromOffset(140, 56), Position = UDim2.new(1, -152, 0.5, -28), Text = buttonText, Parent = card }, unlocked and C.Cash or C.Muted, function()
			if not unlocked then
				HUDController.Toast("Clear the previous stage first!", C.Danger)
				return
			end
			UIKit.CloseWindow("Stages")
			local ok, message = Net.Invoke("StartStage", def.Number)
			HUDController.Toast(message, ok and C.Gold or C.Danger)
		end)
		card.Parent = list
	end
end

-- In-stage HUD ------------------------------------------------------------------------

local function updateTracker()
	local state = current
	tracker.Visible = state.Active == true
	countdown.Visible = state.Active == true and (state.Countdown or 0) > 0
	if not state.Active then
		return
	end
	countdown.Text = tostring(state.Countdown or "")
	trackerTitle.Text = `Stage {state.Stage}: {state.Name}`
	local progress = 0
	if state.Objective == "Survive" then
		local nextIn = (state.NextWaveAt or 0) > 0 and math.max(0, state.NextWaveAt - Workspace:GetServerTimeNow()) or 0
		trackerLine.Text = `Wave {state.Wave}/{state.Waves}` .. (nextIn > 0 and ` \u{2022} next in {math.ceil(nextIn)}s` or ` \u{2022} {state.Alive} left`)
		progress = math.max(0, state.Wave - 1) / math.max(1, state.Waves) + (state.Alive == 0 and 1 / state.Waves or 0)
	elseif state.Objective == "Boss" then
		trackerLine.Text = "\u{1F451} Defeat the boss!"
		progress = 0
	else
		trackerLine.Text = `\u{2694} Enemies {state.Kills}/{state.Total} \u{2022} Wave {state.Wave}/{state.Waves}`
		progress = state.Kills / math.max(1, state.Total)
	end
	trackerFill.Size = UDim2.fromScale(math.clamp(progress, 0.02, 1), 1)
end

local function updateBossBar()
	local arena = Workspace:FindFirstChild("Arenas") and Workspace.Arenas:FindFirstChild(`Run_{player.UserId}`)
	local enemies = arena and arena:FindFirstChild("Enemies")
	local boss: Model? = nil
	if enemies then
		for _, model in enemies:GetChildren() do
			if model:GetAttribute("IsBoss") then
				boss = model :: Model
			end
		end
	end
	local humanoid = boss and boss:FindFirstChildOfClass("Humanoid")
	bossBar.Visible = humanoid ~= nil and humanoid.Health > 0
	if humanoid and boss then
		bossName.Text = `\u{1F451} {boss.Name}  {Format.Commas(humanoid.Health)} / {Format.Commas(humanoid.MaxHealth)}`
		bossFill.Size = UDim2.fromScale(math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1), 1)
	end
end

local function showResult(won: boolean, info: any)
	local title = won and "\u{1F389} STAGE CLEARED! \u{1F389}" or "\u{1F480} DEFEATED"
	local lines = {}
	if won then
		table.insert(lines, `+{Format.Cash(info.Cash)} cash` .. (info.FirstClear and " (first clear x3!)" or ""))
		for fruitId, count in info.Seeds or {} do
			local fruit = Fruits.Get(fruitId)
			table.insert(lines, `+{count} {fruit and fruit.DisplayName or fruitId} seed{count > 1 and "s" or ""}`)
		end
		table.insert(lines, `{info.Kills} {info.Kills == 1 and "enemy" or "enemies"} \u{2022} {math.floor(info.Time or 0)}s`)
	else
		table.insert(lines, info.Reason == "Left" and "You left the stage." or "You were knocked out! Upgrade, eat a stronger fruit, and try again.")
	end
	UIKit.Alert(title, table.concat(lines, "\n"), won and C.Gold or C.Danger)
end

function StageController.Init()
	window = UIKit.Window("Stages", "\u{2694} Verdant Meadows \u{2694}", Vector2.new(760, 600), Color3.fromHex("FF7A4D"))
	local content = window.Content
	UIKit.Label({ Size = UDim2.new(1, 0, 0, 22), Text = "Clear stages in order. Replays pay out every time \u{2014} first clears pay triple!", TextColor3 = C.TextSoft, Parent = content })
	local holder = Instance.new("Frame")
	holder.Position = UDim2.fromOffset(0, 30)
	holder.Size = UDim2.new(1, 0, 1, -30)
	holder.BackgroundTransparency = 1
	holder.Parent = content
	list = UIKit.ScrollList(holder, 10)
	window.OnOpen = render

	screen = UIKit.Screen("Stage", 3)
	tracker = UIKit.Card({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 92), Size = UDim2.fromOffset(460, 92), Visible = false }, C.WoodDark)
	tracker.Parent = screen
	trackerTitle = UIKit.Label({ Size = UDim2.new(1, -130, 0, 30), Position = UDim2.fromOffset(14, 6), Text = "", TextXAlignment = Enum.TextXAlignment.Left, Parent = tracker })
	UIKit.TextStroke(trackerTitle, 3)
	trackerLine = UIKit.Label({ Size = UDim2.new(1, -130, 0, 22), Position = UDim2.fromOffset(14, 38), Text = "", TextXAlignment = Enum.TextXAlignment.Left, Parent = tracker })
	UIKit.TextStroke(trackerLine, 2)
	local back = Instance.new("Frame")
	back.Position = UDim2.new(0, 14, 1, -24)
	back.Size = UDim2.new(1, -140, 0, 14)
	back.BackgroundColor3 = C.Outline
	UIKit.Corner(back, 7)
	back.Parent = tracker
	trackerFill = Instance.new("Frame")
	trackerFill.Size = UDim2.fromScale(0.02, 1)
	trackerFill.BackgroundColor3 = Color3.new(1, 1, 1)
	UIKit.Corner(trackerFill, 7)
	UIKit.Glossy(trackerFill, C.Grass)
	trackerFill.Parent = back
	UIKit.Button({ Size = UDim2.fromOffset(104, 46), Position = UDim2.new(1, -116, 0.5, -23), Text = "Leave", Parent = tracker }, C.Danger, function()
		UIKit.Confirm("Leave this stage? You won't get the reward.", "Leave", function()
			Net.Invoke("LeaveStage")
		end)
	end)

	countdown = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), Size = UDim2.fromOffset(240, 200), Text = "", TextColor3 = C.Gold, Visible = false, Parent = screen })
	UIKit.TextStroke(countdown, 6)

	bossBar = UIKit.Card({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 194), Size = UDim2.fromOffset(620, 58), Visible = false }, Color3.fromHex("5A2E14"))
	bossBar.Parent = screen
	local bossBack = Instance.new("Frame")
	bossBack.Position = UDim2.new(0, 10, 1, -26)
	bossBack.Size = UDim2.new(1, -20, 0, 18)
	bossBack.BackgroundColor3 = C.Outline
	UIKit.Corner(bossBack, 9)
	bossBack.Parent = bossBar
	bossFill = Instance.new("Frame")
	bossFill.Size = UDim2.fromScale(1, 1)
	bossFill.BackgroundColor3 = Color3.new(1, 1, 1)
	UIKit.Corner(bossFill, 9)
	UIKit.Glossy(bossFill, Color3.fromHex("FF4D4D"))
	bossFill.Parent = bossBack
	bossName = UIKit.Label({ Size = UDim2.new(1, -20, 0, 26), Position = UDim2.fromOffset(10, 4), Text = "", Parent = bossBar })
	UIKit.TextStroke(bossName, 3)
end

function StageController.Start()
	Net.Listen("StageState", function(state)
		local wasCounting = (current.Countdown or 0) > 0
		current = state
		updateTracker()
		if state.Active and (state.Countdown or 0) > 0 then
			UIKit.Pop(countdown, 1.6)
		elseif wasCounting and state.Active then
			countdown.Visible = true
			countdown.Text = "GO!"
			UIKit.Pop(countdown, 1.6)
			task.delay(0.8, function()
				countdown.Visible = false
			end)
		end
	end)
	Net.Listen("StageResult", showResult)
	Net.Listen("EnemyFX", function(kind: string, ...)
		CombatFX.EnemyFX(kind, ...)
	end)
	-- Listen through ProximityPromptService so it works no matter when the portal streams in.
	game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt)
		if prompt.Name == "OpenStages" then
			UIKit.OpenWindow("Stages")
		end
	end)
	DataController.Observe("Stages", function()
		if UIKit.IsOpen("Stages") then
			render()
		end
	end)
	task.spawn(function()
		while true do
			if current.Active then
				updateTracker()
				updateBossBar()
			elseif bossBar.Visible then
				bossBar.Visible = false
			end
			task.wait(0.2)
		end
	end)
end

return StageController
