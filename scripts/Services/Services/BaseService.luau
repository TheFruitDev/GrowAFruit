--!strict
-- Garden plots. One is assigned to each player when their data loads and released when they
-- leave. Progress lives in the profile, so a player can get a different physical plot on a
-- different server and everything is rebuilt from data.
--
-- Workspace.Bases.Anchors holds one invisible anchor Part per plot (front/gate = LookVector).
-- ServerStorage.Assets.Plot is the template cloned onto every anchor. Its pivot is the center
-- of the soil at ground level; plant positions are stored plot-local (X, Z) so they work on
-- any plot. Template children used by code: Soil, Sign, SpawnPoint, Collector.CollectPad, Plants.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local GameSettings = require(Shared.Config.GameSettings)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local DataService = require(script.Parent.DataService)

local BaseService = {}

BaseService.BaseAssigned = Signal.new() -- (player, plotModel)
BaseService.BaseReleased = Signal.new() -- (player, plotModel)

type Base = { Id: number, Model: Model, Owner: Player? }

local bases: { Base } = {}
local baseByPlayer: { [Player]: Base } = {}

local function setSign(base: Base, title: string, subtitle: string, image: string)
	local gui = base.Model:FindFirstChild("Sign") and (base.Model :: any).Sign:FindFirstChild("SignGui")
	if not gui then
		return
	end
	local frame = gui:FindFirstChildOfClass("Frame") :: Frame
	local ownerLabel = frame:FindFirstChild("OwnerName") :: TextLabel
	local subtitleLabel = frame:FindFirstChild("Subtitle") :: TextLabel
	local avatar = frame:FindFirstChild("Avatar") :: ImageLabel
	ownerLabel.Text = title
	subtitleLabel.Text = subtitle
	avatar.Image = image
end

local function resetBase(base: Base)
	base.Owner = nil
	base.Model:SetAttribute("OwnerUserId", 0)
	setSign(base, "Empty Garden", "Waiting for a gardener...", "")
end

local function teleportToBase(player: Player)
	local base = baseByPlayer[player]
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not base or not root or not character then
		return
	end
	local spawnPoint = base.Model:FindFirstChild("SpawnPoint") :: BasePart
	character:PivotTo(spawnPoint.CFrame + Vector3.new(0, 3.5, 0))
end

local function assign(player: Player, _data: any)
	if baseByPlayer[player] then
		return
	end
	local free: Base? = nil
	for _, base in bases do
		if base.Owner == nil then
			free = base
			break
		end
	end
	if not free then
		warn(`BaseService: no free plot for {player.Name} (server full?)`)
		return
	end

	free.Owner = player
	baseByPlayer[player] = free
	free.Model:SetAttribute("OwnerUserId", player.UserId)
	player:SetAttribute("BaseId", free.Id)

	local function subtitle(): string
		local data = DataService.Get(player)
		return `@{player.Name}  •  \u{2764} {data and data.Likes or 0}`
	end
	setSign(free, `{player.DisplayName}'s Garden`, subtitle(), "")
	free.Model:SetAttribute("Avatar", "")
	task.spawn(function()
		local ok, image = pcall(Players.GetUserThumbnailAsync, Players, player.UserId,
			Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size180x180)
		if ok and baseByPlayer[player] == free then
			free.Model:SetAttribute("Avatar", image)
			setSign(free, `{player.DisplayName}'s Garden`, subtitle(), image)
		end
	end)

	teleportToBase(player)
	BaseService.BaseAssigned:Fire(player, free.Model)
end

local function release(player: Player)
	local base = baseByPlayer[player]
	if not base then
		return
	end
	baseByPlayer[player] = nil
	BaseService.BaseReleased:Fire(player, base.Model)
	resetBase(base)
end

-- Public API ---------------------------------------------------------------------

function BaseService.GetBase(player: Player): Model?
	local base = baseByPlayer[player]
	return base and base.Model
end

-- World CFrame of a plot-local position on the soil surface.
function BaseService.PlotToWorld(player: Player, x: number, z: number): CFrame?
	local model = BaseService.GetBase(player)
	local soil = model and model:FindFirstChild("Soil") :: BasePart?
	if not model or not soil then
		return nil
	end
	local top = soil.Position.Y + soil.Size.Y / 2
	local pivot = model:GetPivot()
	local cf = pivot * CFrame.new(x, 0, z)
	return CFrame.new(cf.X, top, cf.Z) * pivot.Rotation
end

-- Is the player standing on or near their plot?
function BaseService.IsNearPlot(player: Player, distance: number): boolean
	local model = BaseService.GetBase(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not model or not root then
		return false
	end
	local localPos = model:GetPivot():PointToObjectSpace(root.Position)
	local half = GameSettings.PlotSize / 2
	return math.abs(localPos.X) <= half.X + distance and math.abs(localPos.Z) <= half.Y + distance
end

BaseService.TeleportToBase = teleportToBase

-- Redraw a player's sign (after their like count changed).
function BaseService.RefreshSign(player: Player)
	local base = baseByPlayer[player]
	local data = DataService.Get(player)
	if base and data then
		setSign(base, `{player.DisplayName}'s Garden`, `@{player.Name}  •  \u{2764} {data.Likes}`, base.Model:GetAttribute("Avatar") or "")
	end
end

-- Who owns plot baseId right now (nil if empty).
function BaseService.GetOwner(baseId: number): Player?
	local base = bases[baseId]
	return base and base.Owner
end

function BaseService.Init()
	local root = workspace:WaitForChild("Bases")
	local anchors = root:WaitForChild("Anchors"):GetChildren()
	table.sort(anchors, function(a, b)
		return (a:GetAttribute("BaseId") :: number) < (b:GetAttribute("BaseId") :: number)
	end)
	local template = ServerStorage.Assets.Plot
	for i, anchor in anchors do
		if i > GameSettings.MaxBases then
			break
		end
		local model = template:Clone()
		model.Name = `Base{i}`
		model:PivotTo((anchor :: BasePart).CFrame)
		model:SetAttribute("BaseId", i)
		model.Parent = root
		local base: Base = { Id = i, Model = model, Owner = nil }
		table.insert(bases, base)
		resetBase(base)
	end

	Net.On("GoToBase", teleportToBase)
end

function BaseService.Start()
	DataService.ProfileLoaded:Connect(assign)
	Players.PlayerRemoving:Connect(release)
	local function hookRespawn(player: Player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("HumanoidRootPart", 10)
			task.defer(teleportToBase, player)
		end)
	end
	Players.PlayerAdded:Connect(hookRespawn)
	for _, player in Players:GetPlayers() do
		hookRespawn(player)
	end
end

return BaseService
