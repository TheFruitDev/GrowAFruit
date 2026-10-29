--!strict
local Emitters = {}
Emitters.FireColor = ColorSequence.new({ColorSequenceKeypoint.new(0, Color3.fromHex("FFF6D8")), ColorSequenceKeypoint.new(0.2, Color3.fromHex("FFE066")), ColorSequenceKeypoint.new(0.55, Color3.fromHex("FF7A1A")), ColorSequenceKeypoint.new(1, Color3.fromHex("E8352B"))})
function Emitters.Fire(scope: any, parent: Instance, rate: number, size: number, box: boolean?): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/fire_main.dds"
	e.Color = Emitters.FireColor
	e.LightEmission = 1 e.LightInfluence = 0
	e.Lifetime = NumberRange.new(0.22, 0.44)
	e.Speed = NumberRange.new(2, 5)
	e.SpreadAngle = Vector2.new(12, 12)
	e.Rotation = NumberRange.new(-25, 25)
	e.RotSpeed = NumberRange.new(-25, 25)
	e.Acceleration = Vector3.new(0, 8, 0)
	e.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, size * 0.4), NumberSequenceKeypoint.new(0.3, size), NumberSequenceKeypoint.new(1, 0)})
	e.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.7, 0.45), NumberSequenceKeypoint.new(1, 1)})
	e.Rate = rate * (scope.Quality == "Low" and 0.25 or scope.Quality == "Medium" and 0.6 or 1)
	if box then e.Shape = Enum.ParticleEmitterShape.Box e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume end
	e.Parent = parent
	scope:Track(e)
	return e
end
return Emitters
