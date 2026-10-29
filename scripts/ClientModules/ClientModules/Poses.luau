--!strict
-- Procedural attack poses for fruit moves (client only, works on any R15 character).
-- Each frame, right after Roblox's animator, the active pose overrides joint Transforms
-- (AnimationConstraint or Motor6D) and blends back to the normal animation at the end.
-- Other players see poses because every client plays them on that character from AbilityFX.
--
-- A pose is a list of keyframes { T = seconds, J = { JointName = CFrame } }; joints missing from a
-- keyframe keep animating normally. Angles: shoulder X+ = arm forward/up, shoulder Z+ = right arm
-- out (Z- for the left), Root/Waist X- = lean forward, Waist Y+ = twist so the right shoulder leads.
--
-- Baked clips (PoseData, converted from the Blender FBX set) replace the hand-made poses of the
-- same name: every joint at a fixed frame rate, sampled linearly, optionally looping.

local RunService = game:GetService("RunService")

local Poses = {}

type Keyframe = { T: number, J: { [string]: CFrame } }
type Active = { Start: number, Frames: { Keyframe }, Length: number, Joints: { [string]: Instance }, Loop: boolean, Step: number? }
export type PlayOptions = { Loop: boolean?, Baked: boolean?, From: number? }

local BLEND_OUT = 0.12
local active: { [Model]: Active } = {}

local function rad(x: number, y: number?, z: number?): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y or 0), math.rad(z or 0))
end
Poses.Rad = rad

local function findJoints(character: Model): { [string]: Instance }
	local joints = {}
	for _, d in character:GetDescendants() do
		if d:IsA("AnimationConstraint") or d:IsA("Motor6D") then
			joints[d.Name] = d
		end
	end
	return joints
end

-- Pose at time t for one joint: linear blend between the surrounding keyframes (eased).
local function sample(frames: { Keyframe }, name: string, t: number): CFrame?
	local before: Keyframe? = nil
	local after: Keyframe? = nil
	for _, frame in frames do
		if frame.J[name] then
			if frame.T <= t then
				before = frame
			elseif not after then
				after = frame
			end
		end
	end
	if not before then
		return after and CFrame.identity:Lerp(after.J[name], math.clamp(t / math.max(after.T, 0.01), 0, 1)) or nil
	end
	if not after then
		return before.J[name]
	end
	local alpha = (t - before.T) / math.max(after.T - before.T, 0.01)
	alpha = 1 - (1 - alpha) * (1 - alpha) -- ease out
	return before.J[name]:Lerp(after.J[name], alpha)
end

-- Baked clip: frames are evenly spaced, so jump straight to the right pair and blend linearly.
local function sampleBaked(frames: { Keyframe }, step: number, name: string, t: number): CFrame?
	local f = t / step
	local i = math.floor(f) + 1
	local a = frames[math.min(i, #frames)]
	local b = frames[math.min(i + 1, #frames)]
	local ja = a.J[name]
	if not ja then
		return nil
	end
	return ja:Lerp(b.J[name] or ja, math.clamp(f - (i - 1), 0, 1))
end

function Poses.Play(character: Model?, frames: { Keyframe }, length: number, options: PlayOptions?)
	if not character then
		return
	end
	local o: PlayOptions = options or {}
	local current = active[character]
	local step = nil
	if o.Baked and #frames > 1 then
		step = frames[2].T - frames[1].T
	end
	active[character] = {
		Start = os.clock() - (o.From or 0),
		Frames = frames,
		Length = length,
		Joints = current and current.Joints or findJoints(character),
		Loop = o.Loop == true,
		Step = step,
	}
end

function Poses.Stop(character: Model)
	active[character] = nil
end

RunService.PreSimulation:Connect(function()
	local now = os.clock()
	for character, pose in active do
		local t = now - pose.Start
		if not character.Parent or (not pose.Loop and t > pose.Length + BLEND_OUT) then
			active[character] = nil
		else
			-- fade back to the normal animation over the last BLEND_OUT seconds
			local weight = (not pose.Loop and t > pose.Length) and 1 - (t - pose.Length) / BLEND_OUT or 1
			local blendIn = math.clamp(t / 0.05, 0, 1)
			local clipT = pose.Loop and t % math.max(pose.Length, 0.01) or math.min(t, pose.Length)
			for name, joint in pose.Joints do
				local target = if pose.Step then sampleBaked(pose.Frames, pose.Step, name, clipT) else sample(pose.Frames, name, clipT)
				if target then
					local j = joint :: any
					j.Transform = j.Transform:Lerp(target, weight * blendIn)
				end
			end
		end
	end
end)

-- Library ---------------------------------------------------------------------------------------

Poses.Library = {
	JabR = { Length = 0.22, Frames = {
		{ T = 0.06, J = { RightShoulder = rad(90), RightElbow = rad(0), LeftShoulder = rad(45), LeftElbow = rad(100), Waist = rad(0, 28, 0) } },
		{ T = 0.22, J = { RightShoulder = rad(80), LeftShoulder = rad(40), LeftElbow = rad(95), Waist = rad(0, 20, 0) } },
	} },
	JabL = { Length = 0.22, Frames = {
		{ T = 0.06, J = { LeftShoulder = rad(90), LeftElbow = rad(0), RightShoulder = rad(45), RightElbow = rad(100), Waist = rad(0, -28, 0) } },
		{ T = 0.22, J = { LeftShoulder = rad(80), RightShoulder = rad(40), RightElbow = rad(95), Waist = rad(0, -20, 0) } },
	} },
	PalmThrust = { Length = 0.38, Frames = {
		{ T = 0.08, J = { RightShoulder = rad(20, 0, 30), LeftShoulder = rad(20, 0, -30), RightElbow = rad(110), LeftElbow = rad(110), Root = rad(8), Waist = rad(10) } },
		{ T = 0.14, J = { RightShoulder = rad(95, 0, -10), LeftShoulder = rad(95, 0, 10), RightElbow = rad(0), LeftElbow = rad(0), Root = rad(-14), Waist = rad(-8), RightHip = rad(-25), LeftHip = rad(30), LeftKnee = rad(-25) } },
		{ T = 0.38, J = { RightShoulder = rad(85, 0, -10), LeftShoulder = rad(85, 0, 10), Root = rad(-10), RightHip = rad(-20), LeftHip = rad(25) } },
	} },
	Throw = { Length = 0.48, Frames = {
		{ T = 0.16, J = { RightShoulder = rad(150, 0, 25), RightElbow = rad(80), LeftShoulder = rad(60), Waist = rad(0, -32, 0), Root = rad(6) } },
		{ T = 0.24, J = { RightShoulder = rad(95, 0, -5), RightElbow = rad(0), LeftShoulder = rad(-20), Waist = rad(0, 30, 0), Root = rad(-12), LeftHip = rad(30), LeftKnee = rad(-20) } },
		{ T = 0.48, J = { RightShoulder = rad(70), LeftShoulder = rad(-10), Waist = rad(0, 18, 0), Root = rad(-6) } },
	} },
	Dash = { Length = 0.36, Frames = {
		{ T = 0.05, J = { Root = rad(-38), Neck = rad(25), RightShoulder = rad(-65, 0, 10), LeftShoulder = rad(-65, 0, -10), RightElbow = rad(20), LeftElbow = rad(20), RightHip = rad(35), LeftHip = rad(-30), RightKnee = rad(-50), LeftKnee = rad(-15) } },
		{ T = 0.36, J = { Root = rad(-30), Neck = rad(20), RightShoulder = rad(-55, 0, 10), LeftShoulder = rad(-55, 0, -10), RightHip = rad(25), LeftHip = rad(-20) } },
	} },
	Eruption = { Length = 0.78, Frames = {
		{ T = 0.2, J = { RightShoulder = rad(170, 0, 15), LeftShoulder = rad(170, 0, -15), RightElbow = rad(20), LeftElbow = rad(20), Root = CFrame.new(0, -0.6, 0) * rad(8), Neck = rad(25), RightHip = rad(35), LeftHip = rad(35), RightKnee = rad(-55), LeftKnee = rad(-55) } },
		{ T = 0.36, J = { RightShoulder = rad(175, 0, 10), LeftShoulder = rad(175, 0, -10), RightElbow = rad(5), LeftElbow = rad(5), Root = CFrame.new(0, 0.2, 0) * rad(4), Neck = rad(30), RightHip = rad(10), LeftHip = rad(10), RightKnee = rad(-15), LeftKnee = rad(-15) } },
		{ T = 0.46, J = { RightShoulder = rad(60, 0, 25), LeftShoulder = rad(60, 0, -25), RightElbow = rad(0), LeftElbow = rad(0), Root = CFrame.new(0, -1.1, 0) * rad(-22), Neck = rad(10), RightHip = rad(70), LeftHip = rad(40), RightKnee = rad(-90), LeftKnee = rad(-60) } },
		{ T = 0.78, J = { RightShoulder = rad(50, 0, 25), LeftShoulder = rad(50, 0, -25), Root = CFrame.new(0, -0.9, 0) * rad(-18), RightHip = rad(60), LeftHip = rad(35), RightKnee = rad(-80), LeftKnee = rad(-55) } },
	} },
	-- Kicker style (Breeze, Volt, Tempest, Thunderbird) ---------------------------------------
	KickR = { Length = 0.26, Frames = {
		{ T = 0.07, J = { RightHip = rad(95), RightKnee = rad(0), LeftKnee = rad(-15), Root = rad(-12, -15, 0), RightShoulder = rad(-20, 0, 20), LeftShoulder = rad(40, 0, -30), LeftElbow = rad(80) } },
		{ T = 0.26, J = { RightHip = rad(70), RightKnee = rad(-20), Root = rad(-8, -10, 0), LeftShoulder = rad(35), LeftElbow = rad(70) } },
	} },
	KickL = { Length = 0.26, Frames = {
		{ T = 0.07, J = { LeftHip = rad(95), LeftKnee = rad(0), RightKnee = rad(-15), Root = rad(-12, 15, 0), LeftShoulder = rad(-20, 0, -20), RightShoulder = rad(40, 0, 30), RightElbow = rad(80) } },
		{ T = 0.26, J = { LeftHip = rad(70), LeftKnee = rad(-20), Root = rad(-8, 10, 0), RightShoulder = rad(35), RightElbow = rad(70) } },
	} },
	SpinKick = { Length = 0.42, Frames = {
		{ T = 0.1, J = { Root = rad(0, 120, 0), RightHip = rad(40, 0, 40), RightShoulder = rad(0, 0, 70), LeftShoulder = rad(0, 0, -70) } },
		{ T = 0.2, J = { Root = rad(0, 240, 0), RightHip = rad(80, 0, 60), RightKnee = rad(0), RightShoulder = rad(0, 0, 80), LeftShoulder = rad(0, 0, -80) } },
		{ T = 0.3, J = { Root = rad(0, 360, 0), RightHip = rad(85, 0, 30), RightShoulder = rad(0, 0, 60), LeftShoulder = rad(0, 0, -60) } },
		{ T = 0.42, J = { Root = rad(0, 360, 0), RightHip = rad(30), RightShoulder = rad(20), LeftShoulder = rad(20) } },
	} },
	Leap = { Length = 0.4, Frames = {
		{ T = 0.06, J = { Root = CFrame.new(0, 0.6, 0) * rad(-25), RightHip = rad(70), LeftHip = rad(40), RightKnee = rad(-90), LeftKnee = rad(-70), RightShoulder = rad(-50, 0, 40), LeftShoulder = rad(-50, 0, -40), Neck = rad(15) } },
		{ T = 0.4, J = { Root = CFrame.new(0, 0.3, 0) * rad(-20), RightHip = rad(50), LeftHip = rad(25), RightKnee = rad(-70), LeftKnee = rad(-50), RightShoulder = rad(-40, 0, 35), LeftShoulder = rad(-40, 0, -35) } },
	} },
	Stomp = { Length = 0.5, Frames = {
		{ T = 0.18, J = { RightHip = rad(80), RightKnee = rad(-70), Root = rad(5), RightShoulder = rad(30, 0, 40), LeftShoulder = rad(30, 0, -40) } },
		{ T = 0.26, J = { RightHip = rad(5), RightKnee = rad(-5), Root = CFrame.new(0, -0.5, 0) * rad(-10), LeftKnee = rad(-35), LeftHip = rad(30), RightShoulder = rad(10, 0, 50), LeftShoulder = rad(10, 0, -50) } },
		{ T = 0.5, J = { Root = CFrame.new(0, -0.4, 0) * rad(-8), LeftKnee = rad(-30), LeftHip = rad(25) } },
	} },
	-- Mage style (Prism, Gem, Echo, Rift, Cosmic, Aurora, Eclipse) ----------------------------
	CastR = { Length = 0.28, Frames = {
		{ T = 0.08, J = { RightShoulder = rad(95, 0, -10), RightElbow = rad(5), LeftShoulder = rad(20, 0, -15), LeftElbow = rad(60), Waist = rad(0, 25, 0) } },
		{ T = 0.28, J = { RightShoulder = rad(85, 0, -10), RightElbow = rad(10), Waist = rad(0, 15, 0) } },
	} },
	CastL = { Length = 0.28, Frames = {
		{ T = 0.08, J = { LeftShoulder = rad(95, 0, 10), LeftElbow = rad(5), RightShoulder = rad(20, 0, 15), RightElbow = rad(60), Waist = rad(0, -25, 0) } },
		{ T = 0.28, J = { LeftShoulder = rad(85, 0, 10), LeftElbow = rad(10), Waist = rad(0, -15, 0) } },
	} },
	CastTwo = { Length = 0.45, Frames = {
		{ T = 0.15, J = { RightShoulder = rad(40, 0, 50), LeftShoulder = rad(40, 0, -50), RightElbow = rad(70), LeftElbow = rad(70), Root = rad(6), Neck = rad(-10) } },
		{ T = 0.22, J = { RightShoulder = rad(90, 0, -15), LeftShoulder = rad(90, 0, 15), RightElbow = rad(0), LeftElbow = rad(0), Root = rad(-8), RightHip = rad(-20), LeftHip = rad(25), LeftKnee = rad(-20) } },
		{ T = 0.45, J = { RightShoulder = rad(85, 0, -15), LeftShoulder = rad(85, 0, 15), Root = rad(-6) } },
	} },
	CastUp = { Length = 0.6, Frames = {
		{ T = 0.25, J = { RightShoulder = rad(175, 0, 5), LeftShoulder = rad(175, 0, -5), RightElbow = rad(0), LeftElbow = rad(0), Neck = rad(30), Root = CFrame.new(0, 0.3, 0) * rad(6) } },
		{ T = 0.4, J = { RightShoulder = rad(120, 0, 25), LeftShoulder = rad(120, 0, -25), Neck = rad(10), Root = rad(-4) } },
		{ T = 0.6, J = { RightShoulder = rad(110, 0, 25), LeftShoulder = rad(110, 0, -25) } },
	} },
	CastDown = { Length = 0.45, Frames = {
		{ T = 0.15, J = { RightShoulder = rad(150, 0, 10), RightElbow = rad(30), LeftShoulder = rad(30, 0, -20), Root = rad(5) } },
		{ T = 0.22, J = { RightShoulder = rad(45, 0, -5), RightElbow = rad(0), LeftShoulder = rad(-10, 0, -30), Root = rad(-14), Neck = rad(-20), RightHip = rad(-15), LeftHip = rad(30), LeftKnee = rad(-30) } },
		{ T = 0.45, J = { RightShoulder = rad(40), Root = rad(-10), Neck = rad(-15) } },
	} },
	Spin = { Length = 0.55, Frames = {
		{ T = 0.12, J = { Root = CFrame.new(0, 0.4, 0) * rad(0, 120, 0), RightShoulder = rad(0, 0, 85), LeftShoulder = rad(0, 0, -85), Neck = rad(15) } },
		{ T = 0.24, J = { Root = CFrame.new(0, 0.6, 0) * rad(0, 240, 0), RightShoulder = rad(0, 0, 90), LeftShoulder = rad(0, 0, -90) } },
		{ T = 0.36, J = { Root = CFrame.new(0, 0.4, 0) * rad(0, 360, 0), RightShoulder = rad(0, 0, 85), LeftShoulder = rad(0, 0, -85) } },
		{ T = 0.55, J = { Root = rad(0, 360, 0), RightShoulder = rad(60, 0, 40), LeftShoulder = rad(60, 0, -40) } },
	} },
	Glide = { Length = 0.36, Frames = {
		{ T = 0.06, J = { Root = rad(-15), RightShoulder = rad(-30, 0, 50), LeftShoulder = rad(-30, 0, -50), RightHip = rad(-10), LeftHip = rad(-10), Neck = rad(10) } },
		{ T = 0.36, J = { Root = rad(-12), RightShoulder = rad(-25, 0, 45), LeftShoulder = rad(-25, 0, -45) } },
	} },
	-- Nature style (Sprout, Bramble, Venom, Syrup, Bubble, Frost, Dune) --------------------------
	SweepR = { Length = 0.3, Frames = {
		{ T = 0.06, J = { RightShoulder = rad(90, 0, 60), RightElbow = rad(20), Waist = rad(0, -30, 0) } },
		{ T = 0.16, J = { RightShoulder = rad(90, 0, -40), RightElbow = rad(0), Waist = rad(0, 35, 0), LeftShoulder = rad(30, 0, -30) } },
		{ T = 0.3, J = { RightShoulder = rad(70, 0, -40), Waist = rad(0, 25, 0) } },
	} },
	SweepL = { Length = 0.3, Frames = {
		{ T = 0.06, J = { LeftShoulder = rad(90, 0, -60), LeftElbow = rad(20), Waist = rad(0, 30, 0) } },
		{ T = 0.16, J = { LeftShoulder = rad(90, 0, 40), LeftElbow = rad(0), Waist = rad(0, -35, 0), RightShoulder = rad(30, 0, 30) } },
		{ T = 0.3, J = { LeftShoulder = rad(70, 0, 40), Waist = rad(0, -25, 0) } },
	} },
	GroundSlam = { Length = 0.6, Frames = {
		{ T = 0.18, J = { RightShoulder = rad(165, 0, 10), LeftShoulder = rad(165, 0, -10), Root = CFrame.new(0, 0.3, 0) * rad(6), Neck = rad(20) } },
		{ T = 0.28, J = { RightShoulder = rad(30, 0, 15), LeftShoulder = rad(30, 0, -15), RightElbow = rad(0), LeftElbow = rad(0), Root = CFrame.new(0, -1.2, 0) * rad(-35), Neck = rad(-10), RightHip = rad(75), LeftHip = rad(45), RightKnee = rad(-100), LeftKnee = rad(-70) } },
		{ T = 0.6, J = { RightShoulder = rad(25, 0, 15), LeftShoulder = rad(25, 0, -15), Root = CFrame.new(0, -1, 0) * rad(-30), RightHip = rad(65), LeftHip = rad(40), RightKnee = rad(-90), LeftKnee = rad(-60) } },
	} },
}

-- Absorbing a fruit (4 s = the absorb channel). Hand-made on purpose: legs stay straight the
-- whole time (the baked clip's deep knee bend read badly). Hold the fruit at the chest, lift it
-- overhead, pull it into the chest with a little energy shudder, then a big arms-up power pose.
Poses.Library.Absorb = { Length = 4, Frames = {
	{ T = 0.35, J = { RightShoulder = rad(65, 0, -25), LeftShoulder = rad(65, 0, 25), RightElbow = rad(55), LeftElbow = rad(55), Neck = rad(-12) } },
	{ T = 1.0, J = { RightShoulder = rad(70, 0, -25), LeftShoulder = rad(70, 0, 25), RightElbow = rad(50), LeftElbow = rad(50), Neck = rad(-8) } },
	{ T = 1.7, J = { RightShoulder = rad(168, 0, -12), LeftShoulder = rad(168, 0, 12), RightElbow = rad(12), LeftElbow = rad(12), Neck = rad(28), Waist = rad(6) } },
	{ T = 2.1, J = { RightShoulder = rad(170, 0, -10), LeftShoulder = rad(170, 0, 10), RightElbow = rad(8), LeftElbow = rad(8), Neck = rad(30), Waist = rad(8) } },
	{ T = 2.5, J = { RightShoulder = rad(55, 0, -30), LeftShoulder = rad(55, 0, 30), RightElbow = rad(100), LeftElbow = rad(100), Neck = rad(-15), Waist = rad(-6) } },
	{ T = 2.75, J = { RightShoulder = rad(55, 0, -30), LeftShoulder = rad(55, 0, 30), RightElbow = rad(100), LeftElbow = rad(100), Neck = rad(-15), Waist = rad(-6, 5, 0) } },
	{ T = 3.0, J = { RightShoulder = rad(55, 0, -30), LeftShoulder = rad(55, 0, 30), RightElbow = rad(100), LeftElbow = rad(100), Neck = rad(-15), Waist = rad(-6, -5, 0) } },
	{ T = 3.25, J = { RightShoulder = rad(55, 0, -30), LeftShoulder = rad(55, 0, 30), RightElbow = rad(100), LeftElbow = rad(100), Neck = rad(-15), Waist = rad(-6, 4, 0) } },
	{ T = 3.5, J = { RightShoulder = rad(55, 0, -30), LeftShoulder = rad(55, 0, 30), RightElbow = rad(100), LeftElbow = rad(100), Neck = rad(-12), Waist = rad(-4) } },
	{ T = 3.7, J = { RightShoulder = rad(160, 0, 35), LeftShoulder = rad(160, 0, -35), RightElbow = rad(0), LeftElbow = rad(0), Neck = rad(18), Waist = rad(10) } },
	{ T = 4.0, J = { RightShoulder = rad(155, 0, 38), LeftShoulder = rad(155, 0, -38), RightElbow = rad(5), LeftElbow = rad(5), Neck = rad(15), Waist = rad(8) } },
} }

-- Hover travel: lean into the ride, arms back, knees soft (looped by HoverController).
Poses.Library.Hover = { Length = 1e6, Frames = {
	{ T = 0.15, J = { Root = rad(-12), Neck = rad(8), RightShoulder = rad(-25, 0, 30), LeftShoulder = rad(-25, 0, -30), RightElbow = rad(15), LeftElbow = rad(15), RightHip = rad(15), LeftHip = rad(5), RightKnee = rad(-25), LeftKnee = rad(-12) } },
} }

function Poses.IsActive(character: Model): boolean
	return active[character] ~= nil
end

-- Fighting style per fruit: which pose plays for each kind of move.
-- Roles: Combo (list, alternates), Finisher, Bolt, Beam, Burst, Sky, Nova, Push, Dash, Buff.
local STYLES = {
	Brawler = { Combo = { "JabR", "JabL" }, Finisher = "PalmThrust", Bolt = "Throw", Beam = "PalmThrust", Burst = "GroundSlam", Sky = "Eruption", Nova = "Eruption", Push = "PalmThrust", Dash = "Dash", Buff = "Eruption" },
	Kicker = { Combo = { "KickR", "KickL", "JabR" }, Finisher = "SpinKick", Bolt = "Throw", Beam = "CastTwo", Burst = "Stomp", Sky = "CastUp", Nova = "SpinKick", Push = "CastTwo", Dash = "Leap", Buff = "CastUp" },
	Mage = { Combo = { "CastR", "CastL" }, Finisher = "CastTwo", Bolt = "CastR", Beam = "CastTwo", Burst = "CastDown", Sky = "CastUp", Nova = "Spin", Push = "CastTwo", Dash = "Glide", Buff = "CastUp" },
	Nature = { Combo = { "SweepR", "SweepL" }, Finisher = "PalmThrust", Bolt = "Throw", Beam = "CastTwo", Burst = "GroundSlam", Sky = "CastUp", Nova = "GroundSlam", Push = "CastTwo", Dash = "Dash", Buff = "CastUp" },
}
local FRUIT_STYLE = {
	Ember = "Brawler", Magma = "Brawler", Stone = "Brawler", Gravity = "Brawler", Magnet = "Brawler",
	Breeze = "Kicker", Volt = "Kicker", Tempest = "Kicker", Thunderbird = "Kicker",
	Prism = "Mage", Gem = "Mage", Echo = "Mage", Rift = "Mage", Cosmic = "Mage", Aurora = "Mage", Eclipse = "Mage",
	Sprout = "Nature", Bramble = "Nature", Venom = "Nature", Syrup = "Nature", Bubble = "Nature", Frost = "Nature", Dune = "Nature",
}

-- Pose name for a fruit + role (count = combo hit number).
function Poses.For(fruitId: string?, role: string, count: number?): string
	local style = STYLES[FRUIT_STYLE[fruitId or ""] or "Brawler"]
	local pick = style[role]
	if type(pick) == "table" then
		return pick[((count or 1) - 1) % #pick + 1]
	end
	return pick or "Throw"
end

-- Baked clips from Blender replace the hand-made poses (old name -> clip name). Anything without
-- a baked clip keeps its hand-made pose above.
local Baked = require(script.Parent.PoseData) :: any
local BAKED_FOR = {
	JabR = "Brawler_JabR", JabL = "Brawler_JabL", PalmThrust = "Brawler_PalmThrust",
	KickR = "Kicker_KickR", KickL = "Kicker_KickL", SpinKick = "Kicker_SpinKick",
	CastR = "Mage_CastR", CastL = "Mage_CastL", CastTwo = "Mage_CastTwo",
	SweepR = "Nature_SweepR", SweepL = "Nature_SweepL",
	Throw = "Skill_Throw", Dash = "Skill_Dash", GroundSlam = "Skill_GroundSlam", Eruption = "Skill_Eruption",
	CastUp = "Skill_CastUp", CastDown = "Skill_CastDown", Spin = "Skill_Spin", Stomp = "Skill_Stomp",
	Leap = "Skill_Leap", Glide = "Skill_Glide", Hover = "Hover_Loop",
	NPCIdle = "NPC_Idle", NPCTalk = "NPC_Talk", Victory = "Victory",
}
for name, clip in BAKED_FOR do
	if Baked[clip] then
		Poses.Library[name] = Baked[clip]
	end
end

-- Play a library pose by name. from = start this many seconds into the clip.
function Poses.Named(character: Model?, name: string, from: number?)
	local def = Poses.Library[name]
	if def then
		Poses.Play(character, def.Frames, def.Length, { Loop = def.Loop, Baked = def.Baked, From = from })
	end
end

return Poses
