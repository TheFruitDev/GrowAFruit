--!strict
-- Client-side read-only mirror of the local player's saved data.
-- The server sends a full snapshot after ClientReady, then top-level key updates.
-- UI should use DataController.Observe(key, fn), which fires now (if loaded) and on every change.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)

local DataController = {}

DataController.Data = nil :: any
DataController.Loaded = Signal.new() -- (data)
DataController.Changed = Signal.new() -- (key, value)

function DataController.Get(key: string): any
	return DataController.Data and DataController.Data[key]
end

function DataController.Observe(key: string, fn: (any) -> ())
	if DataController.Data then
		task.spawn(fn, DataController.Data[key])
	end
	return DataController.Changed:Connect(function(changedKey, value)
		if changedKey == key then
			fn(value)
		end
	end)
end

function DataController.Init()
	Net.Listen("DataSync", function(key: string, value: any)
		if key == "*" then
			local first = DataController.Data == nil
			DataController.Data = value
			if first then
				DataController.Loaded:Fire(value)
			end
			for k, v in value do
				DataController.Changed:Fire(k, v)
			end
		elseif DataController.Data then
			DataController.Data[key] = value
			DataController.Changed:Fire(key, value)
		end
	end)
end

function DataController.Start()
	Net.Send("ClientReady")
end

return DataController
