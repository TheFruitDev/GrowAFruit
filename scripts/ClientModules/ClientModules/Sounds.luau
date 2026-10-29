--!strict
-- Combat sound effects (client only). Free Creator Store sounds, checked to load in-game.
-- Each fruit theme picks which sound plays for each event (and at what pitch), so the same
-- move type sounds different per fruit. Swap any id here to change a sound everywhere.

local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Sounds = {}

local IDS: { [string]: number } = {
	Punch = 109316755832781,
	PunchHeavy = 138208560796742,
	Boom = 138533090376585,
	BoomBig = 140278004623742,
	Zap = 106119082753414,
	Thunder = 15110260312,
	Whoosh = 74818885604525,
	Rush = 112621352309978,
	Ice = 80067573243829,
	IceBreak = 77180791455569,
	Magic = 93989620006639,
	MagicSoft = 87633794002285,
	Rock = 9118617342,
	Stomp = 107670829150182,
	Bubble = 109359226723492,
	Laser = 1906350651,
	LaserBig = 117981030107275,
	PowerUp = 3406813517,
	PowerUp2 = 133977339172345,
	Wind = 110536638811166,
	Gust = 224339308,
	Fire = 118217695193917,
	FireBlast = 2741718865,
	Flame = 99265113726181,
	ShockHit = 98753363372264,
	-- UI
	ShopBell = 9125935023, -- shop door bell (Pro Sound Effects)
	Register = 134810204798705, -- cash register ka-ching: buying
	Coins = 607665037, -- coin jingle: selling
}

-- Event -> { sound, pitch } per theme. Events: Swing, Hit, Cast, Impact, Beam, Dash, Big, Buff.
type Set = { [string]: { any } }
local DEFAULT: Set = {
	Swing = { "Whoosh", 1.5 }, Hit = { "Punch", 1 }, Cast = { "Magic", 1 }, Impact = { "Boom", 1.1 },
	Beam = { "Laser", 1 }, Dash = { "Rush", 1.1 }, Big = { "BoomBig", 0.9 }, Buff = { "PowerUp2", 1 },
}
local SETS: { [string]: Set } = {
	Ember = { Cast = { "Fire", 1 }, Impact = { "FireBlast", 1 }, Dash = { "Flame", 1.1 }, Big = { "FireBlast", 0.8 } },
	Magma = { Cast = { "Fire", 0.8 }, Impact = { "FireBlast", 0.85 }, Dash = { "Flame", 0.9 }, Big = { "BoomBig", 0.75 }, Hit = { "PunchHeavy", 0.9 } },
	Stone = { Hit = { "PunchHeavy", 0.85 }, Impact = { "Rock", 0.9 }, Big = { "Stomp", 0.8 }, Cast = { "Rock", 1.2 } },
	Gravity = { Hit = { "PunchHeavy", 0.8 }, Impact = { "Rock", 0.7 }, Big = { "BoomBig", 0.6 }, Cast = { "MagicSoft", 0.6 }, Beam = { "LaserBig", 0.6 } },
	Dune = { Impact = { "Rock", 1.1 }, Big = { "Stomp", 0.9 }, Cast = { "Gust", 1.2 }, Dash = { "Wind", 1 } },
	Breeze = { Swing = { "Wind", 1.4 }, Cast = { "Gust", 1.3 }, Impact = { "Wind", 1 }, Beam = { "Wind", 1.6 }, Dash = { "Wind", 1.2 }, Big = { "Gust", 0.9 } },
	Volt = { Hit = { "ShockHit", 1.2 }, Cast = { "Zap", 1.3 }, Impact = { "Zap", 1 }, Beam = { "Zap", 0.9 }, Dash = { "Zap", 1.5 }, Big = { "Thunder", 1 } },
	Tempest = { Hit = { "ShockHit", 1 }, Cast = { "Gust", 1 }, Impact = { "Thunder", 1.1 }, Beam = { "Zap", 0.8 }, Dash = { "Wind", 0.9 }, Big = { "Thunder", 0.8 } },
	Thunderbird = { Hit = { "ShockHit", 1.1 }, Cast = { "Wind", 1.2 }, Impact = { "Zap", 0.9 }, Beam = { "Thunder", 1.2 }, Dash = { "Gust", 1.1 }, Big = { "Thunder", 0.9 } },
	Frost = { Cast = { "MagicSoft", 1.3 }, Impact = { "Ice", 1 }, Big = { "IceBreak", 0.85 }, Beam = { "Laser", 1.3 } },
	Aurora = { Cast = { "MagicSoft", 1.1 }, Impact = { "Ice", 1.2 }, Big = { "IceBreak", 0.9 }, Beam = { "Laser", 1.2 } },
	Prism = { Cast = { "Magic", 1.3 }, Impact = { "IceBreak", 1.4 }, Big = { "IceBreak", 1 }, Beam = { "Laser", 1.4 } },
	Gem = { Cast = { "Magic", 1.2 }, Impact = { "IceBreak", 1.25 }, Big = { "BoomBig", 1.1 }, Beam = { "LaserBig", 1.3 } },
	Bubble = { Hit = { "Bubble", 1.2 }, Cast = { "Bubble", 1 }, Impact = { "Bubble", 0.8 }, Big = { "Bubble", 0.6 } },
	-- 3rd/4th entries = a second sound layered on top (bubbly pop + a real impact thud)
	Syrup = { Hit = { "Bubble", 0.7, "Punch", 0.85 }, Cast = { "Bubble", 0.6 }, Impact = { "Bubble", 0.5, "Rock", 0.75 }, Big = { "Stomp", 0.9, "Bubble", 0.45 } },
	Venom = { Hit = { "Bubble", 0.9 }, Cast = { "Bubble", 0.7 }, Impact = { "Bubble", 0.55 }, Big = { "BoomBig", 0.8 } },
	Sprout = { Swing = { "Whoosh", 1.7 }, Cast = { "MagicSoft", 1.2 }, Impact = { "Rock", 1.3 } },
	Bramble = { Swing = { "Whoosh", 1.6 }, Cast = { "MagicSoft", 0.9 }, Impact = { "Rock", 1.2 }, Big = { "Stomp", 1 } },
	Magnet = { Hit = { "PunchHeavy", 1.1 }, Cast = { "Zap", 0.7 }, Impact = { "Rock", 1.1 }, Big = { "BoomBig", 0.9 } },
	Echo = { Cast = { "MagicSoft", 0.8 }, Impact = { "Boom", 0.7 }, Beam = { "LaserBig", 0.7 }, Big = { "BoomBig", 0.7 } },
	Rift = { Cast = { "MagicSoft", 0.7 }, Impact = { "Magic", 0.6 }, Beam = { "LaserBig", 0.8 }, Big = { "BoomBig", 0.65 }, Dash = { "MagicSoft", 1.1 } },
	Cosmic = { Cast = { "Magic", 0.8 }, Impact = { "Magic", 0.7 }, Beam = { "LaserBig", 0.9 }, Big = { "BoomBig", 0.55 }, Dash = { "MagicSoft", 1.3 }, Buff = { "PowerUp", 0.8 } },
	Eclipse = { Cast = { "Magic", 1 }, Impact = { "FireBlast", 1.1 }, Beam = { "LaserBig", 1.1 }, Big = { "BoomBig", 0.8 }, Buff = { "PowerUp", 1 } },
}

local cache: { [string]: Sound } = {}

local function template(name: string): Sound?
	local id = IDS[name]
	if not id then
		return nil
	end
	local sound = cache[name]
	if not sound then
		sound = Instance.new("Sound")
		sound.SoundId = `rbxassetid://{id}`
		sound.Parent = SoundService
		cache[name] = sound
	end
	return sound
end

-- Play a named sound at a world position (3D) with a little random pitch so repeats don't drone.
function Sounds.Play(name: string, at: Vector3?, volume: number?, pitch: number?)
	local base = template(name)
	if not base then
		return
	end
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = at or Vector3.zero
	anchor.Parent = Workspace.Terrain
	local s = base:Clone()
	s.Volume = volume or 0.6
	s.PlaybackSpeed = (pitch or 1) * (0.94 + math.random() * 0.12)
	s.RollOffMinDistance = 12
	s.RollOffMaxDistance = 160
	s.Parent = at and anchor or SoundService
	s:Play()
	task.delay(math.min(s.TimeLength > 0 and s.TimeLength / s.PlaybackSpeed or 3, 4) + 0.2, function()
		anchor:Destroy()
		if s.Parent then
			s:Destroy()
		end
	end)
end

-- Flat (non-3D) UI sound: "ShopBell" | "Register" | "Coins".
function Sounds.UI(name: string, volume: number?)
	Sounds.Play(name, nil, volume or 0.5, 1)
end

-- Play the theme's sound for an event ("Swing", "Hit", "Cast", "Impact", "Beam", "Dash", "Big", "Buff").
function Sounds.Event(theme: string?, event: string, at: Vector3?, volume: number?)
	local set = theme and SETS[theme]
	local pick = (set and set[event]) or DEFAULT[event]
	if pick then
		Sounds.Play(pick[1], at, volume, pick[2])
		if pick[3] then
			Sounds.Play(pick[3], at, (volume or 0.6) * 0.85, pick[4] or 1)
		end
	end
end

-- Warm the cache so the first cast isn't silent.
function Sounds.Preload()
	local list = {}
	for name in IDS do
		table.insert(list, template(name) :: any)
	end
	task.spawn(function()
		game:GetService("ContentProvider"):PreloadAsync(list)
	end)
end

return Sounds
