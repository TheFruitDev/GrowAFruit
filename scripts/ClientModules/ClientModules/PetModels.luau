--!strict
-- Collectible voxel creatures, each with its own anatomy and silhouette.
-- Front -Z, up +Y. Body-centered origin. All geometry scales with s.
-- Saved IDs are deliberately retained even when a creature's display name changes.
local PetModels = {}
local V = Vector3.new
local C = CFrame.new
local WHITE = Color3.fromHex("FFF2DB")
local INK = Color3.fromHex("241F30")
local function pale(c: Color3): Color3 return c:Lerp(WHITE, 0.6) end
local function dark(c: Color3): Color3 return c:Lerp(INK, 0.32) end

-- A small sculpting kit: only blocks and wedges, with optional whole-part rotations.
local function kit(m: Model, s: number, c: Color3)
	local function b(name: string, x: number, y: number, z: number, px: number, py: number, pz: number, color: Color3?, rx: number?, ry: number?, rz: number?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = V(x, y, z) * s
		p.CFrame = C(V(px, py, pz) * s) * CFrame.Angles(rx or 0, ry or 0, rz or 0)
		p.Color = color or c
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = m
		return p
	end
	-- A face is mounted to the head, so it follows the actual head proportions.
	local function eyes(head: BasePart, spread: number, y: number, z: number, color: Color3?)
		local eyeColor = color or (head.Color.R + head.Color.G + head.Color.B < 1.1 and WHITE or INK)
		for _, side in (spread == 0 and { 0 } or { -1, 1 }) do
			local p = b("Eye", 0.13, 0.18, 0.06, 0, 0, 0, eyeColor)
			p.CFrame = head.CFrame * C(side * spread * s, y * s, z * s)
		end
	end
	local function gem(x: number, y: number, z: number, h: number, color: Color3)
		b("Crystal", 0.25, h, 0.25, x, y, z, color)
		b("CrystalTip", 0.13, 0.15, 0.13, x, y + h / 2 + 0.06, z, color)
	end
	local function star(x: number, y: number, z: number, color: Color3)
		b("Star", 0.14, 0.46, 0.16, x, y, z, color)
		b("StarArms", 0.42, 0.14, 0.18, x, y, z, color)
	end
	return b, eyes, gem, star
end

-- Feather fans and stepped membranes are broad silhouettes, not surface ornament.
local function featherWings(m: Model, s: number, c: Color3, a: Color3, y: number, span: number)
	local b = kit(m, s, c)
	for _, side in { -1, 1 } do
		b("WingShoulder", 0.58, 0.3, 0.7, side * 0.66, y, 0.05, c, 0, 0, side * 0.3)
		b("FeatherWingBase", span + 0.5, 0.47, 0.44, side * (0.82 + span / 3), y + 0.1, 0.4, c)
		for i = 0, 2 do
			b("FlightFeather", 0.31, 0.82 - i * 0.1, 0.2, side * (0.83 + i * span / 3), y + 0.22 + i * 0.13, 0.25 + i * 0.13, i == 2 and a or c, -0.18, 0, -side * 0.3)
		end
	end
end
local function membraneWings(m: Model, s: number, c: Color3, a: Color3, y: number, width: number, height: number)
	local b = kit(m, s, c)
	for _, side in { -1, 1 } do
		b("WingArm", 0.18, height + 0.28, 0.2, side * 0.67, y + height / 2, 0.25, c, -0.12, 0, -side * 0.16)
		for i = 0, 2 do
			local h = height * (1 - i * 0.19)
			b("WingMembrane", width / 3 + 0.035, h, 0.14, side * (0.82 + i * width / 3), y + height - h / 2, 0.38 + i * 0.09, a)
		end
		b("WingSpar", width + 0.2, 0.14, 0.18, side * (0.67 + width / 2), y + height + 0.02, 0.46, c, 0, -side * 0.12, 0)
	end
end

type Builder = (Model, number, Color3, Color3) -> BasePart
local BUILDERS: { [string]: Builder } = {}

-- DESERT: a low shell, cactus kitty, curled scorpion, fennec, griffin and water drake.
BUILDERS.Sandling = function(m, s, c, a)
	local b, eyes = kit(m, s, c)
	local body = b("Body", 1.4, 0.65, 1.65, 0, 0, 0, a)
	b("Shell", 1.55, 0.48, 1.52, 0, 0.37, 0.05, c)
	b("ShellTop", 1.0, 0.25, 1.08, 0, 0.72, 0.1, c)
	local head = b("Head", 0.68, 0.48, 0.65, 0, -0.04, -1.02, pale(c))
	eyes(head, 0.19, 0.05, -0.35)
	for _, side in { -1, 1 } do for _, z in { -0.52, 0.6 } do
		b("FlipperFoot", 0.42, 0.25, 0.52, side * 0.69, -0.38, z, pale(c), 0, side * 0.18, 0)
	end end
	b("Tail", 0.2, 0.18, 0.42, 0, -0.12, 0.98, pale(c))
	return body
end
BUILDERS.CactusCat = function(m, s, c, a)
	local b, eyes = kit(m, s, c)
	local body = b("Body", 0.92, 0.95, 1.15, 0, 0, 0.05)
	local head = b("Head", 1.15, 0.85, 0.85, 0, 0.57, -0.42)
	eyes(head, 0.27, 0.05, -0.45)
	b("Muzzle", 0.4, 0.2, 0.1, 0, 0.38, -0.9, pale(c))
	b("Nose", 0.13, 0.08, 0.08, 0, 0.43, -0.99, INK)
	for _, side in { -1, 1 } do
		b("Ear", 0.32, 0.38, 0.3, side * 0.38, 1.14, -0.35)
		b("InnerEar", 0.15, 0.18, 0.06, side * 0.38, 1.16, -0.53, a)
		for _, z in { -0.35, 0.4 } do b("Paw", 0.28, 0.32, 0.32, side * 0.3, -0.59, z, a) end
		b("CactusArm", 0.34, 0.2, 0.25, side * 0.58, 0.12, 0.24, a)
		b("CactusArmTip", 0.2, 0.45, 0.25, side * 0.7, 0.31, 0.24, a)
	end
	b("Tail", 0.22, 0.22, 0.58, 0, 0.12, 0.8)
	b("TailUp", 0.22, 0.54, 0.22, 0, 0.38, 1.03)
	b("Flower", 0.44, 0.14, 0.44, 0, 1.05, -0.34, Color3.fromHex("FF9BB6"))
	b("FlowerCenter", 0.16, 0.12, 0.16, 0, 1.17, -0.34, Color3.fromHex("FFE18B"))
	return body
end
BUILDERS.DuneHopper = function(m, s, c, a)
	local b, eyes = kit(m, s, c)
	local body = b("Body", 0.9, 0.4, 1.2, 0, 0, 0)
	local head = b("Head", 0.76, 0.36, 0.46, 0, 0.02, -0.73)
	eyes(head, 0.2, 0.08, -0.26)
	for _, side in { -1, 1 } do
		for i = 0, 2 do b("Leg", 0.55, 0.13, 0.2, side * 0.61, -0.22, -0.25 + i * 0.36, a, 0, side * (i - 1) * 0.25, 0) end
		b("PincerArm", 0.2, 0.17, 0.62, side * 0.49, 0.02, -0.85, a, 0, side * 0.38, 0)
		for _, x in { 0.55, 0.83 } do b("Claw", 0.16, 0.3, 0.46, side * x, 0.06, -1.27, c) end
		b("ClawJoint", 0.4, 0.26, 0.22, side * 0.69, 0.05, -1.03, c)
	end
	b("TailBase", 0.3, 0.3, 0.6, 0, 0.06, 0.79, a)
	b("TailRise", 0.26, 0.78, 0.26, 0, 0.5, 1.02, a)
	b("TailCurl", 0.24, 0.24, 0.62, 0, 0.94, 0.8, a)
	b("Stinger", 0.22, 0.32, 0.24, 0, 0.77, 0.52, c)
	return body
end
BUILDERS.MirageFox = function(m, s, c, a)
	local b, eyes = kit(m, s, c)
	local body = b("Body", 0.84, 0.7, 1.4, 0, 0, 0.08)
	local head = b("Head", 0.94, 0.72, 0.74, 0, 0.45, -0.64)
	eyes(head, 0.24, 0.05, -0.4)
	b("Snout", 0.5, 0.27, 0.42, 0, 0.24, -1.13, a)
	b("Nose", 0.18, 0.12, 0.09, 0, 0.32, -1.38, INK)
	for _, side in { -1, 1 } do
		b("FennecEar", 0.34, 0.9, 0.27, side * 0.37, 1.17, -0.52, c, 0, 0, -side * 0.16)
		b("InnerEar", 0.16, 0.58, 0.06, side * 0.4, 1.19, -0.69, a, 0, 0, -side * 0.16)
		for _, z in { -0.44, 0.58 } do b("Leg", 0.22, 0.52, 0.28, side * 0.28, -0.52, z, a) end
	end
	b("Tail", 0.52, 0.5, 0.88, 0.2, 0.08, 1.05, c, -0.22, 0.25, 0)
	b("TailTip", 0.46, 0.42, 0.4, 0.35, 0.23, 1.62, a, -0.22, 0.25, 0)
	return body
end
BUILDERS.Sunbird = function(m, s, c, a)
	local b, eyes = kit(m, s, c)
	local body = b("Body", 0.92, 0.76, 1.45, 0, 0, 0.12)
	b("EagleChest", 0.82, 0.95, 0.7, 0, 0.35, -0.52, pale(c))
	local head = b("Head", 0.7, 0.6, 0.62, 0, 0.91, -0.71, pale(c))
	eyes(head, 0.19, 0.06, -0.34)
	b("Beak", 0.26, 0.2, 0.36, 0, 0.79, -1.15, a)
	b("BeakHook", 0.2, 0.2, 0.16, 0, 0.67, -1.29, a)
	for _, side in { -1, 1 } do
		b("EagleLeg", 0.18, 0.5, 0.2, side * 0.29, -0.52, -0.43, a)
		b("TalonFoot", 0.3, 0.15, 0.42, side * 0.29, -0.8, -0.54, a)
		b("LionHaunch", 0.36, 0.56, 0.48, side * 0.37, -0.37, 0.65)
		b("HindPaw", 0.32, 0.2, 0.4, side * 0.37, -0.75, 0.64)
	end
	featherWings(m, s, c, a, 0.45, 1.25)
	b("LionTail", 0.14, 0.14, 0.76, 0, 0.07, 1.1)
	b("TailTuft", 0.3, 0.3, 0.3, 0, 0.08, 1.59, a)
	return body
end
BUILDERS.OasisDragon = function(m, s, c, a)
	local b, eyes = kit(m, s, c)
	local body = b("Body", 0.8, 0.68, 1.65, 0, 0, 0)
	b("Neck", 0.5, 0.65, 0.52, 0, 0.43, -0.78)
	local head = b("Head", 0.76, 0.5, 0.7, 0, 0.79, -1.0)
	eyes(head, 0.21, 0.05, -0.38)
	b("LongSnout", 0.56, 0.3, 0.62, 0, 0.64, -1.47, pale(c))
	for _, side in { -1, 1 } do
		b("GillFrill", 0.18, 0.78, 0.6, side * 0.48, 0.71, -0.73, a, 0, 0, -side * 0.3)
		for _, z in { -0.52, 0.58 } do
			b("Leg", 0.32, 0.48, 0.34, side * 0.42, -0.37, z)
			b("WebFoot", 0.43, 0.16, 0.49, side * 0.47, -0.66, z - 0.08, a)
		end
	end
	for i = 0, 2 do b("DorsalFin", 0.14, 0.34 - i * 0.06, 0.3, 0, 0.47, -0.15 + i * 0.48, a) end
	b("Tail", 0.42, 0.35, 0.72, 0, 0, 1.06)
	b("TailTip", 0.26, 0.24, 0.55, 0, 0.02, 1.62)
	b("TailFluke", 0.8, 0.16, 0.44, 0, 0.04, 1.95, a)
	return body
end

-- FROST: long-eared hare, penguin, horned ram, yeti, antlered kirin, two-legged wyvern.
BUILDERS.Snowpuff = function(m, s, c, a)
	local b, eyes = kit(m, s, c)
	local body = b("Body", 0.94, 0.9, 1.14, 0, 0, 0.13)
	local head = b("Head", 0.82, 0.76, 0.7, 0, 0.49, -0.5)
	eyes(head, 0.22, 0.03, -0.38)
	b("Nose", 0.16, 0.1, 0.08, 0, 0.36, -0.92, a)
	for _, side in { -1, 1 } do
		b("LongEar", 0.25, 0.92, 0.23, side * 0.25, 1.29, -0.43, c, 0.1, 0, -side * 0.12)
		b("EarLining", 0.11, 0.62, 0.05, side * 0.28, 1.3, -0.58, a, 0.1, 0, -side * 0.12)
		b("HindHaunch", 0.42, 0.6, 0.62, side * 0.43, -0.25, 0.46)
		b("LongHindFoot", 0.35, 0.2, 0.78, side * 0.43, -0.62, 0.24, a)
		b("FrontPaw", 0.2, 0.4, 0.25, side * 0.25, -0.47, -0.36)
	end
	b("CottonTail", 0.4, 0.4, 0.38, 0, 0, 0.88)
	return body
end
BUILDERS.FrostCat = function(m, s, c, a)
	local b, eyes = kit(m, s, c)
	local body = b("Body", 0.98, 1.15, 0.84, 0, 0, 0)
	b("WhiteBelly", 0.68, 0.77, 0.1, 0, -0.12, -0.46, WHITE)
	local head = b("Head", 0.79, 0.64, 0.73, 0, 0.78, -0.06)
	b("FacePatch", 0.58, 0.4, 0.08, 0, 0.7, -0.47, WHITE)
	eyes(head, 0.2, -0.03, -0.48, INK)
	b("Beak", 0.25, 0.15, 0.3, 0, 0.57, -0.61, Color3.fromHex("FFCB6B"))
	for _, side in { -1, 1 } do
		b("Flipper", 0.2, 0.82, 0.35, side * 0.6, -0.05, 0, a, 0, 0, side * 0.3)
		b("Foot", 0.38, 0.18, 0.48, side * 0.29, -0.69, -0.17, Color3.fromHex("FFCB6B"))
	end
	b("Scarf", 0.91, 0.16, 0.86, 0, 0.44, -0.04, a)
	b("ScarfEnd", 0.19, 0.39, 0.08, 0.3, 0.2, -0.55, a)
	return body
end
BUILDERS.IceBeetle = function(m, s, c, a)
	local b, eyes = kit(m, s, c)
	local body = b("Body", 1.04, 0.83, 1.46, 0, 0, 0.16, pale(c))
	b("WoolBack", 0.86, 0.23, 1.16, 0, 0.48, 0.18, pale(c))
	local head = b("Head", 0.74, 0.66, 0.65, 0, 0.28, -0.78)
	eyes(head, 0.2, 0.03, -0.36)
	b("Muzzle", 0.5, 0.22, 0.25, 0, 0.03, -1.18, a)
	for _, side in { -1, 1 } do
		b("HornUp", 0.29, 0.58, 0.28, side * 0.53, 0.64, -0.58, a)
		b("HornCurl", 0.3, 0.24, 0.65, side * 0.53, 0.98, -0.77, a)
		b("HornTip", 0.22, 0.34, 0.22, side * 0.53, 0.72, -1.06, pale(c))
		for _, z in { -0.34, 0.68 } do
			b("Leg", 0.26, 0.44, 0.3, side * 0.36, -0.55, z, c)
			b("Hoof", 0.28, 0.18, 0.32, side * 0.36, -0.84, z, a)
		end
	end
	return body
end
BUILDERS.PolarPup = function(m, s, c, a)
	local b, eyes = kit(m, s, c)
	local body = b("Body", 1.12, 1.0, 0.8, 0, 0, 0)
	b("Shoulders", 1.5, 0.42, 0.77, 0, 0.43, 0)
	local head = b("Head", 0.79, 0.72, 0.69, 0, 0.92, -0.05)
	b("FaceMask", 0.64, 0.43, 0.1, 0, 0.87, -0.42, a)
	eyes(head, 0.18, 0.03, -0.49, INK)
	b("Nose", 0.17, 0.11, 0.11, 0, 0.79, -0.51, pale(c))
	for _, side in { -1, 1 } do
		b("LongArm", 0.34, 0.86, 0.39, side * 0.76, -0.04, -0.02, c, 0, 0, side * 0.12)
		b("MittenHand", 0.37, 0.3, 0.43, side * 0.82, -0.61, -0.05, a)
		b("Leg", 0.34, 0.39, 0.38, side * 0.3, -0.67, 0.02)
		b("BigFoot", 0.4, 0.2, 0.65, side * 0.3, -0.94, -0.1, a)
	end
	b("Forelock", 0.27, 0.2, 0.43, 0.12, 1.34, -0.02)
	return body
end
BUILDERS.AuroraOwl = function(m, s, c, a)
	local b, eyes = kit(m, s, c)
	local body = b("Body", 0.72, 0.7, 1.26, 0, 0, 0.15)
	b("Chest", 0.56, 0.93, 0.52, 0, 0.37, -0.47)
	local head = b("Head", 0.57, 0.49, 0.72, 0, 0.97, -0.73)
	eyes(head, 0.16, 0.05, -0.39)
	b("Muzzle", 0.43, 0.26, 0.35, 0, 0.8, -1.16, pale(c))
	for _, side in { -1, 1 } do
		b("Antler", 0.13, 0.64, 0.13, side * 0.23, 1.51, -0.51, a, -0.18, 0, -side * 0.15)
		b("AntlerBranch", 0.33, 0.12, 0.13, side * 0.35, 1.58, -0.48, a)
		b("AntlerTip", 0.11, 0.24, 0.12, side * 0.47, 1.75, -0.48, a)
		b("Ear", 0.2, 0.16, 0.35, side * 0.35, 1.15, -0.55, c)
		for _, z in { -0.3, 0.6 } do
			b("Leg", 0.17, 0.63, 0.2, side * 0.25, -0.59, z, c)
			b("Hoof", 0.22, 0.18, 0.27, side * 0.25, -0.99, z, a)
		end
	end
	for i = 0, 2 do b("Mane", 0.18, 0.35, 0.3, 0, 0.77 - i * 0.24, -0.2 + i * 0.22, a) end
	b("Tail", 0.25, 0.3, 0.78, 0, 0.14, 1.07, a, -0.2, 0, 0)
	return body
end
BUILDERS.GlacierDragon = function(m, s, c, a)
	local b, eyes = kit(m, s, c)
	local body = b("Body", 0.78, 0.87, 1.1, 0, 0, 0.05)
	b("Neck", 0.46, 0.8, 0.44, 0, 0.58, -0.42, c, -0.25, 0, 0)
	local head = b("Head", 0.76, 0.48, 0.65, 0, 1.03, -0.65)
	eyes(head, 0.21, 0.02, -0.36)
	b("Snout", 0.54, 0.26, 0.56, 0, 0.89, -1.15, pale(c))
	for _, side in { -1, 1 } do
		b("Horn", 0.17, 0.4, 0.18, side * 0.26, 1.46, -0.46, a, -0.28, 0, 0)
		b("Haunch", 0.36, 0.5, 0.55, side * 0.38, -0.37, 0.36)
		b("Shin", 0.22, 0.37, 0.22, side * 0.41, -0.74, 0.43)
		b("Foot", 0.3, 0.17, 0.51, side * 0.41, -1.0, 0.29, a)
	end
	membraneWings(m, s, c, a, 0.24, 1.22, 1.13)
	b("LongTail", 0.34, 0.3, 0.8, 0, -0.1, 0.95, c, -0.14, 0, 0)
	b("TailTip", 0.19, 0.21, 0.69, 0, 0.02, 1.6, a, -0.18, 0, 0)
	return body
end

-- CRYSTAL: heavy golem, spiral snail, tiny fairy, six-legged basilisk, hippogriff, upright dragon.
BUILDERS.Shardling = function(m, s, c, a)
	local b, eyes, gem = kit(m, s, c)
	local body = b("Body", 0.95, 0.9, 0.69, 0, 0, 0)
	local head = b("Head", 0.78, 0.6, 0.65, 0, 0.8, -0.04)
	eyes(head, 0.2, 0, -0.36)
	for _, side in { -1, 1 } do
		b("BoulderShoulder", 0.47, 0.47, 0.62, side * 0.7, 0.37, 0)
		b("RockFist", 0.42, 0.52, 0.46, side * 0.76, -0.13, -0.05, a)
		b("Leg", 0.36, 0.35, 0.4, side * 0.29, -0.59, 0)
		b("HeavyFoot", 0.43, 0.23, 0.56, side * 0.3, -0.87, -0.09, a)
	end
	gem(0, 1.27, 0, 0.27, a)
	b("ChestGem", 0.3, 0.36, 0.1, 0, 0.05, -0.4, a)
	return body
end
BUILDERS.GemCat = function(m, s, c, a)
	local b, eyes = kit(m, s, c)
	local body = b("Body", 0.84, 0.28, 1.75, 0, -0.24, 0.02, pale(c))
	b("Shell", 0.95, 1.18, 0.98, 0, 0.44, 0.31)
	-- A raised square spiral on both sides of the shell.
	for _, side in { -1, 1 } do
		b("SpiralTop", 0.09, 0.13, 0.71, side * 0.52, 0.83, 0.31, a)
		b("SpiralBack", 0.09, 0.7, 0.13, side * 0.52, 0.55, 0.63, a)
		b("SpiralBottom", 0.09, 0.13, 0.55, side * 0.52, 0.23, 0.39, a)
		b("SpiralInner", 0.09, 0.38, 0.13, side * 0.52, 0.36, 0.17, a)
		b("EyeStalk", 0.14, 0.5, 0.14, side * 0.23, 0.17, -0.74, pale(c))
		local eye = b("EyePod", 0.24, 0.24, 0.24, side * 0.23, 0.48, -0.74, pale(c))
		eyes(eye, 0, 0, -0.15)
	end
	b("Smile", 0.2, 0.06, 0.06, 0, -0.2, -0.9, INK)
	return body
end
BUILDERS.PrismMoth = function(m, s, c, a)
	local b, eyes, _, star = kit(m, s, c)
	local body = b("Body", 0.42, 0.57, 0.33, 0, 0, 0)
	b("Dress", 0.72, 0.33, 0.56, 0, -0.35, 0, a)
	local head = b("Head", 0.65, 0.6, 0.56, 0, 0.62, -0.03, pale(c))
	eyes(head, 0.16, 0.02, -0.31)
	b("HairCap", 0.71, 0.2, 0.61, 0, 0.96, -0.01, a)
	for _, side in { -1, 1 } do
		b("PointedEar", 0.22, 0.13, 0.15, side * 0.4, 0.62, 0, pale(c))
		b("Arm", 0.16, 0.48, 0.18, side * 0.34, 0.08, 0, pale(c), 0, 0, -side * 0.35)
		b("Leg", 0.14, 0.35, 0.17, side * 0.18, -0.68, 0, pale(c))
		b("UpperWing", 0.72, 0.72, 0.14, side * 0.59, 0.47, 0.27, c, 0, 0, -side * 0.4)
		b("LowerWing", 0.49, 0.46, 0.16, side * 0.48, -0.06, 0.27, a, 0, 0, side * 0.3)
	end
	b("Wand", 0.09, 0.66, 0.09, -0.52, 0.12, -0.1, a)
	star(-0.52, 0.64, -0.1, WHITE)
	return body
end
BUILDERS.GeodeFox = function(m, s, c, a)
	local b, eyes, gem = kit(m, s, c)
	local body = b("Body", 0.9, 0.5, 1.65, 0, 0, 0)
	local head = b("Head", 0.78, 0.47, 0.72, 0, 0.15, -0.99)
	eyes(head, 0.21, 0.05, -0.39)
	b("Muzzle", 0.61, 0.25, 0.44, 0, 0, -1.43, pale(c))
	for _, side in { -1, 1 } do
		for i = 0, 2 do
			b("BentLeg", 0.42, 0.2, 0.26, side * 0.57, -0.22, -0.5 + i * 0.57, c, 0, side * 0.2, 0)
			b("Foot", 0.23, 0.28, 0.3, side * 0.76, -0.43, -0.5 + i * 0.57, a)
		end
		b("HeadHorn", 0.16, 0.34, 0.17, side * 0.25, 0.53, -0.74, a)
	end
	b("StoneArmor", 0.82, 0.18, 1.2, 0, 0.34, 0.11, Color3.fromHex("777080"))
	for i = 0, 2 do gem(0, 0.55, -0.28 + i * 0.46, 0.29, a) end
	b("Tail", 0.45, 0.32, 0.69, 0, 0, 1.08)
	b("TailTip", 0.22, 0.2, 0.62, 0, 0.05, 1.67, a)
	return body
end
BUILDERS.CrystalHawk = function(m, s, c, a)
	local b, eyes, gem = kit(m, s, c)
	local body = b("Body", 0.83, 0.78, 1.36, 0, 0, 0.16)
	b("HorseNeck", 0.52, 0.8, 0.49, 0, 0.54, -0.43)
	local head = b("EagleHead", 0.64, 0.53, 0.58, 0, 1.05, -0.63, pale(c))
	eyes(head, 0.17, 0.05, -0.32)
	b("Beak", 0.26, 0.18, 0.4, 0, 0.94, -1.06, a)
	b("Hook", 0.19, 0.2, 0.16, 0, 0.82, -1.2, a)
	for _, side in { -1, 1 } do
		b("Foreleg", 0.18, 0.61, 0.22, side * 0.27, -0.65, -0.32, pale(c))
		b("Talon", 0.29, 0.17, 0.45, side * 0.27, -1.04, -0.45, a)
		b("HorseHaunch", 0.33, 0.5, 0.49, side * 0.31, -0.36, 0.65)
		b("Hindleg", 0.18, 0.43, 0.22, side * 0.32, -0.79, 0.68)
		b("Hoof", 0.24, 0.17, 0.3, side * 0.32, -1.08, 0.62, a)
	end
	featherWings(m, s, c, a, 0.54, 1.0)
	gem(0, 1.43, -0.42, 0.2, a)
	b("HorseTail", 0.23, 0.74, 0.26, 0, -0.18, 1.0, a, -0.3, 0, 0)
	return body
end
BUILDERS.AmethystDragon = function(m, s, c, a)
	local b, eyes, gem = kit(m, s, c)
	local body = b("Body", 0.98, 1.05, 0.91, 0, 0, 0.15)
	b("Belly", 0.59, 0.74, 0.1, 0, -0.02, -0.35, pale(a))
	b("Neck", 0.52, 0.91, 0.48, 0, 0.7, -0.19)
	local head = b("Head", 0.93, 0.65, 0.79, 0, 1.28, -0.48)
	eyes(head, 0.27, 0.05, -0.43)
	b("LongSnout", 0.74, 0.33, 0.66, 0, 1.08, -1.03)
	b("LowerJaw", 0.66, 0.13, 0.63, 0, 0.87, -1.02, pale(a))
	for _, side in { -1, 1 } do
		b("Horn", 0.2, 0.4, 0.2, side * 0.31, 1.8, -0.25, pale(a))
		b("Arm", 0.25, 0.58, 0.28, side * 0.62, 0.24, -0.26, c, -0.3, 0, -side * 0.15)
		b("Hand", 0.28, 0.19, 0.35, side * 0.67, -0.09, -0.4, pale(a))
		b("Haunch", 0.43, 0.58, 0.53, side * 0.45, -0.38, 0.24)
		b("Leg", 0.29, 0.39, 0.32, side * 0.45, -0.77, 0.12)
		b("Foot", 0.36, 0.19, 0.6, side * 0.45, -1.04, -0.05, pale(a))
	end
	membraneWings(m, s, c, a, 0.58, 0.96, 1.02)
	b("TailBase", 0.48, 0.43, 0.8, 0, -0.17, 0.94)
	b("TailTip", 0.28, 0.27, 0.72, 0, -0.04, 1.6, a, -0.2, 0, 0)
	gem(0, 0.66, 0.57, 0.25, a)
	return body
end

-- COSMIC: star sprite, flying serpent, lunar moth, manta, true phoenix, void leviathan.
BUILDERS.Stardust = function(m, s, c, a)
	local b, eyes, _, star = kit(m, s, c)
	local body = b("Body", 0.7, 0.62, 0.48, 0, 0, 0)
	local head = b("Head", 0.7, 0.57, 0.52, 0, 0.55, -0.05)
	eyes(head, 0.18, 0.01, -0.29, WHITE)
	for _, side in { -1, 1 } do
		b("StarArm", 0.5, 0.23, 0.28, side * 0.49, 0.07, 0, a, 0, 0, side * 0.35)
		b("StarFoot", 0.25, 0.5, 0.28, side * 0.24, -0.48, 0, a, 0, 0, side * 0.3)
	end
	star(0, 1.16, -0.02, a)
	b("ChestStar", 0.22, 0.22, 0.08, 0, 0.03, -0.29, a)
	return body
end
BUILDERS.CometCat = function(m, s, c, a)
	local b, eyes = kit(m, s, c)
	local body = b("Body", 0.48, 0.46, 0.92, 0, 0, 0)
	b("Neck", 0.4, 0.58, 0.4, 0, 0.34, -0.5, c, -0.28, 0, 0)
	local head = b("Head", 0.66, 0.45, 0.69, 0, 0.7, -0.77)
	eyes(head, 0.18, 0.04, -0.38, WHITE)
	b("Snout", 0.48, 0.23, 0.4, 0, 0.58, -1.23, pale(a))
	-- Connected, narrowing S-shaped body, followed by a tiny detached comet trail.
	b("CoilOne", 0.44, 0.4, 0.72, 0.18, -0.08, 0.65, c, 0, 0.44, 0)
	b("CoilTwo", 0.33, 0.3, 0.67, 0.39, 0.08, 1.16, a, -0.3, 0.25, 0)
	b("Tail", 0.21, 0.2, 0.66, 0.37, 0.35, 1.67, a, -0.45, -0.26, 0)
	for i = 1, 2 do b("CometTrail", 0.18 / i, 0.18 / i, 0.25, 0.25 - i * 0.06, 0.6 + i * 0.12, 1.98 + i * 0.3, pale(a)) end
	for _, side in { -1, 1 } do
		b("HeadFin", 0.2, 0.42, 0.5, side * 0.38, 0.79, -0.52, a, 0, 0, -side * 0.4)
		b("SideFin", 0.5, 0.13, 0.44, side * 0.43, 0.09, 0.1, a, 0, side * 0.3, side * 0.2)
	end
	return body
end
BUILDERS.MoonMite = function(m, s, c, a)
	local b, eyes = kit(m, s, c)
	local body = b("Body", 0.33, 0.42, 1.12, 0, 0, 0.18, a)
	local head = b("Head", 0.53, 0.46, 0.44, 0, 0.11, -0.55, c)
	eyes(head, 0.14, 0.03, -0.25)
	for _, side in { -1, 1 } do
		b("Antenna", 0.1, 0.4, 0.1, side * 0.19, 0.53, -0.54, a, 0, 0, -side * 0.2)
		b("UpperWing", 0.83, 0.18, 0.94, side * 0.68, 0.17, -0.1, c, 0, -side * 0.22, side * 0.2)
		b("LowerWing", 0.65, 0.16, 0.73, side * 0.57, 0.05, 0.67, pale(c), 0, side * 0.22, side * 0.1)
		b("WingMoon", 0.3, 0.09, 0.33, side * 0.79, 0.4, -0.16, a)
		b("RibbonTail", 0.15, 0.13, 0.92, side * 0.54, -0.03, 1.37, a, 0.15, side * 0.14, 0)
	end
	return body
end
BUILDERS.NebulaFox = function(m, s, c, a)
	local b, eyes, _, star = kit(m, s, c)
	local body = b("Body", 0.88, 0.3, 1.36, 0, 0, 0)
	local head = b("Head", 0.94, 0.29, 0.62, 0, 0.04, -0.64)
	eyes(head, 0.28, 0.03, -0.34, WHITE)
	for _, side in { -1, 1 } do
		b("MantaWingRoot", 0.7, 0.2, 1.11, side * 0.66, 0.02, 0.03, c, 0, side * 0.12, side * 0.12)
		b("MantaWingTip", 0.74, 0.16, 0.62, side * 1.22, 0.18, 0.22, a, 0, side * 0.36, side * 0.26)
		b("CephalicFin", 0.18, 0.17, 0.48, side * 0.44, 0.07, -1.1, a, 0, side * 0.15, 0)
	end
	b("WhipTail", 0.17, 0.15, 1.02, 0, 0, 1.12, a, 0.05, 0, 0)
	star(0, 0.15, 1.83, a)
	return body
end
BUILDERS.StarPhoenix = function(m, s, c, a)
	local b, eyes = kit(m, s, c)
	local body = b("Body", 0.7, 0.82, 1.15, 0, 0, 0.1, c, -0.2, 0, 0)
	b("Breast", 0.53, 0.62, 0.3, 0, 0.2, -0.47, pale(a))
	b("LongNeck", 0.3, 0.86, 0.34, 0, 0.7, -0.43, c, -0.25, 0, 0)
	local head = b("Head", 0.49, 0.46, 0.49, 0, 1.18, -0.65)
	eyes(head, 0.13, 0.04, -0.27)
	b("Beak", 0.21, 0.16, 0.4, 0, 1.09, -1.04, a)
	for i = 0, 2 do b("FlameCrest", 0.13, 0.35 + i * 0.08, 0.2, 0, 1.52, -0.55 + i * 0.17, a, -0.3, 0, 0) end
	-- Long individual primaries make a bird silhouette rather than a square with tabs.
	for _, side in { -1, 1 } do
		b("WingUpperArm", 0.72, 0.24, 0.55, side * 0.57, 0.44, 0.03, c, 0, 0, side * 0.36)
		b("FlameWingBase", 1.2, 0.55, 0.4, side * 1.05, 0.65, 0.4, c)
		for i = 0, 3 do
			b("FlameFeather", 0.27, 1.05 - i * 0.12, 0.2, side * (0.78 + i * 0.25), 0.7 + i * 0.15, 0.24 + i * 0.12, i % 2 == 0 and a or pale(c), -0.2, 0, -side * 0.38)
		end
		b("Leg", 0.14, 0.42, 0.16, side * 0.22, -0.58, 0.03, a)
		b("Talon", 0.23, 0.12, 0.36, side * 0.22, -0.85, -0.07, a)
	end
	for i = -1, 1 do
		b("LongTailPlume", 0.22, 0.15, 1.65 - math.abs(i) * 0.3, i * 0.29, -0.17 - math.abs(i) * 0.04, 1.3, i == 0 and a or pale(c), 0.15, i * 0.21, 0)
		b("TailFlame", 0.27, 0.22, 0.38, i * 0.46, -0.31, 2.0 - math.abs(i) * 0.2, a, 0.15, i * 0.21, 0)
	end
	return body
end
BUILDERS.VoidDragon = function(m, s, c, a)
	local b, eyes = kit(m, s, c)
	local body = b("Body", 0.8, 0.65, 1.44, 0, 0, 0)
	local head = b("Head", 0.91, 0.6, 0.89, 0, 0.21, -0.99)
	eyes(head, 0.26, 0.05, -0.48, WHITE)
	b("LongJaw", 0.73, 0.3, 0.61, 0, 0.03, -1.58, dark(a))
	b("LowerJaw", 0.64, 0.12, 0.54, 0, -0.2, -1.55, pale(a))
	for _, side in { -1, 1 } do
		b("CrownHorn", 0.18, 0.62, 0.23, side * 0.31, 0.79, -0.71, a, -0.35, 0, -side * 0.2)
		b("CheekFin", 0.23, 0.67, 0.55, side * 0.57, 0.23, -0.68, a, 0.2, 0, -side * 0.35)
		b("Flipper", 0.72, 0.19, 0.65, side * 0.68, -0.09, -0.03, a, 0, side * 0.3, side * 0.22)
		b("TailFluke", 0.66, 0.14, 0.48, side * 0.3, 0.03, 2.0, a, 0, side * 0.28, 0)
	end
	b("TailBase", 0.57, 0.45, 0.79, 0, -0.03, 1.02)
	b("TailTip", 0.34, 0.27, 0.65, 0, 0.02, 1.62)
	for i = 0, 2 do b("DorsalSpine", 0.17, 0.38 - i * 0.05, 0.36, 0, 0.43 - i * 0.05, -0.1 + i * 0.55, a) end
	return body
end

function PetModels.HasCustom(id: string): boolean return BUILDERS[id] ~= nil end
function PetModels.Build(pet: any, scale: number?): Model
	local s = scale or 1
	local m = Instance.new("Model")
	m.Name = pet.Name
	local c, a = Color3.fromHex(pet.Color), Color3.fromHex(pet.Accent)
	local builder = BUILDERS[pet.Id] or BUILDERS.Sandling
	local body = builder(m, s, c, a)
	body.Name = "Body"
	m.PrimaryPart = body
	if pet.Rarity == "Legendary" or pet.Rarity == "Mythic" then
		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparkle.Color = ColorSequence.new(a)
		sparkle.Size = NumberSequence.new(0.14 * s, 0)
		sparkle.Lifetime = NumberRange.new(0.5, 0.8)
		sparkle.Rate = pet.Rarity == "Mythic" and 3 or 2
		sparkle.SpreadAngle = Vector2.new(180, 180)
		sparkle.Speed = NumberRange.new(0.2, 0.6)
		sparkle.Parent = body
	end
	return m
end

-- Square inventory view: fit every bounding-box corner with a small margin.
-- This lets the phoenix have long feathers and the wyvern have broad wings.
function PetModels.FrameCamera(model: Model, camera: Camera)
	local cf, size = model:GetBoundingBox()
	local target = cf.Position
	local view = CFrame.lookAt(target + V(-0.7, 0.38, -1).Unit, target)
	camera.FieldOfView = 32
	local tan = math.tan(math.rad(camera.FieldOfView / 2))
	local distance = 0
	for _, x in { -1, 1 } do for _, y in { -1, 1 } do for _, z in { -1, 1 } do
		local corner = cf:PointToWorldSpace(size * V(x, y, z) * 0.5)
		local p = view:VectorToObjectSpace(corner - target)
		distance = math.max(distance, math.max(math.abs(p.X), math.abs(p.Y)) * 1.13 / tan + p.Z)
	end end end
	camera.CFrame = CFrame.lookAt(target + V(-0.7, 0.38, -1).Unit * distance, target)
end

return PetModels
