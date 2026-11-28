--!strict
--[[
	State – the client's copy of the server snapshot plus a change signal.
	The server is authoritative; this is only used to draw UI.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))

local State = {}

State.data = { ready = false } :: { [string]: any }
local changed = Instance.new("BindableEvent")
State.Changed = changed.Event
local notify = Instance.new("BindableEvent")
State.Notified = notify.Event -- (text, kind)

function State.set(newState: { [string]: any })
	State.data = newState
	State.receivedAt = os.clock()
	changed:Fire(newState)
end
State.receivedAt = os.clock()

function State.owns(category: string, id: string): boolean
	local owned = State.data.owned
	return owned ~= nil and owned[category .. ":" .. id] == true
end

function State.toast(text: string, kind: string?)
	notify:Fire(text, kind or "info")
end

function State.init()
	Net.event("StateSync").OnClientEvent:Connect(function(s)
		if type(s) == "table" then
			State.set(s)
		end
	end)
	Net.event("Notify").OnClientEvent:Connect(function(text, kind)
		if type(text) == "string" then
			State.toast(text, kind)
		end
	end)
	task.spawn(function()
		for _ = 1, 30 do
			local r = Net.call("GetState")
			if r.ok and r.state and r.state.ready then
				State.set(r.state)
				return
			end
			task.wait(1)
		end
	end)
end

return State
