--!strict
--[[
	Net
	Declares every remote in one place. The server creates them at startup;
	clients wait for them. All client→server calls are RemoteFunctions that
	return a result table { ok = boolean, err = string?, ... } so the UI can
	always react (no silent failures, no stuck controls).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = {}

-- client → server (RemoteFunction)
Net.FUNCTIONS = {
	"GetState",
	"AcceptOrder",
	"CompleteStage",
	"CancelOrder",
	"ShipOrder",
	"BuyItem",
	"BuyUpgrade",
	"ClaimDaily",
	"SaveSettings",
	"PromptPremium",
	"FinishTutorial",
	"QuoteShip",
	"CafeBite",
	"BuyShelf",
	"TakeSquishy",
	"ReturnSquishy",
	"SqueezeCarry",
	"SetStoreName",
	"MinigameAction",
}

-- server → client (RemoteEvent)
Net.EVENTS = {
	"Notify", -- (text, kind)
	"StateSync", -- (state table)
	"MinigamePush", -- live board updates for a friend in the same puzzle
}

local folder: Folder? = nil

function Net.init()
	assert(RunService:IsServer(), "Net.init is server-only")
	local f = ReplicatedStorage:FindFirstChild("Remotes")
	if not f then
		f = Instance.new("Folder")
		f.Name = "Remotes"
		f.Parent = ReplicatedStorage
	end
	for _, name in Net.FUNCTIONS do
		if not f:FindFirstChild(name) then
			local rf = Instance.new("RemoteFunction")
			rf.Name = name
			rf.Parent = f
		end
	end
	for _, name in Net.EVENTS do
		if not f:FindFirstChild(name) then
			local re = Instance.new("RemoteEvent")
			re.Name = name
			re.Parent = f
		end
	end
	folder = f :: Folder
end

local function getFolder(): Folder
	if folder then
		return folder
	end
	local f = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	folder = f
	return f
end

function Net.fn(name: string): RemoteFunction
	return getFolder():WaitForChild(name) :: RemoteFunction
end

function Net.event(name: string): RemoteEvent
	return getFolder():WaitForChild(name) :: RemoteEvent
end

-- Client helper: invoke safely, never throws, always returns a table.
function Net.call(name: string, ...: any): { [string]: any }
	local rf = Net.fn(name)
	local ok, result = pcall(rf.InvokeServer, rf, ...)
	if not ok then
		return { ok = false, err = "Connection hiccup – please try again." }
	end
	if type(result) ~= "table" then
		return { ok = false, err = "Unexpected reply." }
	end
	return result
end

return Net
