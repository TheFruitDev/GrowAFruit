--!strict
-- Per-effect ownership, one clock, bounded pools and quality selection.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Input = game:GetService("UserInputService")
local CombatFX = require(script.Parent.Parent.CombatFX)
local Core = {}
local pools: {[Instance]: {Instance}} = {}
local scopes: {any} = {}
local serial = 0
local peaks = {Parts = 0, Emitters = 0, Lights = 0}
local function counts(root: Instance): any
	local c = {Parts = 0, Emitters = 0, Lights = 0}
	for _, p in root:GetDescendants() do
		if p:IsA("BasePart") then c.Parts += 1
		elseif p:IsA("ParticleEmitter") and p.Enabled then c.Emitters += 1
		elseif p:IsA("Light") and p.Enabled then c.Lights += 1 end
	end
	return c
end
function Core.Metrics(): any
	return {Live = counts(CombatFX.Folder()), Peak = table.clone(peaks), Active = #scopes}
end
function Core.ResetMetrics()
	peaks = {Parts = 0, Emitters = 0, Lights = 0}
end
function Core.Quality(): string
	local pick = Players.LocalPlayer:GetAttribute("VFXQuality")
	if pick == "High" or pick == "Medium" or pick == "Low" then return pick end
	local level = UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value
	if level > 0 and level <= 3 then return "Low" end
	if Input.TouchEnabled or (level > 0 and level <= 6) then return "Medium" end
	return "High"
end
function Core.IsNear(at: Vector3, range: number): boolean
	local cam = workspace.CurrentCamera
	return cam ~= nil and (cam.CFrame.Position - at).Magnitude <= range
end
function Core.Begin(ctx: any, lifetime: number): any
	serial += 1
	local quality = Core.Quality()
	if not ctx.IsLocal and not Core.IsNear(ctx.Origin, 120) then quality = "Low" end
	local enabled = Players.LocalPlayer:GetAttribute("VFXEnabled") ~= false
	if not ctx.IsLocal and not Core.IsNear(ctx.Origin, 250) then enabled = false end
	local folder = Instance.new("Folder")
	folder.Name = "PhoenixRise_" .. serial
	folder.Parent = CombatFX.Folder()
	local self: any = {Start = os.clock(), Quality = quality, Alive = true, Enabled = enabled, Folder = folder, Owned = {}, Updates = {}, Steps = {}, Character = ctx.Character, Random = Random.new(serial), Lifetime = lifetime}
	function self:Track(object: Instance, release: any?): Instance
		table.insert(self.Owned, {Object = object, Release = release})
		return object
	end
	function self:Release(object: Instance)
		for i = #self.Owned, 1, -1 do
			local entry = self.Owned[i]
			if entry.Object == object then
				table.remove(self.Owned, i)
				if entry.Release then entry.Release(object) else object:Destroy() end
				return
			end
		end
	end
	function self:Acquire(template: Instance): any
		local pool = pools[template]
		if not pool then pool = {} pools[template] = pool end
		local object = table.remove(pool) or template:Clone()
		object.Parent = self.Folder
		self:Track(object, function(inst: Instance)
			inst.Parent = nil
			if inst:IsA("BasePart") then
				inst:ClearAllChildren()
				inst.Transparency = 0
			end
			if #pool < 8 then table.insert(pool, inst) else inst:Destroy() end
		end)
		return object
	end
	function self:At(at: number, fn: () -> ())
		table.insert(self.Steps, {At = at, Do = fn, Done = false})
	end
	function self:Update(fn: (number, number) -> ())
		table.insert(self.Updates, fn)
	end
	function self:Finish()
		if not self.Alive then return end
		self.Alive = false
		for i = #self.Owned, 1, -1 do
			local e = self.Owned[i]
			if e.Release then e.Release(e.Object) else e.Object:Destroy() end
		end
		table.clear(self.Owned)
		self.Folder:Destroy()
	end
	table.insert(scopes, self)
	return self
end
RunService.Heartbeat:Connect(function(dt: number)
	for i = #scopes, 1, -1 do
		local s = scopes[i]
		local t = os.clock() - s.Start
		local hum = s.Character and s.Character:FindFirstChildOfClass("Humanoid")
		if t >= s.Lifetime or (s.Character and (not s.Character.Parent or (hum and hum.Health <= 0))) then s:Finish() end
		if s.Alive then
			local ok, err = pcall(function()
				for _, step in s.Steps do
					if not step.Done and t >= step.At then step.Done = true step.Do() end
				end
				for _, fn in s.Updates do fn(t, dt) end
			end)
			if not ok then s:Finish() warn("[PhoenixRise VFX]", err) end
		end
		if not s.Alive then table.remove(scopes, i) end
	end
	local live = counts(CombatFX.Folder())
	for k, v in live do peaks[k] = math.max(peaks[k], v) end
end)
return Core
