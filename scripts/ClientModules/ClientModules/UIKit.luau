--!strict
-- Shared UI building blocks. Style: "garden bed" — every window/popup is semi-transparent dirt
-- (brown with speckles) under a solid grass banner (green with blades and a ragged grass edge),
-- saturated rarity-colored cards, chunky dark-brown outlines, FredokaOne everywhere.
-- Also owns window management (one window at a time) and 3D fruit icons.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Rarities = require(ReplicatedStorage.Shared.Config.Rarities)

local UIKit = {}

UIKit.Font = Enum.Font.FredokaOne
UIKit.Colors = {
	-- frame & panels
	Wood = Color3.fromHex("B5713A"),
	WoodLight = Color3.fromHex("CF8A4B"),
	WoodDark = Color3.fromHex("7A4520"),
	Cream = Color3.fromHex("8A6342"), -- cards/rows on the dirt (lighter soil)
	CreamDark = Color3.fromHex("4A2F1B"), -- progress bar wells, insets
	-- garden-bed theme
	Dirt = Color3.fromHex("6E4A2E"),
	DirtLight = Color3.fromHex("8A6342"),
	DirtDark = Color3.fromHex("4A2F1B"),
	GrassTop = Color3.fromHex("7BD14A"),
	GrassBottom = Color3.fromHex("4FA82E"),
	GrassDeep = Color3.fromHex("3C8A22"),
	Outline = Color3.fromHex("2E1A0C"),
	Grass = Color3.fromHex("74DB3F"),
	GrassDark = Color3.fromHex("3E9E22"),
	-- text
	Text = Color3.fromHex("FFF4E0"), -- light text: windows are dark dirt now
	TextSoft = Color3.fromHex("E6CFA8"),
	White = Color3.new(1, 1, 1),
	-- actions
	Cash = Color3.fromHex("5CE65C"),
	CashDark = Color3.fromHex("23A33A"),
	Danger = Color3.fromHex("FF4D4D"),
	Gold = Color3.fromHex("FFC21A"),
	Sky = Color3.fromHex("3FC8FF"),
	Muted = Color3.fromHex("A99A87"),
	-- legacy names used by older controllers
	Panel = Color3.fromHex("7A4520"),
	PanelLight = Color3.fromHex("F2DDAA"),
	Stroke = Color3.fromHex("2E1A0C"),
	Accent = Color3.fromHex("74DB3F"),
}
local C = UIKit.Colors

local player = Players.LocalPlayer

function UIKit.Corner(parent: Instance, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 12)
	c.Parent = parent
	return c
end

function UIKit.Stroke(parent: Instance, thickness: number?, color: Color3?)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness or 3
	s.Color = color or C.Outline
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = parent
	return s
end

function UIKit.TextStroke(label: Instance, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness or 2
	s.Color = C.Outline
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = label
	return s
end

function UIKit.Gradient(parent: Instance, top: Color3, bottom: Color3)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(top, bottom)
	g.Rotation = 90
	g.Parent = parent
	return g
end

-- Lighter top, darker bottom version of any color (glossy "candy" look).
function UIKit.Glossy(parent: Instance, color: Color3)
	local h, s, v = color:ToHSV()
	return UIKit.Gradient(parent, Color3.fromHSV(h, s * 0.75, math.min(1, v * 1.12)), Color3.fromHSV(h, math.min(1, s * 1.1), v * 0.78))
end

function UIKit.Label(props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = UIKit.Font
	l.TextColor3 = C.White
	l.TextScaled = true
	for k, v in props do
		(l :: any)[k] = v
	end
	return l
end

function UIKit.Pop(object: GuiObject, amount: number?)
	local scale = object:FindFirstChild("PopScale") :: UIScale?
	if not scale then
		local s = Instance.new("UIScale")
		s.Name = "PopScale"
		s.Parent = object
		scale = s
	end
	assert(scale)
	scale.Scale = amount or 1.12
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

-- A soft white glint that sweeps across an element every few seconds (premium "shiny" look).
function UIKit.Shine(parent: GuiObject, every: number?)
	local holder = Instance.new("Frame")
	holder.Name = "Shine"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundColor3 = Color3.new(1, 1, 1)
	holder.BackgroundTransparency = 0
	holder.ZIndex = (parent.ZIndex or 1) + 1
	local corner = parent:FindFirstChildOfClass("UICorner")
	if corner then
		corner:Clone().Parent = holder
	end
	local g = Instance.new("UIGradient")
	g.Rotation = 20
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.42, 1),
		NumberSequenceKeypoint.new(0.5, 0.55),
		NumberSequenceKeypoint.new(0.58, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	g.Offset = Vector2.new(-1, 0)
	g.Parent = holder
	holder.Parent = parent
	task.spawn(function()
		task.wait(math.random() * 2)
		while holder.Parent do
			g.Offset = Vector2.new(-1, 0)
			TweenService:Create(g, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Offset = Vector2.new(1, 0) }):Play()
			task.wait((every or 3.5) + math.random())
		end
	end)
	return holder
end

-- Soft drop shadow under an element (gives the HUD depth).
function UIKit.Shadow(target: GuiObject, offset: number?, radius: number?)
	local shadow = Instance.new("Frame")
	shadow.Name = target.Name .. "Shadow"
	shadow.AnchorPoint = target.AnchorPoint
	shadow.Position = target.Position + UDim2.fromOffset(0, offset or 5)
	shadow.Size = target.Size
	shadow.BackgroundColor3 = Color3.new(0, 0, 0)
	shadow.BackgroundTransparency = 0.62
	shadow.ZIndex = math.max((target.ZIndex or 1) - 1, 0)
	UIKit.Corner(shadow, radius or 16)
	shadow.LayoutOrder = target.LayoutOrder
	shadow.Parent = target.Parent
	target:GetPropertyChangedSignal("Visible"):Connect(function()
		shadow.Visible = target.Visible
	end)
	-- follow the target if it moves (e.g. the HUD switching between phone and desktop layouts)
	local function follow()
		shadow.AnchorPoint = target.AnchorPoint
		shadow.Position = target.Position + UDim2.fromOffset(0, offset or 5)
		shadow.Size = target.Size
	end
	target:GetPropertyChangedSignal("Position"):Connect(follow)
	target:GetPropertyChangedSignal("AnchorPoint"):Connect(follow)
	target:GetPropertyChangedSignal("Size"):Connect(follow)
	return shadow
end

-- Animated rainbow fill (Robux offers, featured items). Replaces any existing gradient fill.
local rainbows: { UIGradient } = {}
function UIKit.Rainbow(parent: GuiObject, saturation: number?)
	for _, child in parent:GetChildren() do
		if child:IsA("UIGradient") and child.Name ~= "Shine" then
			child:Destroy()
		end
	end
	parent.BackgroundColor3 = Color3.new(1, 1, 1)
	local sat = saturation or 0.75
	local keys = {}
	for i = 0, 6 do
		table.insert(keys, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV((i / 6) % 1, sat, 1)))
	end
	local g = Instance.new("UIGradient")
	g.Name = "Fill"
	g.Color = ColorSequence.new(keys)
	g.Rotation = 25
	g:SetAttribute("Sat", sat)
	g.Parent = parent
	table.insert(rainbows, g)
	return g
end
RunService.Heartbeat:Connect(function()
	if #rainbows == 0 then
		return
	end
	-- scroll the hues (rebuilt each frame so the colors loop seamlessly)
	local shift = (os.clock() * 0.15) % 1
	for i = #rainbows, 1, -1 do
		local g = rainbows[i]
		if not g.Parent then
			table.remove(rainbows, i)
		else
			local sat = g:GetAttribute("Sat") or 0.75
			local keys = table.create(7)
			for k = 0, 6 do
				keys[k + 1] = ColorSequenceKeypoint.new(k / 6, Color3.fromHSV((k / 6 + shift) % 1, sat, 1))
			end
			g.Color = ColorSequence.new(keys)
		end
	end
end)

-- Slowly turn the fruit model inside a FruitIcon viewport (menu icons, showcases).
local spinning: { { Model: Model, Speed: number } } = {}
function UIKit.Spin(icon: GuiObject, speed: number?)
	if icon:IsA("ViewportFrame") then
		local model = icon:FindFirstChildWhichIsA("Model")
		if model then
			table.insert(spinning, { Model = model, Speed = speed or 0.8 })
		end
	end
end
RunService.RenderStepped:Connect(function(dt)
	for i = #spinning, 1, -1 do
		local entry = spinning[i]
		if not entry.Model.Parent then
			table.remove(spinning, i)
		else
			entry.Model:PivotTo(entry.Model:GetPivot() * CFrame.Angles(0, entry.Speed * dt, 0))
		end
	end
end)

-- Chunky glossy button with a little hover grow. onClick receives the button.
function UIKit.Button(props: { [string]: any }, color: Color3, onClick: ((TextButton) -> ())?): TextButton
	local b = Instance.new("TextButton")
	b.BackgroundColor3 = Color3.new(1, 1, 1)
	b.AutoButtonColor = false
	b.Font = UIKit.Font
	b.TextScaled = true
	b.TextColor3 = C.White
	for k, v in props do
		(b :: any)[k] = v
	end
	UIKit.Corner(b, 12)
	UIKit.Stroke(b, 3)
	local gradient = UIKit.Glossy(b, color)
	gradient.Name = "Fill"
	UIKit.TextStroke(b, 2.5)
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.16, 0)
	padding.PaddingBottom = UDim.new(0.16, 0)
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = b
	local hover = Instance.new("UIScale")
	hover.Name = "HoverScale"
	hover.Parent = b
	b.MouseEnter:Connect(function()
		TweenService:Create(hover, TweenInfo.new(0.12), { Scale = 1.05 }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(hover, TweenInfo.new(0.12), { Scale = 1 }):Play()
	end)
	if onClick then
		b.Activated:Connect(function()
			UIKit.Pop(b, 1.08)
			onClick(b)
		end)
	end
	return b
end

-- Recolor a button made with UIKit.Button.
function UIKit.SetButtonColor(button: GuiObject, color: Color3)
	local fill = button:FindFirstChild("Fill")
	if fill then
		fill:Destroy()
	end
	local gradient = UIKit.Glossy(button, color)
	gradient.Name = "Fill"
end

function UIKit.RarityColor(rarity: string): Color3
	local info = Rarities.Info[rarity]
	return info and info.Color or C.White
end

-- Bright card tinted with a color (rarity), dark outline, white text goes on top.
function UIKit.Card(props: { [string]: any }, color: Color3): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = Color3.new(1, 1, 1)
	for k, v in props do
		(f :: any)[k] = v
	end
	UIKit.Corner(f, 14)
	UIKit.Stroke(f, 3)
	local gradient = UIKit.Glossy(f, color)
	gradient.Name = "Fill"
	return f
end

-- Chunky cartoon checkmark badge (green bubble, fat white tick with a dark outline).
function UIKit.Check(size: number, z: number?): Frame
	local zi = z or 6
	local badge = Instance.new("Frame")
	badge.Size = UDim2.fromOffset(size, size)
	badge.BackgroundColor3 = Color3.new(1, 1, 1)
	badge.ZIndex = zi
	UIKit.Corner(badge, math.ceil(size / 2))
	UIKit.Stroke(badge, 2.5)
	UIKit.Gradient(badge, Color3.fromHex("8CF06A"), Color3.fromHex("2FB53A"))
	-- the tick: a short arm and a long arm, rounded, meeting at the bottom
	local function arm(length: number, angle: number, x: number, y: number)
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Size = UDim2.fromOffset(length, size * 0.2)
		bar.Position = UDim2.new(x, 0, y, 0)
		bar.Rotation = angle
		bar.BackgroundColor3 = Color3.new(1, 1, 1)
		bar.ZIndex = zi + 1
		UIKit.Corner(bar, math.ceil(size * 0.1))
		UIKit.Stroke(bar, 1.5)
		bar.Parent = badge
	end
	arm(size * 0.36, 45, 0.36, 0.56)
	arm(size * 0.6, -50, 0.58, 0.47)
	return badge
end

-- Pet token coin: the cash coin's gold look with two paw prints instead of "$".
function UIKit.TokenCoin(size: number, z: number?): Frame
	local zi = z or 3
	local coin = Instance.new("Frame")
	coin.Size = UDim2.fromOffset(size, size)
	coin.BackgroundColor3 = Color3.new(1, 1, 1)
	coin.ZIndex = zi
	UIKit.Corner(coin, math.ceil(size / 2))
	UIKit.Stroke(coin, math.max(2, size / 20))
	UIKit.Gradient(coin, Color3.fromHex("FFE680"), Color3.fromHex("F2A000"))
	local inner = Instance.new("Frame")
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.Position = UDim2.fromScale(0.5, 0.5)
	inner.Size = UDim2.fromScale(0.72, 0.72)
	inner.BackgroundColor3 = Color3.new(1, 1, 1)
	inner.ZIndex = zi
	UIKit.Corner(inner, math.ceil(size * 0.36))
	UIKit.Gradient(inner, Color3.fromHex("F7B500"), Color3.fromHex("FFE066"))
	local ring = Instance.new("UIStroke")
	ring.Color = Color3.fromHex("C77800")
	ring.Thickness = math.max(1, size / 40)
	ring.Parent = inner
	inner.Parent = coin
	-- two paw prints, one up-left, one down-right
	local function paw(cx: number, cy: number, scale: number)
		local function bean(w: number, h: number, x: number, y: number)
			local b = Instance.new("Frame")
			b.AnchorPoint = Vector2.new(0.5, 0.5)
			b.Size = UDim2.fromScale(w * scale, h * scale)
			b.Position = UDim2.fromScale(cx + x * scale, cy + y * scale)
			b.BackgroundColor3 = Color3.fromHex("6B3A12")
			b.BorderSizePixel = 0
			b.ZIndex = zi + 1
			UIKit.Corner(b, 100)
			b.Parent = inner
		end
		bean(0.34, 0.28, 0, 0.1) -- pad
		bean(0.13, 0.16, -0.17, -0.1)
		bean(0.13, 0.17, -0.055, -0.19)
		bean(0.13, 0.17, 0.065, -0.19)
		bean(0.13, 0.16, 0.175, -0.1)
	end
	paw(0.33, 0.36, 0.95)
	paw(0.66, 0.68, 0.95)
	return coin
end

-- Round two-tone swatch, used when a fruit has no 3D model yet.
function UIKit.FruitSwatch(fruit: any, size: number): Frame
	local f = Instance.new("Frame")
	f.Size = UDim2.fromOffset(size, size)
	f.BackgroundColor3 = Color3.new(1, 1, 1)
	UIKit.Corner(f, size)
	UIKit.Stroke(f, 2.5)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(fruit.Colors[1], fruit.Colors[2])
	g.Rotation = 45
	g.Parent = f
	local shine = Instance.new("Frame")
	shine.Size = UDim2.fromScale(0.28, 0.2)
	shine.Position = UDim2.fromScale(0.22, 0.18)
	shine.BackgroundColor3 = Color3.new(1, 1, 1)
	shine.BackgroundTransparency = 0.35
	shine.Rotation = -30
	UIKit.Corner(shine, size)
	shine.Parent = f
	return f
end

local function fruitModel(fruitId: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("FruitModels")
	return folder and folder:FindFirstChild(fruitId)
end

-- Static 3D icon of any model in ReplicatedStorage.Assets.Icons (store passes, menu buttons).
-- Returns nil when the model doesn't exist yet so callers can fall back to an emoji.
function UIKit.ModelIcon(name: string, size: number): ViewportFrame?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Icons")
	local source = folder and folder:FindFirstChild(name)
	if not source then
		return nil
	end
	local viewport = Instance.new("ViewportFrame")
	viewport.Size = UDim2.fromOffset(size, size)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(150, 150, 150)
	viewport.LightColor = Color3.new(1, 1, 1)
	viewport.LightDirection = Vector3.new(-0.6, -1, -0.8)
	local model = source:Clone()
	local boxCf, boxSize = CFrame.new(), Vector3.one
	if model:IsA("Model") then
		boxCf, boxSize = model:GetBoundingBox()
	elseif model:IsA("BasePart") then
		boxCf, boxSize = model.CFrame, model.Size
	end
	model.Parent = viewport
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	-- Fit exactly: push the camera back until every bounding-box corner is inside the view
	-- (with a small margin), measured from the icon's own viewing angle.
	local yaw = (source:GetAttribute("IconYaw") or 0) :: number
	local center = boxCf.Position
	local dir = CFrame.Angles(0, math.rad(yaw), 0):VectorToWorldSpace(Vector3.new(0, 0.2, 1).Unit)
	local look = CFrame.lookAt(Vector3.zero, -dir)
	local right, up = look.RightVector, look.UpVector
	local tanHalf = math.tan(math.rad(camera.FieldOfView / 2)) * 0.95 -- 0.95 = margin
	local distance = 0
	for _, sx in { -0.5, 0.5 } do
		for _, sy in { -0.5, 0.5 } do
			for _, sz in { -0.5, 0.5 } do
				local corner = boxCf:PointToWorldSpace(boxSize * Vector3.new(sx, sy, sz)) - center
				local spread = math.max(math.abs(corner:Dot(right)), math.abs(corner:Dot(up)))
				-- depth counts half: rounded models rarely reach the near box corners
				distance = math.max(distance, corner:Dot(dir) * 0.5 + spread / tanHalf)
			end
		end
	end
	camera.CFrame = CFrame.lookAt(center + dir * distance, center)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	return viewport
end

-- Every imported fruit model shows its decorated front when turned 90 degrees about Y.
local FRUIT_FRONT_YAW = 90

-- 3D icon of the fruit's real model (falls back to a swatch). silhouette = undiscovered look.
function UIKit.FruitIcon(fruit: any, size: number, silhouette: boolean?): GuiObject
	local source = fruitModel(fruit.Id)
	if not source then
		local swatch = UIKit.FruitSwatch(fruit, size)
		if silhouette then
			swatch.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
			local g = swatch:FindFirstChildOfClass("UIGradient")
			if g then
				g:Destroy()
			end
		end
		return swatch
	end
	local viewport = Instance.new("ViewportFrame")
	viewport.Size = UDim2.fromOffset(size, size)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(140, 140, 140)
	viewport.LightColor = Color3.new(1, 1, 1)
	viewport.LightDirection = Vector3.new(-0.6, -1, -0.8)
	if silhouette then
		viewport.ImageColor3 = Color3.fromRGB(25, 20, 18)
	end
	local model = source:Clone()
	if model:IsA("Model") then
		model:PivotTo(CFrame.Angles(0, math.rad(FRUIT_FRONT_YAW - 15), 0))
	end
	model.Parent = viewport
	-- fit the camera to the model's size (imported models come in different scales)
	local extent = 1
	if model:IsA("Model") then
		local _, bbox = model:GetBoundingBox()
		extent = math.max(bbox.X, bbox.Y, bbox.Z)
	elseif model:IsA("BasePart") then
		extent = math.max(model.Size.X, model.Size.Y, model.Size.Z)
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 0.3, 2.3) * extent, Vector3.zero)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	return viewport
end

-- Screens -------------------------------------------------------------------------

-- Screen size ----------------------------------------------------------------------
-- Phones in landscape are short (~390 pt). They get the "compact" layout: a bigger UI scale,
-- HUD buttons in a corner grid / top row instead of tall side columns, windows capped to the
-- screen. Studio can simulate a phone with workspace attribute DebugViewportY (e.g. 390).
local viewportSettled = false
local function viewportY(): number
	if RunService:IsStudio() then
		local debugY = Workspace:GetAttribute("DebugViewportY")
		if typeof(debugY) == "number" then
			return debugY
		end
	end
	-- the camera reports a tiny size for a moment at startup; wait for the real screen
	local camera = Workspace.CurrentCamera
	while camera.ViewportSize.Y < 100 do
		camera:GetPropertyChangedSignal("ViewportSize"):Wait()
	end
	-- first time only: let the window settle. Studio playtests report 1x1, then a half-height
	-- size (e.g. 1791x546 for 0.8-1.5 s while its panels rearrange), then the real one; that
	-- half-height reading would lock the HUD into the phone layout. Real clients settle at once.
	if not viewportSettled then
		viewportSettled = true
		local hold = RunService:IsStudio() and 2.5 or 0.25
		local deadline = os.clock() + 6
		local before, since = camera.ViewportSize, os.clock()
		while os.clock() - since < hold and os.clock() < deadline do
			task.wait(0.1)
			if camera.ViewportSize ~= before then
				before, since = camera.ViewportSize, os.clock()
			end
		end
	end
	return camera.ViewportSize.Y
end

function UIKit.IsCompact(): boolean
	return viewportY() < 560
end

-- Runs apply(compact) now and again whenever the phone/desktop layout flips (window resized,
-- or Studio settling its panels right after Play starts, which can briefly report a small size).
function UIKit.WatchCompact(apply: (compact: boolean) -> ())
	local last = UIKit.IsCompact()
	apply(last)
	local camera = Workspace.CurrentCamera
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		local now = UIKit.IsCompact()
		if now ~= last then
			last = now
			apply(now)
		end
	end)
end

function UIKit.ScreenScale(): number
	if UIKit.IsCompact() then
		return math.clamp(viewportY() / 560, 0.6, 0.85)
	end
	local viewport = Workspace.CurrentCamera.ViewportSize
	return math.clamp(math.min(viewport.X / 1280, viewport.Y / 760), 0.55, 1.25)
end

function UIKit.Screen(name: string, displayOrder: number?): ScreenGui
	local screen = Instance.new("ScreenGui")
	screen.Name = name
	screen.ResetOnSpawn = false
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.DisplayOrder = displayOrder or 0
	local scale = Instance.new("UIScale")
	scale.Name = "ViewportScale"
	scale.Parent = screen
	local camera = Workspace.CurrentCamera
	local function update()
		scale.Scale = UIKit.ScreenScale()
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	update()
	screen.Parent = player:WaitForChild("PlayerGui")
	return screen
end

-- LEGO-style studs (the bright UI style): a grid of faint white dots inside parent.
function UIKit.Studs(parent: GuiObject, count: number?)
	local holder = Instance.new("Frame")
	holder.Name = "Studs"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(1, 1)
	holder.ClipsDescendants = true
	holder.ZIndex = parent.ZIndex
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(8, 8)
	grid.CellPadding = UDim2.fromOffset(6, 6)
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	grid.VerticalAlignment = Enum.VerticalAlignment.Center
	grid.Parent = holder
	for _ = 1, count or 120 do
		local dot = Instance.new("Frame")
		dot.BackgroundColor3 = Color3.new(1, 1, 1)
		dot.BackgroundTransparency = 0.8
		dot.BorderSizePixel = 0
		dot.ZIndex = parent.ZIndex
		UIKit.Corner(dot, 4)
		dot.Parent = holder
	end
	holder.Parent = parent
	return holder
end

UIKit.Outline = Color3.fromHex("1E1430")

-- Garden decorations (also used by the chat box and the store banner) --------------------------

local function dot(parent: Instance, size: number, at: UDim2, color: Color3, z: number, transparency: number?): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = UDim2.fromOffset(size, size)
	f.Position = at
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency or 0
	f.BorderSizePixel = 0
	f.ZIndex = z
	UIKit.Corner(f, math.ceil(size / 2))
	f.Parent = parent
	return f
end

-- A little 5-petal flower centered at `at`.
function UIKit.Flower(parent: Instance, at: UDim2, size: number, color: Color3, z: number?): Frame
	local zi = z or 5
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = at
	holder.Size = UDim2.fromOffset(size, size)
	holder.BackgroundTransparency = 1
	holder.ZIndex = zi
	holder.Parent = parent
	local petal = size * 0.48
	for i = 0, 4 do
		local a = i / 5 * math.pi * 2 - math.pi / 2
		local p = dot(holder, petal, UDim2.new(0.5, math.cos(a) * size * 0.28, 0.5, math.sin(a) * size * 0.28), color, zi)
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 1.5
		stroke.Color = color:Lerp(Color3.new(0, 0, 0), 0.45)
		stroke.Parent = p
	end
	dot(holder, size * 0.36, UDim2.fromScale(0.5, 0.5), Color3.fromHex("FFD93D"), zi + 1)
	return holder
end

-- A little round tree standing on `at` (bottom center).
function UIKit.Tree(parent: Instance, at: UDim2, height: number, z: number?): Frame
	local zi = z or 5
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 1)
	holder.Position = at
	holder.Size = UDim2.fromOffset(height * 0.8, height)
	holder.BackgroundTransparency = 1
	holder.ZIndex = zi
	holder.Parent = parent
	local trunk = Instance.new("Frame")
	trunk.AnchorPoint = Vector2.new(0.5, 1)
	trunk.Position = UDim2.fromScale(0.5, 1)
	trunk.Size = UDim2.new(0, height * 0.16, 0.5, 0)
	trunk.BackgroundColor3 = Color3.fromHex("7A4A26")
	trunk.BorderSizePixel = 0
	trunk.ZIndex = zi
	UIKit.Corner(trunk, 3)
	UIKit.Stroke(trunk, 1.5, C.Outline)
	trunk.Parent = holder
	for _, blob in { { 0.5, 0.36, 0.62 }, { 0.3, 0.46, 0.44 }, { 0.7, 0.46, 0.44 } } do
		local b = dot(holder, height * blob[3], UDim2.fromScale(blob[1], blob[2]), Color3.fromHex("3E9E22"), zi + 1)
		UIKit.Stroke(b, 1.5, C.Outline)
		dot(b, height * blob[3] * 0.4, UDim2.fromScale(0.36, 0.34), Color3.fromHex("74DB3F"), zi + 1, 0.2)
	end
	return holder
end

-- A scattered meadow across a grass banner, from `fromX` (0..1, clear of the title) to the right
-- edge: a few trees of different sizes plus lots of flowers of mixed sizes/colors at uneven
-- heights, some in front of the trees. Same seed = same layout.
local MEADOW_COLORS = { "FF4D6D", "FFD93D", "B98CFF", "FF8AC8", "5BC8FF", "FFFFFF", "FF9A3D" }
function UIKit.Meadow(banner: Frame, fromX: number, seed: number, trees: number?)
	local rng = Random.new(seed)
	local span = 0.95 - fromX
	local count = trees or 3
	for i = 1, count do
		local x = fromX + span * (i - 0.5) / count + rng:NextNumber(-0.04, 0.04)
		UIKit.Tree(banner, UDim2.new(x, 0, 1, -rng:NextInteger(4, 9)), rng:NextInteger(38, 54), 4)
	end
	for i = 1, 22 do
		local x = fromX + span * (i - 0.5) / 22 + rng:NextNumber(-0.02, 0.02)
		local y = rng:NextNumber(0.22, 0.86)
		local size = rng:NextInteger(11, 21)
		local flower = UIKit.Flower(banner, UDim2.new(x, 0, y, 0), size, Color3.fromHex(MEADOW_COLORS[rng:NextInteger(1, #MEADOW_COLORS)]), y > 0.6 and 6 or 4)
		flower.Rotation = rng:NextInteger(0, 72)
	end
end

-- Grass texture on a frame: soft light/dark blade streaks (kept subtle).
local function grassTexture(frame: Frame, width: number, height: number, z: number)
	local rng = Random.new(math.floor(width * 7 + height))
	for _ = 1, math.clamp(math.floor(width / 9), 12, 90) do
		local blade = Instance.new("Frame")
		blade.AnchorPoint = Vector2.new(0.5, 0.5)
		blade.Size = UDim2.fromOffset(3, rng:NextInteger(8, 16))
		blade.Position = UDim2.new(rng:NextNumber(0.02, 0.98), 0, rng:NextNumber(0.15, 0.9), 0)
		blade.Rotation = rng:NextNumber(-18, 18)
		blade.BackgroundColor3 = rng:NextNumber() < 0.5 and Color3.fromHex("A6E86A") or C.GrassDeep
		blade.BackgroundTransparency = 0.55
		blade.BorderSizePixel = 0
		blade.ZIndex = z
		UIKit.Corner(blade, 2)
		blade.Parent = frame
	end
end

-- Dirt texture: darker and lighter crumbs + a few pebbles.
local function dirtTexture(frame: Frame, width: number, height: number, z: number)
	local rng = Random.new(math.floor(width * 3 + height * 11))
	local count = math.clamp(math.floor(width * height / 2600), 20, 120)
	for i = 1, count do
		local pebble = i % 9 == 0
		local size = pebble and rng:NextInteger(7, 11) or rng:NextInteger(3, 6)
		local color = pebble and Color3.fromHex("9C8D7C") or (rng:NextNumber() < 0.55 and C.DirtDark or C.DirtLight)
		local d = dot(frame, size, UDim2.new(0, rng:NextInteger(10, math.max(11, math.floor(width) - 10)), 0, rng:NextInteger(10, math.max(11, math.floor(height) - 10))), color, z, pebble and 0.45 or 0.5)
		if pebble then
			d.Size = UDim2.fromOffset(size, size * 0.7)
		end
	end
end

UIKit.DirtTexture = dirtTexture
UIKit.GrassTexture = grassTexture

-- Ragged grass edge hanging over the dirt: a row of pointed tufts along y = edgeY.
local function grassFringe(parent: Instance, edgeY: number, width: number, z: number)
	local rng = Random.new(math.floor(width))
	local x = 4
	while x < width - 4 do
		local size = rng:NextInteger(9, 15)
		local tuft = Instance.new("Frame")
		tuft.AnchorPoint = Vector2.new(0.5, 0.5)
		tuft.Size = UDim2.fromOffset(size, size)
		tuft.Position = UDim2.fromOffset(x, edgeY)
		tuft.Rotation = 45
		tuft.BackgroundColor3 = C.GrassBottom
		tuft.BorderSizePixel = 0
		tuft.ZIndex = z
		tuft.Parent = parent
		x += size * 0.95
	end
end

-- Garden-bed panel: a grass banner (headerHeight tall, solid green) on top of semi-transparent
-- dirt. Returns (frame, inner content area on the dirt, banner). Sized in offsets (designs
-- are made for a 1280 x 760 screen; UIKit.Screen scales).
local function gardenPanel(size: UDim2, position: UDim2, anchor: Vector2, headerHeight: number): (Frame, Frame, Frame)
	local top = headerHeight
	local w, h = size.X.Offset, size.Y.Offset
	local frame = Instance.new("Frame")
	frame.AnchorPoint = anchor
	frame.Position = position
	frame.Size = size
	frame.BackgroundTransparency = 1

	local dirt = Instance.new("Frame")
	dirt.Name = "Dirt"
	dirt.Position = UDim2.fromOffset(0, top - 10)
	dirt.Size = UDim2.new(1, 0, 1, -(top - 10))
	dirt.BackgroundColor3 = C.Dirt
	dirt.BackgroundTransparency = 0.2
	dirt.ClipsDescendants = true
	dirt.ZIndex = 1
	UIKit.Corner(dirt, 14)
	UIKit.Gradient(dirt, Color3.new(1, 1, 1), Color3.fromHex("C9B8A8"))
	UIKit.Stroke(dirt, 4, C.Outline)
	dirt.Parent = frame
	dirtTexture(dirt, w, math.max(h - top, 40), 1)

	local banner = Instance.new("Frame")
	banner.Name = "Banner"
	banner.Size = UDim2.new(1, 0, 0, top)
	banner.BackgroundColor3 = Color3.new(1, 1, 1)
	banner.ZIndex = 2
	UIKit.Corner(banner, 14)
	UIKit.Gradient(banner, C.GrassTop, C.GrassBottom)
	UIKit.Stroke(banner, 4, C.Outline)
	banner.Parent = frame
	grassTexture(banner, w, top, 2)
	grassFringe(frame, top - 1, w, 2)

	local inner = Instance.new("Frame")
	inner.Name = "Inner"
	inner.BackgroundTransparency = 1
	inner.Position = UDim2.fromOffset(8, top + 4)
	inner.Size = UDim2.new(1, -16, 1, -top - 12)
	inner.ZIndex = 3
	inner.Parent = frame
	return frame, inner, banner
end
UIKit.GardenPanel = gardenPanel

-- Red square close button (bright style).
local function closeButton(parent: Instance, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Name = "Close"
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.Position = UDim2.new(1, -6, 0, 6)
	b.Size = UDim2.fromOffset(46, 44)
	b.BackgroundColor3 = C.Danger
	b.AutoButtonColor = false
	b.Font = UIKit.Font
	b.TextScaled = true
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = "X"
	b.ZIndex = 4
	UIKit.Corner(b, 8)
	local outline = Instance.new("UIStroke")
	outline.Thickness = 3
	outline.Color = UIKit.Outline
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Parent = b
	UIKit.TextStroke(b, 2.5)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.18, 0)
	pad.PaddingBottom = UDim.new(0.18, 0)
	pad.Parent = b
	b.Activated:Connect(function()
		UIKit.Pop(b, 1.1)
		onClick()
	end)
	b.Parent = parent
	return b
end

-- Windows -------------------------------------------------------------------------

export type Window = {
	Id: string,
	Frame: Frame,
	Content: Frame,
	Title: TextLabel,
	Header: Frame, -- the grass banner (title on the left; windows can add their own controls)
	OnOpen: (() -> ())?,
	OnClose: (() -> ())?,
	Size: Vector2, -- design size; the frame shrinks to fit small screens
}

local windows: { [string]: Window } = {}
local openId: string? = nil
local windowScreen: ScreenGui? = nil

local backdrop: TextButton? = nil

local function getWindowScreen(): ScreenGui
	if not windowScreen then
		windowScreen = UIKit.Screen("Windows", 7) -- above the HUD, boss bar and tracker; below the chat box
		-- dims the game behind an open window; clicking it closes the window
		local b = Instance.new("TextButton")
		b.Name = "Backdrop"
		b.Text = ""
		b.AutoButtonColor = false
		b.BackgroundColor3 = Color3.new(0, 0, 0)
		b.BackgroundTransparency = 1
		b.Size = UDim2.new(2, 0, 2, 0)
		b.Position = UDim2.fromScale(-0.5, -0.5)
		b.Visible = false
		b.ZIndex = 0
		b.Activated:Connect(function()
			if openId then
				UIKit.CloseWindow(openId)
			end
		end)
		b.Parent = windowScreen
		backdrop = b
	end
	return windowScreen :: ScreenGui
end

-- accent is ignored now (every window is grass + dirt); kept so callers don't change.
function UIKit.Window(id: string, title: string, size: Vector2, _accent: Color3?): Window
	local frame, inner, banner = gardenPanel(UDim2.fromOffset(size.X, size.Y), UDim2.fromScale(0.5, 0.53), Vector2.new(0.5, 0.5), 62)
	frame.Name = id
	frame.Visible = false

	-- title on the left of the grass banner
	local titleLabel = UIKit.Label({
		Name = "Title",
		Size = UDim2.new(1, -90, 0, 40),
		Position = UDim2.fromOffset(18, 10),
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 4,
	})
	UIKit.TextStroke(titleLabel, 3.5)
	titleLabel.Parent = banner
	local close = closeButton(frame, function()
		UIKit.CloseWindow(id)
	end)
	close.ZIndex = 6

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Position = UDim2.fromOffset(12, 12)
	content.Size = UDim2.new(1, -24, 1, -24)
	content.BackgroundTransparency = 1
	content.Parent = inner

	frame.Parent = getWindowScreen()
	local window: Window = { Id = id, Frame = frame, Content = content, Title = titleLabel, Header = banner, Size = size }
	windows[id] = window
	return window
end

function UIKit.IsOpen(id: string): boolean
	return openId == id
end

function UIKit.AnyOpen(): boolean
	return openId ~= nil
end

-- The hotbar, move bar and absorbed-fruit/battle-slot corner step aside while a window is open
-- or someone is talking (reason = "window" | "dialogue" | ...; shown again when no reason is left).
local barHiders: { [string]: boolean } = {}
local BAR_SCREENS = { "Hotbar", "Combat", "FruitSwap" }
function UIKit.HideBars(reason: string, hidden: boolean)
	barHiders[reason] = hidden or nil
	local gui = player:FindFirstChildOfClass("PlayerGui")
	for _, name in BAR_SCREENS do
		local screen = gui and gui:FindFirstChild(name)
		if screen and screen:IsA("ScreenGui") then
			screen.Enabled = next(barHiders) == nil
		end
	end
end

function UIKit.OpenWindow(id: string)
	if openId and openId ~= id then
		UIKit.CloseWindow(openId)
	end
	local window = windows[id]
	if not window then
		return
	end
	openId = id
	window.Frame.Visible = true
	UIKit.HideBars("window", true)
	-- never bigger than the screen (phones): the frame shrinks and its list scrolls
	local holder = window.Frame.Parent :: any
	local screenScale = UIKit.ScreenScale()
	local availW, availH = holder.AbsoluteSize.X / screenScale, holder.AbsoluteSize.Y / screenScale
	window.Frame.Size = UDim2.fromOffset(math.min(window.Size.X, availW - 24), math.min(window.Size.Y, availH - 36))
	-- slide up + grow in, background dims
	local target = UDim2.fromScale(0.5, 0.53)
	window.Frame.Position = target + UDim2.fromOffset(0, 40)
	TweenService:Create(window.Frame, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = target }):Play()
	UIKit.Pop(window.Frame, 0.82)
	if backdrop then
		backdrop.Visible = true
		TweenService:Create(backdrop, TweenInfo.new(0.2), { BackgroundTransparency = 0.55 }):Play()
	end
	if window.OnOpen then
		window.OnOpen()
	end
end

function UIKit.CloseWindow(id: string)
	local window = windows[id]
	if not window then
		return
	end
	window.Frame.Visible = false
	if openId == id then
		openId = nil
		UIKit.HideBars("window", false)
		if backdrop then
			backdrop.BackgroundTransparency = 1
			backdrop.Visible = false
		end
	end
	if window.OnClose then
		window.OnClose()
	end
end

function UIKit.ToggleWindow(id: string)
	if openId == id then
		UIKit.CloseWindow(id)
	else
		UIKit.OpenWindow(id)
	end
end

-- Vertical scrolling list that sizes its canvas automatically.
function UIKit.ScrollList(parent: Instance, padding: number?): ScrollingFrame
	local list = Instance.new("ScrollingFrame")
	list.Size = UDim2.fromScale(1, 1)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 10
	list.ScrollBarImageColor3 = C.GrassTop
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, padding or 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	local pad = Instance.new("UIPadding")
	pad.PaddingRight = UDim.new(0, 14)
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.PaddingLeft = UDim.new(0, 4)
	pad.Parent = list
	list.Parent = parent
	return list
end

local function modal(name: string, size: Vector2): (ScreenGui, Frame, Frame)
	local screen = UIKit.Screen(name, 20)
	local shade = Instance.new("TextButton")
	shade.Size = UDim2.fromScale(1, 1)
	shade.Text = ""
	shade.AutoButtonColor = false
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BackgroundTransparency = 0.55
	shade.Parent = screen
	local frame, inner = gardenPanel(UDim2.fromOffset(size.X, size.Y), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), 26)
	frame.Parent = screen
	UIKit.Pop(frame, 0.88)
	return screen, frame, inner
end

-- A popup panel over everything (dimmed backdrop) with an X: returns (screen, inner).
-- close() destroys it.
function UIKit.Popup(size: Vector2): (ScreenGui, Frame)
	local screen, frame, inner = modal("Popup", size)
	local close = closeButton(frame, function()
		screen:Destroy()
	end)
	close.ZIndex = 6
	return screen, inner
end

-- Yes/No modal on top of everything.
function UIKit.Confirm(message: string, yesText: string, onYes: () -> ())
	local screen, _, inner = modal("Confirm", Vector2.new(440, 220))
	local text = UIKit.Label({ Size = UDim2.new(1, -40, 0, 100), Position = UDim2.fromOffset(20, 10), Text = message, TextWrapped = true, TextColor3 = C.Text, ZIndex = 4, Parent = inner })
	UIKit.TextStroke(text, 2)
	UIKit.Button({ Size = UDim2.fromOffset(170, 56), Position = UDim2.new(0.5, -180, 1, -72), Text = yesText, Parent = inner }, C.Cash, function()
		screen:Destroy()
		onYes()
	end)
	UIKit.Button({ Size = UDim2.fromOffset(170, 56), Position = UDim2.new(0.5, 10, 1, -72), Text = "Cancel", Parent = inner }, C.Danger, function()
		screen:Destroy()
	end)
end

-- Info popup with one OK button.
function UIKit.Alert(title: string, message: string, color: Color3?)
	local screen, _, inner = modal("Alert", Vector2.new(460, 250))
	local t = UIKit.Label({ Size = UDim2.new(1, -40, 0, 46), Position = UDim2.fromOffset(20, 8), Text = title, TextColor3 = color or C.Grass, ZIndex = 4, Parent = inner })
	UIKit.TextStroke(t, 3)
	local text = UIKit.Label({ Size = UDim2.new(1, -40, 0, 90), Position = UDim2.fromOffset(20, 58), Text = message, TextWrapped = true, TextColor3 = C.Text, ZIndex = 4, Parent = inner })
	UIKit.TextStroke(text, 2)
	UIKit.Button({ Size = UDim2.fromOffset(170, 52), Position = UDim2.new(0.5, -85, 1, -66), Text = "OK", Parent = inner }, C.Cash, function()
		screen:Destroy()
	end)
end

return UIKit
