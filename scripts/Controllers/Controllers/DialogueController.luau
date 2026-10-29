--!strict
-- NPC chat box (garden style): a semi-transparent dirt box framed by a vine border with leaves,
-- a few flowers and thorns, the NPC's portrait on the left (a live 3D view, shoulders up, sitting
-- on the dirt), a grass name tab, and text that types out. Click / tap / E / Space / Enter / A
-- to skip the typing or go to the next line. Only the NPC talks: no player replies. Used by
-- every NPC and the tutorial.
--   DialogueController.Say(npcId, { lines }, onDone?)

local ProximityPromptService = game:GetService("ProximityPromptService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Quests = require(ReplicatedStorage.Shared.Config.Quests)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)

local DialogueController = {}

local TYPE_SPEED = 45 -- characters per second
local VINE = Color3.fromHex("4FA82E")
local VINE_DARK = Color3.fromHex("2F6E1A")
local THORN = Color3.fromHex("5A3A1E")

local box: Frame
local nameTab: Frame
local nameLabel: TextLabel
local portraitFrame: Frame
local viewport: ViewportFrame
local textLabel: TextLabel
local nextArrow: TextLabel

type Conversation = { NpcId: string, Lines: { string }, Index: number, OnDone: (() -> ())? }
local current: Conversation? = nil
local queue: { Conversation } = {}
local typing = false
local typeStarted = 0

-- each NPC's accent color = their shirt color (Elder green, Poppy pink, ...)
local function accentFor(npcId: string): Color3
	local npc = Quests.Npcs[npcId]
	return npc and Color3.fromHex(npc.Shirt) or Color3.fromHex("FFC21A")
end

-- the nearest copy (trial keepers exist once per trial instance)
local function npcModel(npcId: string): Model?
	local character = Players.LocalPlayer.Character
	local here = character and character:GetPivot().Position or Vector3.zero
	local best: Model?, bestDistance = nil, math.huge
	for _, m in CollectionService:GetTagged("QuestNpc") do
		if m:IsA("Model") and m:GetAttribute("Npc") == npcId then
			local distance = (m:GetPivot().Position - here).Magnitude
			if distance < bestDistance then
				best, bestDistance = m, distance
			end
		end
	end
	return best
end

-- live portrait: a copy of the NPC (outfit included) framed on the head and shoulders
local function setPortrait(npcId: string)
	viewport:ClearAllChildren()
	local model = npcModel(npcId)
	if not model then
		return
	end
	model.Archivable = true
	local copy = model:Clone()
	for _, d in copy:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
		elseif d:IsA("BillboardGui") or d:IsA("ProximityPrompt") or d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	local head = copy:FindFirstChild("Head") :: BasePart?
	if not head then
		copy:Destroy()
		return
	end
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	copy:PivotTo(CFrame.new(0, 0, 0) * (copy:GetPivot().Rotation))
	copy.Parent = world
	local look = head.CFrame.LookVector
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.CFrame = CFrame.lookAt(head.Position + look * 7.5 + Vector3.new(0, 0.2, 0), head.Position - Vector3.new(0, 0.9, 0))
	camera.Parent = viewport
	viewport.CurrentCamera = camera
end

local function showLine()
	local c = current
	if not c then
		return
	end
	textLabel.Text = c.Lines[c.Index]
	textLabel.MaxVisibleGraphemes = 0
	typing = true
	typeStarted = os.clock()
	nextArrow.Visible = false
end

local function open(c: Conversation)
	current = c
	local npc = Quests.Npcs[c.NpcId]
	nameLabel.Text = npc and npc.Name or "???"
	nameLabel.TextColor3 = accentFor(c.NpcId):Lerp(Color3.new(1, 1, 1), 0.55)
	setPortrait(c.NpcId)
	box.Visible = true
	UIKit.HideBars("dialogue", true) -- the bars step aside while someone talks
	ProximityPromptService.Enabled = false -- E advances the chat; don't re-trigger the NPC's prompt
	UIKit.Pop(box, 0.9)
	showLine()
end

local function finish()
	local c = current
	current = nil
	box.Visible = false
	if #queue == 0 then
		UIKit.HideBars("dialogue", false)
	end
	task.delay(0.3, function()
		if not current then
			ProximityPromptService.Enabled = true
		end
	end)
	viewport:ClearAllChildren()
	if c and c.OnDone then
		task.spawn(c.OnDone)
	end
	local nextOne = table.remove(queue, 1)
	if nextOne then
		open(nextOne)
	end
end

local function advance()
	local c = current
	if not c then
		return
	end
	if typing then
		typing = false
		textLabel.MaxVisibleGraphemes = -1
		nextArrow.Visible = true
		return
	end
	if c.Index < #c.Lines then
		c.Index += 1
		showLine()
	else
		finish()
	end
end

function DialogueController.IsOpen(): boolean
	return current ~= nil
end

-- Show an NPC's lines. If someone else is talking, this waits its turn.
function DialogueController.Say(npcId: string, lines: { string }, onDone: (() -> ())?)
	if #lines == 0 then
		if onDone then
			task.spawn(onDone)
		end
		return
	end
	local c: Conversation = { NpcId = npcId, Lines = lines, Index = 1, OnDone = onDone }
	if current then
		-- the same NPC talking again replaces their own pending lines
		if current.NpcId == npcId then
			current.Lines = lines
			current.Index = 1
			current.OnDone = onDone
			showLine()
			return
		end
		table.insert(queue, c)
		return
	end
	open(c)
end

function DialogueController.Close()
	queue = {}
	if current then
		current.OnDone = nil
		finish()
	end
end

-- Vine border decoration: two smooth stems wind around the box (a sine wave following a
-- rounded-rectangle path, drawn with short tangent-aligned segments so it reads as one flowing
-- line), with leaves on the bends, a few curling tendrils, sparse thorns and some flowers.
local function vines(holder: Frame, width: number, height: number)
	local rng = Random.new(7)
	local radius = 12
	local straightW, straightH = width - 2 * radius, height - 2 * radius
	local arc = math.pi * radius / 2
	local perimeter = 2 * (straightW + straightH) + 4 * arc

	-- point + outward normal at distance d along the rounded border (clockwise from top-left)
	local function along(d: number): (Vector2, Vector2)
		d = d % perimeter
		local legs = {
			{ Kind = "line", Len = straightW, From = Vector2.new(radius, 0), Dir = Vector2.new(1, 0), Out = Vector2.new(0, -1) },
			{ Kind = "arc", Len = arc, Center = Vector2.new(width - radius, radius), Start = -math.pi / 2 },
			{ Kind = "line", Len = straightH, From = Vector2.new(width, radius), Dir = Vector2.new(0, 1), Out = Vector2.new(1, 0) },
			{ Kind = "arc", Len = arc, Center = Vector2.new(width - radius, height - radius), Start = 0 },
			{ Kind = "line", Len = straightW, From = Vector2.new(width - radius, height), Dir = Vector2.new(-1, 0), Out = Vector2.new(0, 1) },
			{ Kind = "arc", Len = arc, Center = Vector2.new(radius, height - radius), Start = math.pi / 2 },
			{ Kind = "line", Len = straightH, From = Vector2.new(0, height - radius), Dir = Vector2.new(0, -1), Out = Vector2.new(-1, 0) },
			{ Kind = "arc", Len = arc, Center = Vector2.new(radius, radius), Start = math.pi },
		}
		for _, leg in legs do
			if d <= leg.Len then
				if leg.Kind == "line" then
					return leg.From + leg.Dir * d, leg.Out
				end
				local angle = leg.Start + d / radius
				local out = Vector2.new(math.cos(angle), math.sin(angle))
				return leg.Center + out * radius, out
			end
			d -= leg.Len
		end
		return Vector2.new(radius, 0), Vector2.new(0, -1)
	end

	local function segment(from: Vector2, to: Vector2, thickness: number, color: Color3, z: number)
		local mid = (from + to) / 2
		local delta = to - from
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Size = UDim2.fromOffset(delta.Magnitude + thickness * 0.6, thickness)
		f.Position = UDim2.fromOffset(mid.X, mid.Y)
		f.Rotation = math.deg(math.atan2(delta.Y, delta.X))
		f.BackgroundColor3 = color
		f.BorderSizePixel = 0
		f.ZIndex = z
		UIKit.Corner(f, math.ceil(thickness / 2))
		f.Parent = holder
	end

	-- a stem: border path + amplitude * sin(phase), traced in small steps
	local WAVE = 120 -- px per full wiggle
	local function stem(amplitude: number, phase: number, thickness: number, color: Color3, z: number): (number) -> (Vector2, Vector2)
		local function at(d: number): (Vector2, Vector2)
			local p, out = along(d)
			-- the wave swells and settles along the way, so it never looks stamped out
			local swell = 0.55 + 0.45 * math.sin(d / 260 + phase * 0.5)
			return p + out * amplitude * swell * math.sin(d / WAVE * math.pi * 2 + phase), out
		end
		local step = 4
		local prev = at(0)
		for d = step, perimeter, step do
			local p = at(d)
			segment(prev, p, thickness, color, z)
			prev = p
		end
		return at
	end
	local main = stem(6, 0, 5, VINE, 7)
	stem(4, math.pi * 0.8, 2.5, VINE_DARK, 6) -- a thinner stem twisting around the main one

	-- leaves on the outer bends of the main stem, pointing along the flow
	local leafColor = Color3.fromHex("6CCB3E")
	local d = WAVE * 0.25
	local side = 1
	while d < perimeter do
		local p, out = main(d)
		local ahead = main(d + 3)
		local flow = (ahead - p)
		side = -side -- leaves alternate sides
		local leafDir = (flow.Unit + out * side * 0.9).Unit
		local leaf = Instance.new("Frame")
		leaf.AnchorPoint = Vector2.new(0.5, 0.5)
		local leafLength = rng:NextInteger(12, 19)
		leaf.Size = UDim2.fromOffset(leafLength, math.floor(leafLength * 0.5))
		local c = p + leafDir * (leafLength * 0.5)
		leaf.Position = UDim2.fromOffset(c.X, c.Y)
		leaf.Rotation = math.deg(math.atan2(leafDir.Y, leafDir.X))
		leaf.BackgroundColor3 = leafColor
		leaf.BorderSizePixel = 0
		leaf.ZIndex = 8
		UIKit.Corner(leaf, 4)
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 1.2
		stroke.Color = VINE_DARK
		stroke.Parent = leaf
		leaf.Parent = holder
		-- a pale vein down the middle
		local vein = Instance.new("Frame")
		vein.AnchorPoint = Vector2.new(0.5, 0.5)
		vein.Position = UDim2.fromScale(0.5, 0.5)
		vein.Size = UDim2.new(0.7, 0, 0, 1)
		vein.BackgroundColor3 = Color3.fromHex("A6E86A")
		vein.BorderSizePixel = 0
		vein.ZIndex = 9
		vein.Parent = leaf
		d += WAVE / 2 * rng:NextNumber(0.7, 1.4)
	end

	-- curling tendrils: little spirals springing outward here and there
	for _, d in { perimeter * 0.08, perimeter * 0.3, perimeter * 0.47, perimeter * 0.7, perimeter * 0.9 } do
		local base, out = main(d)
		local tangent = Vector2.new(-out.Y, out.X)
		local prev = base
		for i = 1, 18 do
			local t = i / 18
			local angle = t * math.pi * 1.6
			local r = 9 * (1 - t * 0.55)
			local p = base + out * (r * math.sin(angle) + 3) + tangent * (r * (1 - math.cos(angle)))
			segment(prev, p, 2, VINE_DARK, 6)
			prev = p
		end
	end

	-- a few small thorns on the inner bends
	for d = WAVE * 0.75, perimeter, WAVE * 2.5 do
		local p, out = main(d)
		local thorn = Instance.new("Frame")
		thorn.AnchorPoint = Vector2.new(0.5, 0.5)
		thorn.Size = UDim2.fromOffset(4, 4)
		local c = p + out * 4
		thorn.Position = UDim2.fromOffset(c.X, c.Y)
		thorn.Rotation = 45 + math.deg(math.atan2(out.Y, out.X))
		thorn.BackgroundColor3 = THORN
		thorn.BorderSizePixel = 0
		thorn.ZIndex = 7
		thorn.Parent = holder
	end

	-- flowers growing out of the vine
	local colors = { Color3.fromHex("FF4D6D"), Color3.fromHex("FFD93D"), Color3.fromHex("B98CFF"), Color3.fromHex("FF8AC8"), Color3.fromHex("5BC8FF") }
	for i, f in { 0.02, 0.2, 0.36, 0.52, 0.64, 0.83 } do
		local p = main(perimeter * f)
		local flower = UIKit.Flower(holder, UDim2.fromOffset(p.X, p.Y), rng:NextInteger(16, 22), colors[(i - 1) % #colors + 1], 9)
		flower.Rotation = rng:NextInteger(0, 60)
	end
end

function DialogueController.Init()
	local screen = UIKit.Screen("Dialogue", 9)
	local width, height = 780, 176
	box = Instance.new("Frame")
	box.Name = "Box"
	box.AnchorPoint = Vector2.new(0.5, 1)
	box.Position = UDim2.new(0.5, 0, 1, -112) -- above the hotbar
	box.Size = UDim2.fromOffset(width, height)
	box.BackgroundTransparency = 1
	box.Visible = false
	box.Parent = screen

	-- dirt (semi-transparent) inside a thick green vine line
	local dirt = Instance.new("Frame")
	dirt.Name = "Dirt"
	dirt.Size = UDim2.fromScale(1, 1)
	dirt.BackgroundColor3 = UIKit.Colors.Dirt
	dirt.BackgroundTransparency = 0.18
	dirt.ClipsDescendants = true
	dirt.Parent = box
	UIKit.Corner(dirt, 10)
	UIKit.Gradient(dirt, Color3.new(1, 1, 1), Color3.fromHex("C9B8A8"))
	local vineLine = Instance.new("UIStroke")
	vineLine.Thickness = 2 -- thin edge; the drawn vines are the real border
	vineLine.Color = VINE_DARK
	vineLine.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	vineLine.Parent = dirt
	UIKit.DirtTexture(dirt, width, height, 1)
	local decor = Instance.new("Frame")
	decor.Name = "Vines"
	decor.BackgroundTransparency = 1
	decor.Size = UDim2.fromScale(1, 1)
	decor.ZIndex = 6
	decor.Parent = box
	vines(decor, width, height)

	-- name on a little grass tab over the top-left vine
	nameTab = Instance.new("Frame")
	nameTab.AnchorPoint = Vector2.new(0, 0.5)
	nameTab.Position = UDim2.fromOffset(26, 0)
	nameTab.Size = UDim2.fromOffset(230, 38)
	nameTab.BackgroundColor3 = Color3.new(1, 1, 1)
	nameTab.ZIndex = 8
	nameTab.Parent = box
	UIKit.Corner(nameTab, 10)
	UIKit.Gradient(nameTab, UIKit.Colors.GrassTop, UIKit.Colors.GrassBottom)
	UIKit.Stroke(nameTab, 3)
	nameLabel = UIKit.Label({ Size = UDim2.new(1, -16, 1, -8), Position = UDim2.fromOffset(8, 4), Text = "", ZIndex = 9, Parent = nameTab })
	UIKit.TextStroke(nameLabel, 2.5)

	-- portrait sits right on the dirt, shoulders on the bottom edge
	portraitFrame = Instance.new("Frame")
	portraitFrame.BackgroundTransparency = 1
	portraitFrame.AnchorPoint = Vector2.new(0, 1)
	portraitFrame.Position = UDim2.new(0, 14, 1, -3)
	portraitFrame.Size = UDim2.fromOffset(150, 150)
	portraitFrame.ZIndex = 3
	portraitFrame.Parent = box
	viewport = Instance.new("ViewportFrame")
	viewport.BackgroundTransparency = 1
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.Ambient = Color3.fromHex("C8C8C8")
	viewport.LightColor = Color3.new(1, 1, 1)
	viewport.ZIndex = 3
	viewport.Parent = portraitFrame

	textLabel = UIKit.Label({
		Position = UDim2.fromOffset(180, 30),
		Size = UDim2.new(1, -210, 1, -52),
		TextScaled = false,
		TextSize = 28,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextColor3 = UIKit.Colors.Text,
		Text = "",
		ZIndex = 4,
		Parent = box,
	})
	UIKit.TextStroke(textLabel, 2)

	nextArrow = UIKit.Label({ AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -22, 1, -14), Size = UDim2.fromOffset(28, 24), Text = "\u{25BC}", TextColor3 = Color3.fromHex("FFE066"), Visible = false, ZIndex = 9, Parent = box })
	UIKit.TextStroke(nextArrow, 2)

	local hit = Instance.new("TextButton")
	hit.BackgroundTransparency = 1
	hit.Text = ""
	hit.Size = UDim2.fromScale(1, 1)
	hit.ZIndex = 10
	hit.Parent = box
	hit.Activated:Connect(advance)
	if UIKit.IsCompact() then
		local scale = Instance.new("UIScale")
		scale.Scale = 640 / width
		scale.Parent = box
	end
end

function DialogueController.Start()
	UserInputService.InputBegan:Connect(function(input)
		if not current then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.E or key == Enum.KeyCode.Space or key == Enum.KeyCode.Return or key == Enum.KeyCode.ButtonA then
			advance()
		end
	end)
	RunService.RenderStepped:Connect(function()
		if typing and current then
			local shown = math.floor((os.clock() - typeStarted) * TYPE_SPEED)
			local total = utf8.len(textLabel.Text) or #textLabel.Text
			if shown >= total then
				typing = false
				textLabel.MaxVisibleGraphemes = -1
				nextArrow.Visible = true
			else
				textLabel.MaxVisibleGraphemes = shown
			end
		end
	end)
	-- little bob on the "next" arrow
	task.spawn(function()
		while true do
			TweenService:Create(nextArrow, TweenInfo.new(0.4), { Position = UDim2.new(1, -22, 1, -10) }):Play()
			task.wait(0.4)
			TweenService:Create(nextArrow, TweenInfo.new(0.4), { Position = UDim2.new(1, -22, 1, -14) }):Play()
			task.wait(0.4)
		end
	end)
end

return DialogueController
