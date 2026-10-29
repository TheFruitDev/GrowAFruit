--!strict
-- Inventory: the 9-slot hotbar + a Minecraft-style backpack panel that opens right above it
-- (` key or the backpack button) listing everything NOT on the hotbar: seed stacks and picked
-- fruits. Tap an item, then tap where it should go. Selecting a FRUIT shows Absorb / Sell (and
-- Battle in the backpack). The panel also shows your absorbed fruit and 3 battle slots (slot 1
-- bought with cash, 2-3 game passes). Roblox's own backpack is disabled.
-- Hidden in combat areas (the move bar + battle-slot swap column take over).
-- Selecting a SEED enters planting mode: a preview circle
-- follows the mouse over YOUR plot's soil, green where Economy.CanPlace allows it, red where not.
-- Click (or tap on mobile) to plant. Same key / Q / right click cancels.
-- While planting, the local player attribute "Placing" is true so combat ignores the click.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Fruits = require(Shared.Config.Fruits)
local SeedImages = require(Shared.Config.SeedImages)
local Witch = require(Shared.Config.Witch)
local Packs = require(Shared.Config.Packs)
local World = require(Shared.Config.World)
local Mutations = require(Shared.Config.Mutations)
local GameSettings = require(Shared.Config.GameSettings)
local Format = require(Shared.Util.Format)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local Sounds = require(script.Parent.Parent.ClientModules.Sounds)
local DataController = require(script.Parent.DataController)
local HUDController = require(script.Parent.HUDController)
local GardenController = require(script.Parent.GardenController)
local PackController = require(script.Parent.PackController)

local HotbarController = {}

local player = Players.LocalPlayer
local C = UIKit.Colors
local MAX_SLOTS = 9
local SLOT_SIZE = 70
local KEYS = {
	[Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4, [Enum.KeyCode.Five] = 5, [Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7, [Enum.KeyCode.Eight] = 8, [Enum.KeyCode.Nine] = 9,
}
local VALID = Color3.fromHex("5CE65C")
local INVALID = Color3.fromHex("FF4D4D")

local screen: ScreenGui
local bar: Frame
local selected: string? = nil -- seed fruitId while planting
local ghost: Model? = nil
local hover: { X: number, Z: number, Valid: boolean, Reason: string }? = nil
local planting = false

-- Ghost preview ---------------------------------------------------------------------------

local function clearGhost()
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
	hover = nil
end

local function ghostPart(model: Model, shape: Enum.PartType, size: Vector3): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Transparency = 0.45
	p.Parent = model
	return p
end

local function makeGhost(fruitId: string)
	clearGhost()
	local r = Economy.PlantRadius(fruitId)
	local model = Instance.new("Model")
	model.Name = "PlantGhost"
	local disc = ghostPart(model, Enum.PartType.Cylinder, Vector3.new(0.3, r * 2, r * 2))
	disc.Name = "Disc"
	local sapling = ghostPart(model, Enum.PartType.Ball, Vector3.one * math.max(1.5, r * 0.6))
	sapling.Name = "Sapling"
	model.Parent = Workspace
	ghost = model
end

local function soilPart(): BasePart?
	local plot = GardenController.MyPlot()
	return plot and plot:FindFirstChild("Soil") :: BasePart? or nil
end

-- Hit-test a screen point against your own soil; returns plot-local x, z.
local function soilAt(screenPoint: Vector2, viewport: boolean): (Vector3?, number, number)
	local soil = soilPart()
	local camera = Workspace.CurrentCamera
	if not soil or not camera then
		return nil, 0, 0
	end
	local ray = viewport and camera:ViewportPointToRay(screenPoint.X, screenPoint.Y)
		or camera:ScreenPointToRay(screenPoint.X, screenPoint.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { soil }
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * 600, params)
	if not hit then
		return nil, 0, 0
	end
	local plot = soil.Parent :: Model
	local localPos = plot:GetPivot():PointToObjectSpace(hit.Position)
	return hit.Position, localPos.X, localPos.Z
end

local function updateGhost(position: Vector3?, x: number, z: number)
	local data = DataController.Data
	if not selected or not ghost or not data then
		return
	end
	if not position then
		hover = nil
		for _, p in ghost:GetChildren() do
			(p :: BasePart).Transparency = 1
		end
		return
	end
	local ok, reason = Economy.CanPlace(data, selected, x, z)
	hover = { X = x, Z = z, Valid = ok, Reason = reason }
	local color = ok and VALID or INVALID
	local disc = ghost:FindFirstChild("Disc") :: BasePart
	local sapling = ghost:FindFirstChild("Sapling") :: BasePart
	disc.CFrame = CFrame.new(position + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	sapling.CFrame = CFrame.new(position + Vector3.new(0, sapling.Size.Y / 2, 0))
	for _, p in { disc, sapling } do
		p.Color = color
		p.Transparency = 0.45
	end
end

-- Planting --------------------------------------------------------------------------------

local function tryPlant()
	if not selected or planting then
		return
	end
	if not hover then
		HUDController.Toast("Click on your garden's soil to plant.", C.Danger)
		return
	end
	if not hover.Valid then
		HUDController.Toast(hover.Reason, C.Danger)
		return
	end
	planting = true
	local fruitId = selected
	local ok, message = Net.Invoke("PlantSeed", fruitId, hover.X, hover.Z)
	planting = false
	HUDController.Toast(message, ok and C.Cash or C.Danger)
end


-- Items -------------------------------------------------------------------------------------
-- An item key is "S:<fruitId>" (a stack of seeds), "F:<storageId>" (one picked fruit),
-- "P:<potionId>" (a stack of Witch Hazel's potions), "K:<zoneId>" (Gardening Packs of a zone) or
-- "B:<boosterId>" (plant boosters). For the last three, Fruit is a stand-in with name/rarity.

type Item = { Key: string, Kind: string, Fruit: any, Record: any?, Count: number, Potion: any?, Pack: string?, Booster: any? }

local function itemFor(data: any, key: string): Item?
	local kind, ref = key:sub(1, 2), key:sub(3)
	if kind == "S:" then
		local count = data.Seeds[ref] or 0
		local fruit = Fruits.Get(ref)
		return (count > 0 and fruit) and { Key = key, Kind = "Seed", Fruit = fruit, Count = count } or nil
	elseif kind == "P:" then
		local count = (data.Potions or {})[ref] or 0
		local potion = Witch.PotionById[ref]
		return (count > 0 and potion) and { Key = key, Kind = "Potion", Fruit = { Id = potion.Id, DisplayName = potion.Name, Rarity = "Rare" }, Potion = potion, Count = count } or nil
	elseif kind == "K:" then
		local count = (data.Packs or {})[ref] or 0
		local zone = World.Zones[tonumber(ref) or 0]
		return count > 0 and { Key = key, Kind = "Pack", Fruit = { Id = "Pack" .. ref, DisplayName = `{zone and zone.Name or "Zone " .. ref} Pack`, Rarity = "Epic" }, Pack = ref, Count = count } or nil
	elseif kind == "B:" then
		local count = (data.Boosters or {})[ref] or 0
		local booster = Packs.BoosterById[ref]
		return (count > 0 and booster) and { Key = key, Kind = "Booster", Fruit = { Id = ref, DisplayName = booster.Name, Rarity = "Uncommon" }, Booster = booster, Count = count } or nil
	elseif kind == "F:" then
		for _, record in data.Storage do
			if record.Id == ref then
				local fruit = Fruits.Get(record.Fruit)
				return fruit and { Key = key, Kind = "Fruit", Fruit = fruit, Record = record, Count = 1 } or nil
			end
		end
	end
	return nil
end

-- Everything in the backpack: seed stacks (shop order, then boss seeds), potions, then fruits
-- (picked order).
local function allItems(data: any): { Item }
	local list = {}
	for _, group in { Fruits.List, Fruits.BossList } do
		for _, fruit in group do
			local item = itemFor(data, "S:" .. fruit.Id)
			if item then
				table.insert(list, item)
			end
		end
	end
	for _, potion in Witch.Potions do
		local item = itemFor(data, "P:" .. potion.Id)
		if item then
			table.insert(list, item)
		end
	end
	for zoneId = 1, #World.Zones do
		local item = itemFor(data, "K:" .. zoneId)
		if item then
			table.insert(list, item)
		end
	end
	for _, booster in Packs.Boosters do
		local item = itemFor(data, "B:" .. booster.Id)
		if item then
			table.insert(list, item)
		end
	end
	for _, record in data.Storage do
		local item = itemFor(data, "F:" .. record.Id)
		if item then
			table.insert(list, item)
		end
	end
	return list
end

local function fruitTitle(record: any, fruit: any): (string, Color3)
	local mutation = record.Mut ~= "" and Mutations.Get(record.Mut) or nil
	return (mutation and `{mutation.DisplayName} ` or "") .. (fruit.DisplayName:gsub(" Fruit$", "")) .. " Fruit",
		mutation and mutation.Color or UIKit.RarityColor(fruit.Rarity)
end

-- A little part-built potion bottle in a viewport.
local function potionIcon(potion: any, size: number): GuiObject
	local viewport = Instance.new("ViewportFrame")
	viewport.BackgroundTransparency = 1
	viewport.Size = UDim2.fromOffset(size, size)
	viewport.Ambient = Color3.fromRGB(200, 200, 200)
	viewport.LightDirection = Vector3.new(-1, -1, -1)
	local model = Instance.new("Model")
	local function piece(shape: Enum.PartType, partSize: Vector3, cf: CFrame, color: Color3, material: Enum.Material, transparency: number?)
		local p = Instance.new("Part")
		p.Anchored = true
		p.Shape = shape
		p.Size = partSize
		p.CFrame = cf
		p.Color = color
		p.Material = material
		p.Transparency = transparency or 0
		p.Parent = model
	end
	local liquid = Color3.fromHex(potion.Color)
	piece(Enum.PartType.Ball, Vector3.one * 2.2, CFrame.new(0, -0.3, 0), Color3.fromHex("DDEEFF"), Enum.Material.Glass, 0.45)
	piece(Enum.PartType.Ball, Vector3.one * 1.9, CFrame.new(0, -0.4, 0), liquid, Enum.Material.Neon)
	piece(Enum.PartType.Cylinder, Vector3.new(0.9, 0.7, 0.7), CFrame.new(0, 1.1, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromHex("DDEEFF"), Enum.Material.Glass, 0.3)
	piece(Enum.PartType.Cylinder, Vector3.new(0.5, 0.8, 0.8), CFrame.new(0, 1.7, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromHex("8C5E3C"), Enum.Material.Wood)
	model.Parent = viewport
	local camera = Instance.new("Camera")
	camera.FieldOfView = 40
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 0.6, -6.2), Vector3.new(0, 0.3, 0))
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	return viewport
end

-- Icon for an item: seed art for seeds, the fruit's 3D model for fruits, a bottle for potions.
-- A wooden crate with a green ribbon and a leaf (Gardening Pack).
local function packIcon(size: number): GuiObject
	local box = Instance.new("Frame")
	box.Size = UDim2.fromOffset(size, size)
	box.BackgroundTransparency = 1
	local crate = Instance.new("Frame")
	crate.AnchorPoint = Vector2.new(0.5, 1)
	crate.Position = UDim2.fromScale(0.5, 0.95)
	crate.Size = UDim2.fromScale(0.8, 0.62)
	crate.BackgroundColor3 = Color3.fromHex("B5713A")
	UIKit.Corner(crate, 6)
	UIKit.Stroke(crate, 2.5)
	crate.Parent = box
	for _, y in { 0.33, 0.66 } do
		local plank = Instance.new("Frame")
		plank.Position = UDim2.fromScale(0, y)
		plank.Size = UDim2.new(1, 0, 0, 2)
		plank.BackgroundColor3 = Color3.fromHex("7A4520")
		plank.BorderSizePixel = 0
		plank.Parent = crate
	end
	local ribbon = Instance.new("Frame")
	ribbon.AnchorPoint = Vector2.new(0.5, 0)
	ribbon.Position = UDim2.fromScale(0.5, 0)
	ribbon.Size = UDim2.new(0.18, 0, 1, 0)
	ribbon.BackgroundColor3 = Color3.fromHex("5BC83A")
	ribbon.BorderSizePixel = 0
	ribbon.Parent = crate
	local leaf = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.3), Size = UDim2.fromScale(0.5, 0.5), Text = "\u{1F331}", Parent = box })
	leaf.ZIndex = 4
	return box
end

local function itemIcon(item: Item, size: number): GuiObject
	if item.Potion then
		return potionIcon(item.Potion, size)
	elseif item.Pack then
		return packIcon(size)
	elseif item.Booster then
		return UIKit.Label({ Size = UDim2.fromOffset(size, size), Text = item.Booster.Icon })
	end
	local image = item.Kind == "Seed" and SeedImages[item.Fruit.Id]
	if image then
		local label = Instance.new("ImageLabel")
		label.BackgroundTransparency = 1
		label.Image = image
		label.ScaleType = Enum.ScaleType.Fit
		label.Size = UDim2.fromOffset(size, size)
		return label
	end
	return UIKit.FruitIcon(item.Fruit, size)
end

-- One square tile (hotbar slot or backpack cell).
local function tile(item: Item?, size: number, keyText: string?): Frame
	local color = item and (item.Potion and Color3.fromHex(item.Potion.Color) or UIKit.RarityColor(item.Fruit.Rarity)) or Color3.fromHex("3A2E44")
	local slot = UIKit.Card({ Size = UDim2.fromOffset(size, size) }, color)
	if not item then
		slot.BackgroundTransparency = 0.35
	end
	if keyText then
		local key = UIKit.Label({ Size = UDim2.fromOffset(20, 18), Position = UDim2.fromOffset(4, 2), Text = keyText, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4, Parent = slot })
		UIKit.TextStroke(key, 2)
	end
	if not item then
		return slot
	end
	local icon = itemIcon(item, size - 26)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.42)
	icon.ZIndex = 3
	icon.Parent = slot
	local text, textColor = (item.Fruit.DisplayName:gsub(" Fruit$", "")) .. " Seed", Color3.new(1, 1, 1)
	if item.Potion then
		text = item.Potion.Name
	elseif item.Pack or item.Booster then
		text = item.Fruit.DisplayName
	end
	if item.Kind == "Fruit" then
		local fullName, mutColor = fruitTitle(item.Record, item.Fruit)
		text = fullName -- e.g. "Giant Frost Fruit"
		textColor = item.Record.Mut ~= "" and mutColor or textColor
		local kg = UIKit.Label({ Size = UDim2.fromOffset(size - 8, 16), Position = UDim2.new(0, 4, 0, 2), Text = Format.Kg(item.Record.Kg), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 4, Parent = slot })
		UIKit.TextStroke(kg, 1.5)
		local stroke = slot:FindFirstChildOfClass("UIStroke")
		if stroke and item.Record.Mut ~= "" then
			stroke.Color = textColor
		end
	else
		local count = UIKit.Label({ Size = UDim2.fromOffset(40, 18), Position = UDim2.new(1, -44, 0, 2), Text = `x{item.Count}`, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 4, Parent = slot })
		UIKit.TextStroke(count, 2)
	end
	-- fixed text size; names too long for the tile end in "..." instead of shrinking or spilling out
	local name = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -3), Size = UDim2.new(1, -6, 0, 15), Text = text, TextColor3 = textColor, TextScaled = false, TextSize = 12, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 4, Parent = slot })
	UIKit.TextStroke(name, 1.5)
	return slot
end

-- zone = what this button is for moving items: { Zone = "hotbar", Slot = i } | { Zone = "pack", Key = k }
-- | { Zone = "battle", Slot = i, Key = k? } (a battle slot; Key = the fruit in it)
type Zone = { Zone: string, Slot: number?, Key: string? }
local zones: { [GuiObject]: Zone } = {}
local onPress: (button: GuiButton, zone: Zone, input: InputObject) -> () = function() end
local suppressUntil = 0 -- a drag just ended: ignore the click that follows it

local function clickable(parent: GuiObject, onClick: () -> (), zone: Zone?)
	local button = Instance.new("TextButton")
	button.BackgroundTransparency = 1
	button.Size = UDim2.fromScale(1, 1)
	button.Text = ""
	button.ZIndex = 6
	button.Selectable = true
	button.Activated:Connect(function()
		if os.clock() < suppressUntil then
			return
		end
		onClick()
	end)
	if zone then
		zones[button] = zone
		button.Destroying:Connect(function()
			zones[button] = nil
		end)
	end
	button.Parent = parent
end

-- Actions -----------------------------------------------------------------------------------

local function absorb(record: any)
	local ok, message, seconds = Net.Invoke("EatStored", record.Id)
	if ok and seconds then
	elseif message then
		HUDController.Toast(message, ok and C.Grass or C.Danger)
	end
end

local function sell(record: any, fruit: any)
	local value = Economy.FruitValue(record.Fruit, record.Mut, record.Kg)
	UIKit.Confirm(`Sell your {(fruitTitle(record, fruit))} ({Format.Kg(record.Kg)}) for {Format.Cash(value)}?`, "Sell", function()
		local ok, message = Net.Invoke("SellStored", record.Id)
		HUDController.Toast(message, ok and C.Cash or C.Danger)
		if ok then
			Sounds.UI("Coins")
		end
	end)
end

-- Hotbar + backpack (Minecraft style) ------------------------------------------------------------
-- The backpack opens as a panel right above the hotbar and only lists items that are NOT on the
-- hotbar. Moving: tap an item (hotbar or backpack), then tap where it should go:
--   backpack item -> hotbar slot   = put it there (the slot's old item drops into the backpack)
--   hotbar item  -> hotbar slot    = swap the two slots
--   hotbar item  -> backpack       = take it off the hotbar
-- New items (bought seeds, picked fruit) go to the first empty hotbar slot, else the backpack.

local STEP = SLOT_SIZE + 6
local slots: { Item? } = {} -- resolved hotbar contents 1..9
local selectedSlot: number? = nil -- hotbar selection while the backpack is closed (planting / actions)
local actionBar: Frame
local panel: Frame
local header: Frame
local grid: ScrollingFrame
local capacity: TextLabel
local emptyLabel: TextLabel
local open = false
local picked: { From: string, Slot: number?, Key: string }? = nil
local known: { [string]: boolean } = {}
local initialized = false

local function pickedItem(data: any): Item?
	return picked and itemFor(data, picked.Key) or nil
end

-- Saved layout, plus auto-placing brand-new items into empty slots.
local function resolveSlots(data: any)
	local onBar = {}
	for i = 1, MAX_SLOTS do
		local key = data.Hotbar[tostring(i)]
		local item = key and itemFor(data, key)
		slots[i] = item
		if item then
			onBar[item.Key] = true
		end
	end
	local present = {}
	local fillAll = not initialized and next(data.Hotbar) == nil
	for _, item in allItems(data) do
		present[item.Key] = true
		local isNew = (initialized and not known[item.Key]) or fillAll
		if isNew and not onBar[item.Key] then
			for i = 1, MAX_SLOTS do
				if not slots[i] then
					slots[i] = item
					onBar[item.Key] = true
					Net.Send("SetHotbar", i, item.Key)
					break
				end
			end
		end
	end
	known = present
	initialized = true
	return onBar
end

local function showActions(item: Item?)
	for _, child in actionBar:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	actionBar.Visible = item ~= nil and (item.Kind == "Fruit" or item.Kind == "Potion" or item.Kind == "Pack" or item.Kind == "Booster")
	actionBar.Position = open and UDim2.new(0.5, 0, 1, -(panel.Size.Y.Offset + STEP + 26)) or UDim2.new(0.5, 0, 1, -(STEP + 20))
	if item and item.Pack then
		local label = UIKit.Label({ Size = UDim2.fromOffset(300, 30), Text = `{item.Fruit.DisplayName} (x{item.Count})`, TextColor3 = Color3.fromHex("C9A6FF"), TextScaled = false, TextSize = 20, TextTruncate = Enum.TextTruncate.AtEnd, LayoutOrder = 1, Parent = actionBar })
		UIKit.TextStroke(label, 2.5)
		local zoneKey = item.Pack
		UIKit.Button({ Size = UDim2.fromOffset(130, 44), Text = "\u{1F4E6} Open", LayoutOrder = 2, Parent = actionBar }, C.Grass, function()
			task.spawn(PackController.Open, zoneKey)
		end)
		return
	end
	if item and item.Booster then
		local booster = item.Booster
		local label = UIKit.Label({ Size = UDim2.fromOffset(320, 30), Text = `{booster.Name}: {booster.Text}`, TextColor3 = Color3.fromHex(booster.Color), TextScaled = false, TextSize = 20, TextTruncate = Enum.TextTruncate.AtEnd, LayoutOrder = 1, Parent = actionBar })
		UIKit.TextStroke(label, 2.5)
		UIKit.Button({ Size = UDim2.fromOffset(120, 44), Text = "Use", LayoutOrder = 2, Parent = actionBar }, C.Grass, function()
			local ok, message = Net.Invoke("UseBooster", booster.Id)
			HUDController.Toast(message, ok and C.Grass or C.Danger)
		end)
		return
	end
	if item and item.Potion then
		local potion = item.Potion
		local label = UIKit.Label({ Size = UDim2.fromOffset(300, 30), Text = `{potion.Name}: +{math.round(potion.Boost * 100)}% {potion.Stat}, {potion.Minutes} min`, TextColor3 = Color3.fromHex(potion.Color), TextScaled = false, TextSize = 20, TextTruncate = Enum.TextTruncate.AtEnd, LayoutOrder = 1, Parent = actionBar })
		UIKit.TextStroke(label, 2.5)
		UIKit.Button({ Size = UDim2.fromOffset(130, 44), Text = "\u{1F9EA} Drink", LayoutOrder = 2, Parent = actionBar }, Color3.fromHex("A259FF"), function()
			local ok, message = Net.Invoke("WitchAction", "Drink", potion.Id)
			HUDController.Toast(message, ok and C.Grass or C.Danger)
		end)
		return
	end
	if not item or item.Kind ~= "Fruit" then
		return
	end
	local data = DataController.Data
	local record, fruit = item.Record, item.Fruit
	local value = Economy.FruitValue(record.Fruit, record.Mut, record.Kg) * (data and Economy.CashMultiplier(data) or 1)
	local title, color = fruitTitle(record, fruit)
	local label = UIKit.Label({ Size = UDim2.fromOffset(230, 30), Text = `{title} • {Format.Kg(record.Kg)}`, TextColor3 = color, TextScaled = false, TextSize = 20, TextTruncate = Enum.TextTruncate.AtEnd, LayoutOrder = 1, Parent = actionBar })
	UIKit.TextStroke(label, 2.5)
	UIKit.Button({ Size = UDim2.fromOffset(120, 44), Text = "✨ Absorb", LayoutOrder = 2, Parent = actionBar }, C.Grass, function()
		absorb(record)
	end)
	if open and data then
		local inBattle = table.find(data.Battle, record.Id)
		UIKit.Button({ Size = UDim2.fromOffset(120, 44), Text = inBattle and "⚔️ Remove" or "⚔️ Battle", LayoutOrder = 3, Parent = actionBar }, Color3.fromHex("FF7A4D"), function()
			local ok, message = Net.Invoke("SetBattle", inBattle or (#data.Battle + 1), inBattle and "" or record.Id)
			HUDController.Toast(message, ok and C.Grass or C.Danger)
		end)
	end
	UIKit.Button({ Size = UDim2.fromOffset(130, 44), Text = `Sell {Format.Cash(math.floor(value))}`, LayoutOrder = 4, Parent = actionBar }, C.Gold, function()
		sell(record, fruit)
	end)
end

local function highlight(frame: Frame, on: boolean)
	local stroke = frame:FindFirstChildOfClass("UIStroke")
	if stroke then
		if stroke:GetAttribute("Base") == nil then
			stroke:SetAttribute("Base", stroke.Color)
		end
		stroke.Color = on and C.White or stroke:GetAttribute("Base")
		stroke.Thickness = on and 5 or 3
	end
end

-- Hotbar selection while the backpack is closed: seeds -> planting mode, fruits -> actions.
local function selectSlot(index: number?)
	if index and selectedSlot == index then
		index = nil
	end
	selectedSlot = index
	local item = index and slots[index]
	local seedId = item and item.Kind == "Seed" and item.Fruit.Id or nil
	if selected ~= seedId then
		selected = seedId
		player:SetAttribute("Placing", seedId ~= nil)
		if seedId then
			makeGhost(seedId)
			if not GardenController.MyPlot() then
				HUDController.Toast("Your garden isn't ready yet.", C.Danger)
			end
		else
			clearGhost()
		end
	end
	showActions(item)
	for _, child in bar:GetChildren() do
		local slotIndex = child:GetAttribute("Slot")
		if slotIndex then
			highlight(child :: Frame, slotIndex == selectedSlot)
			if slotIndex == selectedSlot then
				UIKit.Pop(child :: GuiObject, 1.1)
			end
		end
	end
end

local rebuild: () -> ()

local function setPicked(value: { From: string, Slot: number?, Key: string }?)
	picked = value
	local data = DataController.Data
	showActions(data and pickedItem(data) or nil)
	rebuild()
end

-- Move an item from one place to another (used by tap-tap, drag & drop).
-- fromSlot = hotbar slot it came from (nil = backpack); to = hotbar slot or "pack".
local function move(key: string, fromSlot: number?, to: number | string)
	if to == "pack" then
		if fromSlot then
			Net.Send("SetHotbar", fromSlot, "") -- off the bar, into the backpack
		end
		return
	end
	local target = to :: number
	if fromSlot == target then
		return
	end
	local other = slots[target]
	Net.Send("SetHotbar", target, key)
	if other and fromSlot then
		Net.Send("SetHotbar", fromSlot, other.Key) -- hotbar <-> hotbar swap
	end
end

-- Shift-click / gamepad Y: hotbar -> backpack, backpack -> first empty hotbar slot.
local function quickMove(zone: Zone)
	if zone.Zone == "hotbar" then
		local item = slots[zone.Slot :: number]
		if item and open then
			move(item.Key, zone.Slot, "pack")
		end
	elseif zone.Zone == "pack" and zone.Key then
		for i = 1, MAX_SLOTS do
			if not slots[i] then
				move(zone.Key, nil, i)
				return
			end
		end
		HUDController.Toast("Your hotbar is full! Drag the item onto a slot to swap.", C.Gold)
	end
end

local function shiftHeld(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
end

local function onHotbarClick(i: number)
	if shiftHeld() then
		quickMove({ Zone = "hotbar", Slot = i })
		setPicked(nil)
		return
	end
	if not open then
		if slots[i] then
			selectSlot(i)
		end
		return
	end
	if picked then
		move(picked.Key, picked.From == "hotbar" and picked.Slot or nil, i)
		setPicked(nil)
	elseif slots[i] then
		setPicked({ From = "hotbar", Slot = i, Key = (slots[i] :: Item).Key })
	end
end

local function onPackClick(item: Item?)
	if item and shiftHeld() then
		quickMove({ Zone = "pack", Key = item.Key })
		setPicked(nil)
	elseif picked and picked.From == "hotbar" then
		-- swap the hotbar item with this backpack item (or just take it off the bar)
		Net.Send("SetHotbar", picked.Slot :: number, item and item.Key or "")
		setPicked(nil)
	elseif item and picked and picked.Key == item.Key then
		setPicked(nil)
	elseif item then
		setPicked({ From = "pack", Key = item.Key })
	end
end

-- Drag & drop ---------------------------------------------------------------------------------

local dragLayer: ScreenGui
local drag: { Zone: Zone, Start: Vector2, Button: GuiButton, Ghost: GuiObject? }? = nil

local function pointer(input: InputObject?): Vector2
	if input and input.UserInputType == Enum.UserInputType.Touch then
		return Vector2.new(input.Position.X, input.Position.Y)
	end
	local mouse = UserInputService:GetMouseLocation()
	return mouse - GuiService:GetGuiInset()
end

function onPress(button: GuiButton, zone: Zone, input: InputObject)
	if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
		return
	end
	if zone.Zone == "hotbar" and not slots[zone.Slot :: number] then
		return
	end
	if zone.Zone == "battle" and not zone.Key then
		return -- empty battle slot: nothing to drag
	end
	drag = { Zone = zone, Start = pointer(input), Button = button }
end

local function zoneAt(position: Vector2): (Zone?, GuiButton?)
	for _, object in player.PlayerGui:GetGuiObjectsAtPosition(position.X, position.Y) do
		local zone = zones[object]
		if zone then
			return zone, object :: GuiButton
		end
		if object.Name == "DropZone" then
			return { Zone = "pack" }, nil
		end
	end
	return nil, nil
end

local function endDrag(input: InputObject?)
	local current = drag
	drag = nil
	if not current or not current.Ghost then
		return
	end
	current.Ghost:Destroy()
	suppressUntil = os.clock() + 0.15
	local target = zoneAt(pointer(input))
	local source = current.Zone
	local key = source.Zone == "hotbar" and slots[source.Slot :: number] and (slots[source.Slot :: number] :: Item).Key or source.Key
	if not target or not key then
		return
	end
	local fromSlot = source.Zone == "hotbar" and source.Slot or nil
	-- battle slots: drop a fruit on one to put it there; drag one out to take it off; drag one
	-- onto another to swap them
	if target.Zone == "battle" or source.Zone == "battle" then
		local function setBattle(slot: number, id: string)
			local ok, message = Net.Invoke("SetBattle", slot, id)
			HUDController.Toast(message, ok and C.Grass or C.Danger)
		end
		task.spawn(function()
			if target.Zone == "battle" and key:sub(1, 2) == "F:" then
				local previous = target.Key
				setBattle(target.Slot :: number, key:sub(3))
				if source.Zone == "battle" and previous and source.Slot ~= target.Slot then
					setBattle(source.Slot :: number, previous:sub(3))
				end
			elseif target.Zone == "battle" then
				HUDController.Toast("Only fruits go in battle slots!", C.Danger)
			elseif source.Zone == "battle" then
				setBattle(source.Slot :: number, "")
			end
		end)
		setPicked(nil)
		return
	end
	if target.Zone == "hotbar" then
		move(key, fromSlot, target.Slot :: number)
	elseif target.Zone == "pack" and fromSlot then
		if target.Key then
			Net.Send("SetHotbar", fromSlot, target.Key) -- dropped on a backpack item: swap
		else
			move(key, fromSlot, "pack")
		end
	end
	setPicked(nil)
end

local function updateDrag(input: InputObject)
	local current = drag
	if not current then
		return
	end
	local at = pointer(input)
	if not current.Ghost then
		if (at - current.Start).Magnitude < 8 then
			return
		end
		-- start dragging: a copy of the tile follows the pointer
		local source = current.Button.Parent :: GuiObject
		local ghost = source:Clone()
		for _, d in ghost:GetDescendants() do
			if d:IsA("GuiButton") then
				d:Destroy()
			end
		end
		ghost.AnchorPoint = Vector2.new(0.5, 0.5)
		ghost.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
		ghost.Rotation = 6
		local scale = ghost:FindFirstChild("DragScale") or Instance.new("UIScale")
		scale.Name = "DragScale";
		(scale :: UIScale).Scale = UIKit.ScreenScale() * 1.08
		scale.Parent = ghost
		ghost.Parent = dragLayer
		current.Ghost = ghost
	end
	(current.Ghost :: GuiObject).Position = UDim2.fromOffset(at.X, at.Y)
end

local function battleTile(order: number, slotIndex: number, data: any)
	local owned = Economy.BattleSlotCount(data)
	local id = data.Battle[slotIndex]
	local item = id and itemFor(data, "F:" .. id)
	local frame = tile(item, SLOT_SIZE, nil)
	frame.LayoutOrder = order
	frame.Parent = header
	local tag = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -1), Size = UDim2.fromOffset(SLOT_SIZE, 14), Text = `⚔️ Battle {slotIndex}`, ZIndex = 4, Parent = frame })
	UIKit.TextStroke(tag, 1.5)
	if slotIndex > owned then
		frame.BackgroundTransparency = 0.5
		local text = slotIndex == 1 and `🔒\n{Format.Cash(GameSettings.BattleSlotPrice)}` or "🔒\nR$ Pass"
		local lock = UIKit.Label({ Size = UDim2.new(1, -8, 1, -8), Position = UDim2.fromOffset(4, 4), Text = text, ZIndex = 4, Parent = frame })
		UIKit.TextStroke(lock, 2)
		clickable(frame, function()
			if slotIndex == 1 then
				UIKit.Confirm(`Buy your first battle slot for {Format.Cash(GameSettings.BattleSlotPrice)}? Fruits in battle slots are the only ones you can swap to during fights.`, "Buy", function()
					local ok, message = Net.Invoke("BuyBattleSlot")
					HUDController.Toast(message, ok and C.Grass or C.Danger)
					if ok then
						Sounds.UI("Register")
					end
				end)
			else
				UIKit.OpenWindow("Store")
			end
		end)
		return
	end
	if not item then
		local plus = UIKit.Label({ Size = UDim2.new(1, -10, 1, -10), Position = UDim2.fromOffset(5, 5), Text = "+", ZIndex = 4, Parent = frame })
		UIKit.TextStroke(plus, 2)
	end
	clickable(frame, function()
		local chosen = DataController.Data and pickedItem(DataController.Data)
		if chosen and chosen.Kind == "Fruit" then
			local ok, message = Net.Invoke("SetBattle", slotIndex, chosen.Record.Id)
			HUDController.Toast(message, ok and C.Grass or C.Danger)
			setPicked(nil)
		elseif item then
			local ok, message = Net.Invoke("SetBattle", slotIndex, "")
			HUDController.Toast(message, ok and C.Grass or C.Danger)
		else
			HUDController.Toast("Drag a fruit here (or tap a fruit, then this slot).", C.Gold)
		end
	end, { Zone = "battle", Slot = slotIndex, Key = item and item.Key or nil })
end

local function renderPanel(data: any, onBar: { [string]: boolean })
	for _, holder in { header, grid } do
		for _, child in holder:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end
	-- absorbed fruit
	local absorbed = UIKit.Card({ LayoutOrder = 1, Size = UDim2.fromOffset(250, SLOT_SIZE) }, Color3.fromHex("3A2E44"))
	absorbed.Parent = header
	if data.Power.Fruit ~= "" then
		local fruit = Fruits.Get(data.Power.Fruit) :: any
		local icon = UIKit.FruitIcon(fruit, SLOT_SIZE - 12)
		icon.Position = UDim2.fromOffset(4, 6)
		icon.Parent = absorbed
		local title, color = fruitTitle(data.Power, fruit)
		local name = UIKit.Label({ Position = UDim2.fromOffset(SLOT_SIZE, 4), Size = UDim2.new(1, -SLOT_SIZE - 6, 0, 24), Text = `✨ {title}`, TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Left, Parent = absorbed })
		UIKit.TextStroke(name, 2)
		UIKit.Button({ Position = UDim2.fromOffset(SLOT_SIZE, 32), Size = UDim2.new(1, -SLOT_SIZE - 8, 0, 32), Text = "Un-absorb", Parent = absorbed }, C.Sky, function()
			local ok, message = Net.Invoke("Unequip")
			HUDController.Toast(message, ok and C.Grass or C.Danger)
		end)
	else
		local none = UIKit.Label({ Size = UDim2.new(1, -12, 1, -10), Position = UDim2.fromOffset(6, 5), Text = "✨ No fruit absorbed", Parent = absorbed })
		UIKit.TextStroke(none, 2)
	end
	for i = 1, 3 do
		battleTile(i + 1, i, data)
	end
	capacity.Text = `🎒 Backpack  •  Fruits {#data.Storage}/{Economy.StorageCap(data)}`
	-- items not on the hotbar
	local count = 0
	for _, item in allItems(data) do
		if not onBar[item.Key] then
			count += 1
			local cell = tile(item, SLOT_SIZE, nil)
			cell.LayoutOrder = count
			highlight(cell, picked ~= nil and picked.Key == item.Key)
			clickable(cell, function()
				onPackClick(item)
			end, { Zone = "pack", Key = item.Key })
			cell.Parent = grid
		end
	end
	emptyLabel.Visible = count == 0
end

function rebuild()
	for _, child in bar:GetChildren() do
		if child:IsA("GuiObject") and child.Name ~= "Backpack" then
			child:Destroy()
		end
	end
	local data = DataController.Data
	if not data then
		return
	end
	local onBar = resolveSlots(data)
	if picked and not itemFor(data, picked.Key) then
		picked = nil
	end
	for i = 1, MAX_SLOTS do
		local item = slots[i]
		local slot = tile(item, SLOT_SIZE, tostring(i))
		slot.Name = `Slot{i}`
		slot.LayoutOrder = i + 1
		slot:SetAttribute("Slot", i)
		highlight(slot, (open and picked ~= nil and picked.From == "hotbar" and picked.Slot == i) or (not open and selectedSlot == i))
		clickable(slot, function()
			onHotbarClick(i)
		end, { Zone = "hotbar", Slot = i })
		slot.Parent = bar
	end
	if not open and selectedSlot then
		if not slots[selectedSlot] then
			selectSlot(nil)
		else
			showActions(slots[selectedSlot])
		end
	end
	if open then
		renderPanel(data, onBar)
		showActions(pickedItem(data))
	end
end

local function setVisible(visible: boolean)
	bar.Visible = visible
	if not visible then
		selectSlot(nil)
	end
end

local function setOpen(value: boolean)
	if value and player:GetAttribute("CombatArea") then
		HUDController.Toast("⚔️ You're locked to your battle slots while fighting!", C.Gold)
		return
	end
	open = value
	picked = nil
	panel.Visible = open
	selectSlot(nil)
	rebuild()
	if open then
		UIKit.Pop(panel, 0.94)
	end
end

local function toggleBackpack()
	setOpen(not open)
end

-- The fruit (storage id) currently selected in the hotbar / backpack, for capsules.
function HotbarController.SelectedFruit(): string?
	local data = DataController.Data
	local item = data and (open and pickedItem(data) or (selectedSlot and slots[selectedSlot]))
	return item and item.Kind == "Fruit" and item.Record.Id or nil
end

local function buildPanel()
	local rows = UIKit.IsCompact() and 2 or 3
	local width = (MAX_SLOTS + 1) * STEP + 10
	panel = UIKit.Card({ Name = "BackpackPanel", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -(STEP + 20)), Size = UDim2.fromOffset(width, 34 + SLOT_SIZE + 22 + rows * STEP + 12), Visible = false }, Color3.fromHex("2C2238"))
	panel.Parent = screen
	capacity = UIKit.Label({ Position = UDim2.fromOffset(12, 6), Size = UDim2.new(0.6, 0, 0, 24), Text = "", TextXAlignment = Enum.TextXAlignment.Left, Parent = panel })
	UIKit.TextStroke(capacity, 2)
	local hint = UIKit.Label({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 9), Size = UDim2.new(0.45, -12, 0, 18), Text = "Drag, tap-tap, or Shift-click / (Y) to move", TextColor3 = Color3.fromHex("CDBFE0"), TextXAlignment = Enum.TextXAlignment.Right, Parent = panel })
	UIKit.TextStroke(hint, 1.5)
	header = Instance.new("Frame")
	header.BackgroundTransparency = 1
	header.Position = UDim2.fromOffset(12, 50)
	header.Size = UDim2.new(1, -24, 0, SLOT_SIZE)
	local headerLayout = Instance.new("UIListLayout")
	headerLayout.FillDirection = Enum.FillDirection.Horizontal
	headerLayout.Padding = UDim.new(0, 10)
	headerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	headerLayout.Parent = header
	header.Parent = panel
	-- grid lines up under hotbar slots 1-9; tapping its empty space takes a hotbar item off the bar
	local drop = Instance.new("TextButton")
	drop.Name = "DropZone"
	drop.Text = ""
	drop.AutoButtonColor = false
	drop.BackgroundColor3 = Color3.new(0, 0, 0)
	drop.BackgroundTransparency = 0.7
	drop.Position = UDim2.fromOffset(12, 50 + SLOT_SIZE + 10)
	drop.Size = UDim2.new(1, -24, 0, rows * STEP + 4)
	UIKit.Corner(drop, 10)
	drop.Activated:Connect(function()
		onPackClick(nil)
	end)
	drop.Parent = panel
	emptyLabel = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -40, 0, 26), Text = "Everything you own is on your hotbar! Drag or Shift-click a hotbar item here to store it.", TextColor3 = Color3.fromHex("CDBFE0"), Parent = drop })
	grid = Instance.new("ScrollingFrame")
	grid.BackgroundTransparency = 1
	grid.BorderSizePixel = 0
	grid.Position = drop.Position + UDim2.fromOffset(3, 3)
	grid.Size = drop.Size - UDim2.fromOffset(6, 2)
	grid.ScrollBarThickness = 6
	grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	grid.CanvasSize = UDim2.new()
	grid.ZIndex = 2
	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
	gridLayout.CellPadding = UDim2.fromOffset(6, 6)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = grid
	grid.Parent = panel
end

function HotbarController.Init()
	screen = UIKit.Screen("Hotbar", 3)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false) -- our own backpack replaces Roblox's
	bar = Instance.new("Frame")
	bar.Name = "Hotbar"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -12)
	bar.Size = UDim2.fromOffset((MAX_SLOTS + 1) * STEP, SLOT_SIZE + 10)
	bar.BackgroundTransparency = 1
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = bar
	bar.Parent = screen
	dragLayer = Instance.new("ScreenGui")
	dragLayer.Name = "DragLayer"
	dragLayer.IgnoreGuiInset = false
	dragLayer.DisplayOrder = 50
	dragLayer.ResetOnSpawn = false
	dragLayer.Parent = player:WaitForChild("PlayerGui")
	-- backpack button (also the ` key)
	local pack = UIKit.Card({ Name = "Backpack", LayoutOrder = 0, Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE) }, Color3.fromHex("8C5CFF"))
	local packIcon = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.48), Size = UDim2.fromScale(0.62, 0.62), Text = "🎒", ZIndex = 3, Parent = pack })
	packIcon.TextScaled = true
	local packKey = UIKit.Label({ Size = UDim2.fromOffset(20, 18), Position = UDim2.fromOffset(4, 2), Text = "`", TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4, Parent = pack })
	UIKit.TextStroke(packKey, 2)
	clickable(pack, toggleBackpack)
	pack.Parent = bar
	-- fruit actions (absorb / battle / sell) above the hotbar or the open backpack
	actionBar = Instance.new("Frame")
	actionBar.Name = "FruitActions"
	actionBar.AnchorPoint = Vector2.new(0.5, 1)
	actionBar.Size = UDim2.fromOffset(640, 50)
	actionBar.BackgroundTransparency = 1
	actionBar.Visible = false
	local actionLayout = Instance.new("UIListLayout")
	actionLayout.FillDirection = Enum.FillDirection.Horizontal
	actionLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	actionLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	actionLayout.Padding = UDim.new(0, 10)
	actionLayout.SortOrder = Enum.SortOrder.LayoutOrder
	actionLayout.Parent = actionBar
	actionBar.Parent = screen
	buildPanel()
end

function HotbarController.Start()
	for _, key in { "Seeds", "Storage", "Hotbar", "Battle", "Power", "BattleSlots", "Passes", "Potions", "Packs", "Boosters" } do
		DataController.Observe(key, rebuild)
	end
	setVisible(not player:GetAttribute("CombatArea"))
	player:GetAttributeChangedSignal("CombatArea"):Connect(function()
		local combat = player:GetAttribute("CombatArea") == true
		if combat and open then
			setOpen(false)
		end
		setVisible(not combat)
		actionBar.Visible = false
	end)

	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			updateDrag(input)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			endDrag(input)
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		-- mouse / touch press on a slot or backpack item may start a drag
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			local zone, button = zoneAt(pointer(input))
			if zone and button then
				onPress(button, zone, input)
			end
		end
		-- gamepad: Y on a highlighted slot quick-moves it; Select opens the backpack
		if input.KeyCode == Enum.KeyCode.ButtonY then
			local selectedObject = GuiService.SelectedObject
			local zone = selectedObject and zones[selectedObject]
			if zone then
				quickMove(zone)
				return
			end
		elseif input.KeyCode == Enum.KeyCode.ButtonSelect then
			toggleBackpack()
			return
		end
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Backquote then
			toggleBackpack()
			return
		end
		if not bar.Visible then
			return
		end
		local index = KEYS[input.KeyCode]
		if index then
			onHotbarClick(index)
		elseif input.KeyCode == Enum.KeyCode.Q or input.UserInputType == Enum.UserInputType.MouseButton2 then
			if selectedSlot then
				selectSlot(nil)
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 and selected then
			tryPlant()
		end
	end)
	UserInputService.TouchTapInWorld:Connect(function(position, processed)
		if processed or not selected then
			return
		end
		local at, x, z = soilAt(position, false)
		updateGhost(at, x, z)
		tryPlant()
	end)

	RunService.RenderStepped:Connect(function()
		if selected and ghost and UserInputService.MouseEnabled then
			local at, x, z = soilAt(UserInputService:GetMouseLocation(), true)
			updateGhost(at, x, z)
		end
	end)
end

return HotbarController
