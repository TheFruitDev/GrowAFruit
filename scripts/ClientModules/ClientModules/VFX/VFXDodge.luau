--!strict
local Poses = require(script.Parent.Parent.Poses)
local Core = require(script.Parent.VFXCore)
local Parts = require(script.Parent.VFXParts)
local Settings = require(game.ReplicatedStorage.Shared.Config.GameSettings)

local Dodge = {}
local R = Poses.Rad
local duration = Settings.DodgeSeconds * 1.5
local angles = {0, 10, 33, 72, 124, 177, 229, 277, 318, 347, 360}
local tucks = {0, 0.45, 0.85, 1, 1, 1, 1, 0.95, 0.75, 0.35, 0}

local function rollFrames(yaw: number, drop: number)
	local frames = {}
	for index, angle in angles do
		local tuck = tucks[index]
		local time = (index - 1) / (#angles - 1) * duration
		table.insert(frames, {T = time, J = {
			Root = CFrame.new(0, -drop * tuck, 0) * CFrame.Angles(0, yaw * math.min(tuck * 2, 1), 0) * R(-angle),
			Waist = R(-22 * tuck, 0, 9 * tuck),
			Neck = R(-25 * tuck),
			RightShoulder = R(92 * tuck, 0, 18 * tuck),
			LeftShoulder = R(80 * tuck, 0, -15 * tuck),
			RightElbow = R(78 * tuck),
			LeftElbow = R(92 * tuck),
			RightHip = R(74 * tuck),
			LeftHip = R(87 * tuck),
			RightKnee = R(-116 * tuck),
			LeftKnee = R(-122 * tuck),
			RightAnkle = R(20 * tuck),
			LeftAnkle = R(20 * tuck),
		}})
	end
	return frames
end

local function dust(scope: any, character: Model, root: BasePart, humanoid: Humanoid, direction: Vector3, count: number)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {character}
	params.RespectCanCollide = true
	local reach = humanoid.HipHeight + root.Size.Y / 2 + 1
	local hit = workspace:Raycast(root.Position - direction * 0.65, -Vector3.yAxis * reach, params)
	if not hit then return end
	local tint = Color3.fromRGB(157, 125, 93)
	if hit.Material == Enum.Material.Snow or hit.Material == Enum.Material.Ice then
		tint = Color3.fromRGB(197, 221, 231)
	elseif hit.Material == Enum.Material.Sand or hit.Material == Enum.Material.Sandstone then
		tint = Color3.fromRGB(218, 177, 114)
	end
	local at = hit.Position + hit.Normal * 0.12
	local puff = Parts.Part(scope, Vector3.one * 0.1, CFrame.lookAt(at, at - direction + hit.Normal * 0.45), tint, 1)
	puff.Name = "DodgeDust"
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Enabled = false
	emitter.EmissionDirection = Enum.NormalId.Front
	emitter.Color = ColorSequence.new(tint, tint:Lerp(Color3.new(1, 1, 1), 0.24))
	emitter.Lifetime = NumberRange.new(0.24, 0.4)
	emitter.Speed = NumberRange.new(5, 10)
	emitter.SpreadAngle = Vector2.new(48, 24)
	emitter.Rotation = NumberRange.new(-180, 180)
	emitter.RotSpeed = NumberRange.new(-95, 95)
	emitter.Drag = 5
	emitter.Acceleration = Vector3.new(0, 1.5, 0)
	emitter.Size = NumberSequence.new(0.65, 2.2)
	emitter.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(0.35, 0.4), NumberSequenceKeypoint.new(1, 1)})
	emitter.Parent = puff
	emitter:Emit(count)
end

function Dodge.Play(character: Model, direction: Vector3, isLocal: boolean, elapsed: number?)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local age = math.max(0, elapsed or 0)
	if not root or not humanoid or humanoid.Health <= 0 or age >= duration then return end
	local flat = direction * Vector3.new(1, 0, 1)
	if flat.Magnitude < 0.1 then flat = root.CFrame.LookVector * Vector3.new(1, 0, 1) end
	if flat.Magnitude < 0.1 then return end
	flat = flat.Unit
	local localDirection = root.CFrame:VectorToObjectSpace(flat)
	local yaw = math.atan2(-localDirection.X, -localDirection.Z)
	-- Leave clearance for the live R15 body during the inverted part of the roll.
	local drop = (humanoid.HipHeight + root.Size.Y / 2) * 0.18
	Poses.Play(character, rollFrames(yaw, drop), duration, {Baked = true, From = age})

	local scope = Core.Begin({Origin = root.Position, Character = character, IsLocal = isLocal}, 0.57)
	if not scope.Enabled then scope:Finish() return end
	local count = if scope.Quality == "High" then 8 elseif scope.Quality == "Medium" then 6 else 4
	dust(scope, character, root, humanoid, flat, count)
	local contact = Settings.DodgeSeconds * 0.58
	if age < contact then
		scope:At(contact - age, function()
			dust(scope, character, root, humanoid, flat, math.max(2, count - 2))
		end)
	end
end

return Dodge
