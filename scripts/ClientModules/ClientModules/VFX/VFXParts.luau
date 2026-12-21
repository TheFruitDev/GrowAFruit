--!strict
local Parts = {}
function Parts.GroundAt(at: Vector3): Vector3
	local ignore: {Instance} = {}
	for _, p in game.Players:GetPlayers() do if p.Character then table.insert(ignore, p.Character) end end
	for _, enemy in game.CollectionService:GetTagged("Enemy") do table.insert(ignore, enemy) end
	for _, f in workspace:GetChildren() do if f.Name == "LocalFX" or f.Name == "PhoenixReviewSnapshot" then table.insert(ignore, f) end end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(at + Vector3.new(0, 8, 0), Vector3.new(0, -100, 0), params)
	return hit and hit.Position or at
end
local template = Instance.new("Part")
template.Name = "VFXPart"
template.Anchored = true
template.CanCollide = false
template.CanQuery = false
template.CanTouch = false
template.CastShadow = false
template.Material = Enum.Material.Neon
template.TopSurface = Enum.SurfaceType.Smooth
template.BottomSurface = Enum.SurfaceType.Smooth
function Parts.Part(scope: any, size: Vector3, cf: CFrame, color: Color3, transparency: number?): Part
	local p = scope:Acquire(template)
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Transparency = transparency or 0
	p.Material = Enum.Material.Neon
	p.Shape = Enum.PartType.Block
	p.Reflectance = 0
	p.Name = "VFXPart"
	return p
end
function Parts.Ring(scope: any, at: Vector3, radius: number, color: Color3, seconds: number)
	local anchor = Parts.Part(scope, Vector3.one * 0.05, CFrame.new(at), color, 1)
	local n = scope.Quality == "Low" and 6 or 12
	local beams, attachments = {}, {}
	for i = 1, n do
		local a = Instance.new("Attachment") a.Parent = anchor
		local b = Instance.new("Beam") b.FaceCamera = true b.Width0 = 0.16 b.Width1 = 0.16 b.LightEmission = 1 b.Color = ColorSequence.new(color) b.Parent = anchor
		attachments[i] = a beams[i] = b
	end
	for i, b in beams do b.Attachment0 = attachments[i] b.Attachment1 = attachments[i % n + 1] end
	local start = os.clock()
	local done = false
	scope:Update(function()
		if done or not anchor.Parent then return end
		local t = (os.clock() - start) / seconds
		if t >= 1 then done = true scope:Release(anchor) return end
		local r = radius * (0.2 + 0.8 * (1 - (1 - t)^2))
		for i, a in attachments do a.Position = Vector3.new(math.cos(i * math.pi * 2 / n) * r, 0, math.sin(i * math.pi * 2 / n) * r) end
		for _, b in beams do b.Transparency = NumberSequence.new(t) end
	end)
end
function Parts.Light(scope: any, parent: BasePart, color: Color3, seconds: number)
	if scope.Quality ~= "High" then return end
	local light = Instance.new("PointLight")
	light.Color = color light.Brightness = 2 light.Range = 18 light.Shadows = false light.Parent = parent
	scope:Track(light)
	local start = os.clock()
	scope:Update(function() if light.Parent then light.Brightness = 2 * math.max(0, 1 - (os.clock() - start) / seconds) end end)
end
function Parts.Ribbon(scope: any, parent: BasePart, at: Vector3, color: ColorSequence)
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Position = at + Vector3.new(0, 0.14, 0) b.Position = at - Vector3.new(0, 0.14, 0)
	a.Parent = parent b.Parent = parent
	scope:Track(a) scope:Track(b)
	local trail = Instance.new("Trail")
	trail.Attachment0 = a trail.Attachment1 = b trail.Color = color trail.Lifetime = 0.19 trail.LightEmission = 1 trail.FaceCamera = true trail.Transparency = NumberSequence.new(0.25, 1) trail.Parent = parent
	scope:Track(trail)
end
return Parts
