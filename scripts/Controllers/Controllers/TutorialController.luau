--!strict
-- Getting Started (Elder Bloom's tutorial) on the client:
--   * after loading, Elder Bloom pops up in the chat box and asks new players to come see her;
--   * while the tutorial runs, ONE gold "!" floats over the current target and a trail of glowing
--     arrows on the ground leads you there (path found with PathfindingService, refreshed often);
--   * garden and shop targets are reached with the top-bar teleport buttons: while you're far
--     from them, a bouncing arrow points at the Garden / Shop button instead (no trail);
--   * Elder Bloom already wears a quest "!" (QuestController), so she gets no second one;
--   * each time a step is done (server fires TutorialStep), she says what to do next.
-- Steps and lines live in Config/Quests (Quests.Tutorial). Target positions come from Workspace
-- attributes (Target_*) and your garden from the PlotPosition player attribute.

local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Quests = require(Shared.Config.Quests)
local World = require(Shared.Config.World)
local Net = require(Shared.Net)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local DataController = require(script.Parent.DataController)
local DialogueController = require(script.Parent.DialogueController)
local HUDController = require(script.Parent.HUDController)

local TutorialController = {}

local player = Players.LocalPlayer
local GOLD = Color3.fromHex("FFC93C")
local TRAIL_COUNT = 14 -- arrows on the ground
local TRAIL_SPACING = 6 -- studs between arrows
local TRAIL_SPEED = 6 -- studs per second the arrows flow toward the target
local TELEPORT_DISTANCE = 60 -- farther than this from the garden/shop: use the top-bar button
local ARRIVED = 12 -- this close: no trail

local anchor: Part
local marker: BillboardGui
local trail: { Model } = {}
local trailFolder: Folder
local buttonArrow: TextLabel
local lastStep: number? = nil -- Active.GS last time we looked (nil = tutorial not running)
local ready = false -- set after the welcome-on-join check, so loading data doesn't trigger speech

local path: { Vector3 } = {} -- current route (waypoints), recomputed every PATH_EVERY seconds
local pathTarget: Vector3? = nil
local pathAt = 0
local PATH_EVERY = 1.2

local function gs(): (number?, boolean)
	local data = DataController.Data
	local q = data and data.Quests
	if not q or not q.Active then
		return nil, false
	end
	return q.Active.GS, q.Done ~= nil and q.Done.GS == true
end

-- The current target name ("Elder" | "Garden" | "Shop" | ...) and its position.
local function currentTarget(): (string?, Vector3?)
	local step, done = gs()
	if done then
		return nil, nil
	end
	local target
	if step == nil or step >= #Quests.Tutorial then
		target = "Elder" -- not started yet, or finished: go see Elder Bloom
	else
		target = Quests.Tutorial[step + 1].Target
	end
	if target == "Garden" then
		return target, player:GetAttribute("PlotPosition")
	end
	return target, Workspace:GetAttribute("Target_" .. target)
end

local function linesForStep(step: number): { string }
	if step >= #Quests.Tutorial then
		return Quests.TutorialDone
	end
	return Quests.Tutorial[step + 1].Lines
end

-- Arrow trail -------------------------------------------------------------------------------

-- One ground chevron ("V" pointing forward, -Z) made of two glowing bars.
local function chevron(): Model
	local m = Instance.new("Model")
	m.Name = "TrailArrow"
	for _, side in { -1, 1 } do
		local bar = Instance.new("Part")
		bar.Anchored = true
		bar.CanCollide = false
		bar.CanQuery = false
		bar.CanTouch = false
		bar.CastShadow = false
		bar.Material = Enum.Material.Neon
		bar.Color = GOLD
		bar.Size = Vector3.new(0.7, 0.14, 2.5)
		bar.Name = side < 0 and "Left" or "Right"
		bar.Parent = m
	end
	m.Parent = trailFolder
	return m
end

local function placeChevron(m: Model, at: Vector3, direction: Vector3, fade: number)
	local cf = CFrame.lookAt(at, at + direction)
	for _, bar in m:GetChildren() do
		local side = bar.Name == "Left" and -1 or 1
		-- arm from the tip (0, 0, -1.2) back to (side * 1.6, 0, 0.5)
		local tip = Vector3.new(0, 0, -1.2)
		local tail = Vector3.new(side * 1.6, 0, 0.5)
		local mid = (tip + tail) / 2
		local part = bar :: BasePart
		part.CFrame = cf * CFrame.lookAt(mid, tail)
		part.Transparency = fade
	end
end

local function hideTrail()
	for _, m in trail do
		for _, bar in m:GetChildren() do
			(bar :: BasePart).Transparency = 1
		end
	end
end

local function groundY(at: Vector3, fallback: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { trailFolder }
	if player.Character then
		table.insert(exclude, player.Character)
	end
	params.FilterDescendantsInstances = exclude
	local hit = Workspace:Raycast(at + Vector3.new(0, 6, 0), Vector3.new(0, -20, 0), params)
	return hit and hit.Position.Y or fallback
end

local function recomputePath(from: Vector3, to: Vector3)
	pathAt = os.clock()
	pathTarget = to
	task.spawn(function()
		local p = PathfindingService:CreatePath({ AgentRadius = 2.5, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 4 })
		local ok = pcall(function()
			p:ComputeAsync(from, to)
		end)
		local points = {}
		if ok and p.Status == Enum.PathStatus.Success then
			for _, waypoint in p:GetWaypoints() do
				table.insert(points, waypoint.Position)
			end
		else
			points = { from, to } -- no path (far / blocked): straight line
		end
		if pathTarget == to then
			path = points
		end
	end)
end

-- Place the arrows along the route, starting a little in front of the player and flowing on.
local function drawTrail(root: BasePart, target: Vector3)
	if pathTarget == nil or ((pathTarget :: Vector3) - target).Magnitude > 6 or os.clock() - pathAt > PATH_EVERY then
		recomputePath(root.Position - Vector3.new(0, 2.5, 0), target)
	end
	local points = table.clone(path)
	if #points < 2 then
		hideTrail()
		return
	end
	-- start the route at the player (drop waypoints already passed)
	local nearest, best = 1, math.huge
	for i, point in points do
		local d = (Vector3.new(point.X, 0, point.Z) - Vector3.new(root.Position.X, 0, root.Position.Z)).Magnitude
		if d < best then
			nearest, best = i, d
		end
	end
	local route = { root.Position }
	for i = nearest + 1, #points do
		table.insert(route, points[i])
	end
	if #route < 2 then
		table.insert(route, target)
	end
	local offset = 3 + (os.clock() * TRAIL_SPEED) % TRAIL_SPACING
	local segment, walked = 1, 0
	for i = 1, TRAIL_COUNT do
		local want = offset + (i - 1) * TRAIL_SPACING
		local m = trail[i]
		-- walk the route to distance `want`
		while segment < #route do
			local a, b = route[segment], route[segment + 1]
			local length = (Vector3.new(b.X, 0, b.Z) - Vector3.new(a.X, 0, a.Z)).Magnitude
			if walked + length >= want then
				break
			end
			walked += length
			segment += 1
		end
		if segment >= #route then
			for _, bar in m:GetChildren() do
				(bar :: BasePart).Transparency = 1
			end
			continue
		end
		local a, b = route[segment], route[segment + 1]
		local flatDir = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local length = flatDir.Magnitude
		if length < 0.01 then
			continue
		end
		local t = (want - walked) / length
		local at = a:Lerp(b, t)
		at = Vector3.new(at.X, groundY(at, at.Y) + 0.25, at.Z)
		-- fade in near the player, fade out at the far end
		local fade = math.clamp(0.15 + (i / TRAIL_COUNT) * 0.6, 0.15, 0.8)
		if i == 1 then
			fade = math.max(fade, 1 - (offset - 3) / TRAIL_SPACING * 0.85)
		end
		placeChevron(m, at, flatDir.Unit, fade)
	end
end

-- "Defeat monsters" step: one "!" over each of your Zone 1 monsters --------------------------------

-- (billboards don't draw on the invisible logic rigs, so each "!" rides its own little anchor part)
local enemyMarks: { [Model]: { Anchor: Part, Gui: BillboardGui } } = {}

local function markOf(model: Model): boolean
	local mark = enemyMarks[model]
	if not mark then
		local a = anchor:Clone()
		a.Name = "TutorialEnemyAnchor"
		a.Parent = Workspace
		local m = Instance.new("BillboardGui")
		m.Name = "TutorialEnemyMark"
		m.Size = UDim2.fromOffset(56, 70)
		m.AlwaysOnTop = false -- (AlwaysOnTop marks didn't draw here)
		m.MaxDistance = 400
		m.LightInfluence = 0
		local label = UIKit.Label({ Size = UDim2.fromScale(1, 1), Text = "!", TextColor3 = GOLD, Parent = m })
		UIKit.TextStroke(label, 4)
		m.Parent = a -- inside the part, like the NPC quest markers
		mark = { Anchor = a, Gui = m }
		enemyMarks[model] = mark
	end
	mark.Anchor.Position = model:GetPivot().Position + Vector3.new(0, 7, 0)
	return true
end

-- Marks every live Zone 1 monster of yours (bosses excluded); returns the nearest one's position.
local function markEnemies(on: boolean, from: Vector3?): Vector3?
	local nearest, best = nil, math.huge
	local seen = {}
	if on then
		for _, model in CollectionService:GetTagged("Enemy") do
			if model:IsA("Model") and model:GetAttribute("OwnerUserId") == player.UserId and not model:GetAttribute("IsBoss") then
				local humanoid = model:FindFirstChildOfClass("Humanoid")
				local position = model:GetPivot().Position
				if humanoid and humanoid.Health > 0 and World.ZoneAt(position) == 1 and markOf(model) then
					seen[model] = true
					local d = from and (position - from).Magnitude or 0
					if d < best then
						nearest, best = position, d
					end
				end
			end
		end
	end
	for model, mark in enemyMarks do
		if not seen[model] then
			mark.Gui:Destroy()
			mark.Anchor:Destroy()
			enemyMarks[model] = nil
		end
	end
	return nearest
end

-- Per frame -------------------------------------------------------------------------------------

local function update()
	local name, pos = currentTarget()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	-- fight step: the "!" goes over each monster and the trail leads to the nearest one
	local monster = markEnemies(name == "Gate" and root ~= nil, root and root.Position)
	if monster then
		buttonArrow.Visible = false
		marker.Enabled = false
		local flat = Vector3.new(monster.X, root.Position.Y, monster.Z)
		if (flat - root.Position).Magnitude <= ARRIVED then
			hideTrail()
		else
			drawTrail(root, monster)
		end
		return
	end
	if not name or not pos or not root then
		marker.Enabled = false
		buttonArrow.Visible = false
		hideTrail()
		return
	end
	local distance = (Vector3.new(pos.X, root.Position.Y, pos.Z) - root.Position).Magnitude
	-- garden / shop far away: point at the top-bar teleport button instead of walking there
	local button = (name == "Garden" or name == "Shop") and distance > TELEPORT_DISTANCE and HUDController.TopButton(name)
	if button then
		marker.Enabled = false
		hideTrail()
		if buttonArrow.Parent ~= button then
			buttonArrow.Parent = button
		end
		buttonArrow.Visible = not DialogueController.IsOpen()
		return
	end
	buttonArrow.Visible = false
	anchor.Position = pos + Vector3.new(0, 9, 0)
	marker.Enabled = name ~= "Elder" -- she already shows the quest "!"
	if distance <= ARRIVED then
		hideTrail()
	else
		drawTrail(root, pos)
	end
end

-- Elder Bloom speaks when the tutorial starts or moves on.
local function onQuestsChanged()
	if not ready then
		return
	end
	local step, done = gs()
	if done then
		lastStep = nil
		return
	end
	if step ~= nil and step ~= lastStep then
		if lastStep == nil or step > lastStep then
			DialogueController.Say("Elder", linesForStep(step))
		end
	end
	lastStep = step
end

function TutorialController.Init()
	anchor = Instance.new("Part")
	anchor.Name = "TutorialAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Parent = Workspace
	-- the "!" (same look as the quest markers over NPCs)
	marker = Instance.new("BillboardGui")
	marker.Name = "TutorialMarker"
	marker.Adornee = anchor
	marker.AlwaysOnTop = true
	marker.LightInfluence = 0
	marker.Size = UDim2.fromOffset(56, 70)
	marker.Enabled = false
	local mark = UIKit.Label({ Size = UDim2.fromScale(1, 1), Text = "!", TextColor3 = GOLD })
	UIKit.TextStroke(mark, 4)
	mark.Parent = marker
	marker.Parent = player:WaitForChild("PlayerGui")

	trailFolder = Instance.new("Folder")
	trailFolder.Name = "TutorialTrail"
	trailFolder.Parent = Workspace
	for i = 1, TRAIL_COUNT do
		trail[i] = chevron()
	end
	hideTrail()

	-- pointer under a top-bar button (parented to the button's slot when needed)
	buttonArrow = UIKit.Label({ Name = "TutorialPointer", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 2), Size = UDim2.fromOffset(60, 56), Text = "\u{25B2}", TextColor3 = GOLD, ZIndex = 20, Visible = false })
	UIKit.TextStroke(buttonArrow, 4)

	-- bob the "!" and the button pointer
	task.spawn(function()
		while true do
			TweenService:Create(marker, TweenInfo.new(0.5, Enum.EasingStyle.Sine), { StudsOffset = Vector3.new(0, 1.2, 0) }):Play()
			TweenService:Create(buttonArrow, TweenInfo.new(0.5, Enum.EasingStyle.Sine), { Position = UDim2.new(0.5, 0, 1, 14) }):Play()
			task.wait(0.5)
			TweenService:Create(marker, TweenInfo.new(0.5, Enum.EasingStyle.Sine), { StudsOffset = Vector3.new(0, 0, 0) }):Play()
			TweenService:Create(buttonArrow, TweenInfo.new(0.5, Enum.EasingStyle.Sine), { Position = UDim2.new(0.5, 0, 1, 2) }):Play()
			task.wait(0.5)
		end
	end)
end

function TutorialController.Start()
	RunService.RenderStepped:Connect(update)
	DataController.Observe("Quests", onQuestsChanged)
	Net.Listen("TutorialStep", function()
		onQuestsChanged()
	end)
	-- first visit: once the game has loaded, Elder Bloom calls you over
	task.spawn(function()
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
		while not DataController.Data do
			task.wait(0.5)
		end
		task.wait(2)
		local step, done = gs()
		lastStep = step
		ready = true
		if not done and step == nil then
			DialogueController.Say("Elder", { "Hi there! I'm Elder Bloom.", "Follow the arrows and come see me!" })
		elseif not done and step ~= nil then
			DialogueController.Say("Elder", { "Welcome back!", table.unpack(linesForStep(step)) })
		end
	end)
end

return TutorialController
