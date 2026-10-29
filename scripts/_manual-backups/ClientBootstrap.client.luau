--!strict
-- Client entry point. Same Init-then-Start pattern as the server Bootstrap.
-- DataController starts last so every controller is already observing data.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Controllers = script.Parent:WaitForChild("Controllers")

local ORDER = {
	"HUDController",
	"ShopController",
	"IndexController",
	"TreeController",
	"FruitsController",
	"GardenController",
	"HotbarController",
	"CombatController",
	"EnemyViewController",
	"ZoneController",
	"SprintController",
	"StoreController",
	"UpgradesController",
	"DialogueController",
	"QuestController",
	"TutorialController",
	"AchievementsController",
	"GiftsController",
	"TeleportController",
	"PetController",
	"WitchController",
	"TrialController",
	"CameraLockController",
	"PackController",
	"CapsuleController",
	"HoverController",
	"DataController",
}

Net.Init()

local loaded = {}
for _, name in ORDER do
	loaded[name] = require(Controllers:WaitForChild(name)) :: any
end
for _, name in ORDER do
	loaded[name].Init()
end
for _, name in ORDER do
	loaded[name].Start()
end
