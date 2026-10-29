--!strict
-- Pets on the client:
--   * every player's equipped pets (PetsShown attribute) follow them, bobbing behind in an arc;
--     fighting pets dash at the enemy they hit (PetAttack);
--   * egg stands (prompt "OpenEgg"): a window with the egg's odds and an OPEN button, then a
--     rolling strip of pets that slows down and lands on the one you hatched;
--   * the Pets window (side "Pets" button): grass banner with a name search, equipped x/y (+ = the
--     extra-slot Robux pass) and storage x/y (+ = Robux +50 storage); the dirt below holds your
--     pets as picture tiles, equipped first (with a check), then rarest first. Click a pet for its
--     buffs + Equip / Unequip / Sell;
--   * Pet Keeper Pip's upgrades window (after his quest): more storage / the 2nd slot for tokens;
--   * a small token counter above the cash bar.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Pets = require(Shared.Config.Pets)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local Sounds = require(script.Parent.Parent.ClientModules.Sounds)
local PetModels = require(script.Parent.Parent.ClientModules.PetModels)
local DataController = require(script.Parent.DataController)
local HUDController = require(script.Parent.HUDController)

local PetController = {}

local C = UIKit.Colors
local player = Players.LocalPlayer
local PET_ICON = "\u{1F43E}"

-- Following pets ----------------------------------------------------------------------------------

-- Parts/Offsets: every part of the pet and its offset from the pivot, so a frame's move is one
-- BulkMoveTo instead of a PivotTo walking 40-80 parts.
type Follower = { Model: Model, Slot: number, Count: number, Width: number, Spread: number, Dash: { From: number, Target: Vector3 }?, Pivot: CFrame, Parts: { BasePart }, Offsets: { CFrame } }
local followers: { [Player]: { Follower } } = {}
local folder: Folder

local function rebuild(who: Player)
	for _, f in followers[who] or {} do
		f.Model:Destroy()
	end
	followers[who] = {}
	local shown = who:GetAttribute("PetsShown")
	if type(shown) ~= "string" or shown == "" then
		return
	end
	local ids = string.split(shown, ",")
	for slot, id in ids do
		local pet = Pets.Get(id)
		if pet then
			local model = PetModels.Build(pet, 0.8 + Pets.Tier(pet) * 0.1)
			local pivot = model:GetPivot()
			local parts, offsets = {}, {}
			for _, p in model:GetDescendants() do
				if p:IsA("BasePart") then
					table.insert(parts, p)
					table.insert(offsets, pivot:ToObjectSpace(p.CFrame))
				end
			end
			model.Parent = folder
			local _, bounds = model:GetBoundingBox()
			table.insert(followers[who], { Model = model, Slot = slot, Count = #ids, Width = bounds.X, Spread = 0, Pivot = pivot, Parts = parts, Offsets = offsets })
		end
	end
	-- Center the group using actual wingspans, leaving room between adjacent creatures.
	local list = followers[who]
	local cursor = 0
	for _, f in list do
		f.Spread = cursor + f.Width / 2
		cursor += f.Width + 0.65
	end
	local center = (#list > 0 and cursor - 0.65 or 0) / 2
	for _, f in list do
		f.Spread -= center
	end
end

local function follow(dt: number)
	local now = os.clock()
	for who, list in followers do
		local character = who.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			continue
		end
		for _, f in list do
			-- arc behind the owner: 1 pet straight behind, more spread out
			local spread = f.Spread
			local goal = root.CFrame * CFrame.new(spread, -1.2 + math.sin(now * 3 + f.Slot) * 0.35, 4.5 + math.abs(spread) * 0.25)
			local dash = f.Dash
			if dash then
				local t = (now - dash.From) / 0.45
				if t >= 1 then
					f.Dash = nil
				else
					local hop = math.sin(t * math.pi)
					goal = CFrame.lookAt(goal.Position:Lerp(dash.Target, hop), dash.Target)
				end
			end
			local pos = f.Pivot.Position:Lerp(goal.Position, math.clamp(dt * 8, 0, 1))
			local look = root.CFrame.LookVector
			local pivot = CFrame.lookAt(pos, pos + Vector3.new(look.X, 0, look.Z))
			f.Pivot = pivot
			local cframes = table.create(#f.Offsets)
			for i, offset in f.Offsets do
				cframes[i] = pivot * offset
			end
			workspace:BulkMoveTo(f.Parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end
end

local function watch(who: Player)
	who:GetAttributeChangedSignal("PetsShown"):Connect(function()
		rebuild(who)
	end)
	rebuild(who)
end

-- Pets window -------------------------------------------------------------------------------------

local window: UIKit.Window
local grid: ScrollingFrame
local searchBox: TextBox
local equippedLabel: TextLabel
local storageLabel: TextLabel
local lockedCover: Frame -- covers the whole pets area until Pip's quest is done
local slotPlus: TextButton
local tokenPill: TextLabel
local upgradesWindow: UIKit.Window
local upgradeRows: Frame

local function petIcon(pet: any, size: number): ViewportFrame
	local vp = Instance.new("ViewportFrame")
	vp.BackgroundTransparency = 1
	vp.Size = UDim2.fromOffset(size, size)
	vp.Ambient = Color3.fromHex("C8C8C8")
	local model = PetModels.Build(pet, 1)
	model.Parent = vp
	local camera = Instance.new("Camera")
	PetModels.FrameCamera(model, camera) -- fit long tails, wings and horns
	camera.Parent = vp
	vp.CurrentCamera = camera
	return vp
end

local function act(action: string, uid: string)
	local ok, message = Net.Invoke("PetAction", action, uid)
	HUDController.Toast(message, ok and C.Cash or C.Danger)
	if ok and action:sub(1, 3) == "Buy" then
		Sounds.UI("Register")
	elseif ok and action == "Sell" then
		Sounds.UI("Coins")
	end
end

local RARITY_ORDER = { Mythic = 1, Legendary = 2, Epic = 3, Rare = 4, Uncommon = 5, Common = 6 }

-- Click a pet tile: its buffs + Equip / Unequip / Sell.
local function petPopup(uid: string, pet: any, equippedNow: boolean)
	local screen, inner = UIKit.Popup(Vector2.new(480, 300))
	local rarity = Color3.fromHex(Pets.RarityColors[pet.Rarity])
	local tile = UIKit.Card({ Size = UDim2.fromOffset(150, 150), Position = UDim2.fromOffset(14, 14), ZIndex = 4 }, rarity)
	tile.Parent = inner
	local icon = petIcon(pet, 140)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.ZIndex = 5
	icon.Parent = tile
	local name = UIKit.Label({ Position = UDim2.fromOffset(182, 12), Size = UDim2.new(1, -196, 0, 40), Text = pet.Name, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4, Parent = inner })
	UIKit.TextStroke(name, 3)
	local tier = UIKit.Label({ Position = UDim2.fromOffset(182, 54), Size = UDim2.new(1, -196, 0, 26), Text = pet.Rarity, TextColor3 = rarity, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4, Parent = inner })
	UIKit.TextStroke(tier, 2.5)
	local buffs = UIKit.Label({ Position = UDim2.fromOffset(182, 86), Size = UDim2.new(1, -196, 0, 70), Text = Pets.BuffText(pet), TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextScaled = false, TextSize = 22, ZIndex = 4, Parent = inner })
	UIKit.TextStroke(buffs, 2)
	UIKit.Button({ Size = UDim2.fromOffset(200, 54), Position = UDim2.new(0, 14, 1, -66), Text = equippedNow and "UNEQUIP" or "EQUIP", ZIndex = 4, Parent = inner }, equippedNow and C.Muted or C.Cash, function()
		screen:Destroy()
		act(equippedNow and "Unequip" or "Equip", uid)
	end)
	UIKit.Button({ Size = UDim2.fromOffset(200, 54), Position = UDim2.new(1, -214, 1, -66), Text = "SELL", ZIndex = 4, Parent = inner }, C.Danger, function()
		local egg = Pets.EggById[pet.Egg]
		local refund = math.max(1, math.floor((egg and egg.Price or 0) * Pets.SellShare))
		UIKit.Confirm(`Sell {pet.Name} for {refund} pet tokens?`, "SELL", function()
			screen:Destroy()
			act("Sell", uid)
		end)
	end)
end

local function refreshWindow()
	local data = DataController.Data
	if not data then
		return
	end
	local equipped = data.PetEquipped or {}
	equippedLabel.Text = `{#equipped}/{Economy.PetSlots(data)}`
	storageLabel.Text = `{Economy.PetCount(data)}/{Economy.PetStorage(data)}`
	slotPlus.Visible = not Economy.HasPass(data, Pets.Slot3Pass)
	if not UIKit.IsOpen("Pets") then
		return
	end
	for _, child in grid:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local function note(text: string)
		local label = UIKit.Label({ Size = UDim2.fromOffset(780, 60), Text = text, TextWrapped = true, TextColor3 = C.TextSoft })
		UIKit.TextStroke(label, 2)
		label.Parent = grid
	end
	local locked = not Economy.PetsUnlocked(data)
	lockedCover.Visible = locked
	grid.Visible = not locked
	if locked then
		return
	end
	-- equipped first, then rarest first; the search box filters by name
	local query = string.lower(searchBox.Text)
	local list = {}
	for uid, petId in data.Pets or {} do
		local pet = Pets.Get(petId)
		if pet and (query == "" or string.find(string.lower(pet.Name), query, 1, true)) then
			table.insert(list, { Uid = uid, Pet = pet, On = table.find(equipped, uid) ~= nil })
		end
	end
	table.sort(list, function(a, b)
		if a.On ~= b.On then
			return a.On
		end
		if a.Pet.Rarity ~= b.Pet.Rarity then
			return RARITY_ORDER[a.Pet.Rarity] < RARITY_ORDER[b.Pet.Rarity]
		end
		return a.Pet.Name < b.Pet.Name
	end)
	if #list == 0 then
		note(query ~= "" and "No pets with that name." or "No pets yet! Open an egg (they stand next to the zone camps).")
	end
	for i, entry in list do
		local pet = entry.Pet
		local tile = UIKit.Card({ LayoutOrder = i }, Color3.fromHex(Pets.RarityColors[pet.Rarity]))
		local icon = petIcon(pet, 100)
		icon.AnchorPoint = Vector2.new(0.5, 0)
		icon.Position = UDim2.new(0.5, 0, 0, 2)
		icon.Parent = tile
		local name = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -4), Size = UDim2.new(1, -8, 0, 20), Text = pet.Name, Parent = tile })
		UIKit.TextStroke(name, 2)
		if entry.On then
			-- small cartoon check on the top-right corner (clear of the name)
			local check = UIKit.Check(26, 6)
			check.AnchorPoint = Vector2.new(0.5, 0.5)
			check.Position = UDim2.new(1, -6, 0, 6)
			check.Parent = tile
		end
		local hit = Instance.new("TextButton")
		hit.BackgroundTransparency = 1
		hit.Text = ""
		hit.Size = UDim2.fromScale(1, 1)
		hit.ZIndex = 6
		hit.Parent = tile
		hit.Activated:Connect(function()
			UIKit.Pop(tile, 1.08)
			petPopup(entry.Uid, pet, entry.On)
		end)
		tile.Parent = grid
	end
end

-- Pet Keeper Pip's upgrades (opened after talking to him once his quest is done).
local function refreshUpgrades()
	if not upgradesWindow or not UIKit.IsOpen("PetUpgrades") then
		return
	end
	local data = DataController.Data
	if not data then
		return
	end
	for _, child in upgradeRows:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local function row(order: number, title: string, info: string, buttonText: string, enabled: boolean, onClick: () -> ())
		local card = UIKit.Card({ LayoutOrder = order, Size = UDim2.new(1, 0, 0, 96) }, C.Cream)
		local t = UIKit.Label({ Position = UDim2.fromOffset(16, 10), Size = UDim2.new(1, -260, 0, 36), Text = title, TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
		UIKit.TextStroke(t, 3)
		local d = UIKit.Label({ Position = UDim2.fromOffset(16, 50), Size = UDim2.new(1, -260, 0, 30), Text = info, TextColor3 = C.TextSoft, TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
		UIKit.TextStroke(d, 2)
		UIKit.Button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(220, 60), Text = buttonText, Parent = card }, enabled and C.Gold or C.Muted, enabled and onClick or nil)
		card.Parent = upgradeRows
	end
	local tokens = data.PetTokens or 0
	local bought = data.PetStorage or 0
	if bought < Pets.StorageUpgrades then
		local price = Pets.StoragePrice(bought)
		row(1, "\u{1F392} Bigger Pet Storage", `{Economy.PetStorage(data)} \u{2192} {Economy.PetStorage(data) + Pets.StorageStep} pets`, `{PET_ICON} {price}`, tokens >= price, function()
			act("BuyStorage", "")
		end)
	else
		row(1, "\u{1F392} Bigger Pet Storage", "Pip made it as big as he can!", "MAXED", false, function() end)
	end
	if (data.PetSlots or 0) < 1 then
		row(2, `{PET_ICON} Extra Pet Slot`, "Equip one more pet at once", `{PET_ICON} {Pets.Slot2Price}`, tokens >= Pets.Slot2Price, function()
			act("BuySlot", "")
		end)
	else
		row(2, `{PET_ICON} Extra Pet Slot`, "You already have Pip's slot!", "OWNED", false, function() end)
	end
	local multi = data.PetMultiOpen or 0
	if multi < Pets.MultiOpenMax then
		local price = Pets.MultiOpenPrice(multi)
		row(3, "\u{1F95A} Open More Eggs", `Open {multi + 2} eggs at once (max {1 + Pets.MultiOpenMax})`, `{PET_ICON} {price}`, tokens >= price, function()
			act("BuyMulti", "")
		end)
	else
		row(3, "\u{1F95A} Open More Eggs", `You can open {1 + Pets.MultiOpenMax} eggs at once!`, "MAXED", false, function() end)
	end
	if not data.PetAutoOpen then
		row(4, "\u{1F501} Auto-Open", "Eggs keep hatching by themselves", `{PET_ICON} {Pets.AutoOpenPrice}`, tokens >= Pets.AutoOpenPrice, function()
			act("BuyAuto", "")
		end)
	else
		row(4, "\u{1F501} Auto-Open", "Switch it on in the egg window", "OWNED", false, function() end)
	end
	upgradesWindow.Title.Text = `\u{1F95A} PIP'S UPGRADES   {PET_ICON}{Format.Commas(tokens)}`
end

-- Eggs ----------------------------------------------------------------------------------------------
-- Egg window: the egg's 6 pets (picture + chance; silhouettes with "?" until you've hatched one),
-- then [-] OPEN n (coin) price [+] (n up to Economy.EggsPerOpen) and the Auto-Open switch (Pip
-- upgrade). Opening n eggs rolls n strips stacked on top of each other. With Auto-Open on, the
-- next batch starts by itself after each roll until you switch it off or can't open any more.

local eggWindow: UIKit.Window
local eggList: Frame
local eggOpenButton: TextButton
local eggOpenLabel: TextLabel
local eggPriceLabel: TextLabel
local eggMinus: TextButton
local eggPlus: TextButton
local autoButtons: { TextButton } = {}
local currentEgg: string? = nil
local rollScreen: ScreenGui
local rollStack: Frame
local rolling = false
local eggCount = 1
local autoOn = false

local function maxEggs(): number
	local data = DataController.Data
	return data and Economy.EggsPerOpen(data) or 1
end

local function refreshAuto()
	local data = DataController.Data
	local owned = data ~= nil and data.PetAutoOpen == true
	for _, button in autoButtons do
		button.Text = not owned and "\u{1F512} Auto-Open (from Pip)" or autoOn and "Auto-Open: ON" or "Auto-Open: OFF"
		UIKit.SetButtonColor(button, not owned and C.Muted or autoOn and C.Cash or C.Danger)
	end
end

-- One rolling strip in `holder`: cards slide by, slow down and stop on petId under the pointer.
local function buildStrip(holder: Frame, eggId: string, petId: string, card: number): (Frame, number)
	local egg = Pets.EggById[eggId]
	local strip = Instance.new("Frame")
	strip.Name = "Strip"
	strip.BackgroundTransparency = 1
	strip.Size = UDim2.fromOffset(10, card)
	strip.Parent = holder
	local count = 42
	local landAt = count - 10 -- enough cards after the winner to fill the right side
	local rng = Random.new()
	for i = 1, count do
		local id = i == landAt and petId or (Pets.Roll(eggId, rng) or egg.Pets[1])
		local pet = Pets.Get(id) :: any
		local f = Instance.new("Frame")
		f.Name = tostring(i)
		f.Size = UDim2.fromOffset(card - 10, card - 10)
		f.Position = UDim2.fromOffset((i - 1) * card + 5, 5)
		f.BackgroundColor3 = Color3.fromHex(Pets.RarityColors[pet.Rarity])
		UIKit.Corner(f, 12)
		UIKit.Stroke(f, 3)
		local icon = petIcon(pet, card - 30)
		icon.AnchorPoint = Vector2.new(0.5, 0)
		icon.Position = UDim2.new(0.5, 0, 0, 2)
		icon.Parent = f
		local label = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -2), Size = UDim2.new(1, -6, 0, 18), Text = pet.Name, Parent = f })
		UIKit.TextStroke(label, 2)
		f.Parent = strip
	end
	return strip, landAt
end

local RARITY_RANK = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6 }

-- Rolls one strip per hatched pet, stacked; all land together.
local function rollAnimation(eggId: string, petIds: { string })
	rolling = true
	rollScreen.Enabled = true
	refreshAuto()
	for _, child in rollStack:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local card = #petIds > 3 and 104 or 130
	local width = rollScreen.AbsoluteSize.X / math.max(UIKit.ScreenScale(), 0.01)
	local strips = {}
	for i, petId in petIds do
		local holder = Instance.new("Frame")
		holder.LayoutOrder = i
		holder.Size = UDim2.new(1, 0, 0, card)
		holder.BackgroundColor3 = Color3.fromHex("1E1430")
		holder.BackgroundTransparency = 0.2
		holder.ClipsDescendants = true
		holder.Parent = rollStack
		local pointer = Instance.new("Frame")
		pointer.AnchorPoint = Vector2.new(0.5, 0)
		pointer.Position = UDim2.fromScale(0.5, 0)
		pointer.Size = UDim2.new(0, 6, 1, 0)
		pointer.BackgroundColor3 = Color3.fromHex("FFF27A")
		pointer.ZIndex = 5
		pointer.Parent = holder
		local strip, landAt = buildStrip(holder, eggId, petId, card)
		strip.Position = UDim2.fromOffset(width / 2, 0)
		-- each strip spins a little longer than the one above
		local tween = TweenService:Create(strip, TweenInfo.new(3.6 + i * 0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(width / 2 - ((landAt - 1) * card + card / 2), 0) })
		tween:Play()
		table.insert(strips, { Tween = tween, Strip = strip, LandAt = landAt })
	end
	strips[#strips].Tween.Completed:Wait()
	local best: any = nil
	for i, entry in strips do
		local winner = entry.Strip:FindFirstChild(tostring(entry.LandAt)) :: Frame?
		if winner then
			UIKit.Pop(winner, 1.2)
		end
		local pet = Pets.Get(petIds[i]) :: any
		if not best or RARITY_RANK[pet.Rarity] > RARITY_RANK[best.Rarity] then
			best = pet
		end
	end
	local result = rollScreen:FindFirstChild("Result") :: TextLabel
	result.Text = #petIds == 1 and `{best.Rarity}! {best.Name}` or `Best: {best.Rarity} {best.Name}!`
	result.TextColor3 = Color3.fromHex(Pets.RarityColors[best.Rarity])
	result.Visible = true
	task.wait(autoOn and 1.2 or 2.2)
	result.Visible = false
	rollScreen.Enabled = false
	rolling = false
end

local function refreshEgg()
	local eggId = currentEgg
	local egg = eggId and Pets.EggById[eggId]
	if not egg then
		return
	end
	local data = DataController.Data
	eggWindow.Title.Text = `\u{1F95A} {egg.Name:upper()}`
	for _, child in eggList:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for i, id in egg.Pets do
		local pet = Pets.Get(id) :: any
		local known = data ~= nil and Economy.PetDiscovered(data, id)
		local card = UIKit.Card({ LayoutOrder = i }, Color3.fromHex(Pets.RarityColors[pet.Rarity]))
		local icon = petIcon(pet, 96)
		icon.AnchorPoint = Vector2.new(0.5, 0)
		icon.Position = UDim2.new(0.5, 0, 0, 4)
		icon.Parent = card
		if not known then
			-- black silhouette with question marks
			icon.ImageColor3 = Color3.new(0, 0, 0)
			for _, q in { { 0.22, 0.2, -14 }, { 0.78, 0.18, 12 }, { 0.5, 0.5, 0 } } do
				local mark = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(q[1], q[2]), Size = UDim2.fromOffset(28, 34), Rotation = q[3], Text = "?", ZIndex = 4, Parent = card })
				UIKit.TextStroke(mark, 2.5)
			end
		end
		local odds = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -6), Size = UDim2.new(1, -8, 0, 30), Text = `{math.round(pet.Chance * 1000) / 10}%`, TextColor3 = Color3.fromHex("FFF27A"), ZIndex = 4, Parent = card })
		UIKit.TextStroke(odds, 2.5)
		card.Parent = eggList
	end
	local unlocked = data and Economy.PetsUnlocked(data)
	eggCount = math.clamp(eggCount, 1, maxEggs())
	eggMinus.Visible = unlocked == true
	eggPlus.Visible = unlocked == true
	UIKit.SetButtonColor(eggMinus, eggCount > 1 and C.Cash or C.Muted)
	UIKit.SetButtonColor(eggPlus, eggCount < maxEggs() and C.Cash or C.Muted)
	local price = egg.Price * eggCount
	if unlocked then
		eggOpenLabel.Text = `OPEN {eggCount}`
		eggPriceLabel.Text = tostring(price)
		eggPriceLabel.Visible = true
		eggOpenButton:FindFirstChild("Coin").Visible = true
	else
		eggOpenLabel.Text = "\u{1F512} Talk to Pip"
		eggPriceLabel.Visible = false
		eggOpenButton:FindFirstChild("Coin").Visible = false
	end
	UIKit.SetButtonColor(eggOpenButton, unlocked and (data.PetTokens or 0) >= price and C.Cash or C.Muted)
	refreshAuto()
end

-- Open eggCount eggs (and keep going while Auto-Open is on).
local function openEgg()
	local eggId = currentEgg
	if not eggId or rolling then
		return
	end
	repeat
		local ok, message, petIds = Net.Invoke("OpenEgg", eggId, eggCount)
		if not ok or type(petIds) ~= "table" then
			HUDController.Toast(message, C.Danger)
			if autoOn then
				autoOn = false
				refreshAuto()
			end
			return
		end
		Sounds.UI("Register", 0.4)
		rolling = true -- before closing the window, so closing it doesn't switch Auto-Open off
		UIKit.CloseWindow("Egg")
		rollAnimation(eggId, petIds)
		HUDController.Toast(message, C.Gold)
		local data = DataController.Data
	until not (autoOn and data and data.PetAutoOpen and currentEgg == eggId)
	if not UIKit.IsOpen("Egg") then
		UIKit.OpenWindow("Egg") -- back to the egg window after the last roll
	end
end

local function toggleAuto()
	local data = DataController.Data
	if not data or not data.PetAutoOpen then
		HUDController.Toast("Pet Keeper Pip sells Auto-Open!", C.Gold)
		return
	end
	autoOn = not autoOn
	refreshAuto()
	if autoOn and not rolling and UIKit.IsOpen("Egg") then
		task.spawn(openEgg)
	end
end

-- Lifecycle -------------------------------------------------------------------------------------

function PetController.Init()
	folder = Instance.new("Folder")
	folder.Name = "PetModels"
	folder.Parent = Workspace

	window = UIKit.Window("Pets", "PETS", Vector2.new(860, 580))
	local banner = window.Header
	window.Title.Size = UDim2.fromOffset(110, 40)
	-- search by name
	local searchHolder = Instance.new("Frame")
	searchHolder.Position = UDim2.fromOffset(130, 12)
	searchHolder.Size = UDim2.fromOffset(250, 38)
	searchHolder.BackgroundColor3 = C.GrassDeep
	searchHolder.ZIndex = 4
	UIKit.Corner(searchHolder, 10)
	UIKit.Stroke(searchHolder, 2.5)
	searchHolder.Parent = banner
	searchBox = Instance.new("TextBox")
	searchBox.BackgroundTransparency = 1
	searchBox.Position = UDim2.fromOffset(12, 4)
	searchBox.Size = UDim2.new(1, -20, 1, -8)
	searchBox.Font = UIKit.Font
	searchBox.TextScaled = true
	searchBox.TextColor3 = C.White
	searchBox.PlaceholderText = "Search..."
	searchBox.PlaceholderColor3 = Color3.fromHex("CDEFB8")
	searchBox.Text = ""
	searchBox.ClearTextOnFocus = false
	searchBox.TextXAlignment = Enum.TextXAlignment.Left
	searchBox.ZIndex = 5
	searchBox.Parent = searchHolder
	searchBox:GetPropertyChangedSignal("Text"):Connect(refreshWindow)
	-- equipped x/y (paw) with + for the Robux slot pass, storage x/y (backpack) with + for +50
	local function counter(x: number, iconText: string, onPlus: () -> ()): (TextLabel, TextButton)
		local icon = UIKit.Label({ Position = UDim2.fromOffset(x, 12), Size = UDim2.fromOffset(38, 38), Text = iconText, ZIndex = 4, Parent = banner })
		icon.Name = "Icon"
		local value = UIKit.Label({ Position = UDim2.fromOffset(x + 40, 12), Size = UDim2.fromOffset(100, 38), Text = "0/0", TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4, Parent = banner })
		UIKit.TextStroke(value, 3)
		local plus = UIKit.Button({ Position = UDim2.fromOffset(x + 142, 14), Size = UDim2.fromOffset(36, 34), Text = "+", ZIndex = 4, Parent = banner }, C.Cash, onPlus)
		local padding = plus:FindFirstChildOfClass("UIPadding")
		if padding then
			padding:Destroy() -- a big, plain "+"
		end
		return value, plus
	end
	local function buy(kind: string, key: string)
		local ok, message = Net.Invoke("BuyItem", kind, key)
		if message and message ~= "" then
			HUDController.Toast(message, ok and C.Cash or C.Gold)
		end
	end
	equippedLabel, slotPlus = counter(400, PET_ICON, function()
		buy("Pass", Pets.Slot3Pass)
	end)
	storageLabel = counter(610, "\u{1F392}", function()
		buy("Product", "PetStorage")
	end)
	grid = UIKit.ScrollList(window.Content, 10)
	local list = grid:FindFirstChildOfClass("UIListLayout")
	if list then
		list:Destroy()
	end
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(120, 128) -- 6 per row
	layout.CellPadding = UDim2.fromOffset(14, 14)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid

	-- locked: one big message over the whole pets area
	lockedCover = Instance.new("Frame")
	lockedCover.BackgroundTransparency = 1
	lockedCover.Size = UDim2.fromScale(1, 1)
	lockedCover.Visible = false
	lockedCover.ZIndex = 5
	lockedCover.Parent = window.Content
	local lock = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.fromOffset(140, 140), Text = "\u{1F512}", ZIndex = 5, Parent = lockedCover })
	UIKit.TextStroke(lock, 4)
	local lockText = UIKit.Label({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.56), Size = UDim2.new(0.8, 0, 0, 110), Text = "Find Pet Keeper Pip in Zone 2 to unlock pets!", TextWrapped = true, ZIndex = 5, Parent = lockedCover })
	UIKit.TextStroke(lockText, 3.5)

	upgradesWindow = UIKit.Window("PetUpgrades", "PIP'S UPGRADES", Vector2.new(640, 480))
	upgradeRows = UIKit.ScrollList(upgradesWindow.Content, 10)
	upgradesWindow.OnOpen = refreshUpgrades
	window.OnOpen = refreshWindow

	eggWindow = UIKit.Window("Egg", "\u{1F95A} EGG", Vector2.new(860, 360))
	eggList = Instance.new("Frame")
	eggList.BackgroundTransparency = 1
	eggList.Size = UDim2.new(1, 0, 0, 150)
	eggList.Parent = eggWindow.Content
	local eggLayout = Instance.new("UIGridLayout")
	eggLayout.CellSize = UDim2.new(1 / 6, -12, 1, -6)
	eggLayout.CellPadding = UDim2.fromOffset(12, 0)
	eggLayout.SortOrder = Enum.SortOrder.LayoutOrder
	eggLayout.Parent = eggList
	-- [-] OPEN n (coin) price [+]
	eggOpenButton = UIKit.Button({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 176), Size = UDim2.fromOffset(330, 64), Text = "" }, C.Cash, function()
		task.spawn(openEgg)
	end)
	eggOpenButton.Parent = eggWindow.Content
	eggOpenLabel = UIKit.Label({ Position = UDim2.fromScale(0.04, 0), Size = UDim2.fromScale(0.52, 1), Text = "OPEN 1", TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 4, Parent = eggOpenButton })
	UIKit.TextStroke(eggOpenLabel, 3)
	local coin = UIKit.TokenCoin(34, 4)
	coin.Name = "Coin"
	coin.AnchorPoint = Vector2.new(0, 0.5)
	coin.Position = UDim2.new(0.6, 0, 0.5, 0)
	coin.Parent = eggOpenButton
	eggPriceLabel = UIKit.Label({ Position = UDim2.new(0.6, 40, 0, 0), Size = UDim2.new(0.4, -44, 1, 0), Text = "25", TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4, Parent = eggOpenButton })
	UIKit.TextStroke(eggPriceLabel, 3)
	local function stepButton(text: string, x: number, delta: number): TextButton
		local b = UIKit.Button({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, x, 0, 208), Size = UDim2.fromOffset(52, 52), Text = text }, C.Cash, function()
			eggCount = math.clamp(eggCount + delta, 1, maxEggs())
			refreshEgg()
		end)
		local padding = b:FindFirstChildOfClass("UIPadding")
		if padding then
			padding:Destroy()
		end
		-- FredokaOne's -/+ sit a little low: lift the glyph to the button's middle
		local lift = Instance.new("UIPadding")
		lift.PaddingBottom = UDim.new(0, 7)
		lift.PaddingTop = UDim.new(0, 1)
		lift.Parent = b
		b.Parent = eggWindow.Content
		return b
	end
	eggMinus = stepButton("-", -206, -1)
	eggPlus = stepButton("+", 206, 1)
	local auto = UIKit.Button({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 254), Size = UDim2.fromOffset(300, 48), Text = "Auto-Open: OFF" }, C.Danger, toggleAuto)
	auto.Parent = eggWindow.Content
	table.insert(autoButtons, auto)
	eggWindow.OnOpen = refreshEgg
	eggWindow.OnClose = function()
		if not rolling then
			autoOn = false -- leaving the egg stops auto-hatching
		end
	end

	-- egg rolling overlay: one strip per egg, stacked; Auto-Open can be switched off mid-roll
	rollScreen = UIKit.Screen("EggRoll", 12)
	rollScreen.Enabled = false
	local shade = Instance.new("Frame")
	shade.Size = UDim2.new(2, 0, 2, 0)
	shade.Position = UDim2.fromScale(-0.5, -0.5)
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BackgroundTransparency = 0.45
	shade.Parent = rollScreen
	rollStack = Instance.new("Frame")
	rollStack.AnchorPoint = Vector2.new(0.5, 0.5)
	rollStack.Position = UDim2.new(0.5, 0, 0.5, 10)
	rollStack.Size = UDim2.new(1, 0, 0, 600)
	rollStack.BackgroundTransparency = 1
	rollStack.Parent = rollScreen
	local stackLayout = Instance.new("UIListLayout")
	stackLayout.Padding = UDim.new(0, 8)
	stackLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	stackLayout.SortOrder = Enum.SortOrder.LayoutOrder
	stackLayout.Parent = rollStack
	local result = UIKit.Label({ Name = "Result", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 40), Size = UDim2.fromOffset(700, 60), Text = "", Visible = false, Parent = rollScreen })
	UIKit.TextStroke(result, 4)
	local rollAuto = UIKit.Button({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -24), Size = UDim2.fromOffset(300, 52), Text = "Auto-Open: OFF" }, C.Danger, toggleAuto)
	rollAuto.Parent = rollScreen
	table.insert(autoButtons, rollAuto)

	-- token counter above the cash bar
	local hud = UIKit.Screen("PetTokens", 1)
	tokenPill = UIKit.Label({ AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 70, 1, -100), Size = UDim2.fromOffset(200, 30), Text = "", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromHex("FFB45C"), Visible = false, Parent = hud })
	UIKit.TextStroke(tokenPill, 3)
	-- the token coin (gold, two paw prints) to the left of the count
	local coin = UIKit.TokenCoin(34, 2)
	coin.AnchorPoint = Vector2.new(1, 0.5)
	coin.Position = UDim2.new(0, -4, 0.5, 0)
	coin.Parent = tokenPill
	UIKit.WatchCompact(function(compact)
		if compact then -- phones: under the cash bar at the top
			tokenPill.AnchorPoint = Vector2.new(0.5, 0)
			tokenPill.Position = UDim2.new(0.5, 0, 0, 160)
			tokenPill.TextXAlignment = Enum.TextXAlignment.Center
		else
			tokenPill.AnchorPoint = Vector2.new(0, 1)
			tokenPill.Position = UDim2.new(0, 70, 1, -100) -- clear of the cash bar's top edge (bar top = -82)
			tokenPill.TextXAlignment = Enum.TextXAlignment.Left
		end
	end)
end

function PetController.Start()
	for _, who in Players:GetPlayers() do
		watch(who)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(who)
		for _, f in followers[who] or {} do
			f.Model:Destroy()
		end
		followers[who] = nil
	end)
	RunService.RenderStepped:Connect(follow)
	Net.Listen("PetAttack", function(userId: number, slot: number, target: Vector3)
		local who = Players:GetPlayerByUserId(userId)
		local list = who and followers[who]
		local f = list and list[slot]
		if f then
			f.Dash = { From = os.clock(), Target = target }
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name == "OpenEgg" then
			currentEgg = prompt:GetAttribute("EggId")
			UIKit.OpenWindow("Egg")
		end
	end)
	local function refreshAll()
		refreshWindow()
		refreshUpgrades()
		if UIKit.IsOpen("Egg") then
			refreshEgg()
		end
		local data = DataController.Data
		local tokens = data and data.PetTokens or 0
		tokenPill.Visible = tokens > 0 or (data ~= nil and Economy.PetsUnlocked(data))
		tokenPill.Text = `{Format.Commas(tokens)} tokens`
	end
	for _, key in { "Pets", "PetEquipped", "PetTokens", "PetSlots", "PetStorage", "PetStorageRobux", "PetMultiOpen", "PetAutoOpen", "PetIndex", "Passes", "Quests" } do
		DataController.Observe(key, refreshAll)
	end
end

return PetController
