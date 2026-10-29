--!strict
-- Awakening trials on the client (Config/Trials, server: TrialService):
--   * HUD while the trial runs: trial name, wave x/y + enemies left (Waves) or the time left
--     (Survive), plus a 3-2-1 countdown.
--   * The trial move button (Prism: Crystallize, key T) with its cooldown.
--   * A crystal shell around anyone whose CrystalUntil attribute is running (Crystallize / Crystal Guard).
--   * Low gravity while an obby trial runs (Cosmic), and the Gravitational Force pulse.
--   * Win / lose popups. ("I am ready" is asked by QuestController after talking to the keeper.)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Trials = require(Shared.Config.Trials)
local Quests = require(Shared.Config.Quests)
local Net = require(Shared.Net)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)

local TrialController = {}

local C = UIKit.Colors
local player = Players.LocalPlayer
local card: Frame
local title: TextLabel
local info: TextLabel
local countdown: TextLabel
local counting = false
local moveButton: TextButton
local moveKey: Enum.KeyCode? = nil
local moveName = ""
local moveReadyAt = 0
local shells: { [Player]: BasePart } = {}
local normalGravity = workspace.Gravity

local function keeperName(trialName: string): string
	for _, trial in Trials.List do
		if trial.Name == trialName then
			local npc = Quests.Npcs[trial.Npc]
			return npc and npc.Name or "the keeper"
		end
	end
	return "the keeper"
end

local function runCountdown()
	if counting then
		return
	end
	counting = true
	task.spawn(function()
		for i = Trials.Countdown, 1, -1 do
			countdown.Text = tostring(i)
			countdown.Visible = true
			UIKit.Pop(countdown, 1.3)
			task.wait(1)
		end
		countdown.Text = "FIGHT!"
		UIKit.Pop(countdown, 1.3)
		task.wait(0.8)
		countdown.Visible = false
		counting = false
	end)
end

local function trialByName(name: string): any
	for _, trial in Trials.List do
		if trial.Name == name then
			return trial
		end
	end
	return nil
end

local function onState(state: any)
	card.Visible = state.Active == true
	-- the trial move button shows while the trial runs
	moveButton.Visible = state.Active == true and state.Move ~= nil and state.Status == "Active"
	moveName = state.Move or ""
	moveKey = state.MoveKey and (Enum.KeyCode :: any)[state.MoveKey] or nil
	if not state.Active then
		return
	end
	local trial = trialByName(state.Name or "")
	local color = Color3.fromHex(state.Color or "FF6A1A")
	title.Text = `{trial and trial.Icon or ""} {(state.Name or "Trial"):upper()}`
	title.TextColor3 = color
	info.TextColor3 = Color3.new(1, 1, 1)
	if state.Status == "Countdown" then
		info.Text = "Get ready..."
		runCountdown()
	elseif state.Mode == "Survive" then
		info.Text = `Survive! {state.TimeLeft or 0}s left`
	elseif state.Mode == "Obby" then
		local oxygen = state.TimeLeft
		info.Text = `Planet {state.Progress or 1}/{state.Planets or 0}  \u{2022}  Oxygen {oxygen or "--"}s`
		info.TextColor3 = (oxygen and oxygen <= 20) and Color3.fromHex("FF6B6B") or Color3.new(1, 1, 1)
	else
		info.Text = `Wave {state.Wave}/{state.Waves}  \u{2022}  {state.Left} left`
	end
end

local function useMove()
	if not moveButton.Visible or os.clock() < moveReadyAt then
		return
	end
	local trial = nil
	for _, t in Trials.List do
		if t.Move and t.Move.Name == moveName then
			trial = t
		end
	end
	local ok = Net.Invoke("TrialAction", "Move")
	if ok and trial then
		moveReadyAt = os.clock() + trial.Move.Cooldown
	end
end

-- Crystal shell (Crystallize / Crystal Guard) on any player while CrystalUntil runs.
local function updateShells()
	local now = workspace:GetServerTimeNow()
	for _, who in Players:GetPlayers() do
		local on = (who:GetAttribute("CrystalUntil") or 0) > now
		local character = who.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local shell = shells[who]
		if on and root then
			if not shell or not shell.Parent then
				local s = Instance.new("Part")
				s.Name = "CrystalShell"
				s.Shape = Enum.PartType.Ball
				s.Size = Vector3.one * 8
				s.Material = Enum.Material.Glass
				s.Color = Color3.fromHex("C9A6FF")
				s.Transparency = 0.45
				s.Anchored = true
				s.CanCollide = false
				s.CanQuery = false
				s.CanTouch = false
				s.CastShadow = false
				local light = Instance.new("PointLight")
				light.Color = Color3.fromHex("B66BFF")
				light.Range = 14
				light.Brightness = 2
				light.Parent = s
				local glints = Instance.new("ParticleEmitter")
				glints.Texture = "rbxasset://textures/particles/sparkles_main.dds"
				glints.Color = ColorSequence.new(Color3.fromHex("FFFFFF"), Color3.fromHex("9FF3FF"))
				glints.LightEmission = 1
				glints.Size = NumberSequence.new(0.6, 0)
				glints.Lifetime = NumberRange.new(0.5, 1)
				glints.Rate = 12
				glints.Speed = NumberRange.new(1, 2)
				glints.SpreadAngle = Vector2.new(180, 180)
				glints.Parent = s
				s.Parent = workspace
				shells[who] = s
				shell = s
			end
			(shell :: BasePart).CFrame = root.CFrame * CFrame.Angles(0, os.clock() % (math.pi * 2), 0)
		elseif shell then
			shell:Destroy()
			shells[who] = nil
		end
	end
	-- move button cooldown text
	if moveButton.Visible then
		local left = moveReadyAt - os.clock()
		local key = moveKey and moveKey.Name or ""
		moveButton.Text = left > 0 and `{moveName} {math.ceil(left)}s` or `{moveName} [{key}]`
		UIKit.SetButtonColor(moveButton, left > 0 and C.Muted or Color3.fromHex("B66BFF"))
	end
end

-- Obby trials float you: low gravity while one runs.
local function applyGravity()
	local trial = Trials.ById[player:GetAttribute("InTrial") or ""]
	local obby = trial ~= nil and trial.Mode == "Obby"
	workspace.Gravity = obby and Trials.ObbyGravity or normalGravity
	-- JumpHeight jumps stay the same height in any gravity: use a jump power so low gravity really
	-- means big floaty jumps
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.UseJumpPower = obby
		if obby then
			humanoid.JumpPower = Trials.ObbyJumpPower
		end
	end
end

-- Gravitational Force: a pink shockwave ring bursting out from you.
local function gravityPulse()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local ringPart = Instance.new("Part")
	ringPart.Shape = Enum.PartType.Cylinder
	ringPart.Anchored = true
	ringPart.CanCollide = false
	ringPart.CanQuery = false
	ringPart.CastShadow = false
	ringPart.Material = Enum.Material.Neon
	ringPart.Color = Color3.fromHex("FF8AD8")
	ringPart.Transparency = 0.3
	ringPart.Size = Vector3.new(0.6, 4, 4)
	ringPart.CFrame = CFrame.new(root.Position - Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	ringPart.Parent = workspace
	game:GetService("TweenService"):Create(ringPart, TweenInfo.new(0.7, Enum.EasingStyle.Quad), { Size = Vector3.new(0.6, 80, 80), Transparency = 1 }):Play()
	task.delay(0.8, function()
		ringPart:Destroy()
	end)
end

local function onResult(won: boolean, trialName: string)
	local keeper = keeperName(trialName)
	if won then
		local trial = trialByName(trialName)
		UIKit.Alert(`{trial and trial.Icon or ""} {trialName} complete!`, `Talk to {keeper} for your reward.`, C.Gold)
	else
		local trial = trialByName(trialName)
		if trial and trial.Mode == "Obby" then
			UIKit.Alert("You fell!", `Lost in space! Talk to {keeper} to try again.`, C.Danger)
		else
			UIKit.Alert("Defeated!", `Not this time! Talk to {keeper} to try again.`, C.Danger)
		end
	end
end

function TrialController.Init()
	local screen = UIKit.Screen("TrialHud", 3)
	card = UIKit.Card({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 150), Size = UDim2.fromOffset(360, 70), Visible = false }, Color3.fromHex("2B2626"))
	card.Parent = screen
	title = UIKit.Label({ Size = UDim2.new(1, -16, 0, 32), Position = UDim2.fromOffset(8, 4), Text = "", ZIndex = 3, Parent = card })
	UIKit.TextStroke(title, 3)
	info = UIKit.Label({ Size = UDim2.new(1, -16, 0, 26), Position = UDim2.fromOffset(8, 38), Text = "", ZIndex = 3, Parent = card })
	UIKit.TextStroke(info, 2.5)
	countdown = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), Size = UDim2.fromOffset(400, 140), Text = "", TextColor3 = C.Gold, Visible = false, Parent = screen })
	UIKit.TextStroke(countdown, 6)
	moveButton = UIKit.Button({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -150), Size = UDim2.fromOffset(260, 58), Text = "", Visible = false }, Color3.fromHex("B66BFF"), useMove)
	moveButton.Parent = screen
end

function TrialController.Start()
	Net.Listen("TrialState", onState)
	Net.Listen("TrialResult", onResult)
	player:GetAttributeChangedSignal("InTrial"):Connect(applyGravity)
	player:GetAttributeChangedSignal("GravityPulse"):Connect(gravityPulse)
	RunService.RenderStepped:Connect(updateShells)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and moveKey and input.KeyCode == moveKey then
			useMove()
		end
	end)
	Players.PlayerRemoving:Connect(function(who)
		if shells[who] then
			shells[who]:Destroy()
			shells[who] = nil
		end
	end)
	-- the server teleports you around the trial (in, to the arena, back after a win or a knockout):
	-- after each jump put the camera behind you so you face where you're meant to go
	local last: Vector3? = nil
	RunService.Heartbeat:Connect(function()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			last = nil
			return
		end
		local position = root.Position
		if last and (position - last).Magnitude > 40 and player:GetAttribute("TrialZone") then
			local camera = workspace.CurrentCamera
			camera.CFrame = CFrame.lookAt((root.CFrame * CFrame.new(0, 6, 14)).Position, position + Vector3.new(0, 2, 0))
		end
		last = position
	end)
end

return TrialController
