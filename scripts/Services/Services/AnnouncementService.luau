--!strict
-- Server-wide banners (rare restocks, rare grows) and personal toasts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)

local AnnouncementService = {}

function AnnouncementService.Announce(message: string, color: Color3?)
	Net.FireAll("Announce", message, (color or Color3.new(1, 1, 1)):ToHex())
end

function AnnouncementService.Notify(player: Player, message: string, color: Color3?)
	Net.Fire("Notify", player, message, color and color:ToHex() or nil)
end

function AnnouncementService.Init() end
function AnnouncementService.Start() end

return AnnouncementService
