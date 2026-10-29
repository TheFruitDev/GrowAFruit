--!strict
-- Playtime Gifts: 8 rewards that unlock after you've played this long in one session
-- (the clock and the claims reset when you rejoin). Claimed from the Gifts window (top right).
-- Cash is in "kills" of your newest zone (like quest rewards), so gifts stay worth it at every
-- stage. Free rewards only, no Robux, so no paid-random-item rules apply.

export type Gift = {
	Minutes: number,
	Name: string,
	Icon: string,
	Reward: { Kills: number?, Seed: boolean?, BossSeed: number?, PotionMinutes: number? },
	Rainbow: boolean?,
}

local Gifts = {}

Gifts.List = {
	{ Minutes = 2, Name = "Small Cash", Icon = "\u{1F4B5}", Reward = { Kills = 15 } },
	{ Minutes = 5, Name = "Seed", Icon = "\u{1F331}", Reward = { Seed = true } },
	{ Minutes = 10, Name = "Cash Pile", Icon = "\u{1F4B0}", Reward = { Kills = 40 } },
	{ Minutes = 15, Name = "2x Cash 10m", Icon = "\u{1F9EA}", Reward = { PotionMinutes = 10 } },
	{ Minutes = 20, Name = "Rare Seed", Icon = "\u{1F31F}", Reward = { BossSeed = 1 } },
	{ Minutes = 30, Name = "Big Cash", Icon = "\u{1F3E6}", Reward = { Kills = 100 } },
	{ Minutes = 45, Name = "2x Cash 20m", Icon = "\u{1F9EA}", Reward = { PotionMinutes = 20 } },
	{ Minutes = 60, Name = "MEGA GIFT", Icon = "\u{1F381}", Reward = { Kills = 200, BossSeed = 1, PotionMinutes = 15 }, Rainbow = true },
} :: { Gift }

return Gifts
