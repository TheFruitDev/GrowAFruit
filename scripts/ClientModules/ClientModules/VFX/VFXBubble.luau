--!strict
-- Reusable soap membrane and foam pop. No textures or uploaded assets required.
local Parts = require(script.Parent.VFXParts)
local Core = require(script.Parent.VFXCore)
local Bubble = {}
local CYAN = Color3.fromHex("7FD6FF")
local PINK = Color3.fromHex("FF8AD8")
local WHITE = Color3.fromHex("F4FCFF")
function Bubble.Create(scope: any, at: Vector3, diameter: number): any
	local shell = Parts.Part(scope, Vector3.one * diameter, CFrame.new(at), CYAN, 0.86)
	shell.Name = "SoapMembrane" shell.Shape = Enum.PartType.Ball
	shell.Material = Enum.Material.Glass shell.Reflectance = 0.12
	local points, beams = {}, {}
	local low, high = scope.Quality == "Low", scope.Quality == "High"
	local function arc(count: number, first: number, last: number, color: Color3, thickness: number, highlight: boolean)
		local prev: Attachment? = nil
		local prevWidth = 0
		for i = 0, count do
			local u = i / count
			local angle = first + (last - first) * u
			local r = highlight and 0.68 or 0.985
			local v = Vector3.new(math.cos(angle) * r, math.sin(angle) * r, -math.sqrt(1 - r * r))
			local a = Instance.new("Attachment") a.Position = v * diameter / 2 a.Parent = shell
			table.insert(points, {Attachment = a, Unit = v})
			local w = thickness * (0.15 + math.sin(u * math.pi) * 0.85)
			if prev then
				local b = Instance.new("Beam") b.Name = "SoapSheen"
				b.Attachment0 = prev b.Attachment1 = a b.FaceCamera = true b.Segments = 1
				b.Width0 = prevWidth * diameter b.Width1 = w * diameter
				b.Color = ColorSequence.new(color) b.LightEmission = 0.65 b.LightInfluence = 0
				b.Transparency = NumberSequence.new(highlight and 0.05 or 0.22) b.Parent = shell
				table.insert(beams, {Beam = b, W0 = prevWidth, W1 = w, Alpha = highlight and 0.05 or 0.22})
			end
			prev = a prevWidth = w
		end
	end
	arc(low and 4 or high and 7 or 5, -0.3, math.pi * 1.35, CYAN, 0.023, false)
	if not low then arc(high and 5 or 3, math.pi * 1.1, math.pi * 1.94, PINK, 0.026, false) end
	arc(low and 2 or 3, 1.75, 2.5, WHITE, 0.06, true)
	local state: any = {Part = shell, Alive = true}
	function state:Set(cf: CFrame, size: number, wobble: number?)
		if not self.Alive then return end
		local w = wobble or 0
		shell.CFrame = cf shell.Size = Vector3.new(size * (1 + w), size * (1 - w), size)
		for _, point in points do
			point.Attachment.Position = point.Unit * Vector3.new(1 + w, 1 - w, 1) * size / 2
		end
		for _, entry in beams do entry.Beam.Width0 = entry.W0 * size entry.Beam.Width1 = entry.W1 * size end
	end
	function state:Fade(alpha: number)
		if not self.Alive then return end
		shell.Transparency = 0.86 + 0.14 * alpha
		for _, entry in beams do entry.Beam.Transparency = NumberSequence.new(entry.Alpha + (1 - entry.Alpha) * alpha) end
	end
	function state:Release()
		if not self.Alive then return end
		self.Alive = false scope:Release(shell)
	end
	return state
end
function Bubble.Pop(at: Vector3, diameter: number, isLocal: boolean)
	local scope = Core.Begin({Origin = at, IsLocal = isLocal}, 0.48)
	if not scope.Enabled then scope:Finish() return end
	local membrane = Bubble.Create(scope, at, diameter)
	local n = scope.Quality == "Low" and 2 or scope.Quality == "Medium" and 4 or 6
	local drops = {}
	for i = 1, n do
		local theta = i / n * math.pi * 2
		local velocity = Vector3.new(math.cos(theta) * 8, scope.Random:NextNumber(2, 7), math.sin(theta) * 8)
		local size = scope.Random:NextNumber(0.22, 0.48)
		local p = Parts.Part(scope, Vector3.one * size, CFrame.new(at), i % 2 == 0 and WHITE or PINK, 0.15)
		p.Name = "SoapFoam" p.Shape = Enum.PartType.Ball
		table.insert(drops, {Part = p, Velocity = velocity, Size = size})
	end
	scope:Update(function(t: number)
		if membrane.Alive then
			local cam = workspace.CurrentCamera
			membrane:Set(cam and CFrame.lookAt(at, cam.CFrame.Position) or CFrame.new(at), diameter * (1 + t * 1.8))
			membrane:Fade(math.clamp(t / 0.18, 0, 1))
		end
		for _, d in drops do
			d.Part.Position = at + d.Velocity * t + Vector3.new(0, -12 * t * t, 0)
			d.Part.Transparency = math.clamp(t / 0.45, 0, 1)
			d.Part.Size = Vector3.one * math.max(0.02, d.Size * (1 - t / 0.48))
		end
	end)
	scope:At(0.18, function() membrane:Release() end)
end
return Bubble

