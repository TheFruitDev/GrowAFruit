local p = game.Players.LocalPlayer
local m = p.PlayerScripts:WaitForChild("ClientModules")
local Bubble = require(m.MoveEffects.Bubble)
local FX = require(m.CombatFX)
local Parts = require(m.VFX.VFXParts)
local Core = require(m.VFX.VFXCore)
local ability = require(game.ReplicatedStorage.Shared.Config.Abilities).Get("Bubble", "C")
local Http = game:GetService("HttpService")
local Run = game:GetService("RunService")
local results, errors = {}, {}
local originalQuality, originalEnabled = p:GetAttribute("VFXQuality"), p:GetAttribute("VFXEnabled")
local cam = workspace.CurrentCamera
local originalType, originalCF, originalFOV = cam.CameraType, cam.CFrame, cam.FieldOfView
local char = p.Character
local root = char:WaitForChild("HumanoidRootPart")
local from = root.Position
cam.CameraType = Enum.CameraType.Scriptable
cam.CFrame = CFrame.lookAt(from + Vector3.new(0, 12, 28), from)
local fixedCamera = cam.CFrame
local log = game:GetService("LogService").MessageOut:Connect(function(msg, kind)
	if kind == Enum.MessageType.MessageError or (kind == Enum.MessageType.MessageWarning and (msg:find("PhoenixRise") or msg:find("MoveFX"))) then table.insert(errors, msg) end
end)
local function scan()
	local c = {Parts = 0, Beams = 0, Emitters = 0, Lights = 0, Scopes = 0}
	for _, f in FX.Folder():GetChildren() do
		if not f.Name:match("^PhoenixRise_") then continue end
		c.Scopes += 1
		for _, d in f:GetDescendants() do
			if d:IsA("BasePart") then
				c.Parts += 1
				assert(d.Anchored and not d.CanCollide and not d.CanQuery and not d.CanTouch, "Unsafe cosmetic Part")
			elseif d:IsA("Beam") then c.Beams += 1
			elseif d:IsA("ParticleEmitter") then c.Emitters += 1
			elseif d:IsA("Light") then c.Lights += 1 end
		end
	end
	return c
end
local function clean()
	local c = scan()
	assert(c.Parts == 0 and c.Scopes == 0 and c.Beams == 0 and c.Emitters == 0 and c.Lights == 0, "VFX leak")
	return c
end
local function cast(isLocal)
	Bubble.Cast({Origin = from + Vector3.new(0, 1.2, 0), Target = from + Vector3.xAxis * ability.Range, Character = char, IsLocal = isLocal, Ability = ability})
end
local ok, err = pcall(function()
	assert(FX.Has("BubbleBubbleTrap"), "Move not registered")
	for _, q in {"High", "Medium", "Low"} do
		p:SetAttribute("VFXQuality", q)
		local peak = {Parts = 0, Beams = 0, Emitters = 0, Lights = 0, Scopes = 0}
		local watch = Run.Heartbeat:Connect(function() local c = scan() for k in peak do peak[k] = math.max(peak[k], c[k]) end end)
		cast(false)
		task.wait(0.27)
		local flight = {}
		for _, f in FX.Folder():GetChildren() do
			if not f.Name:match("^PhoenixRise_") then continue end
			for _, d in f:GetDescendants() do
				if d:IsA("BasePart") and d.Name == "SoapMembrane" then
					local delta = d.Position - from
					table.insert(flight, math.deg(math.atan2(-delta.Z, delta.X)))
				end
			end
		end
		table.sort(flight)
		assert(#flight == 4, "Expected four bubbles")
		for i, expected in {-18, -6, 6, 18} do assert(math.abs(flight[i] - expected) < 0.1, "Incorrect fan angle") end
		task.wait(1.6)
		watch:Disconnect()
		results[q] = {Peak = peak, FanAngles = flight, Clean = clean()}
		assert(cam.CFrame == fixedCamera and cam.FieldOfView == originalFOV, "Non-caster camera changed")
	end
	results.NonCasterCameraUnchanged = true
	p:SetAttribute("VFXQuality", "High")
	for i = 1, 10 do cast(false) task.wait(0.08) end
	task.wait(2)
	results.TenOverlappingCasts = clean()
	-- Confirm a timeout and a destroyed target cannot leave a membrane behind.
	local function fixture(name)
		local model = Instance.new("Model") model.Name = name
		local r = Instance.new("Part") r.Name = "HumanoidRootPart" r.Anchored = true r.CanCollide = false r.Transparency = 1 r.Position = from + Vector3.new(5, 3, 0) r.Parent = model
		local h = Instance.new("Humanoid") h.Parent = model
		model:SetAttribute("FloatingEffect", "BubbleBubbleTrap")
		model:SetAttribute("OwnerUserId", p.UserId)
		model:SetAttribute("FloatingUntil", workspace:GetServerTimeNow() + 0.2)
		model.Parent = workspace
		return model, r, h
	end
	local model, r, hum = fixture("BubbleTimeoutProbe")
	local stop = Bubble.Floating(model, r)
	task.wait(1)
	stop() stop() model:Destroy()
	task.wait(0.6)
	results.Timeout = clean()
	model, r, hum = fixture("BubbleDeathProbe")
	stop = Bubble.Floating(model, r)
	hum.Health = 0
	task.wait(0.12)
	assert(scan().Parts > 1, "Death did not emit foam pop")
	stop() model:Destroy()
	task.wait(0.6)
	results.DeathPop = clean()
	model, r, hum = fixture("BubbleRemovalProbe")
	stop = Bubble.Floating(model, r)
	model:Destroy()
	task.wait(0.1) stop()
	task.wait(0.6)
	results.Removal = clean()
	local poolScope = Core.Begin({Origin = from, IsLocal = true}, 0.1)
	local part = Parts.Part(poolScope, Vector3.one, CFrame.new(from), Color3.new(1,1,1), 1)
	assert(part.Reflectance == 0 and part.Name == "VFXPart", "Pooled soap state leaked")
	poolScope:Finish()
	task.wait(0.1)
	results.PoolReset = clean()
	p:SetAttribute("VFXEnabled", false)
	cast(true)
	task.wait(0.1)
	results.Disabled = clean()
	assert(#errors == 0, table.concat(errors, "\n"))
end)
p:SetAttribute("VFXQuality", originalQuality)
p:SetAttribute("VFXEnabled", originalEnabled)
cam.CameraType = originalType cam.CFrame = originalCF cam.FieldOfView = originalFOV
log:Disconnect()
workspace:SetAttribute("BubbleTestReport", Http:JSONEncode({Passed = ok, Error = not ok and tostring(err) or nil, Results = results, Errors = errors}))
script:Destroy()
