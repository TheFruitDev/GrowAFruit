--!strict
-- Layout of the open world: one winding path leaving the spawn plaza (heading -Z) through
-- consecutive biome zones. Used by the world generator (ServerStorage.Tools.WorldGen) and by
-- gameplay/UI (which zone is the player in?). Change numbers here, then rebuild with WorldGen.

local World = {}

World.StartZ = 845 -- plaza front wall (path starts here and heads toward -Z)
World.StartX = 371.5 -- center of the plaza's front opening
World.GroundY = 41 -- walking surface height (matches the plaza floor)
World.LeadIn = 60 -- straight section before the path starts winding
World.ZoneLength = 540 -- was 460 (zones grew with the bigger houses, 2026-10-25)
World.PathHalfWidth = 110 -- invisible walls sit here (was 90)
World.Amplitude = 75 -- how far the path winds left/right
World.Wavelength = 240

World.Zones = {
	{ Id = 1, Name = "Verdant Meadows", Color = Color3.fromHex("74DB3F"), Mood = { Clock = 14.5, Density = 0.3, Haze = 0, Air = "C7C7C7", Tint = "FFFFFF" } },
	{ Id = 2, Name = "Sunscorch Desert", Color = Color3.fromHex("F2C14E"), Mood = { Clock = 13, Density = 0.35, Haze = 1.5, Air = "F5D9A0", Tint = "FFF4E0" } },
	{ Id = 3, Name = "Murkmire Swamp", Color = Color3.fromHex("6F8F3A"), Mood = { Clock = 16, Density = 0.5, Haze = 2, Air = "7D8F5A", Tint = "E6F2D6" } },
	{ Id = 4, Name = "Frostbite Tundra", Color = Color3.fromHex("9FE3FF"), Mood = { Clock = 12, Density = 0.4, Haze = 1, Air = "DDEEFF", Tint = "EAF4FF" } },
	{ Id = 5, Name = "Ember Peaks", Color = Color3.fromHex("FF6A1A"), Mood = { Clock = 17.6, Density = 0.45, Haze = 2, Air = "FF8A5A", Tint = "FFE2D0" } },
	{ Id = 6, Name = "Crystal Caverns", Color = Color3.fromHex("B66BFF"), Mood = { Clock = 18.3, Density = 0.4, Haze = 1, Air = "A88BE0", Tint = "F0E4FF" } },
	{ Id = 7, Name = "Skyreach Isles", Color = Color3.fromHex("8FD3FF"), Mood = { Clock = 12, Density = 0.2, Haze = 0, Air = "E8F4FF", Tint = "FFFFFF" } },
	{ Id = 8, Name = "Celestial Expanse", Color = Color3.fromHex("FF8AD8"), Mood = { Clock = 0, FixedClock = true, Density = 0.25, Haze = 0, Air = "4A3A80", Tint = "EDE0FF" } },
}

-- Training dummies in the hub counted as a combat area (move bar instead of the seed hotbar).
-- Retired 2026-10-24 (the dummies are stored under the map): Radius 0 = no training area.
World.TrainingArea = { Center = Vector3.new(322, 41, 900), Radius = 0 }

-- Lighting used on the spawn hub / garden plots (zone 0). Hex colors; ZoneController tweens between these.
World.PlazaMood = { Clock = 14.5, Density = 0.3, Haze = 0, Air = "C7C7C7", Tint = "FFFFFF" }

-- Path centerline X at a given Z.
function World.CenterX(z: number): number
	local distance = World.StartZ - z - World.LeadIn
	if distance <= 0 then
		return World.StartX
	end
	local ramp = math.clamp(distance / 120, 0, 1) -- ease into the first bend
	return World.StartX + World.Amplitude * ramp * math.sin(distance / World.Wavelength)
end

-- Z range of a zone: returns (startZ, endZ) with startZ > endZ (the path runs toward -Z).
function World.ZoneRange(id: number): (number, number)
	local startZ = World.StartZ - World.LeadIn - (id - 1) * World.ZoneLength
	if id == 1 then
		startZ = World.StartZ
	end
	local endZ = World.StartZ - World.LeadIn - id * World.ZoneLength
	return startZ, endZ
end

-- Which zone a world position is in (0 = plaza / not on the path).
function World.ZoneAt(position: Vector3): number
	if position.Z > World.StartZ or math.abs(position.X - World.CenterX(position.Z)) > 400 then
		return 0
	end
	for _, zone in World.Zones do
		local startZ, endZ = World.ZoneRange(zone.Id)
		if position.Z <= startZ and position.Z > endZ then
			return zone.Id
		end
	end
	return 0
end

return World
