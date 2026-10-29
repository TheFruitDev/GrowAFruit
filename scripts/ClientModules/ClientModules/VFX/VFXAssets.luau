--!strict
local Assets = {}
local templates: {[string]: Model} = {}
function Assets.Phoenix(scope: any): Model?
	local q = scope.Quality
	local template = templates[q]
	if not template then
		local root = game.ReplicatedStorage:FindFirstChild("Assets")
		local vfx = root and root:FindFirstChild("VFX")
		local ember = vfx and vfx:FindFirstChild("Ember")
		local move = ember and ember:FindFirstChild("EmberPhoenixRise")
		local source = move and move:FindFirstChild("Phoenix")
		if not source or not source:IsA("Model") then warn("Phoenix template missing") return nil end
		template = source:Clone()
		for _, p in template:GetDescendants() do
			if p:IsA("BasePart") then
				if (q == "Low" and p.Name ~= "PhoenixBody" and p.Name ~= "PhoenixWingLeft" and p.Name ~= "PhoenixWingRight" and p.Name ~= "PhoenixTail") or (q == "Medium" and p.Name:find("Flame")) then p:Destroy()
				elseif q == "Low" then p.Color = Color3.fromHex(p.Name == "PhoenixBody" and "FFE066" or "FF7A1A") end
			end
		end
		templates[q] = template
	end
	local model = scope:Acquire(template)
	model:ScaleTo(template:GetScale())
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			local original = template:FindFirstChild(p.Name, true) :: BasePart
			p.CFrame = original.CFrame p.Size = original.Size p.Transparency = 0
		end
	end
	return model
end
return Assets
