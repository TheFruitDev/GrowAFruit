--!strict
-- Everything sold for Robux. Ids are 0 until the pass/product exists on the Creator Dashboard
-- (Monetization > Passes / Developer Products). While an Id is 0 the store shows it with its
-- planned price and a "Coming soon" note instead of opening a purchase prompt.
--
-- Price is only the planned Robux price shown in the store until the real Id is set; after that
-- the store shows the live price from MarketplaceService.
--
-- Paid-random policy (DEVELOPMENT_PLAN §8): anything with Restricted = true (cash packs, luck,
-- seeds) is hidden and inactive for players whose PolicyService says ArePaidRandomItemsRestricted.

export type Pass = {
	Key: string, -- saved in data.Passes[Key]
	Id: number,
	Name: string,
	Icon: string,
	Icon3D: string?, -- static model from ReplicatedStorage.Assets.Icons (falls back to the emoji)
	Desc: string,
	Price: number,
	Color: string,
	Restricted: boolean?,
	Soon: boolean?, -- the perk itself isn't built yet (still sellable later, shown as "perks coming")
}

export type Product = {
	Key: string,
	Id: number,
	Name: string,
	Icon: string,
	Price: number,
	Color: string,
	Kind: "Cash" | "Starter" | "Tokens" | "PetStorage",
	Amount: number?, -- Tokens: pet tokens given
	Minutes: number?, -- cash packs: worth this many minutes of your current income...
	MinCash: number?, -- ...but never less than this
	Restricted: boolean?,
	OneTime: boolean?,
}

local Monetization = {}

Monetization.Passes = {
	{ Key = "DoubleCash", Id = 0, Name = "2x Cash", Icon = "💵", Icon3D = "CashStack", Desc = "Double cash from capsules and fruit sales!", Price = 399, Color = "39D353" },
	{ Key = "DoubleLuck", Id = 0, Name = "2x Luck", Icon = "🍀", Icon3D = "Clover", Desc = "x2 mutation chance on every fruit (odds in the seed shop).", Price = 499, Color = "2ED3B7", Restricted = true },
	{ Key = "VIP", Id = 0, Name = "VIP", Icon = "👑", Icon3D = "Crown", Desc = "Gold [VIP] chat tag + future VIP perks.", Price = 349, Color = "FFC21A" },
	{ Key = "ExtraPlants", Id = 0, Name = "+2 Plant Slots", Icon = "🌳", Icon3D = "Sapling", Desc = "Grow 2 more plants in your garden.", Price = 249, Color = "5BE36B" },
	{ Key = "Strength", Id = 0, Name = "+50% Damage", Icon = "💪", Icon3D = "Fist", Desc = "Your fruit powers hit 50% harder.", Price = 299, Color = "FF5A3C" },
	{ Key = "Speed", Id = 0, Name = "+25% Speed", Icon = "⚡", Icon3D = "WingedBoot", Desc = "Walk and sprint 25% faster.", Price = 149, Color = "3FC8FF" },
	{ Key = "BattleSlot2", Id = 0, Name = "Battle Slot 2", Icon = "⚔️", Desc = "Carry a 2nd fruit you can swap to mid-battle.", Price = 249, Color = "FF7A4D" },
	{ Key = "BattleSlot3", Id = 0, Name = "Battle Slot 3", Icon = "⚔️", Desc = "Carry a 3rd fruit you can swap to mid-battle.", Price = 349, Color = "C04DFF" },
	{ Key = "Teleport", Id = 0, Name = "Zone Teleport", Icon = "🌀", Desc = "Teleport to any zone whose boss you've beaten (Teleport button at the top).", Price = 199, Color = "3FA7FF" },
	{ Key = "PetSlot3", Id = 0, Name = "+1 Pet Slot", Icon = "🐾", Desc = "Equip a 3rd pet at the same time.", Price = 199, Color = "FF9A3D" },
	{ Key = "OfflineBoost", Id = 0, Name = "+12h Offline", Icon = "🌙", Icon3D = "Moon", Desc = "Capsules earn 12 more hours while away.", Price = 149, Color = "8C5CFF" },
} :: { Pass }

Monetization.Products = {
	{ Key = "Starter", Id = 0, Name = "Starter Pack", Icon = "🎁", Price = 49, Color = "FF4FA3", Kind = "Starter", Restricted = true, OneTime = true },
	{ Key = "CashS", Id = 0, Name = "Pile of Cash", Icon = "💵", Price = 29, Color = "39D353", Kind = "Cash", Minutes = 10, MinCash = 1000, Restricted = true },
	{ Key = "CashM", Id = 0, Name = "Bag of Cash", Icon = "💰", Price = 79, Color = "39D353", Kind = "Cash", Minutes = 30, MinCash = 5000, Restricted = true },
	{ Key = "CashL", Id = 0, Name = "Chest of Cash", Icon = "🧰", Price = 199, Color = "39D353", Kind = "Cash", Minutes = 120, MinCash = 25000, Restricted = true },
	{ Key = "CashXL", Id = 0, Name = "Vault of Cash", Icon = "🏦", Price = 449, Color = "39D353", Kind = "Cash", Minutes = 360, MinCash = 100000, Restricted = true },
	-- pet tokens buy eggs (random pets), so they're restricted like cash packs
	{ Key = "TokensS", Id = 0, Name = "Paw Pouch", Icon = "🐾", Price = 49, Color = "FF9A3D", Kind = "Tokens", Amount = 100, Restricted = true },
	{ Key = "TokensM", Id = 0, Name = "Paw Sack", Icon = "🐾", Price = 129, Color = "FF9A3D", Kind = "Tokens", Amount = 300, Restricted = true },
	{ Key = "TokensL", Id = 0, Name = "Paw Crate", Icon = "🐾", Price = 349, Color = "FF9A3D", Kind = "Tokens", Amount = 1000, Restricted = true },
	-- +50 pet storage, buy as many times as you like
	{ Key = "PetStorage", Id = 0, Name = "+50 Pet Storage", Icon = "🎒", Price = 99, Color = "C49A6C", Kind = "PetStorage" },
} :: { Product }

-- Starter Pack contents (one purchase per player).
Monetization.Starter = {
	Cash = 10000,
	Seeds = { Frost = 1, Volt = 1, Magnet = 1 },
	WasPrice = 199, -- shown crossed out
}

-- Free gift: claimable every GiftSeconds, worth GiftMinutes of income (at least GiftMin).
Monetization.GiftSeconds = 15 * 60
Monetization.GiftMinutes = 3
Monetization.GiftMin = 250

-- Codes typed into the store's Codes box: code (lowercase) -> reward. Added before launch.
Monetization.Codes = {} :: { [string]: { Cash: number?, Tokens: number? } }

Monetization.DoubleCashMultiplier = 2
Monetization.LuckMultiplier = 2
Monetization.StrengthMultiplier = 1.5
Monetization.SpeedMultiplier = 1.25
Monetization.ExtraPlants = 2

function Monetization.Pass(key: string): Pass?
	for _, pass in Monetization.Passes do
		if pass.Key == key then
			return pass
		end
	end
	return nil
end

function Monetization.Product(key: string): Product?
	for _, product in Monetization.Products do
		if product.Key == key then
			return product
		end
	end
	return nil
end

-- Cash a pack gives right now for a player earning `rate` cash/sec.
function Monetization.PackCash(product: Product, rate: number): number
	return math.floor(math.max(product.MinCash or 0, rate * 60 * (product.Minutes or 0)))
end

function Monetization.GiftCash(rate: number): number
	return math.floor(math.max(Monetization.GiftMin, rate * 60 * Monetization.GiftMinutes))
end

return Monetization
