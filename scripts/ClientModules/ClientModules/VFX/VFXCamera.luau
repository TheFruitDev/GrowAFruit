--!strict
-- Additive rotational impulses after the normal camera. No FOV ownership.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Core = require(script.Parent.VFXCore)
local Camera = {}
local impulses: {any} = {}
function Camera.Shake(strength: number, seconds: number)
	if Core.Quality() == "Low" or Players.LocalPlayer:GetAttribute("ReduceCameraMotion") then return end
	table.insert(impulses, {Start = os.clock(), Strength = math.min(strength, 1.4), Seconds = math.min(seconds, 0.25)})
end
RunService:BindToRenderStep("PhoenixVFXCamera", Enum.RenderPriority.Camera.Value + 1, function()
	local now = os.clock()
	local pitch, yaw = 0, 0
	for i = #impulses, 1, -1 do
		local e = impulses[i]
		local t = now - e.Start
		if t >= e.Seconds then table.remove(impulses, i)
		else
			local a = e.Strength * (1 - t / e.Seconds) ^ 2
			pitch += math.sin(t * 91) * a
			yaw += math.sin(t * 67) * a * 0.45
		end
	end
	local cam = workspace.CurrentCamera
	if cam and not Players.LocalPlayer:GetAttribute("ReduceCameraMotion") then
		cam.CFrame *= CFrame.Angles(math.rad(math.clamp(pitch, -1.4, 1.4)), math.rad(math.clamp(yaw, -0.7, 0.7)), 0)
	end
end)
function Camera.Flash(color: Color3, alpha: number, seconds: number)
	if Core.Quality() ~= "High" or Players.LocalPlayer:GetAttribute("ReduceFlashes") then return end
	local gui = Instance.new("ScreenGui")
	gui.Name = "PhoenixImpact"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 25
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1)
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.BackgroundTransparency = 1 - math.clamp(alpha, 0, 0.35)
	f.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	game:GetService("TweenService"):Create(f, TweenInfo.new(seconds), {BackgroundTransparency = 1}):Play()
	game:GetService("Debris"):AddItem(gui, math.min(seconds, 0.12) + 0.02)
end
return Camera
