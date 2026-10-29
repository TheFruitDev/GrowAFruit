--!strict
-- Everything the player sees on garden plots:
--  * a floating label over every plant on every plot (name, best mutation, timer / $ per sec,
--    ripe fruit count)
--  * a "View Fruits" prompt on your own trees (opens TreeController)
--  * the uncollected-cash label over your plot's collector + "+$" popups when collecting
--  * grow reveal effects
-- Values are computed locally from plant attributes / replicated data, so nothing here needs a
-- network round trip per frame. Planting itself lives in HotbarController.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Fruits = require(Shared.Config.Fruits)
local Mutations = require(Shared.Config.Mutations)
local Weights = require(Shared.Config.Weights)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local DataController = require(script.Parent.DataController)
local HUDController = require(script.Parent.HUDController)
local TreeController = require(script.Parent.TreeController)

local GardenController = {}

local player = Players.LocalPlayer
local C = UIKit.Colors
local LABEL_DISTANCE = 120

type PlantView = {
	Model: Model,
	Root: BasePart,
	Label: BillboardGui,
	Name: TextLabel,
	Mutation: TextLabel,
	Status: TextLabel,
	Prompt: ProximityPrompt?,
}

local views: { [Model]: PlantView } = {}
local labelScreen: Folder -- BillboardGuis live in a plain folder in PlayerGui (not inside a ScreenGui)
local collectorLabel: BillboardGui? = nil
local collectorText: TextLabel? = nil

function GardenController.MyPlot(): Model?
	local id = player:GetAttribute("BaseId")
	local bases = Workspace:FindFirstChild("Bases")
	return id and bases and bases:FindFirstChild(`Base{id}`) :: Model? or nil
end

local function isMine(model: Model): boolean
	return model:GetAttribute("OwnerUserId") == player.UserId
end

local function plantFromModel(model: Model): any
	return {
		Fruit = model:GetAttribute("Fruit") or "",
		BestMut = model:GetAttribute("BestMutation") or "",
		PlantedAt = model:GetAttribute("PlantedAt") or 0,
		Grown = model:GetAttribute("Grown") or false,
	}
end

local function ripeCount(model: Model): number
	local count = 0
	for _, child in model:GetChildren() do
		if child.Name:match("^Fruit%d") then
			count += 1
		end
	end
	return count
end

local function makeBillboard(adornee: BasePart, offset: Vector3, size: UDim2): BillboardGui
	local bb = Instance.new("BillboardGui")
	bb.Adornee = adornee
	bb.Size = size
	bb.StudsOffsetWorldSpace = offset
	bb.MaxDistance = LABEL_DISTANCE
	bb.LightInfluence = 0
	bb.AlwaysOnTop = false
	bb.Parent = labelScreen
	return bb
end

local function textLine(parent: Instance, y: number, h: number, color: Color3): TextLabel
	local label = UIKit.Label({ Size = UDim2.new(1, 0, h, 0), Position = UDim2.fromScale(0, y), TextColor3 = color, Text = "", Parent = parent })
	UIKit.TextStroke(label, 2)
	return label
end

-- Prompts --------------------------------------------------------------------------------

local function promptMode(model: Model): string?
	if not model:GetAttribute("Grown") then
		return nil
	end
	return isMine(model) and "View" or "Inspect"
end

local PROMPT_TEXT = { View = "View Fruits", Inspect = "Inspect" }

local function onPrompt(model: Model, mode: string)
	if mode == "View" then
		TreeController.Open(model:GetAttribute("PlantUid"))
	elseif mode == "Inspect" then
		TreeController.Inspect(model)
	end
end

local function refreshPrompt(view: PlantView)
	local mode = promptMode(view.Model)
	if view.Prompt and view.Prompt:GetAttribute("Mode") ~= mode then
		view.Prompt:Destroy()
		view.Prompt = nil
	end
	if mode and not view.Prompt then
		local prompt = Instance.new("ProximityPrompt")
		prompt:SetAttribute("Mode", mode)
		prompt.ActionText = PROMPT_TEXT[mode]
		local fruit = Fruits.Get(view.Model:GetAttribute("Fruit") or "")
		prompt.ObjectText = fruit and fruit.DisplayName or "Plant"
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 14
		prompt.RequiresLineOfSight = false
		prompt.Triggered:Connect(function()
			onPrompt(view.Model, mode)
		end)
		prompt.Parent = view.Root
		view.Prompt = prompt
	end
end

-- Plant labels ------------------------------------------------------------------------------

local function watchPlant(model: Model)
	if views[model] or not model:IsA("Model") then
		return
	end
	local root = model:WaitForChild("Root", 10) :: BasePart?
	if not root or not model.Parent then
		return
	end
	local scale = model:GetAttribute("BaseScale") or 1
	-- big rare trees are 30+ studs tall: keep the label at an easy-to-see height, drawn on top
	local bb = makeBillboard(root, Vector3.new(0, math.min(7.5 * scale + 2, 13), 0), UDim2.fromOffset(200, 74))
	bb.AlwaysOnTop = true
	local view: PlantView = {
		Model = model,
		Root = root,
		Label = bb,
		Name = textLine(bb, 0, 0.42, C.White),
		Mutation = textLine(bb, 0.4, 0.28, C.White),
		Status = textLine(bb, 0.68, 0.32, C.Cash),
	}
	views[model] = view
	for _, attribute in { "Grown", "OwnerUserId" } do
		model:GetAttributeChangedSignal(attribute):Connect(function()
			refreshPrompt(view)
		end)
	end
	refreshPrompt(view)
	model.Destroying:Connect(function()
		bb:Destroy()
		views[model] = nil
	end)
end

-- "Like Garden" prompt at the gate of every garden that belongs to someone else.
local function watchLikes(plot: Instance)
	local spawnPoint = plot:WaitForChild("SpawnPoint", 10) :: BasePart?
	if not spawnPoint then
		return
	end
	local prompt: ProximityPrompt? = nil
	local function refresh()
		local owner = plot:GetAttribute("OwnerUserId") or 0
		local show = owner ~= 0 and owner ~= player.UserId
		if show and not prompt then
			local p = Instance.new("ProximityPrompt")
			p.ActionText = "\u{2764} Like Garden"
			p.ObjectText = "Garden"
			p.KeyboardKeyCode = Enum.KeyCode.F
			p.MaxActivationDistance = 14
			p.RequiresLineOfSight = false
			p.Triggered:Connect(function()
				local ok, message = Net.Invoke("LikePlot", plot:GetAttribute("BaseId"))
				HUDController.Toast(message, ok and Color3.fromHex("FF6B9A") or C.Danger)
			end)
			p.Parent = spawnPoint
			prompt = p
		elseif not show and prompt then
			prompt:Destroy()
			prompt = nil
		end
		if prompt then
			local who = Players:GetPlayerByUserId(owner)
			prompt.ObjectText = who and `{who.DisplayName}'s Garden` or "Garden"
		end
	end
	plot:GetAttributeChangedSignal("OwnerUserId"):Connect(refresh)
	refresh()
end

local function watchPlot(plot: Instance)
	task.spawn(watchLikes, plot)
	local plants = plot:WaitForChild("Plants", 10)
	if not plants then
		return
	end
	for _, model in plants:GetChildren() do
		task.spawn(watchPlant, model :: Model)
	end
	plants.ChildAdded:Connect(function(model)
		watchPlant(model :: Model)
	end)
end

local function updateCollector()
	local plot = GardenController.MyPlot()
	local collector = plot and plot:FindFirstChild("Collector")
	local pad = collector and collector:FindFirstChild("CollectPad") :: BasePart?
	if collectorLabel and (not pad or collectorLabel.Adornee ~= pad) then
		collectorLabel:Destroy()
		collectorLabel = nil
		collectorText = nil
	end
	if pad and not collectorLabel then
		local bb = makeBillboard(pad, Vector3.new(0, 7, 0), UDim2.fromOffset(220, 70))
		bb.MaxDistance = 120
		local title = textLine(bb, 0, 0.4, C.White)
		title.Text = "\u{1F4B0} Step here to collect"
		collectorText = textLine(bb, 0.4, 0.6, C.Cash)
		collectorLabel = bb
	end
	local data = DataController.Data
	if collectorText and data then
		collectorText.Text = Format.Cash(Economy.PendingTotal(data, Workspace:GetServerTimeNow()))
	end
end

local function updateLabels()
	local camera = Workspace.CurrentCamera
	local camPos = camera and camera.CFrame.Position or Vector3.zero
	local now = Workspace:GetServerTimeNow()
	for model, view in views do
		local plant = plantFromModel(model)
		local near = (view.Root.Position - camPos).Magnitude < LABEL_DISTANCE
		view.Label.Enabled = near
		local fruit = near and Fruits.Get(plant.Fruit)
		if fruit then
			view.Name.Text = fruit.DisplayName
			view.Name.TextColor3 = UIKit.RarityColor(fruit.Rarity)
			local mutation = plant.Grown and plant.BestMut ~= "" and Mutations.Get(plant.BestMut) or nil
			view.Mutation.Text = mutation and `✨ {mutation.DisplayName:upper()} ✨` or fruit.Rarity
			view.Mutation.TextColor3 = mutation and mutation.Color or UIKit.RarityColor(fruit.Rarity)
			if plant.Grown then
				view.Status.Text = `\u{1F34E} {ripeCount(model)}/3`
				view.Status.TextColor3 = C.Cash
			else
				view.Status.Text = `⏳ {Format.Clock(plant.PlantedAt + fruit.GrowTime - now)}`
				view.Status.TextColor3 = C.White
			end
		end
	end
	updateCollector()
end

-- Effects -----------------------------------------------------------------------------

local function burst(at: BasePart, height: number, color: Color3, count: number)
	local attachment = Instance.new("Attachment")
	attachment.Position = Vector3.new(0, height, 0)
	attachment.Parent = at
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 1
	emitter.Speed = NumberRange.new(8, 16)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Lifetime = NumberRange.new(0.6, 1.2)
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
	emitter.Enabled = false
	emitter.Parent = attachment
	emitter:Emit(count)
	task.delay(2, function()
		attachment:Destroy()
	end)
end

local function floatText(at: BasePart, text: string, color: Color3)
	local bb = Instance.new("BillboardGui")
	bb.Adornee = at
	bb.Size = UDim2.fromOffset(220, 60)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	local label = UIKit.Label({ Size = UDim2.fromScale(1, 1), Text = text, TextColor3 = color, Parent = bb })
	UIKit.TextStroke(label, 3)
	bb.Parent = labelScreen
	local info = TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(bb, info, { StudsOffsetWorldSpace = Vector3.new(0, 10, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1 }):Play()
	task.delay(1.2, function()
		bb:Destroy()
	end)
end

function GardenController.Init()
	labelScreen = Instance.new("Folder")
	labelScreen.Name = "GardenLabels"
	labelScreen.Parent = player:WaitForChild("PlayerGui")
end

function GardenController.Start()
	local bases = Workspace:WaitForChild("Bases")
	for _, plot in bases:GetChildren() do
		if plot:IsA("Model") then
			task.spawn(watchPlot, plot)
		end
	end
	bases.ChildAdded:Connect(function(plot)
		if plot:IsA("Model") then
			watchPlot(plot)
		end
	end)
	player:GetAttributeChangedSignal("BaseId"):Connect(function()
		for _, view in views do
			refreshPrompt(view)
		end
	end)

	Net.Listen("PlantGrown", function(uid: string, fruitId: string, mutationId: string)
		local fruit = Fruits.Get(fruitId)
		if not fruit then
			return
		end
		local mutation = mutationId ~= "" and Mutations.Get(mutationId) or nil
		local color = mutation and mutation.Color or UIKit.RarityColor(fruit.Rarity)
		if mutation then
			HUDController.Toast(`✨ {mutation.DisplayName:upper()} {fruit.DisplayName} finished growing!`, color)
		else
			HUDController.Toast(`🌱 Your {fruit.DisplayName} finished growing!`, color)
		end
		local plot = GardenController.MyPlot()
		local plants = plot and plot:FindFirstChild("Plants")
		local model = plants and plants:FindFirstChild(uid)
		local root = model and model:FindFirstChild("Root") :: BasePart?
		if root then
			burst(root, 4 * Economy.PlantScale(fruitId), color, mutation and 60 or 25)
		end
	end)

	Net.Listen("FruitRipened", function(uid: string, index: number, fruitId: string, mutationId: string, kg: number, tierId: string, upgraded: boolean)
		local fruit = Fruits.Get(fruitId)
		if not fruit then
			return
		end
		local mutation = mutationId ~= "" and Mutations.Get(mutationId) or nil
		local tier = nil
		for _, t in Weights.Tiers do
			if t.Id == tierId then
				tier = t
			end
		end
		local plot = GardenController.MyPlot()
		local plants = plot and plot:FindFirstChild("Plants")
		local model = plants and plants:FindFirstChild(uid)
		local holder = model and model:FindFirstChild(`Fruit{index}`)
		local body = holder and holder:FindFirstChild("Body")
		local at = body and (if body:IsA("BasePart") then body else body:FindFirstChildWhichIsA("BasePart", true))
		if mutation or tier then
			local color = (mutation and mutation.Color) or (tier and tier.Color) or C.White
			local name = (tier and `{tier.DisplayName} ` or "") .. (mutation and `{mutation.DisplayName:upper()} ` or "") .. fruit.DisplayName
			HUDController.Toast(`✨ A {name} ripened! ({Format.Kg(kg)})`, color)
			if at then
				burst(at :: BasePart, 0, color, 50)
			end
		end
		if upgraded and mutation then
			HUDController.Toast(`\u{1F4C8} Your {fruit.DisplayName} tree now glows {mutation.DisplayName}!`, C.Cash)
		end
	end)

	Net.Listen("Collected", function(amount: number)
		local plot = GardenController.MyPlot()
		local collector = plot and plot:FindFirstChild("Collector")
		local pad = collector and collector:FindFirstChild("CollectPad") :: BasePart?
		if pad then
			floatText(pad, `+{Format.Cash(amount)}`, C.Cash)
		end
	end)

	-- first-session hint
	DataController.Loaded:Connect(function(data)
		if next(data.Plants) == nil and next(data.Seeds) ~= nil then
			task.delay(2, function()
				HUDController.Toast("🌱 Pick a seed from your hotbar, then click your garden to plant it!", C.Cash)
			end)
		end
	end)

	task.spawn(function()
		while true do
			local ok, err = pcall(updateLabels)
			if not ok then
				warn("GardenController:", err)
			end
			task.wait(0.2)
		end
	end)
end

return GardenController
