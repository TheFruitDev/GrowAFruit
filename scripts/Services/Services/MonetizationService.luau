--!strict
-- Robux store: game passes, developer products (cash packs, Starter Pack) and the free gift.
--
--  * Passes are checked with UserOwnsGamePassAsync on join and saved in data.Passes[Key], so the
--    rest of the game (Economy.HasPass) never has to ask Roblox.
--  * Developer products are granted in ProcessReceipt. Every PurchaseId is recorded in
--    data.Receipts so a retried receipt is never granted twice, and the profile is force-saved.
--  * PolicyService: players restricted from paid random items get the PaidRandomRestricted
--    attribute; Restricted items are refused for them on the server (and hidden in the store).
--  * Ids of 0 = not created on the Creator Dashboard yet, so purchases are refused ("coming soon").

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Monetization = require(Shared.Config.Monetization)
local Economy = require(Shared.Economy)
local Format = require(Shared.Util.Format)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local CashService = require(script.Parent.CashService)

local MonetizationService = {}

local MAX_RECEIPTS = 100

local function notify(player: Player, message: string, color: string?)
	Net.Fire("Notify", player, message, color)
end

local function applyAttributes(player: Player, data: any)
	player:SetAttribute("VIP", Economy.HasPass(data, "VIP"))
end

-- Give a pass's perk (purchase, join check, or Studio test).
function MonetizationService.Grant(player: Player, key: string)
	local data = DataService.Get(player)
	if not data then
		return
	end
	DataService.Update(player, "Passes", function(passes)
		passes[key] = true
		return nil
	end)
	applyAttributes(player, data)
end

-- Gives a developer product's contents. Returns false if it can't be granted right now.
local function grantProduct(player: Player, product: Monetization.Product): boolean
	local data = DataService.Get(player)
	if not data then
		return false
	end
	if product.Kind == "Cash" then
		local amount = Monetization.PackCash(product, Economy.TotalCashRate(data))
		CashService.Add(player, amount, "Robux:" .. product.Key)
		notify(player, `💰 +{Format.Cash(amount)}! Thanks for your support!`, "39D353")
	elseif product.Kind == "Starter" then
		CashService.Add(player, Monetization.Starter.Cash, "Robux:Starter")
		DataService.Update(player, "Seeds", function(seeds)
			for fruitId, count in Monetization.Starter.Seeds do
				seeds[fruitId] = (seeds[fruitId] or 0) + count
			end
			return nil
		end)
		DataService.Update(player, "Passes", function(passes)
			passes.Starter = true -- one per player
			return nil
		end)
		notify(player, "🎁 Starter Pack unlocked! Seeds are in your hotbar.", "FF4FA3")
	elseif product.Kind == "Tokens" then
		DataService.Update(player, "PetTokens", function(tokens)
			return tokens + (product.Amount or 0)
		end)
		notify(player, `🐾 +{product.Amount} pet tokens! Thanks for your support!`, "FF9A3D")
	elseif product.Kind == "PetStorage" then
		DataService.Update(player, "PetStorageRobux", function(count)
			return (count or 0) + 1
		end)
		notify(player, "🎒 +50 pet storage! Thanks for your support!", "C49A6C")
	end
	return true
end

local function productById(id: number): Monetization.Product?
	for _, product in Monetization.Products do
		if product.Id ~= 0 and product.Id == id then
			return product
		end
	end
	return nil
end

local function processReceipt(info: any): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(info.PlayerId)
	local product = productById(info.ProductId)
	if not player or not product then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local data = DataService.Get(player)
	if not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local purchaseId = tostring(info.PurchaseId)
	if data.Receipts[purchaseId] then
		return Enum.ProductPurchaseDecision.PurchaseGranted -- already given
	end
	if not grantProduct(player, product) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	DataService.Update(player, "Receipts", function(receipts)
		receipts[purchaseId] = os.time()
		-- keep the newest MAX_RECEIPTS only
		local ids = {}
		for id in receipts do
			table.insert(ids, id)
		end
		if #ids > MAX_RECEIPTS then
			table.sort(ids, function(a, b)
				return receipts[a] < receipts[b]
			end)
			for i = 1, #ids - MAX_RECEIPTS do
				receipts[ids[i]] = nil
			end
		end
		return nil
	end)
	DataService.SaveNow(player)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

local function checkPolicy(player: Player)
	local ok, info = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, player)
	if ok and info then
		player:SetAttribute("PaidRandomRestricted", info.ArePaidRandomItemsRestricted == true)
	else
		-- can't tell: play it safe on live servers, allow in Studio so the store can be tested
		player:SetAttribute("PaidRandomRestricted", not RunService:IsStudio())
	end
end

local function checkPasses(player: Player, data: any)
	for _, pass in Monetization.Passes do
		if pass.Id ~= 0 and not Economy.HasPass(data, pass.Key) then
			local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.Id)
			if ok and owns then
				MonetizationService.Grant(player, pass.Key)
			end
		end
	end
	applyAttributes(player, data)
end

-- client asked to buy kind ("Pass" | "Product") key
local function onBuy(player: Player, kind: string, key: string): (boolean, string)
	local item: any = if kind == "Pass" then Monetization.Pass(key) elseif kind == "Product" then Monetization.Product(key) else nil
	if not item then
		return false, "Unknown item."
	end
	if item.Restricted and player:GetAttribute("PaidRandomRestricted") ~= false then
		return false, "This item isn't available in your region."
	end
	local data = DataService.Get(player)
	if not data then
		return false, "Still loading..."
	end
	if kind == "Pass" and Economy.HasPass(data, key) then
		return false, "You already own this!"
	end
	if item.OneTime and Economy.HasPass(data, key) then
		return false, "You already bought this!"
	end
	if item.Id == 0 then
		return false, `{item.Name} is coming soon!`
	end
	if kind == "Pass" then
		MarketplaceService:PromptGamePassPurchase(player, item.Id)
	else
		MarketplaceService:PromptProductPurchase(player, item.Id)
	end
	return true, ""
end

local function onClaimGift(player: Player): (boolean, string, number)
	local data = DataService.Get(player)
	if not data then
		return false, "Still loading...", 0
	end
	local now = os.time()
	local readyAt = (data.LastGift or 0) + Monetization.GiftSeconds
	if now < readyAt then
		return false, `Next gift in {Format.Clock(readyAt - now)}`, readyAt
	end
	local amount = Monetization.GiftCash(Economy.TotalCashRate(data))
	DataService.Set(player, "LastGift", now)
	CashService.Add(player, amount, "FreeGift")
	return true, `🎁 Free gift: +{Format.Cash(amount)}!`, now + Monetization.GiftSeconds
end

-- Store "Codes" box. Each code once per player (data.Codes[code] = true).
local function onRedeem(player: Player, code: string): (boolean, string)
	local data = DataService.Get(player)
	if not data then
		return false, "Still loading..."
	end
	local key = string.lower(string.gsub(code, "%s", ""))
	local reward = Monetization.Codes[key]
	if not reward then
		return false, "That code doesn't work. Check our socials for codes!"
	end
	data.Codes = data.Codes or {}
	if data.Codes[key] then
		return false, "You already used that code!"
	end
	DataService.Update(player, "Codes", function(codes)
		codes = codes or {}
		codes[key] = true
		return codes
	end)
	local parts = {}
	if reward.Cash then
		CashService.Add(player, reward.Cash, "Code:" .. key)
		table.insert(parts, Format.Cash(reward.Cash))
	end
	if reward.Tokens then
		DataService.Update(player, "PetTokens", function(tokens)
			return tokens + reward.Tokens
		end)
		table.insert(parts, `{reward.Tokens} pet tokens`)
	end
	return true, `🎉 Code redeemed! +{table.concat(parts, " + ")}`
end

function MonetizationService.Init()
	Net.OnInvoke("BuyItem", onBuy)
	Net.OnInvoke("RedeemCode", onRedeem)
	Net.OnInvoke("ClaimGift", onClaimGift)
end

function MonetizationService.Start()
	MarketplaceService.ProcessReceipt = processReceipt
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased then
			return
		end
		for _, pass in Monetization.Passes do
			if pass.Id == passId then
				MonetizationService.Grant(player, pass.Key)
				notify(player, `✨ {pass.Name} unlocked! Thank you!`, pass.Color)
				DataService.SaveNow(player)
			end
		end
	end)
	Players.PlayerAdded:Connect(checkPolicy)
	for _, player in Players:GetPlayers() do
		task.spawn(checkPolicy, player)
	end
	DataService.ProfileLoaded:Connect(function(player, data)
		task.spawn(checkPasses, player, data)
	end)
end

-- Studio testing: give a product's contents without a purchase.
function MonetizationService.DebugGrantProduct(player: Player, key: string): boolean
	local product = Monetization.Product(key)
	return product ~= nil and grantProduct(player, product)
end

return MonetizationService
