--!strict
-- Studio-only builder (run from the command bar / MCP, never required at runtime):
--   require(game.ServerScriptService.Modules.TownGen).BuildTown()   -- town square behind the shop
--   require(game.ServerScriptService.Modules.TownGen).BuildCamps()  -- one NPC camp per zone
-- Places invisible "NpcSpot" parts (attribute Npc = id) where QuestService stands each NPC,
-- and a "QuestBoard" model. Layout numbers come from Config.Quests so NPCs and builds agree.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
-- fresh copies (Studio caches requires); the clone sits next to the original for its own requires
local function fresh(module: ModuleScript): any
	local copy = module:Clone()
	copy.Parent = module.Parent
	local result = require(copy)
	copy:Destroy()
	return result
end
local Quests = fresh(Shared.Config.Quests)
local World = fresh(Shared.Config.World)
local Structures = fresh(script.Parent.Structures)

local TownGen = {}

local Y = World.GroundY
local TERRAIN_LIFT = 2 -- see WorldGen: terrain surfaces sit 2 studs above a fill's top

local function ground(pos: Vector3, ignore: { Instance }?): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore or {}
	-- start just above the ground: Crystal Caverns has rock arches over the path
	local hit = workspace:Raycast(pos + Vector3.new(0, 40, 0), Vector3.new(0, -200, 0), params)
	return hit and hit.Position or pos
end

local function spot(parent: Instance, npcId: string, cf: CFrame)
	local p = Instance.new("Part")
	p.Name = "NpcSpot"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(2, 1, 2)
	p.CFrame = cf
	p:SetAttribute("Npc", npcId)
	p.Parent = parent
end

local function facing(pos: Vector3, target: Vector3): CFrame
	return CFrame.lookAt(pos, Vector3.new(target.X, pos.Y, target.Z))
end

local function hex(h: string): Color3
	return Color3.fromHex(h)
end

-- Every town house is different: colors, size, stories, porch, shutters, flower boxes, fences.
-- Pos = house center, Face = direction the door faces, PathX/PathZ = where its walkway leads.
local HOUSES = {
	{ Name = "House", Pos = Vector3.new(178, Y, 1290), Face = Vector3.new(1, 0, 0), PathX = 251, Opts = { Wall = hex("EAD7B2"), Roof = hex("C2453A"), Porch = true, FlowerBoxes = hex("FF6FA0"), Shutters = hex("3E7CB1") } },
	{ Name = "House", Pos = Vector3.new(178, Y, 1370), Face = Vector3.new(1, 0, 0), PathX = 251, Opts = { Wall = hex("A9CDE8"), Roof = hex("4A5A75"), RoofMat = Enum.Material.Slate, Stories = 2, Shutters = hex("FFFFFF"), StoneBase = true, Chimney = false } },
	{ Name = "House", Pos = Vector3.new(176, Y, 1450), Face = Vector3.new(1, 0, 0), PathX = 251, Opts = { Wall = hex("B8E0C2"), Roof = hex("7A4E2D"), RoofMat = Enum.Material.WoodPlanks, Width = 28, Depth = 22, Fence = true } },
	{ Name = "House", Pos = Vector3.new(567, Y, 1290), Face = Vector3.new(-1, 0, 0), PathX = 492, Opts = { Wall = hex("F2C2A0"), Roof = hex("4F8A3A"), Width = 20, Porch = true, FlowerBoxes = hex("FFD23F"), Chimney = false } },
	{ Name = "House", Pos = Vector3.new(565, Y, 1370), Face = Vector3.new(-1, 0, 0), PathX = 492, Opts = { Wall = hex("D8C7EE"), Roof = hex("6B4FA0"), Stories = 2, Porch = true, FlowerBoxes = hex("FF6FA0") } },
	{ Name = "House", Pos = Vector3.new(565, Y, 1450), Face = Vector3.new(-1, 0, 0), PathX = 492, Opts = { Wall = hex("F5E3A0"), Roof = hex("2F8F8A"), StoneBase = true, Shutters = hex("2F8F8A"), Fence = true, Chimney = false } },
	-- back area beside the Hall of Fame (added with the hub expansion)
	{ Name = "House", Pos = Vector3.new(178, Y, 1540), Face = Vector3.new(1, 0, 0), PathX = 251, Opts = { Wall = hex("F7D6E0"), Roof = hex("B5452F"), Stories = 2, FlowerBoxes = hex("FF8A3D"), Shutters = hex("B5452F") } },
	{ Name = "House", Pos = Vector3.new(176, Y, 1620), Face = Vector3.new(1, 0, 0), PathX = 251, Opts = { Wall = hex("C9D6A3"), Roof = hex("5C4B3A"), RoofMat = Enum.Material.WoodPlanks, Width = 28, Porch = true, StoneBase = true } },
	{ Name = "House", Pos = Vector3.new(565, Y, 1540), Face = Vector3.new(-1, 0, 0), PathX = 492, Opts = { Wall = hex("BFE3F2"), Roof = hex("D9483B"), Porch = true, Shutters = hex("FFFFFF"), Fence = true } },
	{ Name = "House", Pos = Vector3.new(567, Y, 1620), Face = Vector3.new(-1, 0, 0), PathX = 492, Opts = { Wall = hex("E8D9B0"), Roof = hex("3E5C8A"), RoofMat = Enum.Material.Slate, Width = 20, Stories = 2, FlowerBoxes = hex("FF6FA0") } },
	{ Name = "ElderHouse", Pos = Vector3.new(288, Y, 1455), Face = Vector3.new(0, 0, -1), PathZ = 1350, Opts = { Wall = hex("D9D2C5"), WallMat = Enum.Material.Cobblestone, Roof = hex("3E6B3A"), RoofMat = Enum.Material.Slate, Width = 30, Depth = 22, Stories = 2, Porch = true, FlowerBoxes = hex("FF8A3D"), Shutters = hex("6B4423") } },
}

local TOWN_SCALE = 1.3 -- town houses + forge are built this much bigger than the base hut
local FORGE_POS = Vector3.new(455, Y, 1455)
local HALL_PLAZA =Vector3.new(371.5, Y, 1548) -- round plaza in front of the Hall of Fame
local HALL_POS = Vector3.new(371.5, Y, 1598) -- hall center; its open front faces the plaza

local function rect(xc: number, zc: number, sx: number, sz: number, material: Enum.Material)
	workspace.Terrain:FillBlock(CFrame.new(xc, Y - 1.5 - TERRAIN_LIFT, zc), Vector3.new(sx, 3, sz), material)
end

-- Paths (all cobblestone; only the plots are dirt): the square links to both side roads, every
-- house door gets a walkway to the nearest road, and the Hall of Fame has its own round plaza on
-- the center road. WorldGen.BuildHub paints the main roads; this adds the town's own pieces.
function TownGen.BuildPaths()
	local c = Quests.TownCenter
	local S = Enum.Material.Cobblestone
	workspace.Terrain:FillCylinder(CFrame.new(c.X, Y - 1.5 - TERRAIN_LIFT, c.Z), 3, 56, S)
	workspace.Terrain:FillCylinder(CFrame.new(HALL_PLAZA.X, Y - 1.5 - TERRAIN_LIFT, HALL_PLAZA.Z), 3, 40, S)
	rect((251 + 320) / 2, c.Z, 320 - 251, 12, S) -- square <-> left road
	rect((424 + 492) / 2, c.Z, 492 - 424, 12, S) -- square <-> right road
	local s = TOWN_SCALE
	for _, house in HOUSES do
		local depth = house.Opts.Depth or 20
		local door = house.Pos + house.Face * (depth / 2 + (house.Opts.Porch and 7 or 0)) * s
		if house.PathX then
			rect((door.X + house.PathX) / 2, door.Z, math.abs(house.PathX - door.X), 8, S)
		else
			rect(door.X, (door.Z + house.PathZ) / 2, 8, math.abs(door.Z - house.PathZ), S)
		end
	end
	local forgeDoorZ = FORGE_POS.Z - 10 * s
	rect(FORGE_POS.X, (forgeDoorZ + c.Z) / 2, 8, forgeDoorZ - c.Z, S)
	-- pave under buildings (and porches) so terrain grass blades don't poke through the floors
	rect(HALL_POS.X, HALL_POS.Z, 70, 42, S)
	rect(FORGE_POS.X, FORGE_POS.Z, 24 * s + 2, 20 * s + 2, S)
	for _, house in HOUSES do
		local porch = house.Opts.Porch and 7 or 0
		local w, d = (house.Opts.Width or 24) * s + 6, ((house.Opts.Depth or 20) + porch) * s + 6 -- margin: long blades lean in
		local mid = house.Pos + house.Face * (porch / 2 * s)
		local alongX = house.Face.X ~= 0
		rect(mid.X, mid.Z, alongX and d or w, alongX and w or d, S)
	end
	-- and under every building as it stands now (they may have been moved/rescaled by hand)
	local town = workspace:FindFirstChild("Hub") and workspace.Hub:FindFirstChild("Town")
	for _, building in town and town:GetChildren() or {} do
		if building:IsA("Model") and (building.Name == "Forge" or building.Name == "HallOfFame") then -- houses: footprint above (keeps their grassy yards)
			local cf, size = building:GetBoundingBox()
			local r = cf - cf.Position
			local sx = math.abs(r.XVector.X) * size.X + math.abs(r.YVector.X) * size.Y + math.abs(r.ZVector.X) * size.Z
			local sz = math.abs(r.XVector.Z) * size.X + math.abs(r.YVector.Z) * size.Y + math.abs(r.ZVector.Z) * size.Z
			rect(cf.X, cf.Z, sx + 4, sz + 4, S)
		end
	end
end

function TownGen.BuildHouses(town: Instance)
	for _, name in { "House", "ElderHouse", "TownHall" } do
		for _, child in town:GetChildren() do
			if child.Name == name then
				child:Destroy()
			end
		end
	end
	for _, house in HOUSES do
		local opts = table.clone(house.Opts)
		opts.Scale = TOWN_SCALE
		local model = Structures.Hut(0, facing(house.Pos, house.Pos + house.Face), house.Name, opts)
		model.Parent = town
	end
end

-- Achievements board: press E to open the achievements window (QuestService adds the prompt).
-- Curator Goldie (Medal Shop) stands behind a gold stall beside it.
function TownGen.BuildAchievementBoard(town: Instance)
	for _, name in { "AchievementBoard", "MedalStall", "HallOfFame" } do
		local old = town:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	for _, s in town:GetChildren() do
		if s.Name == "NpcSpot" and s:GetAttribute("Npc") == "Curator" then
			s:Destroy()
		end
	end
	local boardPos = HALL_PLAZA + Vector3.new(0, 0, 26)
	local board = Structures.Signboard(facing(boardPos, boardPos - Vector3.new(0, 0, 1)), "\u{1F3C5} ACHIEVEMENTS", "Claim Medals for everything you do!", Color3.fromHex("A97CFF"))
	board.Name = "AchievementBoard"
	board.Parent = town
end

-- Stalls with their NPC behind the counter: Elder Bloom's quest stand on the square and Curator
-- Goldie's Medal stall by the achievements board. (Removes the old stalls first.)
function TownGen.BuildStalls(town: Instance)
	-- keep hand-made moves/rotations: rebuild each stand where it stands now (its counter body is
	-- the model's PrimaryPart, built 1.6 studs above the stall's ground CFrame)
	local placed: { [string]: CFrame } = {}
	for _, name in { "QuestStand", "MedalStall" } do
		local old = town:FindFirstChild(name) :: Model?
		if old and old.PrimaryPart then
			placed[name] = old.PrimaryPart.CFrame * CFrame.new(0, -1.6, 0)
		end
	end
	for _, child in town:GetChildren() do
		if (child.Name == "Stall" or child.Name == "MedalStall" or child.Name == "QuestStand")
			or (child.Name == "NpcSpot" and (child:GetAttribute("Npc") == "Elder" or child:GetAttribute("Npc") == "Curator")) then
			child:Destroy()
		end
	end
	local elder = Quests.Npcs.Elder
	local elderPos = elder.Position :: Vector3
	local forward = ((elder.Facing :: Vector3) - elderPos) * Vector3.new(1, 0, 1)
	forward = forward.Unit
	local standPos = Vector3.new(elderPos.X, Y, elderPos.Z) + forward * 2.6
	local stand, elderSpot = Structures.Stall(placed.QuestStand or facing(standPos, standPos + forward), Color3.fromHex("5BA35B"), "QUESTS")
	stand.Name = "QuestStand"
	stand.Parent = town
	spot(town, "Elder", elderSpot)
	local medalPos = HALL_PLAZA + Vector3.new(22, 0, 12)
	local stall, curatorSpot = Structures.Stall(placed.MedalStall or facing(medalPos, medalPos - Vector3.new(0, 0, 1)), Color3.fromHex("FFC21A"), "MEDALS")
	stall.Name = "MedalStall"
	stall.Parent = town
	spot(town, "Curator", curatorSpot)
end

-- Seed shop (Hub.SeedShop, placed by hand): scalloped valance, lanterns, seed sacks, flower pots,
-- a jar shelf, and Poppy the seed seller on a step behind the counter.
function TownGen.DecorateSeedShop()
	local shop = workspace:WaitForChild("Hub"):FindFirstChild("SeedShop") :: Model?
	if not shop then
		return
	end
	local old = shop:FindFirstChild("Decor")
	if old then
		old:Destroy()
	end
	for _, d in shop:GetChildren() do
		if d.Name == "NpcSpot" then
			d:Destroy()
		end
	end
	local folder = Instance.new("Model")
	folder.Name = "Decor"
	local cf = shop:GetPivot() -- front of the counter = local -Z
	-- clear the middle of the counter so Poppy is seen (the center crate + seed tray)
	for _, d in shop:GetChildren() do
		if (d.Name == "Crate" or d.Name == "Seeds") and d:IsA("BasePart") and math.abs(cf:PointToObjectSpace(d.Position).X) < 1 then
			d:Destroy()
		end
	end
	local P = Structures.Part
	local red, white, dark = Color3.fromHex("E8463A"), Color3.fromHex("FFF4DC"), Color3.fromHex("6E4524")
	-- scalloped valance along the awning's front edge
	for i = 0, 15 do
		local ball = P(folder, Vector3.one * 1.7, cf * CFrame.new(-12.8 + i * (25.6 / 15), 15.1, -7.3), i % 2 == 0 and red or white, Enum.Material.Fabric, Enum.PartType.Ball)
		ball.CanCollide = false
	end
	-- lanterns hanging from both poles
	for _, x in { -13, 13 } do
		P(folder, Vector3.new(1.4, 0.25, 1.4), cf * CFrame.new(x, 12.4, -7.4), dark, Enum.Material.Metal)
		local glow = P(folder, Vector3.new(1.1, 1.4, 1.1), cf * CFrame.new(x, 11.5, -7.4), Color3.fromHex("FFE3A3"), Enum.Material.Neon)
		glow.CanCollide = false
		local l = Instance.new("PointLight")
		l.Color = Color3.fromHex("FFD9A0")
		l.Range = 18
		l.Brightness = 1.1
		l.Parent = glow
	end
	-- seed sacks at both ends of the platform
	local sackColors = { "5DBB4A", "FF7A1A", "3D8BFF", "A259FF", "FFC21A", "E8463A" }
	for side = -1, 1, 2 do
		for i = 0, 2 do
			local x = side * 13.2
			local z = -3 + i * 2.2
			P(folder, Vector3.new(1.8, 2.2, 1.8), cf * CFrame.new(x, 1.6, z) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromHex("D9B98C"), Enum.Material.Fabric, Enum.PartType.Cylinder)
			P(folder, Vector3.new(0.3, 1.9, 1.9), cf * CFrame.new(x, 2.75, z) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromHex(sackColors[(i + (side > 0 and 3 or 0)) % 6 + 1]), Enum.Material.Sand, Enum.PartType.Cylinder)
		end
	end
	-- flower pots in front of the platform corners
	for _, x in { -14.5, 14.5 } do
		P(folder, Vector3.new(2, 2.2, 2), cf * CFrame.new(x, 0.6, -9.5), Color3.fromHex("C2653A"), Enum.Material.Brick)
		for j = 0, 4 do
			local a = j / 5 * math.pi * 2
			local f = P(folder, Vector3.one * 0.9, cf * CFrame.new(x + math.cos(a) * 0.6, 2.1, -9.5 + math.sin(a) * 0.6), Color3.fromHSV(j / 5, 0.6, 1), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
			f.CanCollide = false
		end
	end
	-- jar shelf on the back board
	P(folder, Vector3.new(20, 0.3, 1.2), cf * CFrame.new(0, 7.2, 5.1), Color3.fromHex("C49A6C"), Enum.Material.WoodPlanks)
	for i = 0, 8 do
		local jar = P(folder, Vector3.new(1.1, 0.8, 0.8), cf * CFrame.new(-8.8 + i * 2.2, 7.9, 5.1) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromHSV(i / 9, 0.55, 1), Enum.Material.Glass, Enum.PartType.Cylinder)
		jar.Transparency = 0.25
	end
	-- step behind the counter so Poppy is seen over it
	P(folder, Vector3.new(5, 1.2, 3), cf * CFrame.new(0, 1.1, 0.5), Color3.fromHex("8C5E3C"), Enum.Material.WoodPlanks)
	folder.Parent = shop
	spot(shop, "Poppy", cf * CFrame.new(0, 2.7, 0.5))
end

-- The town as it stands (shop + leaderboards were moved to the back of the square by hand and
-- live in Hub.SeedShop / Hub.Leaderboards, not here).
function TownGen.BuildTown()
	local hub = workspace:WaitForChild("Hub")
	local old = hub:FindFirstChild("Town")
	if old then
		old:Destroy()
	end
	local town = Instance.new("Folder")
	town.Name = "Town"
	local c = Quests.TownCenter
	Structures.Fountain(CFrame.new(c)).Parent = town
	for _, p in { Vector3.new(418, Y, 1340), Vector3.new(358, Y, 1404), Vector3.new(360, Y, 1296), Vector3.new(320, Y, 1340), Vector3.new(382, Y, 1296), Vector3.new(419, Y, 1358), Vector3.new(380, Y, 1403) } do
		Structures.Lamp(CFrame.new(p)).Parent = town
	end
	TownGen.BuildHouses(town)
	local forge, smithSpot = Structures.Hut(5, facing(FORGE_POS, FORGE_POS - Vector3.new(0, 0, 1)), "Forge", { Scale = TOWN_SCALE })
	forge.Parent = town
	spot(town, "Smith", smithSpot)
	local boardPos = Quests.BoardPosition
	local board = Structures.Board(facing(boardPos, boardPos - Vector3.new(0, 0, 1)), "QUEST BOARD")
	board.Name = "QuestBoard"
	board.Parent = town
	Structures.Signpost(facing(Vector3.new(390, Y, 1262), Vector3.new(390, Y, 1200)), "Fruit Town").Parent = town
	-- Achievements board (leaderboard style) on the back plaza + Curator Goldie's Medal Shop stall
	TownGen.BuildAchievementBoard(town)
	TownGen.BuildStalls(town)
	for i = 0, 5 do
		local a = math.rad(200 + i * 28)
		Structures.Lamp(CFrame.new(HALL_PLAZA + Vector3.new(math.cos(a) * 38, 0, math.sin(a) * 38))).Parent = town
	end
	local decor = Instance.new("Model")
	decor.Name = "Decor"
	Structures.Props.Pots(decor, CFrame.new(475, Y, 1400))
	Structures.Props.HayBale(decor, CFrame.new(265, Y, 1395) * CFrame.Angles(0, 1.2, 0))
	decor.Parent = town
	town.Parent = hub
	TownGen.BuildPaths()
end

function TownGen.BuildCamps()
	local map = workspace:WaitForChild("Map")
	local old = map:FindFirstChild("Camps")
	if old then
		old:Destroy()
	end
	local camps = Instance.new("Folder")
	camps.Name = "Camps"
	camps.Parent = map
	-- one themed hut per zone (scenery; zone NPCs like the witch get their own spots elsewhere)
	for zoneId, zone in World.Zones do
		-- zone 1's range includes the lead-in, so its gate is further in: keep the camp past it
		local at = Quests.CampAt + (zoneId == 1 and 0.07 or 0)
		local flat = Quests.ZonePoint(zoneId, at, (zoneId % 2 == 1 and -1 or 1) * Quests.CampSide)
		local center = Vector3.new(World.CenterX(flat.Z), flat.Y, flat.Z)
		local pos = ground(flat, { camps })
		local camp = Instance.new("Model")
		camp.Name = `Camp_Zone{zoneId}`
		local s = Structures.CampScale
		local opts = table.clone(Structures.CampHuts[zoneId] or {})
		opts.Scale = s
		local front = facing(pos, center)
		local hut = Structures.Hut(zoneId, front, "Hut", opts)
		hut.Parent = camp
		-- pave under the hut and its porch so grass blades stay out of the floors (only the grassy
		-- zones grow blades; elsewhere a dirt patch would just look out of place)
		if zoneId == 1 or zoneId == 7 then
			local w, d = (opts.Width or 24) * s + 8, ((opts.Depth or 20) + (opts.Porch and 14 or 0)) * s + 8
			workspace.Terrain:FillBlock(front * CFrame.new(0, -1.5 - TERRAIN_LIFT, opts.Porch and -3.5 * s or 0), Vector3.new(w, 3, d), Enum.Material.Ground)
		end
		local function place(x: number, z: number): CFrame
			local p = ground((front * CFrame.new(x * s, 0, z * s)).Position, { camps })
			return CFrame.new(p) * (front - front.Position)
		end
		local decor = Structures.CampDecor(zoneId, place, 1.35)
		decor.Parent = camp
		local spotXZ = Structures.CampBoards[zoneId] or { 12, -30 }
		local board = Structures.NameBoard(place(spotXZ[1], spotXZ[2]), zone.Name, zoneId) -- faces the zone's path
		board.WorldPivot = place(spotXZ[1], spotXZ[2])
		board:ScaleTo(1.35)
		board.Parent = camp
		camp.Parent = camps
		task.wait()
	end
end

-- Zone NPCs (Pet Keeper, the witch...) stand inside their zone's camp hut, facing the door.
function TownGen.PlaceZoneNpcs()
	local camps = workspace:WaitForChild("Map"):FindFirstChild("Camps")
	if not camps then
		return
	end
	for _, npc in Quests.NpcList do
		if npc.Zone > 0 and not npc.Trial then -- trial keepers live in trial instances
			local camp = camps:FindFirstChild(`Camp_Zone{npc.Zone}`)
			local hut = camp and camp:FindFirstChild("Hut")
			if camp and hut then
				local old = camp:FindFirstChild("NpcSpot")
				if old then
					old:Destroy()
				end
				-- Hut() names its floor and puts the NPC spot 4 studs (x its Scale) back from center
				local floor = hut:FindFirstChild("Floor") :: BasePart?
				if floor then
					local s = hut:GetAttribute("Scale") or 1
					spot(camp, npc.Id, floor.CFrame * CFrame.new(0, floor.Size.Y / 2, 4 * s))
				end
			end
		end
	end
end

-- Removes generated scenery (WorldGen rocks, trees, bushes, crystals...) that would clip into a
-- building, camp prop, egg stand, trial portal or chest. Run after BuildCamps / BuildTown and after
-- any WorldGen rebuild. Returns how many props it removed and a list of overlaps it can't fix
-- by itself (camp pieces that hit each other or a runtime stand).
function TownGen.ClearScenery(): (number, { string })
	local Pets = fresh(Shared.Config.Pets)
	local Trials = fresh(Shared.Config.Trials)
	local worldFolder = workspace.Map:FindFirstChild("World")
	local decorFolders = {}
	for _, f in worldFolder and worldFolder:GetChildren() or {} do
		local d = f:FindFirstChild("Decor")
		if d then
			table.insert(decorFolders, d)
		end
	end
	-- reserved areas: { name, cf, size }
	local areas = {}
	local function addModel(name: string, m: Model, pad: number)
		local cf, size = m:GetBoundingBox()
		table.insert(areas, { name, cf, size + Vector3.new(pad, 0, pad) })
	end
	local function addSpot(name: string, flat: Vector3, size: Vector3)
		table.insert(areas, { name, CFrame.new(Vector3.new(flat.X, Y + size.Y / 2 - 2, flat.Z)), size })
	end
	local camps = workspace.Map:FindFirstChild("Camps")
	for _, camp in camps and camps:GetChildren() or {} do
		for _, child in camp:GetChildren() do
			if child:IsA("Model") and child.Name ~= "Decor" then
				addModel(`{camp.Name}.{child.Name}`, child, 2)
			end
		end
		local decor = camp:FindFirstChild("Decor")
		for _, prop in decor and decor:GetChildren() or {} do
			if prop:IsA("Model") then
				addModel(`{camp.Name}.{prop.Name}`, prop, 1)
			end
		end
	end
	local town = workspace:FindFirstChild("Hub") and workspace.Hub:FindFirstChild("Town")
	for _, b in town and town:GetChildren() or {} do
		if b:IsA("Model") then
			addModel(`Town.{b.Name}`, b, 4)
		end
	end
	-- runtime pieces (built by services on server start), same formulas they use
	local runtime = {}
	for _, egg in Pets.Eggs do
		local side = egg.Zone % 2 == 1 and -1 or 1
		addSpot(`Egg.{egg.Id}`, Quests.ZonePoint(egg.Zone, Quests.CampAt + 0.035, side * 34), Vector3.new(16, 30, 16))
		runtime[#areas] = true
	end
	for _, t in Trials.List do
		addSpot(`Portal.{t.Id}`, Quests.ZonePoint(t.Zone, t.Portal.At, t.Portal.Side), Vector3.new(26, 40, 26))
		runtime[#areas] = true
	end
	for _, def in Quests.ChestSpots do
		addSpot(`Chest.{def.Id}`, Quests.ZonePoint(def.Zone, def.At, def.Side), Vector3.new(10, 20, 10))
		runtime[#areas] = true
	end
	-- 1) scenery inside any reserved area goes
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = decorFolders
	local removed = 0
	for _, area in areas do
		for _, p in workspace:GetPartBoundsInBox(area[2], area[3] + Vector3.new(6, 0, 6), params) do -- extra room: a bush against a wall reads as clipping
			local prop: Instance? = p
			while prop and prop.Parent and prop.Parent.Name ~= "Decor" do
				prop = prop.Parent
			end
			if prop and prop.Parent then
				prop:Destroy()
				removed += 1
			end
		end
	end
	-- 2) report reserved areas that overlap each other (camp pieces vs runtime stands etc.)
	local problems = {}
	local function overlaps(a, b): boolean
		-- axis-aligned check on the boxes' world extents (good enough at this scale)
		local function extent(cf: CFrame, size: Vector3): (Vector3, Vector3)
			local r = cf - cf.Position
			local half = Vector3.new(
				math.abs(r.XVector.X) * size.X + math.abs(r.YVector.X) * size.Y + math.abs(r.ZVector.X) * size.Z,
				math.abs(r.XVector.Y) * size.X + math.abs(r.YVector.Y) * size.Y + math.abs(r.ZVector.Y) * size.Z,
				math.abs(r.XVector.Z) * size.X + math.abs(r.YVector.Z) * size.Y + math.abs(r.ZVector.Z) * size.Z
			) / 2
			return cf.Position - half, cf.Position + half
		end
		local a0, a1 = extent(a[2], a[3])
		local b0, b1 = extent(b[2], b[3])
		return a0.X < b1.X and b0.X < a1.X and a0.Z < b1.Z and b0.Z < a1.Z
	end
	for i = 1, #areas do
		for j = i + 1, #areas do
			local a, b = areas[i], areas[j]
			local sameCamp = a[1]:match("^Camp_Zone%d+") and a[1]:match("^Camp_Zone%d+") == b[1]:match("^Camp_Zone%d+")
			local bothTown = a[1]:sub(1, 5) == "Town." and b[1]:sub(1, 5) == "Town."
			if (sameCamp or runtime[i] or runtime[j]) and not bothTown and overlaps(a, b) then
				table.insert(problems, `{a[1]} x {b[1]}`)
			end
		end
	end
	return removed, problems
end

return TownGen
