--!strict
-- The local player's shop on the island, once the server has assigned one.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Plot = {}

function Plot.model(): Model?
	local name = Players.LocalPlayer:GetAttribute("SD_Plot")
	local map = Workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	if plots and type(name) == "string" then
		local plot = plots:FindFirstChild(name)
		if plot and plot:IsA("Model") then
			return plot
		end
	end
	return nil
end

function Plot.contains(inst: Instance): boolean
	local plot = Plot.model()
	return plot ~= nil and inst:IsDescendantOf(plot)
end

return Plot
