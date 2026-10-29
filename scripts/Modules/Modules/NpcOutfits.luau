--!strict
-- Simple part-built outfits for quest NPCs (QuestService dresses each rig after spawning it).
-- Everything is welded to the rig's body parts, massless and non-colliding, so idle/talk poses
-- move it along. Pieces: hair (short / long / bun), hats, beard, glasses, scarf, belt, tops
-- (apron / vest / robe / coat / overalls), satchel, sleeves and shoes.

local NpcOutfits = {}

local M = Enum.Material
local function hex(h: string): Color3
	return Color3.fromHex(h)
end

export type Outfit = {
	Hair: string?, HairStyle: string?, -- "short" | "long" | "bun"
	Hat: string?, HatColor: string?, HatTrim: string?, -- straw | cap | wizard | beanie | captain | beret | bandana | hood | wrap | flowers | furhat
	Beard: string?, Glasses: boolean?, Scarf: string?, Belt: string?, BowTie: string?,
	Top: string?, TopColor: string?, TopTrim: string?, -- apron | vest | robe | coat | overalls
	Satchel: string?, LongSleeves: boolean?, Shoes: string?,
}

-- One outfit per NPC id (Config/Quests). Anything not listed gets a plain cap.
NpcOutfits.ById = {
	Elder = { Hair = "F2F2F2", HairStyle = "bun", Hat = "flowers", HatColor = "FF8AC8", HatTrim = "FFE066", Glasses = true, Top = "robe", TopColor = "4F8F3F", TopTrim = "E8D18A", Belt = "C9A24A", LongSleeves = true, Shoes = "5C3B22" },
	Smith = { Hat = "bandana", HatColor = "C2453A", Beard = "4A3220", Top = "apron", TopColor = "5C3B22", TopTrim = "C9A24A", Belt = "2B1B12", Shoes = "222222" },
	Curator = { Hair = "6B4423", HairStyle = "short", Hat = "beret", HatColor = "6B3FA0", Glasses = true, Top = "vest", TopColor = "4B2A6B", TopTrim = "FFC21A", BowTie = "C2453A", Belt = "2B1B12", Shoes = "2B1B12" },
	PetKeeper = { Hair = "8C5E3C", HairStyle = "short", Hat = "cap", HatColor = "FF9A3D", HatTrim = "FFFFFF", Top = "overalls", TopColor = "3E7CB1", TopTrim = "FFC21A", Satchel = "C49A6C", Shoes = "4A3220" },
	Witch = { Hair = "2E2A40", HairStyle = "long", Hat = "wizard", HatColor = "2E1F3A", HatTrim = "6BD13A", Top = "robe", TopColor = "4B2A6B", TopTrim = "6BD13A", LongSleeves = true, Satchel = "5C3B22", Shoes = "1E1E1E" },
	Poppy = { Hair = "E8743A", HairStyle = "long", Hat = "straw", HatColor = "E8C77A", HatTrim = "D9483B", Top = "apron", TopColor = "5BA35B", TopTrim = "FFF4D6", Shoes = "8C5E3C" },
	Fern = { Hair = "7A4E2D", HairStyle = "long", Hat = "cap", HatColor = "3E7A2E", Top = "vest", TopColor = "8C5E3C", TopTrim = "C9A24A", Belt = "4A3220", Satchel = "A9784C", Shoes = "4A3220" },
	Sahra = { Hat = "wrap", HatColor = "E0B97A", HatTrim = "D9483B", Scarf = "D9483B", Top = "robe", TopColor = "C99A5B", TopTrim = "D9483B", LongSleeves = true, Shoes = "8C5E3C" },
	Murk = { Hair = "9AA0A6", HairStyle = "short", Hat = "straw", HatColor = "B5A25A", HatTrim = "4F6B3A", Beard = "9AA0A6", Top = "overalls", TopColor = "3F5F6B", TopTrim = "C9A24A", Shoes = "3B2F20" },
	Bjorn = { Hat = "furhat", HatColor = "8C6A4A", HatTrim = "F2EBDD", Beard = "C2652A", Top = "coat", TopColor = "8C2F2F", TopTrim = "F2EBDD", Belt = "3B2A1E", LongSleeves = true, Shoes = "3B2A1E" },
	TrialFire = { Hat = "bandana", HatColor = "FF6A1A", Beard = "1E1E1E", Glasses = true, Top = "apron", TopColor = "2B2626", TopTrim = "FF6A1A", Belt = "1E1E1E", Shoes = "1E1E1E" },
	TrialPrism = { Hair = "D8C2FF", HairStyle = "long", Hat = "wizard", HatColor = "6B3FA0", HatTrim = "9FF3FF", Top = "robe", TopColor = "8C5CFF", TopTrim = "9FF3FF", LongSleeves = true, Shoes = "4C4866" },
	TrialCosmic = { Hair = "F2F2F2", HairStyle = "short", Hat = "hood", HatColor = "3A2E5C", HatTrim = "FF8AD8", Glasses = true, Top = "robe", TopColor = "2E2A40", TopTrim = "FF8AD8", LongSleeves = true, Shoes = "2E2A40" },
	Ignis = { Hat = "bandana", HatColor = "FF6A1A", Beard = "1E1E1E", Glasses = true, Top = "apron", TopColor = "2B2626", TopTrim = "FF6A1A", Belt = "1E1E1E", Shoes = "1E1E1E" },
	Lumi = { Hair = "D8C2FF", HairStyle = "long", Hat = "wizard", HatColor = "6B3FA0", HatTrim = "FFE066", Top = "robe", TopColor = "8C5CFF", TopTrim = "FFE066", LongSleeves = true, Shoes = "4C4866" },
	Gale = { Hair = "3B2A1E", HairStyle = "short", Hat = "captain", HatColor = "1F3A6B", HatTrim = "FFC21A", Top = "coat", TopColor = "2F6FD9", TopTrim = "FFC21A", Belt = "1E1E1E", LongSleeves = true, Shoes = "1E1E1E" },
	Nova = { Hair = "F2F2F2", HairStyle = "short", Hat = "hood", HatColor = "3A2E5C", HatTrim = "FF8AD8", Glasses = true, Top = "robe", TopColor = "2E2A40", TopTrim = "FF8AD8", LongSleeves = true, Shoes = "2E2A40" },
} :: { [string]: Outfit }

local function piece(rig: Model, base: BasePart, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = "Outfit"
	p.Size = size
	p.Color = color
	p.Material = material or M.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CFrame = base.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = base
	weld.Part1 = p
	weld.Parent = p
	p.Parent = rig
	return p
end

local UP = CFrame.Angles(0, 0, math.pi / 2) -- cylinder axis X -> Y (upright)

local function hair(rig: Model, head: BasePart, o: Outfit)
	if not o.Hair then
		return
	end
	local c, s = hex(o.Hair), head.Size
	piece(rig, head, Vector3.new(s.X * 1.06, s.Y * 0.3, s.Z * 1.06), CFrame.new(0, s.Y * 0.4, 0.02), c, M.SmoothPlastic)
	piece(rig, head, Vector3.new(s.X * 1.06, s.Y * 0.75, s.Z * 0.22), CFrame.new(0, s.Y * 0.1, s.Z * 0.5), c, M.SmoothPlastic)
	for _, side in { -1, 1 } do
		piece(rig, head, Vector3.new(s.X * 0.14, s.Y * 0.5, s.Z * 0.8), CFrame.new(side * s.X * 0.5, s.Y * 0.18, s.Z * 0.08), c, M.SmoothPlastic)
	end
	if o.HairStyle == "long" then
		piece(rig, head, Vector3.new(s.X * 1.08, s.Y * 1.1, s.Z * 0.24), CFrame.new(0, -s.Y * 0.35, s.Z * 0.52), c, M.SmoothPlastic)
	elseif o.HairStyle == "bun" then
		piece(rig, head, Vector3.one * s.X * 0.62, CFrame.new(0, s.Y * 0.55, s.Z * 0.42), c, M.SmoothPlastic, Enum.PartType.Ball)
	end
end

local function hat(rig: Model, head: BasePart, o: Outfit)
	local kind = o.Hat or "cap"
	local c = hex(o.HatColor or "5BA35B")
	local trim = hex(o.HatTrim or "FFFFFF")
	local s = head.Size
	local top = s.Y / 2
	if kind == "straw" then
		piece(rig, head, Vector3.new(0.14, s.X * 2.3, s.X * 2.3), CFrame.new(0, top + 0.02, 0) * UP, c, M.Fabric, Enum.PartType.Cylinder)
		piece(rig, head, Vector3.new(0.6, s.X * 1.1, s.X * 1.1), CFrame.new(0, top + 0.32, 0) * UP, c, M.Fabric, Enum.PartType.Cylinder)
		piece(rig, head, Vector3.new(0.2, s.X * 1.13, s.X * 1.13), CFrame.new(0, top + 0.15, 0) * UP, trim, M.Fabric, Enum.PartType.Cylinder)
	elseif kind == "cap" then
		piece(rig, head, Vector3.new(s.X * 1.14, 0.4, s.Z * 1.14), CFrame.new(0, top + 0.08, 0), c, M.Fabric) -- wider than the hair (no flush faces)
		piece(rig, head, Vector3.new(s.X * 0.9, 0.1, 0.7), CFrame.new(0, top - 0.06, -s.Z * 0.75), c, M.Fabric)
		piece(rig, head, Vector3.one * 0.22, CFrame.new(0, top + 0.32, 0), trim, M.Fabric, Enum.PartType.Ball)
	elseif kind == "wizard" then
		piece(rig, head, Vector3.new(0.14, s.X * 2, s.X * 2), CFrame.new(0, top + 0.02, 0) * UP, c, M.Fabric, Enum.PartType.Cylinder)
		for i = 0, 4 do
			local d = s.X * (1.05 - i * 0.19)
			piece(rig, head, Vector3.new(0.48, d, d), CFrame.new(0.05 * i, top + 0.3 + i * 0.42, 0.06 * i) * CFrame.Angles(0.05 * i, 0, 0) * UP, c, M.Fabric, Enum.PartType.Cylinder)
		end
		piece(rig, head, Vector3.new(0.2, s.X * 1.08, s.X * 1.08), CFrame.new(0, top + 0.18, 0) * UP, trim, M.Fabric, Enum.PartType.Cylinder)
		local star = piece(rig, head, Vector3.one * 0.32, CFrame.new(0.25, top + 2.3, 0.35), trim, M.Neon, Enum.PartType.Ball)
		star.Name = "Star"
	elseif kind == "beanie" or kind == "furhat" then
		piece(rig, head, Vector3.new(kind == "furhat" and 0.75 or 0.55, s.X * 1.15, s.X * 1.15), CFrame.new(0, top + 0.15, 0) * UP, c, M.Fabric, Enum.PartType.Cylinder)
		piece(rig, head, Vector3.new(0.28, s.X * 1.2, s.X * 1.2), CFrame.new(0, top - 0.08, 0) * UP, trim, M.Fabric, Enum.PartType.Cylinder)
	elseif kind == "captain" then
		piece(rig, head, Vector3.new(0.45, s.X * 1.08, s.X * 1.08), CFrame.new(0, top + 0.12, 0) * UP, c, M.Fabric, Enum.PartType.Cylinder)
		piece(rig, head, Vector3.new(0.14, s.X * 1.35, s.X * 1.35), CFrame.new(0, top + 0.4, 0) * UP, c, M.Fabric, Enum.PartType.Cylinder)
		piece(rig, head, Vector3.new(s.X * 0.85, 0.08, 0.5), CFrame.new(0, top - 0.06, -s.Z * 0.66) * CFrame.Angles(math.rad(12), 0, 0), hex("1E1E1E"), M.SmoothPlastic)
		piece(rig, head, Vector3.new(0.4, 0.3, 0.06), CFrame.new(0, top + 0.18, -s.Z * 0.55), trim, M.Metal)
		piece(rig, head, Vector3.new(0.1, s.X * 1.1, s.X * 1.1), CFrame.new(0, top + 0.02, 0) * UP, trim, M.SmoothPlastic, Enum.PartType.Cylinder)
	elseif kind == "beret" then
		piece(rig, head, Vector3.new(0.3, s.X * 1.3, s.X * 1.3), CFrame.new(0.12, top + 0.06, 0) * CFrame.Angles(0, 0, math.rad(-10)) * UP, c, M.Fabric, Enum.PartType.Cylinder)
		piece(rig, head, Vector3.one * 0.16, CFrame.new(0.15, top + 0.25, 0), c, M.Fabric, Enum.PartType.Ball)
	elseif kind == "bandana" then
		piece(rig, head, Vector3.new(s.X * 1.08, s.Y * 0.36, s.Z * 1.08), CFrame.new(0, top - 0.12, 0), c, M.Fabric)
		piece(rig, head, Vector3.new(0.35, 0.3, 0.3), CFrame.new(0, top - 0.2, s.Z * 0.6), c, M.Fabric)
		piece(rig, head, Vector3.new(0.18, 0.5, 0.18), CFrame.new(0.1, top - 0.5, s.Z * 0.62) * CFrame.Angles(0, 0, 0.3), c, M.Fabric)
	elseif kind == "hood" then
		piece(rig, head, Vector3.new(s.X * 1.18, s.Y * 0.25, s.Z * 1.15), CFrame.new(0, top + 0.05, 0.05), c, M.Fabric)
		piece(rig, head, Vector3.new(s.X * 1.18, s.Y * 1.05, s.Z * 0.2), CFrame.new(0, -0.02, s.Z * 0.6), c, M.Fabric)
		for _, side in { -1, 1 } do
			piece(rig, head, Vector3.new(s.X * 0.12, s.Y * 1.05, s.Z * 1.1), CFrame.new(side * s.X * 0.58, -0.02, 0.05), c, M.Fabric)
		end
		piece(rig, head, Vector3.new(s.X * 1.2, 0.12, 0.14), CFrame.new(0, top - 0.02, -s.Z * 0.55), trim, M.Neon)
	elseif kind == "wrap" then
		piece(rig, head, Vector3.new(s.X * 1.14, s.Y * 0.55, s.Z * 1.14), CFrame.new(0, top - 0.02, 0.03), c, M.Fabric)
		piece(rig, head, Vector3.new(s.X * 1.16, 0.18, s.Z * 1.16), CFrame.new(0, top - 0.28, 0.03), trim, M.Fabric)
		piece(rig, head, Vector3.new(s.X * 1.0, s.Y * 0.9, 0.2), CFrame.new(0, -0.15, s.Z * 0.58), c, M.Fabric)
	elseif kind == "flowers" then
		for i = 1, 7 do
			local a = i / 7 * math.pi * 2
			piece(rig, head, Vector3.one * 0.32, CFrame.new(math.cos(a) * s.X * 0.48, top + 0.05, math.sin(a) * s.Z * 0.48), i % 2 == 0 and trim or c, M.SmoothPlastic, Enum.PartType.Ball)
		end
		piece(rig, head, Vector3.new(0.12, s.X * 1.05, s.X * 1.05), CFrame.new(0, top - 0.02, 0) * UP, hex("4F8F3F"), M.Grass, Enum.PartType.Cylinder)
	end
end

local function face(rig: Model, head: BasePart, o: Outfit)
	local s = head.Size
	if o.Beard then
		local c = hex(o.Beard)
		piece(rig, head, Vector3.new(s.X * 0.8, s.Y * 0.42, 0.28), CFrame.new(0, -s.Y * 0.36, -s.Z * 0.5), c, M.Fabric)
		piece(rig, head, Vector3.new(s.X * 0.5, 0.14, 0.12), CFrame.new(0, -s.Y * 0.1, -s.Z * 0.52), c, M.Fabric)
	end
	if o.Glasses then
		local frame = hex("2B1B12")
		for _, side in { -1, 1 } do
			local lens = piece(rig, head, Vector3.new(0.06, 0.32, 0.32), CFrame.new(side * 0.22, s.Y * 0.08, -s.Z * 0.52) * CFrame.Angles(0, math.pi / 2, 0), hex("BFE8FF"), M.Glass, Enum.PartType.Cylinder)
			lens.Transparency = 0.4
		end
		piece(rig, head, Vector3.new(0.18, 0.05, 0.05), CFrame.new(0, s.Y * 0.1, -s.Z * 0.53), frame, M.Metal)
	end
end

local function body(rig: Model, o: Outfit)
	local upper = rig:FindFirstChild("UpperTorso") :: BasePart?
	local lower = rig:FindFirstChild("LowerTorso") :: BasePart?
	if not upper or not lower then
		return
	end
	local u, l = upper.Size, lower.Size
	local c = hex(o.TopColor or "8C5E3C")
	local trim = hex(o.TopTrim or "FFFFFF")
	local top = o.Top
	if top == "apron" then
		piece(rig, upper, Vector3.new(u.X * 0.62, u.Y * 0.8, 0.08), CFrame.new(0, -u.Y * 0.1, -u.Z * 0.53), c, M.Fabric)
		piece(rig, lower, Vector3.new(u.X * 0.7, 2.1, 0.08), CFrame.new(0, -0.9, -l.Z * 0.56), c, M.Fabric)
		piece(rig, upper, Vector3.new(0.14, 0.4, u.Z * 1.02), CFrame.new(0, u.Y * 0.45, 0), c, M.Fabric)
		piece(rig, upper, Vector3.new(u.X * 0.3, 0.3, 0.06), CFrame.new(0, -u.Y * 0.15, -u.Z * 0.57), trim, M.Fabric) -- pocket
	elseif top == "vest" then
		for _, side in { -1, 1 } do
			piece(rig, upper, Vector3.new(u.X * 0.3, u.Y * 0.95, 0.08), CFrame.new(side * u.X * 0.32, 0, -u.Z * 0.53), c, M.Fabric)
			piece(rig, upper, Vector3.new(0.08, u.Y * 0.97, 0.08), CFrame.new(side * u.X * 0.17, 0, -u.Z * 0.56), trim, M.SmoothPlastic)
		end
		piece(rig, upper, Vector3.new(u.X * 1.02, u.Y * 0.95, 0.08), CFrame.new(0, 0, u.Z * 0.53), c, M.Fabric)
	elseif top == "robe" or top == "coat" then
		local length = top == "robe" and 2.3 or 1.3
		piece(rig, lower, Vector3.new(l.X * 1.08, length, l.Z * 1.15), CFrame.new(0, -length / 2 + 0.15, 0), c, M.Fabric)
		piece(rig, lower, Vector3.new(l.X * 1.1, 0.2, l.Z * 1.17), CFrame.new(0, -length + 0.25, 0), trim, M.Fabric)
		piece(rig, upper, Vector3.new(0.18, u.Y * 0.95, 0.06), CFrame.new(0, 0, -u.Z * 0.53), trim, M.Fabric)
		piece(rig, upper, Vector3.new(u.X * 0.9, 0.3, u.Z * 1.1), CFrame.new(0, u.Y * 0.42, 0), trim, M.Fabric) -- collar
	elseif top == "overalls" then
		piece(rig, upper, Vector3.new(u.X * 0.55, u.Y * 0.5, 0.08), CFrame.new(0, -u.Y * 0.22, -u.Z * 0.53), c, M.Fabric)
		for _, side in { -1, 1 } do
			piece(rig, upper, Vector3.new(0.18, u.Y * 1.0, u.Z * 1.08), CFrame.new(side * u.X * 0.22, 0, 0), c, M.Fabric)
			piece(rig, upper, Vector3.one * 0.14, CFrame.new(side * u.X * 0.22, u.Y * 0.04, -u.Z * 0.56), trim, M.Metal, Enum.PartType.Ball)
		end
		for _, name in { "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg" } do
			local leg = rig:FindFirstChild(name) :: BasePart?
			if leg then
				leg.Color = c
			end
		end
	end
	if o.Belt then
		piece(rig, lower, Vector3.new(l.X * 1.06, 0.3, l.Z * 1.08), CFrame.new(0, 0.02, 0), hex(o.Belt), M.Fabric)
		piece(rig, lower, Vector3.new(0.34, 0.3, 0.06), CFrame.new(0, 0.02, -l.Z * 0.56 - (o.Top == "apron" and 0.08 or 0)), hex("FFC21A"), M.Metal) -- sits on the apron when there is one
	end
	if o.Scarf then
		piece(rig, upper, Vector3.new(u.X * 0.8, 0.36, u.Z * 1.15), CFrame.new(0, u.Y * 0.46, 0), hex(o.Scarf), M.Fabric)
		piece(rig, upper, Vector3.new(0.3, 0.8, 0.1), CFrame.new(u.X * 0.2, u.Y * 0.15, -u.Z * 0.58), hex(o.Scarf), M.Fabric)
	end
	if o.BowTie then
		for _, side in { -1, 1 } do
			piece(rig, upper, Vector3.new(0.26, 0.22, 0.08), CFrame.new(side * 0.15, u.Y * 0.38, -u.Z * 0.58) * CFrame.Angles(0, 0, side * 0.3), hex(o.BowTie), M.Fabric)
		end
	end
	if o.Satchel then
		piece(rig, upper, Vector3.new(0.16, u.Y * 1.25, 0.08), CFrame.new(0, 0, -u.Z * 0.56) * CFrame.Angles(0, 0, math.rad(35)), hex("4A3220"), M.Fabric)
		piece(rig, lower, Vector3.new(0.4, 0.75, 0.75), CFrame.new(l.X * 0.6, -0.25, 0), hex(o.Satchel), M.Fabric)
	end
end

-- Dress a freshly spawned R15 rig. skin/shirt are the NPC's body colors (sleeves use the shirt).
function NpcOutfits.Dress(rig: Model, npcId: string, skin: Color3, shirt: Color3)
	local o = NpcOutfits.ById[npcId] or { Hat = "cap" }
	local head = rig:FindFirstChild("Head") :: BasePart?
	-- short sleeves in the shirt color (skin on the forearms) unless long sleeves
	for _, side in { "Left", "Right" } do
		local upperArm = rig:FindFirstChild(side .. "UpperArm") :: BasePart?
		local lowerArm = rig:FindFirstChild(side .. "LowerArm") :: BasePart?
		local hand = rig:FindFirstChild(side .. "Hand") :: BasePart?
		local foot = rig:FindFirstChild(side .. "Foot") :: BasePart?
		if upperArm then
			upperArm.Color = shirt
		end
		if lowerArm then
			lowerArm.Color = o.LongSleeves and shirt or skin
		end
		if hand then
			hand.Color = skin
		end
		if foot and o.Shoes then
			foot.Color = hex(o.Shoes)
		end
	end
	if head then
		hair(rig, head, o)
		hat(rig, head, o)
		face(rig, head, o)
	end
	body(rig, o)
end

return NpcOutfits
