--!strict
-- Awakening trials. Each trial has a portal against the wall of its zone (usable once that zone's
-- boss is beaten) that leads into a PERSONAL instance (TrialService builds one per player, far
-- off the map): a safe start area with the trial's keeper NPC + an exit portal, and the trial
-- arena. Talk to the keeper to get the quest, then "I am ready" (needs the trial's fruit absorbed)
-- puts you in the arena. Dying sends you back to the start area. Winning sends you back too; claim
-- from the keeper and the trial's passive works for that fruit forever (data.Trials[id] = true).

local Trials = {}

export type Wave = { [string]: number } -- enemyId -> count
-- Kind "FireWave": every Every-th hit, Chance of a Fire Wave (always in the trial).
-- Kind "CrystalGuard": a hit that would knock you out makes you invulnerable for Seconds instead
-- (you can still attack, move at SlowFactor speed), then Cooldown seconds before it can save you again.
-- Kind "GravityWell": when a hit leaves you at or below Threshold health, enemies within Radius float
-- for Seconds, then crash down taking DamageFraction of their max health; Cooldown seconds between.
export type Passive = { Kind: string, Name: string, Text: string, Every: number?, Chance: number?, Seconds: number?, Cooldown: number?, SlowFactor: number?, Threshold: number?, Radius: number?, DamageFraction: number? }
-- A trial-only move (button + key while the trial runs): Crystallize = invulnerable for Seconds.
export type Move = { Name: string, Key: string, Seconds: number, Cooldown: number }
export type TrialDef = {
	Id: string, Name: string, Zone: number, Fruit: string, Npc: string, Quest: string,
	Color: string, Icon: string, Theme: string, -- Theme: "Fire" | "Crystal" | "Cosmic" (instance look)
	Portal: { At: number, Side: number },
	Mode: string, -- "Waves" (clear every wave) | "Survive" (stay alive SurviveSeconds) | "Obby" (reach the goal; falling = fail)
	Waves: { Wave }?, EnemyScale: number, -- x the zone's enemy scale
	SurviveSeconds: number?, Spawn: { Enemy: string, Start: number, Every: number, Max: number }?,
	Move: Move?,
	Passive: Passive,
}

Trials.List = {
	{
		Id = "Fire", Name = "Trial of Fire", Zone = 5, Fruit = "Ember", Npc = "TrialFire", Quest = "FT1",
		Color = "FF6A1A", Icon = "\u{1F525}", Theme = "Fire", Portal = { At = 0.45, Side = 64 },
		Mode = "Waves", Waves = { { FireImp = 8 }, { FireImp = 12 }, { FireImp = 16 } }, EnemyScale = 0.4,
		-- in the trial every 3rd hit always sends a Fire Wave; the passive (after winning) is 25%
		Passive = { Kind = "FireWave", Name = "Fire Wave", Text = "Every 3rd hit has a 25% chance to send out a burning wave.", Every = 3, Chance = 0.25 },
	},
	{
		-- slow crystal golems that hit very hard, with long clear telegraphs: survive 45 s.
		-- Crystallize (T) makes you invulnerable for 3 s to get through the big hits.
		Id = "Prism", Name = "Trial of Prism", Zone = 6, Fruit = "Prism", Npc = "TrialPrism", Quest = "PT1",
		Color = "B66BFF", Icon = "\u{1F48E}", Theme = "Crystal", Portal = { At = 0.45, Side = -64 },
		Mode = "Survive", SurviveSeconds = 45, EnemyScale = 1,
		Spawn = { Enemy = "PrismGolem", Start = 3, Every = 12, Max = 6 },
		Move = { Name = "Crystallize", Key = "T", Seconds = 3, Cooldown = 10 },
		Passive = { Kind = "CrystalGuard", Name = "Crystal Guard", Text = "A hit that would knock you out turns you to crystal for 12 s instead (2 min cooldown).", Seconds = 12, Cooldown = 120, SlowFactor = 0.7 },
	},
	{
		-- low-gravity planet hopping through space: reach the star on the last planet before your
		-- oxygen runs out, timing the fading planets. Falling off or running out = back to the
		-- start. Fruit moves and hover are off while it runs. (Cosmic drops at 0.4%, so this trial
		-- is meant to be rare and tough.)
		Id = "Cosmic", Name = "Trial of Cosmos", Zone = 8, Fruit = "Cosmic", Npc = "TrialCosmic", Quest = "CT1",
		Color = "FF8AD8", Icon = "\u{1F30C}", Theme = "Cosmic", Portal = { At = 0.45, Side = 64 },
		Mode = "Obby", EnemyScale = 1,
		Passive = { Kind = "GravityWell", Name = "Gravitational Force", Text = "When a hit drops you to 10% health, nearby enemies float for 5 s, then crash down hard (60 s cooldown).", Threshold = 0.1, Radius = 40, Seconds = 5, DamageFraction = 0.25, Cooldown = 60 },
	},
} :: { TrialDef }

Trials.ById = {} :: { [string]: TrialDef }
Trials.ByFruit = {} :: { [string]: TrialDef }
for _, def in Trials.List do
	Trials.ById[def.Id] = def
	Trials.ByFruit[def.Fruit] = def
end

Trials.Countdown = 3 -- seconds before wave 1
-- Harder pass (2026-10-28): heavier gravity = shorter, snappier jumps (the long late gaps need a
-- sprint jump), more and smaller planets, fading planets you must time, and an oxygen timer.
-- Max air distance: ~24 studs sprinting on the level (jump 50 at gravity 90 = ~14 high, ~1.1 s
-- airborne). Bot-measured: walking clears gaps up to ~19 studs, so the last gaps (up to 22)
-- need a sprint jump.
Trials.ObbyGravity = 90 -- workspace gravity (client) while an obby trial runs (normal is 196.2; was 60)
Trials.ObbyJumpPower = 50 -- jump power then
Trials.ObbyPlanets = 18 -- was 16
-- Precision course: forgiving entry, then smaller planets and longer zigzag jumps.
Trials.ObbyCourse = {
	Seed = 10,
	StartRadius = 10,
	GoalRadius = 8,
	RadiusStart = 6,
	RadiusEnd = 3.25,
	RadiusVariation = 0.35,
	GapStart = 12,
	GapEnd = 22, -- the last few jumps need a sprint jump (bot-tested: walking falls short)
	SideStart = 12,
	SideEnd = 18,
	HeightPattern = { 3, 5, -2, 4, -3, 6, 2, -3 },
	WalkSpeed = 16,
	SprintSpeed = 22,
	LandingTolerance = 0.8,
	LandingMaxRiseSpeed = 2,
	CheckInterval = 0.05,
	-- Fading planets: from FadeFrom of the way along, every FadeEvery-th planet loops
	-- solid -> blinking (warning) -> gone (no collision). Each one starts at a different point.
	FadeFrom = 0.35,
	FadeEvery = 3,
	FadeSolid = 2.4,
	FadeWarn = 0.9,
	FadeGone = 1.2,
	OxygenSeconds = 150, -- reach the star before your oxygen runs out
}
Trials.WaveGap = 3 -- seconds between waves
-- Instances: one slot per player, far off the map (X > 2500 also makes the client show the move bar).
Trials.SlotOrigin = Vector3.new(6000, 200, 0)
Trials.SlotSpacing = 500
Trials.MaxSlots = 16
Trials.ArenaRadius = 55
Trials.LeaveAfter = 20 -- seconds away from your instance before it's torn down

-- Is this world position on a trial instance's start platform? (safe: normal hotbar, absorbing)
function Trials.InStartArea(position: Vector3): boolean
	local rel = position - Trials.SlotOrigin
	if rel.X < -Trials.SlotSpacing / 2 or math.abs(rel.Y) > 60 then
		return false
	end
	local slotX = math.round(rel.X / Trials.SlotSpacing) * Trials.SlotSpacing
	return math.abs(rel.X - slotX) < 40 and math.abs(rel.Z) < 40
end

-- The Fire Wave itself (server resolves it like a self-centered AoE move; Effect = CombatFX).
Trials.FireWave = {
	Name = "Fire Wave", Kind = "SelfAoE", Damage = 20, Radius = 16, Knockback = 30,
	Burn = { Dps = 5, Seconds = 3 }, Effect = "FireWave",
}

return Trials
