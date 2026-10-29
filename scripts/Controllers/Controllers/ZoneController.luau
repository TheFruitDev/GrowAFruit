--!strict
-- Tracks which biome zone the local player is walking through (Config.World), shows an
-- "entering" banner the first time per visit, and tweens the lighting mood for that zone.
-- Also sets the local player attribute "CombatArea" (true in zones, private stage arenas and
-- at the training dummies) which swaps the seed hotbar for the move bar.
-- Purely cosmetic and client-side; the server decides anything that matters.

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local World = require(ReplicatedStorage.Shared.Config.World)
local Trials = require(ReplicatedStorage.Shared.Config.Trials)
local Zones = require(ReplicatedStorage.Shared.Config.Zones)
local Enemies = require(ReplicatedStorage.Shared.Config.Enemies)
local Net = require(ReplicatedStorage.Shared.Net)
local Format = require(ReplicatedStorage.Shared.Util.Format)
local UIKit = require(script.Parent.Parent.ClientModules.UIKit)
local Poses = require(script.Parent.Parent.ClientModules.Poses)
local HUDController = require(script.Parent.HUDController)

local ZoneController = {}

local player = Players.LocalPlayer
local current: any = -1 -- zone id, or "id:banner" in a trial
local tint: ColorCorrectionEffect
local TWEEN = TweenInfo.new(2.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

function ZoneController.Current(): number
	return math.max(current, 0)
end

-- Day/night: one full day every DAY_SECONDS, shared by everyone (server clock). Daytime takes
-- DAY_SHARE of the cycle so nights are short. Zone 8 (space) is always night.
local DAY_SECONDS = 1200
local DAY_SHARE = 0.7
local NIGHT_AMBIENT = Color3.fromRGB(95, 100, 140)
local DAY_AMBIENT = Color3.fromRGB(150, 150, 150)
local fixedClock: number? = nil

local function cycleClock(): number
	local phase = (Workspace:GetServerTimeNow() % DAY_SECONDS) / DAY_SECONDS
	if phase < DAY_SHARE then
		return 6 + 12 * (phase / DAY_SHARE) -- 6:00 -> 18:00
	end
	return (18 + 12 * ((phase - DAY_SHARE) / (1 - DAY_SHARE))) % 24 -- 18:00 -> 6:00
end

local function updateSky()
	local clock = fixedClock or cycleClock()
	Lighting.ClockTime = clock
	-- brighter fill light at night so fights stay readable
	local daylight = math.clamp(math.sin((clock - 6) / 12 * math.pi), 0, 1)
	Lighting.OutdoorAmbient = NIGHT_AMBIENT:Lerp(DAY_AMBIENT, daylight)
end

local function applyMood(mood: any)
	fixedClock = mood.FixedClock and mood.Clock or nil
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		TweenService:Create(atmosphere, TWEEN, {
			Density = mood.Density,
			Haze = mood.Haze,
			Color = Color3.fromHex(mood.Air),
		}):Play()
	end
	TweenService:Create(tint, TWEEN, { TintColor = Color3.fromHex(mood.Tint) }):Play()
end

-- banner = a different name to show (trial instances use their zone's mood with the trial's name)
local function setZone(id: number, banner: string?)
	local key = banner and `{id}:{banner}` or id
	if key == current then
		return
	end
	local first = current == -1
	current = key
	local zone = World.Zones[id]
	applyMood(zone and zone.Mood or World.PlazaMood)
	if zone and not first then
		HUDController.Banner(banner or zone.Name, zone.Color)
	end
end

function ZoneController.Init()
	tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "ZoneTint"
	tint.Parent = Lighting
end

local function onZoneEntered(zoneId: number, unlocked: boolean, recommended: string)
	local previous = Zones.Get(zoneId - 1)
	local bossDef = previous and Enemies.Get(previous.Boss)
	-- only the "locked zone" warning (no recommended-rarity toast on every entry)
	if not unlocked and bossDef then
		HUDController.Toast(`\u{26A0} You haven't beaten the {bossDef.DisplayName} yet. Everything here will hunt you!`, Color3.fromHex("FF4D4D"))
	end
end

local function onBossDefeated(zoneId: number, bossName: string, cash: number, firstClear: boolean, seeds: string)
	Poses.Named(Players.LocalPlayer.Character, "Victory")
	-- rewards pop up as toasts (like pet tokens), no window
	local lines = { if firstClear then `\u{1F451} {bossName} defeated!` else `{bossName} defeated!`, `\u{1F4B5} +{Format.Cash(cash)}` }
	if seeds ~= "" then
		table.insert(lines, `\u{1F331} {seeds}`)
	end
	local nextZone = World.Zones[zoneId + 1]
	if firstClear and nextZone then
		table.insert(lines, `\u{1F513} {nextZone.Name} is safer now: its enemies won't hunt you on sight.`)
	end
	if firstClear then
		table.insert(lines, "\u{1F4E6} +1 fruit storage slot!")
	end
	for _, line in lines do
		HUDController.Toast(line, UIKit.Colors.Gold)
	end
end

function ZoneController.Start()
	game:GetService("RunService").Heartbeat:Connect(updateSky)
	Net.Listen("ZoneEntered", onZoneEntered)
	Net.Listen("BossDefeated", onBossDefeated)
	task.spawn(function()
		while true do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local position = root.Position
				local zone = World.ZoneAt(position)
				local trialZone = player:GetAttribute("TrialZone") -- inside a trial instance (TrialService)
				if trialZone and zone == 0 then
					setZone(trialZone, player:GetAttribute("TrialName"))
				else
					setZone(zone)
				end
				local training = (position - World.TrainingArea.Center).Magnitude < World.TrainingArea.Radius
				local arena = position.X > 2500 and not Trials.InStartArea(position) -- private arenas / trial arenas (trial start areas are safe)
				player:SetAttribute("CombatArea", zone > 0 or training or arena)
			end
			task.wait(0.5)
		end
	end)
end

return ZoneController
