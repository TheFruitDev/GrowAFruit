--!strict
-- Quick scoop/compression -> two-palm release. No lower-body or root channels.
local function R(x: number, y: number?, z: number?): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y or 0), math.rad(z or 0))
end
return {Length = 0.42, Impact = 0.15, Baked = false, Frames = {
	{T = 0, J = {Waist = CFrame.identity, Neck = CFrame.identity, RightShoulder = R(15, 0, 12), LeftShoulder = R(15, 0, -12), RightElbow = R(30), LeftElbow = R(30)}},
	{T = 0.08, J = {Waist = R(5), Neck = R(-3), RightShoulder = R(48, -28, 12), LeftShoulder = R(48, 28, -12), RightElbow = R(95), LeftElbow = R(95)}},
	{T = 0.15, J = {Waist = R(-8), Neck = R(3), RightShoulder = R(86, -12, 34), LeftShoulder = R(86, 12, -34), RightElbow = R(8), LeftElbow = R(8)}},
	{T = 0.21, J = {Waist = R(-5), Neck = CFrame.identity, RightShoulder = R(80, -8, 40), LeftShoulder = R(80, 8, -40), RightElbow = R(12), LeftElbow = R(12)}},
	{T = 0.42, J = {Waist = CFrame.identity, Neck = CFrame.identity, RightShoulder = CFrame.identity, LeftShoulder = CFrame.identity, RightElbow = CFrame.identity, LeftElbow = CFrame.identity}},
}}

